# Layered configuration for Free Pascal

Use config-fp to read typed settings from defaults, files, environment variables and command-line arguments. When a value surprises you, ask which source supplied it.

## Read a default port

Download the [v1.0.0 source code](https://github.com/ikelaiah/config-fp/releases/tag/v1.0.0) and unpack it. Save this program as `FirstConfig.lpr` beside the `src` directory. The core needs only the Free Pascal runtime library.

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

The included [Deployment example](https://github.com/ikelaiah/config-fp/blob/v1.0.0/examples/Deployment/Deployment.lpr) adds two inputs after the default. It reads the port with the same getter and calls `Settings.SourceOf('server.port')` to explain the result.

```pascal
Settings.AddSource(Environment('APP_'));
Settings.AddSource(CommandLine);
```

Build the example from the project root.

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
