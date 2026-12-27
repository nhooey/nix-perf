def format_bytes:
  if . >= 1073741824 then
    (((. / 1073741824) * 10 | round) / 10 | tostring) + " GiB"
  elif . >= 1048576 then
    (((. / 1048576) * 10 | round) / 10 | tostring) + " MiB"
  elif . >= 1024 then
    (((. / 1024) * 10 | round) / 10 | tostring) + " KiB"
  else
    (tostring) + " B"
  end;

def info_map:
  if type == "object" then .
  elif type == "array" then
    reduce .[] as $item ({}; .[$item.path] = $item)
  else {}
  end;

(info_map) as $info
| ($built[0] // [])
| map(
    ($info[.store_path].closureSize // 0) as $bytes
    | . + {
        bytes: $bytes,
        human: ($bytes | format_bytes)
      }
  )
