(.results // .)
| group_by(.attr // .name // "unknown")
| map({
    attr: (.[0].attr // .[0].name // "unknown"),
    eval: (([.[] | select(.type == "EVAL") | .duration] | add) // 0),
    build: (([.[] | select(.type == "BUILD") | .duration] | add) // 0),
    cacheStatus: (([.[] | .cacheStatus // empty] | first) // "n/a")
  })
| sort_by(-(.build + .eval))
| .[]
| "\(.attr)\tEVAL=\(.eval)s\tBUILD=\(.build)s\tcacheStatus=\(.cacheStatus)"
