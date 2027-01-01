# Changelog

## Unreleased

- Added an RTL-only configuration core with typed reads, validation, origin tracking and atomic source merging.
- Added optional environment, command-line, INI, JSON, TOML, YAML and dotenv sources. Applications control precedence by call order.
- Added independent Lazarus runtime packages, an external-source example, offline deployment examples and dependency audits.
- Added resource limits, checked builds with heap tracing and a [performance baseline](tests/benchmarks/README.md).

Windows x86-64 was verified with FPC 3.2.2 and Lazarus 4.8. Linux x86-64 and hosted workflow execution remain pending. Review [parser limitations](docs/Adapters.md) before deployment, especially the dotenv preflight race and parser allocations before conversion. FPC 3.2.2 emits generic dictionary enumerator warnings while compiling the pinned TOML dependency. They remain visible in normal builds.
