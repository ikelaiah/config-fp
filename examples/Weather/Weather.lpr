program Weather;

{$mode objfpc}{$H+}{$J-}

uses Config, Config.TOML, Config.DotEnv, Config.Environment, Config.CommandLine;

procedure Show(Settings: TConfig; const Key: string);
var
  Origin: TConfigOrigin;
begin
  Origin := Settings.SourceOf(Key);
  WriteLn(Key, '=', Settings.GetString(Key), ' (', Origin.LabelText, ')');
end;

procedure Run;
var
  Settings: TConfig;
begin
  Settings := TConfig.Create;
  try
    Settings.SetDefault('weather.city', 'Wellington');
    Show(Settings, 'weather.city');
    Settings.AddSource(TOMLFile('weather.toml'));
    Show(Settings, 'weather.endpoint');
    Settings.AddSource(DotEnvFile('weather.env', cfRequired, 'APP_'));
    Show(Settings, 'weather.city');
    Settings.AddSource(Environment('APP_'));
    Show(Settings, 'weather.city');
    Settings.AddSource(CommandLine);
    Show(Settings, 'weather.city');
  finally
    Settings.Free;
  end;
end;

begin
  try
    Run;
  except
    on E: EConfigError do
    begin
      WriteLn(StdErr, E.Message);
      ExitCode := 1;
    end;
  end;
end.
