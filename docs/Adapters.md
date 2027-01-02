# Optional inputs

The [Full ZIP](https://github.com/ikelaiah/config-fp/releases/download/v1.1.0/config-fp-full.zip) includes every adapter and the three MIT-licensed parsers. Use `fpc @config-fp.cfg` from the extracted directory followed by your program path. In PowerShell quote `'@config-fp.cfg'`. The response file contains relative search paths, so adjust them if you compile from another directory. Only imported units and their dependencies compile. Install the FPC packages required by your selected inputs.

The Core ZIP supports environment variables and command-line arguments. For file inputs use Full. Import `Config` plus the units you select and call `Settings.AddSource(...)` once per layer.

## Manual unit paths

For a manual build start with `-Fusrc` and add the paths below. In a Git checkout with sibling parser repositories, replace `vendor/` with `../`.

| Factory | Extra paths after `-Fu` | Additional FPC packages observed on Win64 |
|---|---|---|
| `CommandLine` | `sources/rtl` | None |
| `Environment('APP_')` | `sources/rtl`, `sources/shared` | None |
| `INIFile('app.ini')` | `sources/shared`, `adapters/ini` | fcl-base |
| `JSONFile('app.json')` | `sources/shared`, `adapters/json` | fcl-base, fcl-json, rtl-objpas |
| `TOMLFile('app.toml')` | `sources/shared`, `adapters/toml`, `vendor/toml-fp/src` | rtl-generics, rtl-objpas |
| `YAMLFile('app.yaml')` | `sources/shared`, `adapters/yaml`, `vendor/yaml-fp/src` | None |
| `DotEnvFile('app.env', cfOptional, 'APP_')` | `sources/shared`, `adapters/dotenv`, `vendor/dotenv-fp/src` | rtl-objpas |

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
- **Dotenv** uses [dotenv-fp 1.9.0](https://github.com/ikelaiah/dotenv-fp/tree/v1.9.0). The third argument is a prefix, empty by default. It uses the environment name grammar. Only loaded pairs contribute, with interpolation disabled and file values independent of the process. Exact repeated names collapse to the last upstream value. Distinct names that normalize to one key fail. Strict `LoadRequired` reopens the path. Size and UTF-8 checks are preflight only. A changed file can differ from the checked bytes and a failed reopen is an error. Use a trusted, stable path.

All structured formats preserve quoted strings. Every reader builds an independent configuration document. Parser allocations can occur before the document limits take effect. The byte, depth and node limits do not bound total process memory. The listed parser versions are the tested versions. Earlier releases are unverified. Full includes each parser’s license in its own directory under `vendor/`.

## Build the offline Weather example

From the extracted Full directory, create an empty `build` directory and compile with the bundled paths.

```sh
mkdir build
fpc @config-fp.cfg -FUbuild -FEbuild examples/Weather/Weather.lpr
```

For a Git checkout instead, start with an empty `build` directory and fetch only missing siblings.

```sh
git clone --depth 1 --branch v1.2.0 https://github.com/ikelaiah/toml-fp.git ../toml-fp
git clone --depth 1 --branch v1.9.0 https://github.com/ikelaiah/dotenv-fp.git ../dotenv-fp
fpc -B -Fusrc -Fusources/shared -Fusources/rtl -Fuadapters/toml -Fuadapters/dotenv -Fu../toml-fp/src -Fu../dotenv-fp/src -FUbuild -FEbuild examples/Weather/Weather.lpr
```

Run from `examples/Weather` so the two sample files are visible. Use a clean shell with just the intended `APP_` variables. For example, on PowerShell use a disposable child shell or run the controlled combined test below. On Linux use `APP_WEATHER__CITY=Tokyo ../../build/Weather --set weather.city=Lima`. The example prints only the city, sample endpoint and source labels and makes no network requests.

## Lazarus runtime packages

With Full, open `packages/lazarus/config_fp_full.lpk` and add it as a project dependency. This package supplies the bundled unit paths and requires FCL. Use it on its own to avoid mixing paths with separately installed parsers.

For a minimal project or a checkout, use individual packages. Under `packages/lazarus`, open `config_fp.lpk` and use it as a project dependency. A core application needs only this package. For additional inputs link `config_fp_shared.lpk` and the desired package below. Compile the project without installing IDE components.

| Runtime package | Depends on beyond core and shared |
|---|---|
| `config_fp_sources` | No other package |
| `config_fp_ini`, `config_fp_json` | FCL |
| `config_fp_toml` | `toml_fp` |
| `config_fp_yaml` | `yaml_fp` |
| `config_fp_dotenv` | `dotenv_fp` |

The parser packages live under `packages/lazarus` in each parser directory (for example, `vendor/toml-fp/packages/lazarus` in Full). Link those first. All three declare FCL. The upstream YAML Lazarus package includes YAML.JSON and uses fpjson. The plain FPC YAML adapter builds from the YAML facade without that unit. No config-fp JSON adapter is needed.

## Test a Git checkout

After fetching the Weather dependencies above, add `git clone --depth 1 --branch v1.1.5 https://github.com/ikelaiah/yaml-fp.git ../yaml-fp`. Run these commands from the project root. Use `--deps DIRECTORY` to point at another parent of the three clean checkouts. The test harness verifies pinned Git revisions and works in temporary directories.

```sh
python -B tests/ci/check_files.py
python -B tests/ci/check_packages.py
```

Use `--suite json` on either command for just JSON. The file runner also accepts `files`, `ini`, `toml`, `yaml`, `dotenv` and `combined`. The package runner offers each format plus `core`, `shared` and `sources`. The file tests write temporary fixtures. Use the scripts to keep them separate from project files.

## In-memory inputs (unreleased v1.2.0 preview)

Use development sources or a Full archive built from them. These additions use the same optional units and parsers as their file counterparts. The v1.1.0 ZIPs support only the file column.

| Format | File | Text | Stream | Export |
|---|---|---|---|---|
| INI | `INIFile` | `INIText` | `INIStream` | No |
| JSON | `JSONFile` | `JSONText` | `JSONStream` | `ConfigToJSON` |
| TOML | `TOMLFile` | `TOMLText` | `TOMLStream` | No |
| YAML | `YAMLFile` | `YAMLText` | `YAMLStream` | No |
| Dotenv | `DotEnvFile` | `DotEnvText` | `DotEnvStream` | No |

Each text factory copies `const Data: RawByteString` containing UTF-8 bytes. Each stream factory takes `Input: TStream; MaxBytes: Int64` and snapshots bytes from the current cursor immediately. Choose a positive cap, usually `Limits.MaxFileBytes`. A nil stream raises `EConfigStateError`. A nonpositive cap or excess input raises `EConfigLimitError`. The factory may consume one byte beyond the cap to detect overflow. It never seeks, closes or retains the stream. The cursor may advance even on failure.

Short positive reads continue. Zero means EOF. Invalid read counts and stream I/O exceptions produce `EConfigSourceError` with `cfIO`. FPC 3.2.2 handle streams can return zero on a read error. Use a reliable synchronous stream or use the file factory for a path.

Both factories return reusable `IConfigSource` instances. Every `AddSource` checks `MaxFileBytes` including any BOM, validates UTF-8, removes one leading UTF-8 BOM and parses a private copy. Empty input follows the file format's rules. Memory sources never skip. Syntax errors report `cfSyntax` and failed loads leave the previous configuration intact. Origins use `cskCustom` with labels such as `JSON text` and `JSON stream`.

### Load dotenv settings from memory

For a manual build of the development adapter, use dotenv-fp v1.4.0 or a compatible later release and rebuild dependent units and Lazarus packages. The development Full ZIP bundles the parser. The published v1.1.0 ZIP keeps its original file-only adapter.

```pascal
program MemorySettings;
{$mode objfpc}{$H+}
uses Classes, Config, Config.DotEnv;
var
  Settings: TConfig;
  Input: TStringStream;
  Source: IConfigSource;
begin
  Settings := TConfig.Create;
  try
    Settings.AddSource(DotEnvText('APP_DB__PORT=5432', 'APP_'));
    Input := TStringStream.Create('APP_DB__HOST=localhost');
    try
      Source := DotEnvStream(Input, 4096, 'APP_');
    finally
      Input.Free;
    end;
    Settings.AddSource(Source);
    if (Settings.GetInteger('db.port') <> 5432) or
       (Settings.GetString('db.host') <> 'localhost') then Halt(1);
    WriteLn('Database settings loaded');
  finally
    Settings.Free;
  end;
end.
```

Both factories accept an optional final prefix. Omit it to load all keys. Filtering ignores ASCII case and runs after strict validation of the whole document. Even a malformed line outside `APP_` fails the load. Double underscores separate path segments. Values remain `cvText`, including empty strings. References such as `${HOME}` remain literal. No process values are imported. Exact repeats use the final value. Distinct names mapping to the same path fail.

`DotEnvStream` requires a positive byte cap even if the target uses the default 8 MiB. The parser also limits memory input to `High(Integer) - 2` bytes. The stream can be freed immediately after acquisition. A second BOM, an embedded NUL or malformed UTF-8 produces a syntax error without an input preview. Origins use `DotEnv text` or `DotEnv stream` with the original key as the location. Keep key names and raw values out of logs.

`DotEnvFile` retains its preflight and second open for compatibility. The file parser can accept embedded NULs that strict memory loaders reject. Use a trusted stable file or supply checked bytes to `DotEnvText` when the exact bytes matter.

### Try the Lazarus project

In a development Full archive, open `packages/lazarus/config_fp_full.lpk` in Lazarus and compile it. Open `examples/LazarusSettings/LazarusSettings.lpi`, build and run. This console project requires no LCL. To use individual packages instead, replace its Full dependency with `config_fp` and `config_fp_json` after linking `config_fp_shared`. The project prints `Exported 43 bytes`. Keep the payload private because [JSON export](API.md) includes every value.

```pascal
program LazarusSettings;

{$mode objfpc}{$H+}{$J-}

uses Classes, Config, Config.JSON;

var
  Settings: TConfig;
  Input: TStringStream;
  Source: IConfigSource;
  Payload: UTF8String;
begin
  Settings := TConfig.Create;
  try
    Input := TStringStream.Create('{"server":{"host":"localhost"}}');
    try
      Source := JSONStream(Input, 4096);
    finally
      Input.Free;
    end;
    Settings.WithDefault('server.port', 8080)
            .AddSource(Source)
            .WithValue('server.port', 9000);
    Settings.RequireKeys(['server.host', 'server.port']);
    Payload := ConfigToJSON(Settings);
    { Avoid printing a configuration that could include secrets. }
    WriteLn('Exported ', Length(Payload), ' bytes');
  finally
    Settings.Free;
  end;
end.
```
