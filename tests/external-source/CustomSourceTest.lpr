program CustomSourceTest;

{$mode objfpc}{$H+}{$J-}

uses Config, CustomSource;

var
  Checks: Integer;

procedure Check(OK: Boolean; const Name: string);
begin
  Inc(Checks);
  if not OK then
  begin
    WriteLn(StdErr, 'FAIL: ', Name);
    ExitCode := 1;
  end;
end;

procedure TestSource;
var
  Limits: TConfigLimits;
  C: TConfig;
  Source: IConfigSource;
  Probe: TCustomSource;
  Names: TConfigKeys;
  V: Int64;
  Bad: UTF8String;
begin
  Limits := TConfigLimits.Default;
  Limits.MaxDepth := 8;
  C := TConfig.Create(Limits);
  try
    try
      C.AddSource(nil);
      Check(False, 'nil source');
    except
      on EConfigStateError do Check(True, 'nil source');
    end;
    try
      C.AddSource(TCustomSource.Create(scInvalidLoad));
      Check(False, 'loaded without document');
    except
      on EConfigStateError do Check(True, 'invalid load');
    end;
    try
      C.AddSource(TCustomSource.Create(scInvalidSkip));
      Check(False, 'skipped with document');
    except
      on EConfigStateError do Check(True, 'invalid skip');
    end;
    try
      C.AddSource(TCustomSource.Create(scFail));
      Check(False, 'duplicate key');
    except
      on EConfigDuplicateError do Check(True, 'duplicate key');
    end;
    C.AddSource(TCustomSource.Create(scSkip));
    C.SetDefault('open', 1);
    Check(C.Count = 1, 'skipped and rejected sources left defaults open');
    C.AddSource(TCustomSource.Create(scEmpty));
    try
      C.SetDefault('closed', 2);
      Check(False, 'empty source closes defaults');
    except
      on EConfigStateError do Check(True, 'empty source closes defaults');
    end;

    Probe := TCustomSource.Create(scData);
    Source := Probe;
    Check(C.AddSource(Source) = C, 'chaining');
    Check((Probe.Calls = 1) and (Probe.ReceivedLimits.MaxDepth = 8), 'source call');
    Source := nil;
    Check(C.Count('servers') = 3, 'array count');
    Check(C.Count('empty') = 0, 'empty array');
    Check(C.Count('servers[0]') = 2, 'object count');
    Check(C.GetString('servers[0].host') = 'localhost', 'indexed key');
    Check(C.GetBoolean('servers[1][0]'), 'nested index');
    Check(C.Contains('servers[2]') and C.IsNull('servers[2]'), 'array null');
    Check(C.IsNull('unset') and (C.KindOf('unset') = cvNull), 'object null');
    Check(C.GetFloat('a\.b') = 2.5, 'literal dot');
    Check(C.KindOf('servers') = cvArray, 'array kind');
    Names := C.Keys('servers[0]');
    Names[0] := 'changed';
    Check(C.Keys('servers[0]')[0] = 'host', 'keys are copies');
    Check(C.GetInteger('servers[3].port', 7) = 7, 'out of range');
    Check(not C.Contains('empty[0]'), 'missing index');
    V := 3;
    Check(not C.TryGetInteger('unset', V) and (V = 0), 'null try');
    Check(not C.TryGetInteger('unset.port', V), 'null parent try');
    try
      C.GetInteger('unset', 7);
      Check(False, 'fallback on null');
    except
      on EConfigTypeError do Check(True, 'null fallback');
    end;
    try
      C.Contains('unset.port');
      Check(False, 'null parent');
    except
      on EConfigTypeError do Check(True, 'null parent');
    end;
    for Bad in ['servers[-1]', 'servers[]', 'servers[0]host', 'absent[1',
      'empty[999999999999999999999999]', 'servers.[0]'] do
      try
        C.TryGetInteger(Bad, V);
        Check(False, 'invalid index ' + Bad);
      except
        on EConfigPathError do Check(True, 'invalid index');
      end;
  finally
    C.Free;
  end;
end;

begin
  TestSource;
  if Checks <> 30 then
  begin
    WriteLn(StdErr, 'Unexpected check count: ', Checks);
    ExitCode := 1;
  end;
  if ExitCode = 0 then WriteLn('PASS: ', Checks, ' checks');
end.
