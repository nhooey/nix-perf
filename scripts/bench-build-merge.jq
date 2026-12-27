def results_of:
  if type == "object" then (.results // [])
  elif type == "array" then .
  else []
  end;

def tag_group($prefix):
  map(
    (.attr // .name // "unknown") as $attr
    | . + {
        attr: (
          if ($attr | startswith($prefix + ".")) or ($attr == $prefix) then
            $attr
          else
            ($prefix + "." + $attr)
          end
        )
      }
  );

{
  system: $system,
  results: [
    .[]
    | .group as $g
    | (.data | results_of | tag_group($g))[]
  ]
}
