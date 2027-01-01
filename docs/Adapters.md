# Optional inputs

Start with `-Fusrc`. Import `Config` plus the units you select. Call `Settings.AddSource(...)` once per layer. The following paths are relative to the config-fp root, with parser repositories checked out alongside it. In your project, adjust each path to the actual checkout. No parser source belongs in config-fp.

| Factory | Extra paths after `-Fu` | Additional FPC packages observed on Win64 |
|---|---|---|
| `CommandLine` | `sources/rtl` | None |
| `Environment('APP_')` | `sources/rtl`, `sources/shared` | None |
| `INIFile('app.ini')` | `sources/shared`, `adapters/ini` | fcl-base |
| `JSONFile('app.json')` | `sources/shared`, `adapters/json` | fcl-base, fcl-json, rtl-objpas |
| `TOMLFile('app.toml')` | `sources/shared`, `adapters/toml`, `../toml-fp/src` | rtl-generics, rtl-objpas |
| `YAMLFile('app.yaml')` | `sources/shared`, `adapters/yaml`, `../yaml-fp/src` | None |
| `DotEnvFile('app.env', cfOptional, 'APP_')` | `sources/shared`, `adapters/dotenv`, `../dotenv-fp/src` | rtl-objpas |

File policies are `cfRequired` by default or `cfOptional` as the second argument. Optional suppresses only confirmed absence. Directories, denied access, malformed content and invalid UTF-8 fail. Use regular files. The shared helper opens read-only and consumes at most the byte limit plus one detection byte. A leading UTF-8 BOM counts toward the limit and is stripped before buffer parsing. Use LF or CRLF.

## Environment and command line

`Environment(Prefix)` reads process entries at load time. The prefix is mandatory and compared literally with ASCII case folding. Unrelated entries are ignored. After stripping it, use ASCII letters and digits with single underscores inside a segment and exactly two between segments. `APP_DB__POOL_SIZE` becomes `db.pool_size`. Empty segments, leading, trailing and triple underscores and folded collisions fail. Process keys are inserted in normalized order. Lowercase keys do not overwrite mixed-case keys.

`CommandLine` accepts `--set name=value` and `--set=name=value`. Unrelated switches are ignored. A bare `--` ends processing. Keys use normal case-sensitive path syntax. An assignment cannot target an index. A missing assignment, duplicate or parent conflict rejects the layer. Positions start at one after the program name and identify the assignment token. Keep secrets out of command lines because the operating system may expose them.

Both inputs split at the first assignment equals sign and preserve spaces, subsequent equals signs and empty values as `cvText`. For controlled input pass `Environment('APP_', ['APP_SERVER__PORT=9000'])` or `CommandLine(['--set', 'server.port=9100'])`. These overloads copy their arrays, including empty arrays.

## File behavior and limits

