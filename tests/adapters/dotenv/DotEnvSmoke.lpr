program DotEnvSmoke;

{$mode objfpc}{$H+}{$J-}

uses Config, Config.DotEnv, FileCases, AdapterCases;

const
  Valid = 'APP_CITY=first'#10'APP_CITY=last'#10'APP_DB__POOL_SIZE=2'#10+
    'APP_EMPTY='#10'APP_LITERAL=${APP_CITY}'#10'OTHER=skip';

function Factory(const Path: string; Policy: TConfigFilePolicy): IConfigSource;
begin
  Result := DotEnvFile(Path, Policy);
end;

var
  C: TConfig;
begin
  CommonCases(@Factory, Valid, 'private379');
  C := TConfig.Create;
  try
    C.AddSource(DotEnvFile(Input, cfRequired, 'APP_'));
    Check(C.GetString('city') = 'last', 'upstream exact duplicates');
    Check(C.GetInteger('db.pool_size') = 2, 'mapping');
    Check(C.GetString('empty') = '', 'empty');
    Check(C.GetString('literal') = '${APP_CITY}', 'literal dollars');
    Check(not C.Contains('other'), 'prefix filter');
    C.AddSource(DotEnvFile(Input));
    Check(C.GetString('other') = 'skip', 'all names');
  finally
    C.Free;
  end;
  Reject('A=one'#10'a=two');
  Reject('A___X=three');
  RejectLimited('A__B=1', 1, 10);
  Finish(18);
end.
