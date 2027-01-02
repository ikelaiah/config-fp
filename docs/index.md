# Layered configuration for Free Pascal

Use config-fp to read typed settings from defaults, files, environment variables and command-line arguments. When a value surprises you, ask which source supplied it.

## Choose a v1.2.0 download

**[Download config-fp-full.zip](https://github.com/ikelaiah/config-fp/releases/download/v1.2.0/config-fp-full.zip)** · [Download config-fp-core.zip](https://github.com/ikelaiah/config-fp/releases/download/v1.2.0/config-fp-core.zip) · [SHA256SUMS](https://github.com/ikelaiah/config-fp/releases/download/v1.2.0/SHA256SUMS)

Choose **Full** for all supported formats. It includes toml-fp, yaml-fp and dotenv-fp under `vendor/`. Choose **Core** for defaults, overrides, environment variables and command-line arguments using only the RTL. Neither ZIP requires Git or Python. GitHub’s automatic source archives omit the bundled parsers.

Extract one ZIP into an empty folder. Run `fpc @config-fp.cfg examples/Basic/Basic.lpr` from that folder. In PowerShell use `fpc '@config-fp.cfg' examples/Basic/Basic.lpr`. Run `examples/Basic/Basic` on Linux or `.\examples\Basic\Basic.exe` on Windows. The example overrides the default and prints `Listening on localhost:9000`.

## Read a default port

Save this program as `FirstConfig.lpr` beside the `src` directory. The core needs only the Free Pascal runtime library.

```pascal
program FirstConfig;
{$mode objfpc}{$H+}
uses Config;

var
  Settings: TConfig;
begin
  Settings := TConfig.Create;
  try
    Settings.SetDefault('server.port', 8080);
    WriteLn(Settings.GetInteger('server.port'));
  finally
    Settings.Free;
  end;
end.
```

Compile with `fpc -Fusrc FirstConfig.lpr`. Run `.\FirstConfig.exe` on Windows or `./FirstConfig` on Linux. You should see `8080`.

## Find out which source won

The included [Deployment example](https://github.com/ikelaiah/config-fp/blob/main/examples/Deployment/Deployment.lpr) adds two inputs after the default. It reads the port with the same getter and calls `Settings.SourceOf('server.port')` to explain the result.

```pascal
Settings.AddSource(Environment('APP_'));
Settings.AddSource(CommandLine);
```

Build the example from the extracted directory.

```sh
fpc -Fusrc -Fusources/shared -Fusources/rtl examples/Deployment/Deployment.lpr
```

Try it in PowerShell.

```powershell
$env:APP_SERVER__PORT = '9000'
.\examples\Deployment\Deployment.exe
.\examples\Deployment\Deployment.exe --set server.port=9100
```

Or run it in a Linux shell.

```sh
APP_SERVER__PORT=9000 ./examples/Deployment/Deployment
APP_SERVER__PORT=9000 ./examples/Deployment/Deployment --set server.port=9100
```

The first run reads `9000`. The environment source strips `APP_` and maps the double underscore to a dot, so `APP_SERVER__PORT` becomes `server.port`. The second run prints `port=9100 source=command line (argument 2)` because the command-line source was added last.

## Add a file or another source

- See [Optional inputs](Adapters.md) for INI, JSON, TOML, YAML and dotenv setup. Only the TOML adapter needs toml-fp.
- Look up getters, overrides and error handling in the [API reference](API.md).
- Follow [Custom sources](Custom-Sources.md) to load settings from your own data store.

## What’s new in v1.2.0

From either extracted ZIP, compile `examples/Startup/Startup.lpr` with `fpc -Fusrc examples/Startup/Startup.lpr`. It checks for missing settings, supplies a local fallback and applies an override. The [API guide](API.md) explains how to chain calls safely.

For strict dotenv input, use `DotEnvText` or `DotEnvStream` with the Full ZIP. Manual installs need dotenv-fp v1.4.0 or a compatible later release. To load settings from memory, see the [adapter table and Lazarus project](Adapters.md). The project releases its stream before loading and prints only the size of the exported JSON. The JSON itself can contain secrets.
