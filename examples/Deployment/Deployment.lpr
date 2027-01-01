program Deployment;

{$mode objfpc}{$H+}{$J-}

uses Config, Config.Environment, Config.CommandLine;

procedure Run;
var
  Settings: TConfig;
  Port: Int64;
  Origin: TConfigOrigin;
begin
  Settings := TConfig.Create;
  try
    Settings.SetDefault('server.port', 8080);
    Settings.AddSource(Environment('APP_'));
    Settings.AddSource(CommandLine);

    Port := Settings.GetInteger('server.port');
    Origin := Settings.SourceOf('server.port');
    Write('port=', Port, ' source=', Origin.LabelText);
    if Origin.Location <> '' then Write(' (', Origin.Location, ')');
    WriteLn;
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
