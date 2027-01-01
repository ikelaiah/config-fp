# Changelog

## 1.1.0

**[Download config-fp-full.zip](https://github.com/ikelaiah/config-fp/releases/download/v1.1.0/config-fp-full.zip)** for all inputs. The [core ZIP](https://github.com/ikelaiah/config-fp/releases/download/v1.1.0/config-fp-core.zip) includes defaults, overrides, environment and command-line support using only the RTL.

- Full includes INI and JSON adapters plus toml-fp 1.2.0, yaml-fp 1.1.5 and dotenv-fp 1.3.0 with their MIT licenses. No separate parser downloads are needed.
- Both archives include a compiler response file. From the extracted directory run `fpc @config-fp.cfg examples/Basic/Basic.lpr`. Full also includes the `config_fp_full` Lazarus package.
- GitHub Actions tests both ZIPs on Windows and Linux before publishing them with SHA-256 checksums. GitHub's automatic source archives omit the bundled parsers.
- Existing unit paths and APIs are unchanged. [Read the quick start](https://ikelaiah.github.io/config-fp/).

## 1.0.0 — 2027-01-01

- Added an RTL-only configuration core with typed reads, validation, origin tracking and atomic source merging.
- Added optional environment, command-line, INI, JSON, TOML, YAML and dotenv sources. Applications control precedence by call order.
- Added independent Lazarus runtime packages, an external-source example, offline deployment examples and dependency audits.
- Added resource limits, checked builds with heap tracing and a [performance baseline](tests/benchmarks/README.md).

The release matrix covers FPC 3.2.2 on Windows x86-64 with Lazarus 4.8 and Linux x86-64 with Lazarus 3.0. Review [parser limitations](docs/Adapters.md) before deployment, especially the dotenv preflight race and parser allocations before conversion. FPC 3.2.2 emits generic dictionary enumerator warnings while compiling the pinned TOML dependency. They remain visible in normal builds.