- **INI** uses FPC 3.2.2 IniFiles on a memory stream. Use named `[section]` headers and `key=value` lines. Section and key names are case-sensitive literal segments. Dots are literal. Blank lines and full-line semicolon comments are ignored. The parser trims outer whitespace and retains quotes, embedded equals signs and inline semicolons. Empty values are present. Empty sections contribute no settings. Repeated sections, duplicate keys, missing sections, malformed entries and parser discrepancies fail. Output is `cvText`.
- **JSON** uses FPC 3.2.2 fpjson, jsonscanner and jsonparser in strict mode. Supply one object. No comments, trailing data, trailing commas or duplicate members. Integer lexemes must fit Int64 before FPC can fall back to a float. Fractions and exponents must be finite. The reader bounds collection nesting during parsing. Node budgets apply during conversion.
- **TOML** uses [toml-fp 1.2.0](https://github.com/ikelaiah/toml-fp/tree/v1.2.0). Ordered tables, arrays, arrays of tables, quoted keys and typed scalars are copied. The four temporal kinds become canonical strings retaining offsets. Infinity and NaN fail. The parser builds its tree before config-fp applies node and depth limits.
- **YAML** uses [yaml-fp 1.1.5](https://github.com/ikelaiah/yaml-fp/tree/v1.1.5), Core schema, one mapping document, unique string keys and no implicit merge handling. Use quoted `"<<"` for a literal key. Plain merge directives, complex or non-string keys and unsupported explicit tags fail. Explicit `!!str` is supported. The parser enforces input and collection depth. Conversion rejects ancestor cycles and counts each alias expansion independently against depth and node budgets. References to the same anchor in separate branches are allowed.
- **Dotenv** uses [dotenv-fp 1.3.0](https://github.com/ikelaiah/dotenv-fp/tree/v1.3.0). The third argument is a prefix, empty by default. It uses the environment name grammar. Only loaded pairs contribute, with interpolation disabled and file values independent of the process. Exact repeated names collapse to the last upstream value. Distinct names that normalize to one key fail. Strict `LoadRequired` reopens the path. Size and UTF-8 checks are preflight only. A changed file can differ from the checked bytes and a failed reopen is an error. Use a trusted, stable path.

All structured formats preserve quoted strings. Every reader builds an independent configuration document. Parser allocations can occur before the document limits take effect. The byte, depth and node limits do not bound total process memory. The listed parser versions are the tested versions. Earlier releases are unverified. Each third-party project uses MIT and is obtained separately.

## Build the offline Weather example

From the project root, with an empty `build` directory, fetch only TOML and dotenv if you do not already have the pinned sources.

```sh
git clone --depth 1 --branch v1.2.0 https://github.com/ikelaiah/toml-fp.git ../toml-fp
git clone --depth 1 --branch v1.3.0 https://github.com/ikelaiah/dotenv-fp.git ../dotenv-fp
fpc -B -Fusrc -Fusources/shared -Fusources/rtl -Fuadapters/toml -Fuadapters/dotenv -Fu../toml-fp/src -Fu../dotenv-fp/src -FUbuild -FEbuild examples/Weather/Weather.lpr
```

Run from `examples/Weather` so the two sample files are visible. Use a clean shell with just the intended `APP_` variables. For example, on PowerShell use a disposable child shell or run the controlled combined test below. On Linux use `APP_WEATHER__CITY=Tokyo ../../build/Weather --set weather.city=Lima`. The example prints only the city, sample endpoint and source labels and makes no network requests.

## Lazarus runtime packages

Under `packages/lazarus`, open `config_fp.lpk` and use it as a project dependency. A core application needs only this package. For additional inputs link `config_fp_shared.lpk` and the desired package below. Compile the project without installing IDE components.

| Runtime package | Depends on beyond core and shared |
|---|---|
| `config_fp_sources` | No other package |
| `config_fp_ini`, `config_fp_json` | FCL |
| `config_fp_toml` | `toml_fp` |
| `config_fp_yaml` | `yaml_fp` |
| `config_fp_dotenv` | `dotenv_fp` |

The parser packages live under `packages/lazarus` in their own checkouts. Link those first. All three declare FCL. The upstream YAML Lazarus package includes YAML.JSON and uses fpjson. The plain FPC YAML adapter builds from the YAML facade without that unit. No config-fp JSON adapter is needed.

For all suites, add `git clone --depth 1 --branch v1.1.5 https://github.com/ikelaiah/yaml-fp.git ../yaml-fp`. Run these commands from the project root. Use `--deps DIRECTORY` to point at another parent of the three clean checkouts. The test harness verifies pinned Git revisions and works in temporary directories.

```sh
python -B tests/ci/check_files.py
python -B tests/ci/check_packages.py
```

Use `--suite json` on either command for just JSON. The file runner also accepts `files`, `ini`, `toml`, `yaml`, `dotenv` and `combined`. The package runner offers each format plus `core`, `shared` and `sources`. The file tests write temporary fixtures. Use the scripts to keep them separate from project files.
