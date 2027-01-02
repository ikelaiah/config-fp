program CoreSmoke;

{$mode objfpc}{$H+}{$J-}
{$codepage utf8}

uses Config;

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

procedure CheckInvalidPath(Settings: TConfig; const Path: UTF8String);
var
  Value: Int64;
begin
  try
    Settings.TryGetInteger(Path, Value);
    Check(False, 'rejected invalid path ' + Path);
  except
    on EConfigPathError do Check(True, 'invalid path');
  end;
end;

procedure TestPaths;
const
  LiteralKey: UTF8String = 'café.東京[0]\name';
var
  A, B: TConfig;
  Names: TConfigKeys;
begin
  A := TConfig.Create;
  B := TConfig.Create;
  try
    Check(A.GetInteger('missing', 8080) = 8080, 'missing integer');
    A.SetDefault('server.port', 8080);
    A.SetDefault('server.host', 'localhost');
    A.SetDefault('server.port', 8081);
    Check(A.GetInteger('server.port') = 8080, 'first default wins');
    Check(A.GetString('server.host') = 'localhost', 'sibling');
    Check(B.GetInteger('server.port', 0) = 0, 'independent instances');
    Check(A.GetInteger('Server.port', 1) = 1, 'case sensitivity');
    Names := A.Keys('server');
    Check((Length(Names) = 2) and (Names[0] = 'port') and (Names[1] = 'host'),
      'insertion order');
    Names[0] := 'mutated';
    Check(A.Keys('server')[0] = 'port', 'keys are copies');
    A.SetDefault('a\.b', 1);
    A.SetDefault('a.b', 2);
    Check(A.GetInteger('a\.b') = 1, 'literal dot');
    Check(A.GetInteger('a.b') = 2, 'path separator');
    A.SetDefault(EscapeConfigKey(LiteralKey), 3);
    Names := A.Keys;
    Check(Names[High(Names)] = LiteralKey, 'UTF-8 key round trip');
    Check(A.GetInteger('café\.東京\[0\]\\name') = 3, 'escaped brackets and slash');
    try
      A.SetDefault('server', 'scalar');
      Check(False, 'overlapping object default');
    except
      on EConfigTypeError do Check(True, 'object conflict');
    end;
    try
      A.SetDefault('server.port.extra', 7);
      Check(False, 'overlapping scalar default');
    except
      on EConfigTypeError do Check(True, 'scalar conflict');
    end;
    CheckInvalidPath(A, '');
    CheckInvalidPath(A, '.a');
    CheckInvalidPath(A, 'a.');
    CheckInvalidPath(A, 'absent..key');
    CheckInvalidPath(A, 'absent.tail\');
    CheckInvalidPath(A, 'a\q');
    CheckInvalidPath(A, 'a]');
    try
      A.GetInteger('absent..path', 1);
      Check(False, 'malformed fallback path');
    except
      on EConfigPathError do Check(True, 'malformed fallback path');
    end;
    CheckInvalidPath(A, 'a\');
    try
      A.SetValue('items[0]', 42);
      Check(False, 'indexed write');
    except
      on EConfigPathError do Check(True, 'indexed write');
    end;
    try
      A.SetValue('bad..path', 1);
      Check(False, 'malformed write');
    except
      on EConfigPathError do Check(True, 'malformed write');
    end;
    Check(Length(A.Keys) = 4, 'no partial parents');
    try
      A.SetValue('server.port.key', 5);
      Check(False, 'scalar parent in override');
    except
      on EConfigTypeError do Check(True, 'failed override');
    end;
    A.SetDefault('still.open', 4);
    Check(A.GetInteger('still.open') = 4, 'failed overrides keep defaults open');
    A.SetValue('server.port', 'manual');
    Check(A.GetString('server.port') = 'manual', 'scalar kind replacement');
    Check(A.Keys('server')[0] = 'port', 'overrides keep insertion order');
    try
      A.Keys('server.port');
      Check(False, 'enumerating a scalar');
    except
      on EConfigTypeError do Check(True, 'enumerating a scalar');
    end;
  finally
    B.Free;
    A.Free;
  end;
end;

procedure TestScalars;
const
  MessageText: UTF8String = '東京';
var
  C: TConfig;
  I: Int64;
  F: Double;
  S: string;
  B: Boolean;
begin
  C := TConfig.Create;
  try
    C.SetDefault('min', Low(Int64));
    C.SetDefault('max', High(Int64));
    C.SetDefault('empty', '');
    C.SetDefault('port', 0);
    C.SetDefault('enabled', False);
    C.SetDefault('ratio', 3.5);
    C.SetDefault('text', '8080');
    C.SetDefault('unicode', MessageText);
    Check(C.GetString('unicode') = MessageText, 'UTF-8 scalar round trip');
    Check(C.GetInteger('min') = Low(Int64), 'minimum integer');
    Check(C.GetInteger('max') = High(Int64), 'maximum integer');
    Check(C.GetString('empty', 'fallback') = '', 'empty string');
    Check(C.GetInteger('port', 1) = 0, 'zero integer');
    Check(not C.GetBoolean('enabled', True), 'false boolean');
    Check(C.GetFloat('ratio', 1.0) = 3.5, 'double');
    Check(C.GetFloat('port') = 0, 'integer widening');
    Check(C.GetBoolean('missing', True), 'boolean fallback');
    Check(C.GetFloat('missing', 1.5) = 1.5, 'float fallback');
    Check(C.GetString('missing', 'ok') = 'ok', 'string fallback');
    Check(C.TryGetInteger('max', I) and (I = High(Int64)), 'try integer');
    Check(C.TryGetBoolean('enabled', B) and not B, 'try boolean');
    Check(C.TryGetFloat('ratio', F) and (F = 3.5), 'try float');
    Check(C.TryGetString('text', S) and (S = '8080'), 'try string');
    Check(not C.TryGetInteger('text', I) and (I = 0), 'no string coercion');
    B := True;
    Check(not C.TryGetBoolean('missing', B) and not B, 'reset boolean');
    Check(not C.TryGetFloat('empty', F) and (F = 0), 'reset double');
    Check(not C.TryGetString('port.child', S) and (S = ''), 'reset string');
    Check(not C.TryGetInteger('ratio', I), 'no truncation');
    Check(not C.TryGetInteger('missing', I) and (I = 0), 'missing try integer');
    Check(not C.TryGetString('missing', S) and (S = ''), 'missing try string');
    Check(not C.TryGetFloat('missing', F) and (F = 0), 'missing try float');
    Check(not C.TryGetBoolean('text', B) and not B, 'wrong try boolean');
    try
      C.GetString('missing');
      Check(False, 'missing required');
    except
      on EConfigMissingError do Check(True, 'missing required');
    end;
    try
      C.GetInteger('text', 1);
      Check(False, 'fallback on incompatible value');
    except
      on EConfigTypeError do Check(True, 'wrong kind');
    end;
    try
      C.GetInteger('port.child', 1);
      Check(False, 'fallback through scalar');
    except
      on EConfigTypeError do Check(True, 'wrong parent');
    end;
    C.SetValue('port', 8000);
    C.SetValue('port', 9000);
    Check(C.GetInteger('port') = 9000, 'last override wins');
    try
      C.SetDefault('port', 1);
      Check(False, 'late default');
    except
      on EConfigStateError do Check(True, 'defaults closed');
    end;
    C.SetValue('flag', True);
    C.SetValue('pi', 3.125);
    C.SetValue('tag', 'rc');
    Check(C.GetBoolean('flag') and (C.GetFloat('pi') = 3.125) and
      (C.GetString('tag') = 'rc'), 'typed overrides');
  finally
    C.Free;
  end;
end;

procedure TestFluent;
var
  C: TConfig;
  Missing: TConfigKeys;
begin
  C := TConfig.Create;
  try
    Check(C.WithDefault('x', 0).WithDefault('x', 2).WithDefault('flag', False)
      .WithDefault('name', '').WithDefault('rate', 1.5) = C, 'same default target');
    Check((C.GetInteger('x') = 0) and (C.GetFloat('rate') = 1.5) and
      (Length(C.MissingKeys(['x','flag','name'])) = 0), 'zero false and empty present');
    Check(Length(C.MissingKeys([])) = 0, 'empty request');
    Missing := C.MissingKeys(['absent','x','absent']);
    Check((Length(Missing) = 2) and (Missing[1] = 'absent'), 'repeated requests');
    Missing[0] := 'changed';
    Check(C.MissingKeys(['absent'])[0] = 'absent', 'independent result');
    C.WithDefault('é', Int64(3));
    Check(C.WithValue('flag', True).WithValue('name', 'new')
      .WithValue('rate', 2.5).WithValue('é', High(Int64)) = C, 'same override target');
    Check(C.GetBoolean('flag') and (C.GetString('name') = 'new') and
      (C.GetFloat('rate') = 2.5) and (C.GetInteger('é') = High(Int64)), 'typed writes');
  finally
    C.Free;
  end;
end;

begin
  TestFluent;
  TestPaths;
  TestScalars;
  if Checks <> 67 then
  begin
    WriteLn(StdErr, 'Unexpected check count: ', Checks);
    ExitCode := 1;
  end;
  if ExitCode = 0 then WriteLn('PASS: ', Checks, ' checks');
end.
