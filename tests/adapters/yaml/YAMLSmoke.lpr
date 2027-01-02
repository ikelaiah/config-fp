program YAMLSmoke;

{$mode objfpc}{$H+}{$J-}

uses Config, Config.YAML, AdapterCases, FileCases;

const
  Valid = 'server: &srv {port: 8000, quoted: "8000", empty: null}'#10+
    'first: *srv'#10'group: &group [*srv, {}, [], true, 0.5]'#10+
    'copy: *group'#10'"<<": !!str 42'#10;
  Expansion = 'base: &x [1, 2]'#10'more: [*x, *x]';
var
  C: TConfig;
  Limits: TConfigLimits;
begin
  CommonCases(@YAMLFile, Valid, 'private379: [');
  MemoryCases(@YAMLText, @YAMLStream, 'YAML', Valid, 'private379: [');
  C := TConfig.Create;
  try
    C.SetDefault('server.host', 'local');
    C.AddSource(YAMLFile(Input));
    Check((C.GetInteger('server.port') = 8000) and
      (C.KindOf('server.quoted') = cvString), 'typed values');
    Check(C.IsNull('first.empty'), 'null alias child');
    Check((C.Count('copy[1]') = 0) and (C.Count('group[2]') = 0), 'empty containers');
    Check(C.GetBoolean('copy[3]') and (C.GetFloat('copy[4]') = 0.5), 'sequence');
    Check(C.GetString('<<') = '42', 'quoted merge and explicit str');
    Check((C.GetString('server.host') = 'local') and
      (C.SourceOf('server.host').Kind = cskDefault) and
      (C.SourceOf('copy[0].port').Kind = cskFile), 'merged origins');
    C.SetValue('first.port', 1);
    Check((C.GetInteger('copy[0].port') = 8000) and (C.GetInteger('server.port') = 8000),
      'aliases independent after parser release');
    SaveBytes(Input, 'bad: &loop [*loop]');
    try
      C.AddSource(YAMLFile(Input));
      Check(False, 'cycle');
    except
      on E: EConfigError do Check(C.GetInteger('first.port') = 1, 'rollback');
    end;
  finally
    C.Free;
  end;
  Reject('a: 1'#10'---'#10'b: 2');
  Reject('a: 1'#10'a: 2');
  Reject('[1, 2]');
  Reject('a: &a {child: &b [*a]}');
  Reject('a: &a {b: 1}'#10'c: {<<: *a}');
  Reject('true: b');
  Reject('? [x, y]'#10': z');
  Reject('a: !special private379');
  Reject('a: .inf');
  Reject('a: 9223372036854775808');
  Limits := TConfigLimits.Default;
  Limits.MaxDepth := 3;
  Limits.MaxNodes := 11;
  SaveBytes(Input, Expansion);
  C := TConfig.Create(Limits);
  try
    C.AddSource(YAMLFile(Input));
    Check(C.GetInteger('more[1][1]') = 2, 'exact expansion limits');
  finally
    C.Free;
  end;
  RejectLimited(Expansion, 2, 11);
  RejectLimited(Expansion, 3, 10);
  RejectLimited('x: [[[]]]', 1, 20);
  Finish(68);
end.
