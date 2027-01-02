![config-fp — Layered settings with an RTL-only core](docs/assets/config-fp.svg)

# config-fp

**[Download config-fp-full.zip](https://github.com/ikelaiah/config-fp/releases/download/v1.2.0/config-fp-full.zip)** · [Download config-fp-core.zip](https://github.com/ikelaiah/config-fp/releases/download/v1.2.0/config-fp-core.zip) · [SHA256SUMS](https://github.com/ikelaiah/config-fp/releases/download/v1.2.0/SHA256SUMS)

Choose **Full** for all supported formats. It includes toml-fp, yaml-fp and dotenv-fp under `vendor/`. Choose **Core** for defaults, overrides, environment variables and command-line arguments using only the RTL. Neither ZIP requires Git or Python. GitHub’s automatic source archives omit the bundled parsers.

[Online documentation](https://ikelaiah.github.io/config-fp/) · [API reference](docs/API.md) · [Supported inputs](docs/Adapters.md)

Layer application settings in Free Pascal and ask where a value came from. The core uses four units and the Free Pascal runtime library (RTL). Applications choose each input explicitly. There is no global configuration or automatic file search.

## Start with either v1.2.0 ZIP

Extract the ZIP into its own directory. From that directory, run the following command with FPC 3.2.2.

```sh
fpc @config-fp.cfg examples/Basic/Basic.lpr
```

In PowerShell, quote the response file as `'@config-fp.cfg'`. Run `examples/Basic/Basic` on Linux or `.\examples\Basic\Basic.exe` on Windows. Expect `Listening on localhost:9000`.

With Full, try `fpc @config-fp.cfg examples/Weather/Weather.lpr` and run the executable from `examples/Weather`. In Lazarus, open `packages/lazarus/config_fp_full.lpk` and add it to your project dependencies. See [setup and requirements](docs/Adapters.md) for other layouts and FCL requirements.

## Build from a Git checkout

Add `src` to the unit path. [Basic](https://github.com/ikelaiah/config-fp/blob/main/examples/Basic/Basic.lpr) runs with just that directory. From the project root, create an empty `build` directory and compile the example.

```sh
mkdir build
fpc -B -Fusrc -FUbuild -FEbuild examples/Basic/Basic.lpr
```

Run `build/Basic` on Linux or `.\build\Basic.exe` on Windows. The first default wins, and an explicit override changes the port to 9000.

## Add deployment inputs

[Deployment](https://github.com/ikelaiah/config-fp/blob/main/examples/Deployment/Deployment.lpr) uses the same getter after two optional layers. The order of the calls sets their priority.

```pascal
uses Config, Config.Environment, Config.CommandLine;
```

```pascal
Settings := TConfig.Create;
try
  Settings.SetDefault('server.port', 8080);
  Settings.AddSource(Environment('APP_'));
  Settings.AddSource(CommandLine);
  Port := Settings.GetInteger('server.port');
  Origin := Settings.SourceOf('server.port');
finally
  Settings.Free;
end;
```

Build from the same directory with the two extra source paths.

```sh
fpc -B -Fusrc -Fusources/shared -Fusources/rtl -FUbuild -FEbuild examples/Deployment/Deployment.lpr
```

| Input added | Effective port | Origin |
|---|---:|---|
| Default | 8080 | default |
| `APP_SERVER__PORT=9000` | 9000 | environment (APP_SERVER__PORT) |
| `--set server.port=9100` | 9100 | command line (argument 2) |

A bad override fails even when a fallback is available. This catches mistakes such as an empty port or a misspelled Boolean.

## Choose file formats

These versions apply to the current checkout. The v1.2.0 Full ZIP bundles toml-fp, yaml-fp and dotenv-fp.

| Application unit | Parser beyond the RTL |
|---|---|
| `Config.INI` | FPC IniFiles |
| `Config.JSON` | FPC fpjson and jsonparser |
| `Config.TOML` | toml-fp 1.2.0 |
| `Config.YAML` | yaml-fp 1.1.5 |
| `Config.DotEnv` | dotenv-fp 1.9.0 |

See [adapter setup and limits](docs/Adapters.md) for the exact unit paths, tested releases, independent Lazarus runtime packages and the [offline Weather example](https://github.com/ikelaiah/config-fp/blob/main/examples/Weather/Weather.lpr). The core ZIP omits all file adapters.

## Reference and verification

- [API, path syntax, merge rules and diagnostics](docs/API.md)
- [Implement a source](docs/Custom-Sources.md)
- [Benchmarks and verification](https://github.com/ikelaiah/config-fp/blob/main/tests/benchmarks/README.md)
- [Changes and release status](https://github.com/ikelaiah/config-fp/blob/main/CHANGELOG.md)

The [release checks](https://github.com/ikelaiah/config-fp/actions/workflows/ci.yml) target FPC 3.2.2 on Windows and Linux x86-64. Package tests use Lazarus 4.8 on Windows and 3.0 on Ubuntu 24.04. From a Git checkout with Python 3, FPC and the FCL installed, run `python -B tests/ci/check_core.py` to audit both RTL suites. The audit deliberately checks that a normal build can load fpjson and a restricted build cannot. Python is used for testing and packaging only.

To reproduce the release from a checkout, run `python -B tests/ci/build_dist.py` and `python -B tests/ci/check_dist.py` with Git, FPC, FCL and lazbuild available. The builder fetches pinned sources into a temporary directory or accepts `--deps DIRECTORY` for existing clean checkouts. Outputs go to `build/dist`. A pushed stable version tag matching the first changelog entry publishes the tested ZIPs and `SHA256SUMS` after the full matrix passes.

## Parser updates

[Check parser releases](https://github.com/ikelaiah/config-fp/actions/workflows/update-parsers.yml) runs Mondays at 06:17 UTC and can also be started manually on `main`. It compares stable GitHub releases tagged `vMAJOR.MINOR.PATCH` against [the parser pins](https://github.com/ikelaiah/config-fp/blob/main/tests/ci/parsers.json). For each newer version it opens a separate PR updating the pin, the format table and the adapter guide. Closing a PR declines that version. A moved tag or an existing branch without a PR requires manual review.

The workflow uses the built-in GitHub token and requires Actions PR creation to be enabled. It dispatches **Release checks** on the proposed branch so CI can run even when GitHub requests approval for the separate PR event. If dispatch fails, run **Release checks** manually on that branch. Review parser behavior and licensing before merging. Only a maintainer's release tag publishes new ZIPs.

To check a parser locally without making changes, sign in to the GitHub CLI and run `python -B tests/ci/update_parsers.py toml` from a checkout. Substitute `yaml` or `dotenv` for the other parsers.

[MIT license](https://github.com/ikelaiah/config-fp/blob/main/LICENSE) · Copyright 2027 ikelaiah

## What’s new in v1.2.0

From either extracted ZIP, run `fpc -Fusrc examples/Startup/Startup.lpr` to try chained writes and `MissingKeys` with only the RTL.

INI, JSON, TOML, YAML and dotenv accept UTF-8 bytes or a bounded stream. For example, `Settings.AddSource(DotEnvText('APP_DB__PORT=5432', 'APP_'))` sets `db.port`. Manual builds of `Config.DotEnv` require dotenv-fp v1.4.0 or a compatible later release. The optional JSON adapter exports all effective values, including secrets. See the [API guide](docs/API.md) and [input and Lazarus examples](docs/Adapters.md) before using these features.
