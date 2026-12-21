# Parity tooling

`diff.lua` compares two API-surface snapshots (JSON produced by an extractor) and reports missing or
extra names. The ox_lib extractors and goldens were removed with the hosted ox_lib (kora_lib no longer
hosts ox_lib).

```sh
lua5.4 .workspace/tools/parity/diff.lua <golden.json> <surface.json> [--fail-on missing|extra|both] [--soft prefix,prefix]
```
