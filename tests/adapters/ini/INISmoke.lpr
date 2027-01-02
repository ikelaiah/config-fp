program INISmoke;

{$mode objfpc}{$H+}{$J-}

uses Config, Config.INI, AdapterCases, FileCases;

const
  Valid = '; comment'#13#10'[server]'#13#10'port=8000'#10'Port = 1'#10'empty='#10+
    '[Server]'#10'port=2'#10'[a.b]'#10'c.d="quoted"'#10'v=x=y ; suffix';
var
  C: TConfig;
begin
  CommonCases(@INIFile, Valid, '[server]'#10'private379');
  MemoryCases(@INIText, @INIStream, 'INI', Valid, '[server]'#10'private379');
  C := TConfig.Create;
  try
    C.AddSource(INIFile(Input));
    Check((C.GetInteger('server.port') = 8000) and (C.KindOf('server.port') = cvText), 'flat');
    Check((C.GetInteger('server.Port') = 1) and (C.GetInteger('Server.port') = 2), 'case');
    Check(C.GetString('server.empty') = '', 'empty');
    Check(C.GetString('a\.b.c\.d') = '"quoted"', 'literal quotes');
    Check(C.GetString('a\.b.v') = 'x=y ; suffix', 'semicolon in value');
  finally
    C.Free;
  end;
  Reject('outside=1');
  Reject('[]'#10'x=1');
  Reject('[s]'#10'=no');
  Reject('[s]'#10'a=1'#10'a=2');
  Reject('[s]'#10'a=1'#10'[s]'#10'b=1');
  Reject('[s]'#10'[missing=1');
  Finish(31);
end.
