program Layered;

{$mode objfpc}{$H+}{$J-}

uses Classes, SysUtils, Config, Config.TOML, Config.DotEnv, Config.Environment,
  Config.CommandLine, Config.INI, Config.JSON, Config.YAML, FileCases;

procedure CheckLayers;
var
  C: TConfig;
  Stream: TStringStream;

  procedure ExpectCity(const City, Source: string);
  begin
    Check((C.GetString('weather.city') = City) and
      (C.SourceOf('weather.city').LabelText = Source), 'city and origin');
  end;

  procedure ExpectPort(Port: Int64; const Source: string);
  begin
    Check((C.GetInteger('server.port') = Port) and
      (C.SourceOf('server.port').LabelText = Source), 'port and origin');
  end;

begin
  C := TConfig.Create;
  try
    C.SetDefault('weather.city', 'Wellington');
    C.SetDefault('server.port', 8080);
    ExpectCity('Wellington', 'default');
    ExpectPort(8080, 'default');
    C.AddSource(TOMLFile('weather.toml'));
    ExpectPort(8000, 'TOML');
    ExpectCity('Wellington', 'default');
    C.AddSource(DotEnvFile('weather.env', cfRequired, 'APP_'));
    ExpectCity('Oslo', 'DotEnv');
    Check(GetEnvironmentVariable('APP_WEATHER__CITY') = 'Tokyo', 'process unchanged');
    C.AddSource(DotEnvText('APP_SERVER__PORT=8100', 'APP_'));
    ExpectPort(8100, 'DotEnv text');
    ExpectCity('Oslo', 'DotEnv');
    Stream := TStringStream.Create('APP_WEATHER__CITY=Paris');
    try
      C.AddSource(DotEnvStream(Stream, 128, 'APP_'));
    finally
      Stream.Free;
    end;
    ExpectCity('Paris', 'DotEnv stream');
    ExpectPort(8100, 'DotEnv text');
    Check(GetEnvironmentVariable('APP_WEATHER__CITY') = 'Tokyo', 'memory leaves OS unchanged');
    C.AddSource(Environment('APP_'));
    ExpectCity('Tokyo', 'environment');
    ExpectPort(9000, 'environment');
    C.AddSource(CommandLine);
    ExpectCity('Lima', 'command line');
    ExpectPort(9100, 'command line');
    Check((C.GetString('server.host') = 'localhost') and
      (C.SourceOf('server.host').LabelText = 'TOML'), 'host preserved');
    Check((C.GetString('weather.endpoint') = 'https://weather.example.test/forecast') and
      (C.SourceOf('weather.endpoint').LabelText = 'TOML'), 'endpoint preserved');
    SaveBytes('bad.json', '{"private379": [}');
    try
      C.AddSource(JSONFile('bad.json'));
      Check(False, 'invalid layer');
    except
      on E: EConfigSourceError do
        Check((E.SourceName = 'JSON') and (Pos('private379', E.Message) = 0), 'safe error');
    end;
    ExpectPort(9100, 'command line');
  finally
    C.Free;
  end;
  C := TConfig.Create;
  try
    C.AddSource(TOMLFile('weather.toml')).AddSource(Environment('APP_'));
    ExpectPort(9000, 'environment');
    C.AddSource(DotEnvFile('weather.env', cfRequired, 'APP_'));
    ExpectCity('Oslo', 'DotEnv');
    Check(GetEnvironmentVariable('APP_WEATHER__CITY') = 'Tokyo', 'no mutation');
    SaveBytes('a.ini', '[server]'#10'port=8000');
    SaveBytes('b.json', '{"server":{"port":8000}}');
    SaveBytes('c.yaml', 'server: {port: 8000}');
    C.AddSource(INIFile('a.ini'));
    ExpectPort(8000, 'INI');
    Check(C.KindOf('server.port') = cvText, 'INI text');
    Check(Pos('"port":"8000"', ConfigToJSON(C)) > 0, 'INI text remains quoted');
    C.AddSource(JSONFile('b.json'));
    ExpectPort(8000, 'JSON');
    Check(C.KindOf('server.port') = cvInteger, 'JSON integer');
    C.AddSource(YAMLFile('c.yaml'));
    ExpectPort(8000, 'YAML');
  finally
    C.Free;
  end;
end;

begin
  CheckLayers;
  Finish(28);
end.
