![config-fp — Layered settings with an RTL-only core](docs/assets/config-fp.svg)

# config-fp

[Online documentation](https://ikelaiah.github.io/config-fp/) · [API reference](docs/API.md) · [Supported inputs](docs/Adapters.md)

Layer application settings in Free Pascal and ask where a value came from. The core uses four units and the Free Pascal runtime library (RTL). Applications choose each input explicitly. There is no global configuration or automatic file search.

## Start with the core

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

| Application unit | Parser beyond the RTL |
|---|---|
| `Config.INI` | FPC IniFiles |
| `Config.JSON` | FPC fpjson and jsonparser |
| `Config.TOML` | toml-fp 1.2.0 |
| `Config.YAML` | yaml-fp 1.1.5 |
| `Config.DotEnv` | dotenv-fp 1.3.0 |

See [adapter setup and limits](docs/Adapters.md) for the exact unit paths, tested releases, independent Lazarus runtime packages and the [offline Weather example](https://github.com/ikelaiah/config-fp/blob/main/examples/Weather/Weather.lpr). The third-party parsers stay in separate directories.

## Reference and verification

- [API, path syntax, merge rules and diagnostics](docs/API.md)
- [Implement a source](docs/Custom-Sources.md)
- [Benchmarks and verification](https://github.com/ikelaiah/config-fp/blob/main/tests/benchmarks/README.md)
- [Changes and release status](https://github.com/ikelaiah/config-fp/blob/main/CHANGELOG.md)

The [release checks](https://github.com/ikelaiah/config-fp/actions/workflows/ci.yml) target FPC 3.2.2 on Windows and Linux x86-64. Package tests use Lazarus 4.8 on Windows and 3.0 on Ubuntu 24.04. With Python 3, FPC and the FCL installed, run `python -B tests/ci/check_core.py` to audit both RTL suites. The audit deliberately checks that a normal build can load fpjson and a restricted build cannot. Python is used for testing only.

[MIT license](https://github.com/ikelaiah/config-fp/blob/main/LICENSE) · Copyright 2027 ikelaiah
