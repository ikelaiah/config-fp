# Changelog

## 1.2.0

**[Download config-fp-full.zip](https://github.com/ikelaiah/config-fp/releases/download/v1.2.0/config-fp-full.zip)** for all adapters and bundled parsers. Choose [config-fp-core.zip](https://github.com/ikelaiah/config-fp/releases/download/v1.2.0/config-fp-core.zip) for defaults, overrides, environment variables and command-line arguments using only the RTL. Both target FPC 3.2.2.

- Chain typed writes with `WithDefault` and `WithValue`. Use `MissingKeys` to collect absent and null settings before startup. Existing procedural calls still work.
- Load INI, JSON, TOML, YAML and dotenv from UTF-8 text or bounded streams. The caller owns the stream and can free it immediately after creating the source. Zero bytes read means EOF.
- Use `DotEnvText` and `DotEnvStream` for strict validation before prefix filtering. Manual builds of `Config.DotEnv` need dotenv-fp v1.4.0 or a compatible later version. Full includes dotenv-fp v1.9.0 with interpolation disabled. For compatibility, `DotEnvFile` still reopens the file after preflight and can accept embedded NULs. Use a stable file or supply checked bytes.
- Export merged settings with `ConfigToJSON`. Text becomes JSON strings. Output omits origins and includes secrets without redaction. The JSON reader also preserves escaped NULs.
- Try the Startup example in either ZIP or the LazarusSettings console project in Full. GitHub's automatic source archives omit bundled parsers.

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
