"""Weather Underground protocol receiver.

The station sends `GET /weatherstation/updateweatherstation.php?...` to
rtupdate.wunderground.com, which local DNS points here. Each upload is stored
in PostgreSQL (raw imperial values plus metric conversions) and, optionally,
relayed unchanged to the real Weather Underground.

Configuration (environment):
  WX_LISTEN_HOST / WX_LISTEN_PORT  bind address (default 0.0.0.0:80)
  WX_DSN                           libpq connection string (default: peer auth on the local socket)
  WX_RELAY_URL                     upstream base URL; empty disables relaying
  WX_STATION_ID                    if set, uploads with any other ID are rejected
"""

from __future__ import annotations

import json
import logging
import os
import queue
import threading
import urllib.error
import urllib.request
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qsl, urlsplit

import psycopg

LOG = logging.getLogger("wx-receiver")

UPLOAD_PATH = "/weatherstation/updateweatherstation.php"
SECRET_PARAMS = frozenset({"PASSWORD"})
MISSING = frozenset({"", "-9999", "-9999.0", "-9999.00", "NaN", "nan"})
RELAY_QUEUE_MAX = 500
RELAY_TIMEOUT_S = 15

SCHEMA = """
CREATE TABLE IF NOT EXISTS observations (
    id              bigserial PRIMARY KEY,
    received_at     timestamptz NOT NULL DEFAULT now(),
    station_time    timestamptz,
    station_id      text,
    temp_c          double precision,
    dewpoint_c      double precision,
    windchill_c     double precision,
    humidity_pct    double precision,
    wind_dir_deg    double precision,
    wind_speed_kmh  double precision,
    wind_gust_kmh   double precision,
    rain_mm         double precision,
    daily_rain_mm   double precision,
    pressure_hpa    double precision,
    solar_wm2       double precision,
    uv_index        double precision,
    indoor_temp_c   double precision,
    indoor_humidity_pct double precision,
    raw             jsonb NOT NULL
);
CREATE INDEX IF NOT EXISTS observations_received_at_idx ON observations (received_at);
"""

INSERT = """
INSERT INTO observations (
    station_time, station_id, temp_c, dewpoint_c, windchill_c, humidity_pct,
    wind_dir_deg, wind_speed_kmh, wind_gust_kmh, rain_mm, daily_rain_mm,
    pressure_hpa, solar_wm2, uv_index, indoor_temp_c, indoor_humidity_pct, raw
) VALUES (
    %(station_time)s, %(station_id)s, %(temp_c)s, %(dewpoint_c)s, %(windchill_c)s, %(humidity_pct)s,
    %(wind_dir_deg)s, %(wind_speed_kmh)s, %(wind_gust_kmh)s, %(rain_mm)s, %(daily_rain_mm)s,
    %(pressure_hpa)s, %(solar_wm2)s, %(uv_index)s, %(indoor_temp_c)s, %(indoor_humidity_pct)s, %(raw)s
)
"""


def _num(params: dict[str, str], key: str) -> float | None:
    value = params.get(key)
    if value is None or value.strip() in MISSING:
        return None
    try:
        return float(value)
    except ValueError:
        return None


def _f_to_c(f: float | None) -> float | None:
    return None if f is None else round((f - 32.0) * 5.0 / 9.0, 2)


def _scale(v: float | None, factor: float, ndigits: int = 2) -> float | None:
    return None if v is None else round(v * factor, ndigits)


def _station_time(raw: str | None) -> datetime | None:
    if not raw or raw == "now":
        return None
    try:
        return datetime.strptime(raw, "%Y-%m-%d %H:%M:%S").replace(tzinfo=timezone.utc)
    except ValueError:
        return None


def to_row(params: dict[str, str]) -> dict[str, object]:
    """Convert WU imperial parameters to a metric observation row."""
    redacted = {k: v for k, v in params.items() if k not in SECRET_PARAMS}
    return {
        "station_time": _station_time(params.get("dateutc")),
        "station_id": params.get("ID"),
        "temp_c": _f_to_c(_num(params, "tempf")),
        "dewpoint_c": _f_to_c(_num(params, "dewptf")),
        "windchill_c": _f_to_c(_num(params, "windchillf")),
        "humidity_pct": _num(params, "humidity"),
        "wind_dir_deg": _num(params, "winddir"),
        "wind_speed_kmh": _scale(_num(params, "windspeedmph"), 1.609344),
        "wind_gust_kmh": _scale(_num(params, "windgustmph"), 1.609344),
        "rain_mm": _scale(_num(params, "rainin"), 25.4),
        "daily_rain_mm": _scale(_num(params, "dailyrainin"), 25.4),
        "pressure_hpa": _scale(_num(params, "baromin"), 33.8638866667),
        "solar_wm2": _num(params, "solarradiation"),
        "uv_index": _num(params, "UV"),
        "indoor_temp_c": _f_to_c(_num(params, "indoortempf")),
        "indoor_humidity_pct": _num(params, "indoorhumidity"),
        "raw": json.dumps(redacted),
    }


