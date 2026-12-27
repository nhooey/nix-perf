def sanitize:
  tostring | gsub("[^A-Za-z0-9._-]"; "_") | gsub("_+"; "_");

(if type == "object" then (.results // []) elif type == "array" then . else [] end)
| .[]
| (.attr // .name) as $attr
| (.duration // .buildDuration // .build_duration) as $dur
| select($attr != null and ($dur | type) == "number" and (.type == null or .type == "BUILD"))
| "build.\($attr | sanitize).duration_s\t\($dur)"
