# Grafana dashboard for the weather station, as a Nix attrset (rendered to JSON).
# Queries bucket by $__interval (min 1m) because the station uploads every ~12s.
{
  datasourceUid,
  timeZone,
}:

let
  ds = {
    type = "grafana-postgresql-datasource";
    uid = datasourceUid;
  };

  # Start of the current local day, as timestamptz.
  todayStart = "(date_trunc('day', now() AT TIME ZONE '${timeZone}') AT TIME ZONE '${timeZone}')";
  localDay = "(date_trunc('day', received_at AT TIME ZONE '${timeZone}') AT TIME ZONE '${timeZone}')";

  target = format: rawSql: {
    refId = "A";
    datasource = ds;
    editorMode = "code";
    rawQuery = true;
    inherit format rawSql;
  };

  series = cols: ''
    SELECT $__timeGroupAlias(received_at, $__interval), ${cols}
    FROM observations
    WHERE $__timeFilter(received_at)
    GROUP BY 1 ORDER BY 1
  '';

  pos = x: y: w: h: { inherit x y w h; };

  fixed = c: {
    mode = "fixed";
    fixedColor = c;
  };

  # ── Stat tiles ──────────────────────────────────────────────────────────
  stat =
    {
      title,
      gridPos,
      sql,
      format ? "time_series",
      unit,
      decimals ? 1,
      color ? fixed "text",
      graph ? true,
      min ? null,
      max ? null,
      mappings ? [ ],
      calcs ? [ "lastNotNull" ],
      textMode ? "value",
    }:
    {
      type = "stat";
      inherit title gridPos;
      datasource = ds;
      interval = "1m";
      targets = [ (target format sql) ];
      fieldConfig = {
        defaults = {
          inherit unit decimals color mappings;
        }
        // (if min == null then { } else { inherit min; })
        // (if max == null then { } else { inherit max; });
        overrides = [ ];
      };
      options = {
        reduceOptions = {
          inherit calcs;
          fields = "";
          values = false;
        };
        colorMode = "value";
        graphMode = if graph then "area" else "none";
        justifyMode = "center";
        inherit textMode;
        textSize = { };
        wideLayout = true;
        showPercentChange = false;
        orientation = "auto";
      };
    };

  # ── Time series ─────────────────────────────────────────────────────────
  timeseries =
    {
      title,
      gridPos,
      sql,
      unit,
      color,
      overrides ? [ ],
      bars ? false,
      timeFrom ? null,
      interval ? "1m",
      gradientMode ? "opacity",
      min ? null,
      max ? null,
      decimals ? 1,
    }:
    {
      type = "timeseries";
      inherit title gridPos interval;
      datasource = ds;
      targets = [ (target "time_series" sql) ];
      fieldConfig = {
        defaults = {
          inherit unit color decimals;
          custom = {
            drawStyle = if bars then "bars" else "line";
            lineInterpolation = "smooth";
            lineWidth = 2;
            fillOpacity = if bars then 80 else 18;
            inherit gradientMode;
            showPoints = "never";
            spanNulls = 600000; # bridge gaps up to 10 min
            axisBorderShow = false;
            axisPlacement = "auto";
            barAlignment = 0;
            barWidthFactor = 0.7;
          };
        }
        // (if min == null then { } else { inherit min; })
        // (if max == null then { } else { inherit max; });
        inherit overrides;
      };
      options = {
        legend = {
          displayMode = "list";
          placement = "bottom";
          showLegend = true;
          calcs = [ ];
        };
        tooltip = {
          mode = "multi";
          sort = "none";
        };
      };
    }
    // (if timeFrom == null then { } else { inherit timeFrom; });

  byName = name: props: {
    matcher = {
      id = "byName";
      options = name;
    };
    properties = props;
  };
  prop = id: value: { inherit id value; };

  dashedLine = [
    (prop "custom.lineStyle" {
      fill = "dash";
      dash = [
        6
        6
      ];
    })
    (prop "custom.fillOpacity" 0)
    (prop "custom.lineWidth" 1)
  ];

  tempScale = {
    mode = "continuous-BlYlRd";
  };

  compass = [
    {
      type = "range";
      options = {
        from = 0;
        to = 22.5;
        result.text = "N";
      };
    }
  ]
  ++ map
    (p: {
      type = "range";
      options = {
        from = p.from;
        to = p.from + 45;
        result.text = p.text;
      };
    })
    [
      {
        from = 22.5;
        text = "NE";
      }
      {
        from = 67.5;
        text = "E";
      }
      {
        from = 112.5;
        text = "SE";
      }
      {
        from = 157.5;
        text = "S";
      }
      {
        from = 202.5;
        text = "SW";
      }
      {
        from = 247.5;
        text = "W";
      }
      {
        from = 292.5;
        text = "NW";
      }
    ]
  ++ [
    {
      type = "range";
      options = {
        from = 337.5;
        to = 360.1;
        result.text = "N";
      };
    }
  ];
