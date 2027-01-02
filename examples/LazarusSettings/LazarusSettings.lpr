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
