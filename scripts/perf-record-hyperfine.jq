def sanitize:
  tostring | gsub("[^A-Za-z0-9._-]"; "_") | gsub("_+"; "_");

(.results // [])
| .[]
| (.name // .command) as $label
| (.summary.time_wall_clock.mean // .mean) as $mean
| select($label != null and ($mean | type) == "number")
| "cli.\($label | sanitize).\($workload | sanitize)_ms\t\($mean * 1000.0)"