in
{
  uid = "weather-station";
  title = "Weather";
  tags = [ "weather" ];
  timezone = "browser";
  refresh = "1m";
  time = {
    from = "now-24h";
    to = "now";
  };
  timepicker.refresh_intervals = [
    "30s"
    "1m"
    "5m"
    "15m"
  ];
  graphTooltip = 1; # shared crosshair
  editable = true;
  schemaVersion = 39;
  panels = [
    # ── Row 1: now ──
    (stat {
      title = "Temperature";
      gridPos = pos 0 0 4 5;
      sql = series ''avg(temp_c) AS "Temperature"'';
      unit = "celsius";
      color = tempScale;
      min = 0;
      max = 40;
    })
    (stat {
      title = "Today high / low";
      gridPos = pos 4 0 4 5;
      format = "table";
      sql = ''SELECT max(temp_c) AS "High", min(temp_c) AS "Low" FROM observations WHERE received_at >= ${todayStart}'';
      unit = "celsius";
      color = tempScale;
      min = 0;
      max = 40;
      graph = false;
      textMode = "value_and_name";
    })
    (stat {
      title = "Humidity";
      gridPos = pos 8 0 4 5;
      sql = series ''avg(humidity_pct) AS "Humidity"'';
      unit = "humidity";
      decimals = 0;
      color = fixed "#5794F2";
    })
    (stat {
      title = "Dew point";
      gridPos = pos 12 0 4 5;
      sql = series ''avg(dewpoint_c) AS "Dew point"'';
      unit = "celsius";
      color = fixed "#73BF69";
    })
    (stat {
      title = "Wind";
      gridPos = pos 16 0 4 5;
      sql = series ''avg(wind_speed_kmh) AS "Wind"'';
      unit = "velocitykmh";
      color = fixed "#FADE2A";
    })
    (stat {
      title = "Pressure";
      gridPos = pos 20 0 4 5;
      sql = series ''avg(pressure_hpa) AS "Pressure"'';
      unit = "pressurehpa";
      color = fixed "#B877D9";
    })

    # ── Row 2: today ──
    (stat {
      title = "Rain today";
      gridPos = pos 0 5 4 3;
      format = "table";
      sql = "SELECT daily_rain_mm AS \"Rain\" FROM observations ORDER BY id DESC LIMIT 1";
      unit = "lengthmm";
      color = fixed "#8AB8FF";
      graph = false;
    })
    (stat {
      title = "Wind direction";
      gridPos = pos 4 5 4 3;
      format = "table";
      sql = "SELECT wind_dir_deg AS \"Direction\" FROM observations ORDER BY id DESC LIMIT 1";
      unit = "none";
      color = fixed "text";
      graph = false;
      mappings = compass;
    })
    (stat {
      title = "Max gust today";
      gridPos = pos 8 5 4 3;
      format = "table";
      sql = ''SELECT max(wind_gust_kmh) AS "Gust" FROM observations WHERE received_at >= ${todayStart}'';
      unit = "velocitykmh";
      color = fixed "#FF9830";
      graph = false;
    })
    (stat {
      title = "Indoor";
      gridPos = pos 12 5 4 3;
      sql = series ''avg(indoor_temp_c) AS "Indoor"'';
      unit = "celsius";
      color = fixed "text";
      graph = false;
    })
    (stat {
      title = "Indoor humidity";
      gridPos = pos 16 5 4 3;
      sql = series ''avg(indoor_humidity_pct) AS "Indoor humidity"'';
      unit = "humidity";
      decimals = 0;
      color = fixed "text";
      graph = false;
    })
    (stat {
      title = "Last reading";
      gridPos = pos 20 5 4 3;
      format = "table";
      sql = "SELECT extract(epoch FROM max(received_at)) * 1000 AS \"Last reading\" FROM observations";
      unit = "dateTimeFromNow";
      color = fixed "text";
      graph = false;
    })

    # ── Trends ──
    (timeseries {
      title = "Temperature";
      gridPos = pos 0 8 16 10;
      sql = series ''avg(temp_c) AS "Outdoor", avg(dewpoint_c) AS "Dew point", avg(indoor_temp_c) AS "Indoor"'';
      unit = "celsius";
      color = tempScale;
      gradientMode = "scheme";
      overrides = [
        (byName "Dew point" [
          (prop "color" (fixed "#73BF69"))
          (prop "custom.gradientMode" "opacity")
          (prop "custom.fillOpacity" 0)
        ])
        (byName "Indoor" (
          [
            (prop "color" (fixed "#8e8e8e"))
            (prop "custom.gradientMode" "none")
          ]
          ++ dashedLine
        ))
      ];
    })
    (timeseries {
      title = "Humidity";
      gridPos = pos 16 8 8 10;
      sql = series ''avg(humidity_pct) AS "Outdoor", avg(indoor_humidity_pct) AS "Indoor"'';
      unit = "humidity";
      color = fixed "#5794F2";
      min = 0;
      max = 100;
      decimals = 0;
      overrides = [ (byName "Indoor" ([ (prop "color" (fixed "#8e8e8e")) ] ++ dashedLine)) ];
    })
    (timeseries {
      title = "Wind";
      gridPos = pos 0 18 12 9;
      sql = series ''avg(wind_speed_kmh) AS "Average", max(wind_gust_kmh) AS "Gust"'';
      unit = "velocitykmh";
      color = fixed "#FADE2A";
      min = 0;
      overrides = [ (byName "Gust" ([ (prop "color" (fixed "#FF9830")) ] ++ dashedLine)) ];
    })
    (timeseries {
      title = "Pressure";
      gridPos = pos 12 18 12 9;
      sql = series ''avg(pressure_hpa) AS "Pressure"'';
      unit = "pressurehpa";
      color = fixed "#B877D9";
      # A filled area pins the axis to 0; draw a line over a typical range instead.
      overrides = [
        (byName "Pressure" [
          (prop "custom.fillOpacity" 0)
          (prop "custom.axisSoftMin" 1000)
          (prop "custom.axisSoftMax" 1025)
        ])
      ];
    })

    # ── Last 30 days ──
    (timeseries {
      title = "Daily rain · 30 days";
      gridPos = pos 0 27 12 8;
      timeFrom = "30d";
      interval = "1d";
      bars = true;
      sql = ''
        SELECT ${localDay} AS time, max(daily_rain_mm) AS "Rain"
        FROM observations
        WHERE $__timeFilter(received_at)
        GROUP BY 1 ORDER BY 1
      '';
      unit = "lengthmm";
      color = fixed "#8AB8FF";
      min = 0;
    })
    (timeseries {
      title = "Daily high / low · 30 days";
      gridPos = pos 12 27 12 8;
      timeFrom = "30d";
      interval = "1d";
      sql = ''
        SELECT ${localDay} AS time, max(temp_c) AS "High", min(temp_c) AS "Low"
        FROM observations
        WHERE $__timeFilter(received_at)
        GROUP BY 1 ORDER BY 1
      '';
      unit = "celsius";
      color = fixed "#F2495C";
      overrides = [ (byName "Low" [ (prop "color" (fixed "#5794F2")) ]) ];
    })
  ];
}
