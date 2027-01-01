program DeploymentSmoke;

{$mode objfpc}{$H+}{$J-}

uses SysUtils, Config, Config.Environment, Config.CommandLine;

const
  Prefix = 'CFP_TEST_';
  Marker = 'private-value-379';

var
  Checks: Integer;

procedure Check(Condition: Boolean; const Name: string);
begin
  Inc(Checks);
  if not Condition then
  begin
    WriteLn(StdErr, 'FAIL: ', Name);
    ExitCode := 1;
  end;
end;

procedure ExpectEnvironmentFailure(const PrefixText: string;
  const Entries: array of string);
var
  C: TConfig;
begin
  C := TConfig.Create;
  try
    C.SetDefault('before', 42);
    try
      C.AddSource(Environment(PrefixText, Entries));
      Check(False, 'environment entry should fail');
    except
      on E: EConfigError do
        Check((Pos(Marker, E.Message) = 0) and (C.Count = 1) and
          (C.GetInteger('before') = 42), 'atomic environment rejection');
    end;
    C.SetDefault('still.open', 1);
  finally
    C.Free;
  end;
end;

procedure TestEnvironment;
var
  C: TConfig;
  Keys: TConfigKeys;
  Invalid: string;
  Entries: array[0..1] of string;
  Source: IConfigSource;
begin
  C := TConfig.Create;
  try
    C.SetDefault('Database.Host', 'original');
    C.AddSource(Environment('APP_', ['APP_Z=last', 'app_SERVER_PORT=08080',
      'APP_DB__POOL_SIZE=2', 'ApP_DATABASE__HOST=database', 'APP_EMPTY=',
      'APP_DB__ADDRESS= x=y=z ', 'APP_A1=first', 'IGNORE_BAD___NAME=no']));
    Keys := C.Keys;
    Check((Length(Keys) = 7) and (Keys[0] = 'Database') and (Keys[1] = 'a1')
      and (Keys[2] = 'database') and (Keys[3] = 'db') and (Keys[4] = 'empty')
      and (Keys[5] = 'server_port') and (Keys[6] = 'z'), 'ordered environment');
    Check(C.Keys('db')[0] = 'address', 'sorted nested keys');
    Check(C.GetString('Database.Host') = 'original', 'mixed case preserved');
    Check(C.GetString('database.host') = 'database', 'ASCII prefix match');
    Check(C.GetInteger('db.pool_size') = 2, 'single and double underscores');
    Check(C.GetString('db.address') = ' x=y=z ', 'unmodified text');
    Check(C.GetString('empty', 'missing') = '', 'empty environment value');
    Check((C.KindOf('server_port') = cvText) and (C.GetInteger('server_port') = 8080)
      and (C.GetString('server_port') = '08080'), 'flat text conversions');
    Check((C.SourceOf('db.address').Kind = cskEnvironment) and
      (C.SourceOf('db.address').Location = 'APP_DB__ADDRESS'), 'original variable name');
    Entries[0] := 'APP_FIRST=1';
    Entries[1] := 'APP_SECOND=2';
    Source := Environment('APP_', Entries);
    Entries[0] := 'APP_FIRST=3';
    C.AddSource(Source);
    Check(C.GetInteger('first') = 1, 'supplied pairs copied');
    C.AddSource(Environment('APP_', []));
    Check(not C.Contains('sentinel'), 'empty input is not the process');
  finally
    C.Free;
  end;
  for Invalid in ['APP_', 'APP__PORT', 'APP_SERVER___PORT', 'APP_SERVER__',
    'APP_BAD_', 'APP_BAD-NAME', 'APP_a.b', 'APP_A____B', 'APP_PORT[1]'] do
    ExpectEnvironmentFailure('APP_', ['APP_GOOD=1', Invalid + '=' + Marker]);
  ExpectEnvironmentFailure('', ['APP_PORT=2']);
  ExpectEnvironmentFailure('APP_', ['APP_KEY']);
  ExpectEnvironmentFailure('APP_', ['APP_KEY=1', 'App_Key=2']);
  ExpectEnvironmentFailure('APP_', ['APP_X=1', 'APP_X=2']);
  ExpectEnvironmentFailure('APP_', ['APP_DB__HOST=1', 'APP_DB=2']);
  ExpectEnvironmentFailure('APP_', ['APP_DB=1', 'APP_DB__HOST=2']);
end;

procedure ExpectArgumentFailure(const Args: array of string; Index: Integer);
var
  C: TConfig;
begin
  C := TConfig.Create;
  try
    C.SetDefault('before', 42);
    try
      C.AddSource(CommandLine(Args));
      Check(False, 'invalid argument accepted');
    except
      on E: EConfigError do
        Check((Pos('argument ' + IntToStr(Index), E.Message) > 0) and
          (Pos(Marker, E.Message + E.SourceName) = 0) and
          (C.Count = 1) and (C.GetInteger('before') = 42), 'safe CLI error and rollback');
    end;
    C.SetDefault('still.open', 1);
  finally
    C.Free;
  end;
end;

procedure TestArguments;
var
  C: TConfig;
  Args: array[0..1] of string;
  Source: IConfigSource;
