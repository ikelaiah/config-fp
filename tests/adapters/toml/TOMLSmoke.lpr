program TOMLSmoke;

{$mode objfpc}{$H+}{$J-}

uses Config, Config.TOML, AdapterCases, FileCases;

const
  Valid = '"a.b" = [true, [0.5]]'#10'lo = -9223372036854775808'#10+
    'hi = 9223372036854775807'#10'd = 2026-03-04'#10't = 12:30:01'#10+
    'local = 2026-03-04 12:30:01'#10'stamp = 2026-03-04T12:30:01+05:30'#10+
    '[server]'#10'port = 8000'#10'quoted = "8000"'#10+
    '[[hosts]]'#10'name = "a"'#10'[[hosts]]'#10'name = "b"';
var
  C: TConfig;
  N: Int64;
begin
  CommonCases(@TOMLFile, Valid, 'private379 = [');
  MemoryCases(@TOMLText, @TOMLStream, 'TOML', Valid, 'private379 = [');
  C := TConfig.Create;
  try
    C.AddSource(TOMLFile(Input));
    Check((C.GetInteger('server.port') = 8000) and (C.KindOf('server.port') = cvInteger), 'port');
    Check(not C.TryGetInteger('server.quoted', N), 'typed string');
    Check((C.Keys[0] = 'a.b') and C.GetBoolean('a\.b[0]') and
      (C.GetFloat('a\.b[1][0]') = 0.5), 'ordered arrays');
    Check(C.GetString('hosts[1].name') = 'b', 'array of tables');
    Check((C.GetInteger('lo') = Low(Int64)) and (C.GetInteger('hi') = High(Int64)), 'limits');
    Check(C.GetString('d') = '2026-03-04', 'date');
    Check(C.GetString('t') = '12:30:01', 'time');
    Check(C.GetString('local') = '2026-03-04T12:30:01', 'local date time');
    Check(C.GetString('stamp') = '2026-03-04T12:30:01+05:30', 'offset');
  finally
    C.Free;
  end;
  Reject('x=inf');
  Reject('x=nan');
  RejectLimited('x=[[1]]', 2, 20);
  Finish(32);
end.