class Store:
    """One connection, reopened on failure; inserts are serialised by a lock."""

    def __init__(self, dsn: str) -> None:
        self._dsn = dsn
        self._lock = threading.Lock()
        self._conn: psycopg.Connection | None = None

    def _connect(self) -> psycopg.Connection:
        if self._conn is None or self._conn.closed:
            self._conn = psycopg.connect(self._dsn, autocommit=True)
        return self._conn

    def init_schema(self) -> None:
        with self._lock:
            self._connect().execute(SCHEMA)

    def insert(self, row: dict[str, object]) -> None:
        with self._lock:
            try:
                self._connect().execute(INSERT, row)
            except psycopg.OperationalError:
                # Connection dropped (e.g. postgres restart): retry once on a fresh one.
                self._conn = None
                self._connect().execute(INSERT, row)


class Relay:
    """Forwards uploads to the real WU on a background thread so the station never waits."""

    def __init__(self, base_url: str) -> None:
        self._base = base_url.rstrip("/")
        self._queue: queue.Queue[str] = queue.Queue(maxsize=RELAY_QUEUE_MAX)
        threading.Thread(target=self._run, name="wu-relay", daemon=True).start()

    def submit(self, query: str) -> None:
        try:
            self._queue.put_nowait(query)
        except queue.Full:
            LOG.warning("relay queue full; dropping upload")

    def _run(self) -> None:
        while True:
            query = self._queue.get()
            url = f"{self._base}{UPLOAD_PATH}?{query}"
            try:
                with urllib.request.urlopen(url, timeout=RELAY_TIMEOUT_S) as resp:
                    body = resp.read(200).decode("utf-8", "replace").strip()
                if body.lower() != "success":
                    LOG.warning("WU relay answered %r", body)
            except (urllib.error.URLError, OSError) as exc:
                LOG.warning("WU relay failed: %s", exc)


def make_handler(store: Store, relay: Relay | None, station_id: str | None):
    class Handler(BaseHTTPRequestHandler):
        server_version = "Apache"  # what the console expects to talk to; cosmetic only

        def do_GET(self) -> None:  # noqa: N802 (http.server naming)
            parts = urlsplit(self.path)
            if parts.path != UPLOAD_PATH:
                self._reply(404, "not found")
                return

            params = dict(parse_qsl(parts.query, keep_blank_values=True))
            if station_id and params.get("ID") != station_id:
                LOG.warning("rejected upload for station %r", params.get("ID"))
                self._reply(401, "unauthorized")
                return

            try:
                store.insert(to_row(params))
            except Exception:  # noqa: BLE001 - keep serving; the station retries
                LOG.exception("failed to store observation")
                self._reply(500, "error")
                return

            if relay is not None:
                relay.submit(parts.query)
            self._reply(200, "success")

        def _reply(self, status: int, body: str) -> None:
            data = (body + "\n").encode()
            self.send_response(status)
            self.send_header("Content-Type", "text/plain")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, fmt: str, *args) -> None:
            # Default logging would print the full query string, PASSWORD included.
            LOG.debug("%s %s", self.address_string(), fmt % args)

    return Handler


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    host = os.environ.get("WX_LISTEN_HOST", "0.0.0.0")
    port = int(os.environ.get("WX_LISTEN_PORT", "80"))
    dsn = os.environ.get("WX_DSN", "")
    relay_url = os.environ.get("WX_RELAY_URL", "").strip()
    station_id = os.environ.get("WX_STATION_ID", "").strip() or None

    store = Store(dsn)
    store.init_schema()
    relay = Relay(relay_url) if relay_url else None

    server = ThreadingHTTPServer((host, port), make_handler(store, relay, station_id))
    LOG.info("listening on %s:%d (relay: %s)", host, port, relay_url or "disabled")
    server.serve_forever()


if __name__ == "__main__":
    main()
