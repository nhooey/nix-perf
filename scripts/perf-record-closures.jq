def sanitize:
  tostring | gsub("[^A-Za-z0-9._-]"; "_") | gsub("_+"; "_");

.[]
| select(.variant != null and (.bytes | type) == "number")
| "closure.\(.variant | sanitize).bytes\t\(.bytes | floor)"
