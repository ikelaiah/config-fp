program Basic;

{$mode objfpc}{$H+}{$J-}

uses Config;

var
  Settings: TConfig;
begin
  Settings := TConfig.Create;
  try
    Settings.SetDefault('server.host', 'localhost');
    Settings.SetDefault('server.port', 8080);
    Settings.SetDefault('server.port', 8081);
    WriteLn('Default port: ', Settings.GetInteger('server.port'));

    Settings.SetValue('server.port', 9000);
    WriteLn('Listening on ', Settings.GetString('server.host'), ':',
      Settings.GetInteger('server.port'));
    if not Settings.GetBoolean('server.tls', False) then
      WriteLn('TLS disabled');
  finally
    Settings.Free;
  end;
end.
