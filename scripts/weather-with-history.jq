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
# is kept exactly as it is in the file, so the world's snow stays on the ground meanwhile.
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

($weather | del(.history, .snow)) as $cur
| ((.weather | objects | .snow | objects | {snow: .}) // {}) as $snow
| .weather = ($cur + $snow + {history: history(.weather; $cur)})
