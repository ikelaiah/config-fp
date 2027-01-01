# Release baseline

Run `python -B tests/benchmarks/run.py` from the project root. The script builds with `fpc -B -O2 -Fusrc`, using temporary unit and executable paths. Each size runs five times in fresh processes. The figures below are medians on Windows x86-64 build 26300, Intel Core i7-11800H, FPC 3.2.2. Timings are informational.

| Settings | Load ms | Replace 10% ms | 10,000 reads ms | Peak heap through merge, bytes |
|---:|---:|---:|---:|---:|
| 100 | 0.333 | 0.094 | 18.488 | 48,128 |
| 1,000 | 3.524 | 2.088 | 12.689 | 451,520 |
| 10,000 | 33.313 | 16.952 | 19.827 | 4,486,272 |

Half the integer settings are at the root and half under one nested object. The second layer replaces two entries in every twenty. The test checks the initial value and all 10,000 reads, including unchanged values. The Windows clock is QueryPerformanceCounter. Linux uses GetTickCount64, so sub-millisecond intervals may report zero. Peak memory is the Pascal allocator high-water mark since process start sampled immediately after the merge, including the retained path list. It excludes later lookups and is distinct from process RSS.

The initial linear scan took 481.222 ms to load 10,000 settings, 140.659 ms to merge and 454.998 ms for reads, with a 4,285,280 byte peak. Grouping 100 settings per object reduced the load median to 45.886 ms in a diagnostic run. Objects with at least 64 children now build an RTL sorted index on first lookup and retain the original insertion order. Smaller objects still use a linear scan. Index maintenance and runtime noise can outweigh the benefit for small inputs.

## Compatibility record

Windows x86-64 checked builds use `-B -gh -gl -Cr -Co -Ci`. Release checks use `-B -O2`. Both use `-n` and explicit unit paths, with compiler traces checked for unexpected imports. The scripts log the resolved RTL path and selected package paths. The [workflow](../../.github/workflows/ci.yml) checks the same suites on Linux x86-64 with FPC 3.2.2 and Lazarus 3.0. Each checked consumer writes a fresh heap report to a temporary file so buffered console output cannot hide the result.

| Suite | Checks per mode |
|---|---:|
| Core, layers, independent source | 60 + 146 + 30 |
| Environment and CLI | 61 |
| File helper | 15 |
| INI, JSON, TOML, YAML, dotenv | 20 + 34 + 21 + 31 + 18 |
| Combined | 22 |
| Total | 458 |

All checked runs on Windows reported zero unfreed blocks. Basic, Deployment and Weather also ran in both modes. The core-only build excluded the entire optional source tree. The FCL probe succeeded with the normal toolchain and failed specifically on missing fpjson in the restricted build. Eight isolated package consumers passed with Lazarus 4.8 and FPC 3.2.2. Parser versions and transitive packages are listed in [Adapters](../../docs/Adapters.md).
