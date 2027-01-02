program Startup;

{$mode objfpc}{$H+}{$J-}

uses Config;

var
  Settings: TConfig;
  Missing: TConfigKeys;
begin
  Settings := TConfig.Create;
  try
    Settings.WithDefault('server.port', 8080).WithDefault('server.tls', False);
    Missing := Settings.MissingKeys(['server.host', 'server.port']);
    if Length(Missing) > 0 then
    begin
      WriteLn('Missing ', Missing[0], '. Using the local interface.');
      Settings.SetDefault('server.host', 'localhost');
    end;
    Settings.WithValue('server.port', 9000).RequireKeys(['server.host', 'server.port']);
    WriteLn('Ready on ', Settings.GetString('server.host'), ':',
      Settings.GetInteger('server.port'));
  finally
    Settings.Free;
  end;
end.
