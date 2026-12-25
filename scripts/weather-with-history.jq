# Sets .weather to $weather (a new reading, without history) and carries .weather.history
# forward, the same way Aurora does (aurora: src/modules/worldWeather/history.js):
#
# - The reading being replaced goes to the front of the history it already had, exactly as
#   it was published: same fetched_at_unix, same values, only these fields.
# - Never one published with an override on (.override set), never the current reading.
# - Every entry up to 9000 s (150 minutes) older than the new reading, plus the newest one
#   older than that (the reading still in force 150 minutes back); at most 24; newest first.
# - A change of units starts over (values are never converted).
#
# .weather.snow (the winter's weather record, which only Aurora writes: src/modules/worldWeather/snow.js)
# is kept exactly as it is in the file, so the world's snow stays on the ground meanwhile. Only
# this season's: 15 October to 30 April in Central Standard Time, by the new reading's time.
#
# Usage: jq --argjson weather "$weather_obj" -f scripts/weather-with-history.jq data/state.json

def is_reading: type == "object" and (.fetched_at_unix | type) == "number" and (.fetched_at_unix | floor) == .fetched_at_unix;
def entry: {fetched_at_unix, wind_speed, wind_gusts, wind_direction_deg, weather_ids, cloud_cover_percent, is_precipitating};

def history($prev; $cur):
  if ($prev | is_reading) and $prev.units == $cur.units then
    ((if $prev.fetched_at_unix != $cur.fetched_at_unix and ($prev.override == null) then [$prev | entry] else [] end)
      + [($prev.history // [])[]? | select(is_reading) | entry])
    | map(select(.fetched_at_unix < $cur.fetched_at_unix))
    | unique_by(.fetched_at_unix)
    | sort_by(-.fetched_at_unix)
    | ($cur.fetched_at_unix - 9000) as $cutoff
    | (map(select(.fetched_at_unix >= $cutoff)) + (map(select(.fetched_at_unix < $cutoff)) | .[:1]))
    | .[:24]
  else [] end;

# The date the snow season at $unix started, or null outside it.
def season($unix):
  (($unix - 21600) | todate) as $day
  | ($day[0:4] | tonumber) as $year
  | if $day[5:10] >= "10-15" then "\($year)-10-15"
    elif $day[5:10] <= "04-30" then "\($year - 1)-10-15"
    else null end;

($weather | del(.history, .snow)) as $cur
| season($cur.fetched_at_unix) as $season
| ((.weather | objects | .snow | objects
    | select($season != null and (.days | objects | .start_date) == $season) | {snow: .}) // {}) as $snow
| .weather = ($cur + $snow + {history: history(.weather; $cur)})