begin
  C := TConfig.Create;
  try
    C.SetDefault('server.host', 'local');
    C.AddSource(Environment('APP_', ['APP_SERVER__PORT=9000']))
      .AddSource(CommandLine(['ignored', '--set', 'server.port=9100',
        '--set=Name= x=y=z ', '--setting=unused', '--set=empty=', '--set',
        'a\.b=dot', '--set=flags.enabled=true', '--set=token=' + Marker,
        '--', '--set=after=ignored', '--set']));
    Check(C.GetInteger('server.port') = 9100, 'CLI takes precedence');
    Check(C.GetString('server.host') = 'local', 'preserve unrelated defaults');
    Check(C.GetString('Name') = ' x=y=z ', 'preserve spaces and equals');
    Check(not C.Contains('name'), 'case-sensitive CLI key');
    Check(C.GetString('empty', 'fallback') = '', 'empty assignment');
    Check(C.GetString('a\.b') = 'dot', 'literal key');
    Check(C.GetBoolean('flags.enabled'), 'typed CLI read');
    Check(not C.Contains('after') and not C.Contains('unused'), 'stop and ignore');
    Check((C.SourceOf('server.port').Kind = cskCommandLine) and
      (C.SourceOf('server.port').Location = 'argument 3'), 'separate argument origin');
    Check(C.SourceOf('Name').Location = 'argument 4', 'inline argument origin');
    Check(Pos(Marker, C.SourceOf('token').Location + C.SourceOf('token').LabelText) = 0,
      'no secret in origin');
    Args[0] := '--set';
    Args[1] := 'server.port=9200';
    Source := CommandLine(Args);
    Args[1] := 'server.port=9300';
    C.AddSource(Source);
    Check(C.GetInteger('server.port') = 9200, 'arguments copied');
    C.AddSource(CommandLine([]));
    Check(C.GetInteger('server.port') = 9200, 'empty argument list');
    C.AddSource(Environment('APP_', ['APP_SERVER__PORT=9400']));
    Check(C.GetInteger('server.port') = 9400, 'application decides priority');
  finally
    C.Free;
  end;
  ExpectArgumentFailure(['--set'], 1);
  ExpectArgumentFailure(['--set', '--'], 1);
  ExpectArgumentFailure(['--set', '--set=other=1'], 1);
  ExpectArgumentFailure(['--set', 'missing'], 2);
  ExpectArgumentFailure(['--set='], 1);
  ExpectArgumentFailure(['--set==' + Marker], 1);
  ExpectArgumentFailure(['--set=good=ok', '--set=bad..path=' + Marker], 2);
  ExpectArgumentFailure(['--set', 'servers[0].host=' + Marker], 2);
  ExpectArgumentFailure(['--set=a=1', '--set', 'a=' + Marker], 3);
  ExpectArgumentFailure(['--set=a=1', '--set=a.b=' + Marker], 2);
  ExpectArgumentFailure(['--set=a.b=1', '--set=a=' + Marker], 2);
end;

procedure TestProcess;
var
  Live, Supplied: TConfig;
begin
  Live := TConfig.Create;
  Supplied := TConfig.Create;
  try
    Live.AddSource(Environment(Prefix));
    Supplied.AddSource(Environment(Prefix, ['CFP_TEST_SERVER__PORT=9000',
      'CFP_TEST_EMPTY=', 'CFP_TEST_TOKEN= a=b ']));
    Check((Live.Count = Supplied.Count) and (Live.Count = 3), 'child keys');
    Check(Live.GetInteger('server.port') = Supplied.GetInteger('server.port'), 'child port');
    Check(Live.GetString('token') = Supplied.GetString('token'), 'child equals and spaces');
    Check(Live.GetString('empty') = Supplied.GetString('empty'), 'child empty');
    Check(Live.SourceOf('server.port').Location = 'CFP_TEST_SERVER__PORT', 'child source');
    Live.AddSource(CommandLine);
    Supplied.AddSource(CommandLine(['--child', '--set', 'server.port=9100',
      '--set=token= a=b=c ', '--set=blank=', '--', '--set=after=1']));
    Check((Live.GetInteger('server.port') = 9100) and
      (Live.GetInteger('server.port') = Supplied.GetInteger('server.port')), 'process CLI');
    Check(Live.GetString('token') = Supplied.GetString('token'), 'process inline');
    Check(Live.GetString('blank') = '', 'process blank');
    Check(not Live.Contains('after'), 'process terminator');
    Check(Live.SourceOf('token').Location = Supplied.SourceOf('token').Location,
      'process argument position');
  finally
    Supplied.Free;
    Live.Free;
  end;
end;

begin
  TestEnvironment;
  TestArguments;
  if ParamStr(1) = '--child' then TestProcess;
  if ((ParamStr(1) = '--child') and (Checks <> 61)) or
    ((ParamStr(1) <> '--child') and (Checks <> 51)) then
  begin
    WriteLn(StdErr, 'Unexpected check count: ', Checks);
    ExitCode := 1;
  end;
  if ExitCode = 0 then WriteLn('PASS: ', Checks, ' checks');
end.
