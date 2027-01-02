program DotEnvSmoke;

{$mode objfpc}{$H+}{$J-}

uses Classes, SysUtils, DotEnv, Config, Config.DotEnv, FileCases, AdapterCases;

const
  Valid = 'APP_CITY=first'#10'APP_CITY=last'#10'APP_DB__POOL_SIZE=2'#10+
    'APP_EMPTY='#10'APP_LITERAL=${APP_CITY}'#10'OTHER=skip';

function Factory(const Path: string; Policy: TConfigFilePolicy): IConfigSource;
begin
  Result := DotEnvFile(Path, Policy);
end;

function FromText(const Bytes: RawByteString): IConfigSource;
begin
  Result := DotEnvText(Bytes);
end;

function FromStream(S: TStream; MaxBytes: Int64): IConfigSource;
begin
  Result := DotEnvStream(S, MaxBytes);
end;

const
  BOM = #$EF#$BB#$BF;
  Payload = BOM + 'APP_DB__PORT=1'#10'APP_DB__PORT=5432'#10 +
    'APP_TITLE='#$C3#$A9#10'APP_EMPTY='#10'APP_REF=${APP_DB__PORT}'#10'OTHER=x';

type
  TShortStream = class(TStringStream)
    FailAtEnd: Boolean;
    function Read(var Buffer; Count: LongInt): LongInt; override;
  end;

function TShortStream.Read(var Buffer; Count: LongInt): LongInt;
begin
  Result := inherited Read(Buffer, 1);
  if (Result = 0) and FailAtEnd then raise EReadError.Create('private379');
end;

function Prefixed(const Data: RawByteString; UseStream: Boolean): IConfigSource;
var
  S: TShortStream;
begin
  if not UseStream then Exit(DotEnvText(Data, 'app_'));
  S := TShortStream.Create(Data);
  try
    Result := DotEnvStream(S, Length(Data) + 1, 'app_');
  finally
    S.Free;
  end;
end;

procedure CheckRollback(const Data: RawByteString; UseStream: Boolean; Expected: ExceptClass);
var
  C: TConfig;
  Keys: TConfigKeys;
  Source: IConfigSource;
begin
  Source := Prefixed('APP_FIRST=private379'#10 + Data, UseStream);
  C := TConfig.Create;
  try
    C.WithDefault('first', 1).WithDefault('second', 2);
    try
      C.AddSource(Source);
      Check(False, 'invalid layer accepted');
    except
      on E: EConfigError do
      begin
        if not E.InheritsFrom(Expected) then raise;
        if E is EConfigSourceError then
          Check(EConfigSourceError(E).Failure = cfSyntax, 'syntax category');
        Keys := C.Keys;
        Check((Pos('private379', E.Message + E.SourceName) = 0) and
          (Length(Keys) = 2) and (Keys[0] = 'first') and (Keys[1] = 'second') and
          (C.GetInteger('first') = 1) and (C.SourceOf('first').Kind = cskDefault),
          'safe atomic failure');
      end;
    end;
    C.SetDefault('third', 3);
  finally
    C.Free;
  end;
end;

procedure CheckMemory(UseStream: Boolean);
var
  C: TConfig;
  Origin: TConfigOrigin;
  Expected: string;
begin
  if UseStream then Expected := 'DotEnv stream' else Expected := 'DotEnv text';
  C := TConfig.Create;
  try
    C.AddSource(Prefixed(Payload, UseStream));
    Origin := C.SourceOf('db.port');
    Check((Origin.Kind = cskCustom) and (Origin.Location = 'APP_DB__PORT') and
      (Origin.LabelText = Expected), 'memory provenance');
    Check((C.KindOf('db.port') = cvText) and (C.GetInteger('db.port') = 5432),
      'case insensitive prefix and last duplicate');
    Check((C.GetString('title') = string(#$C3#$A9)) and (C.GetString('empty') = '') and
      (C.GetString('ref') = '${APP_DB__PORT}') and not C.Contains('other'), 'literal text');
  finally
    C.Free;
  end;
  C := TConfig.Create;
  try
    C.AddSource(Prefixed('OTHER=ignored', UseStream));
    try
      C.SetDefault('late', 1);
      Check(False, 'filtered document skipped');
    except
      on EConfigStateError do Check(C.Count = 0, 'filtered document loaded');
    end;
  finally
    C.Free;
  end;
  CheckRollback('OTHER-private379', UseStream, EConfigSourceError);
  CheckRollback('OTHER=x'#0'y', UseStream, EConfigSourceError);
  CheckRollback('APP_first=x', UseStream, EConfigDuplicateError);
  CheckRollback('APP_BAD___KEY=x', UseStream, EConfigPathError);
end;

procedure CheckStream;
var
  S: TShortStream;
  Env: TDotEnv;
  Source: IConfigSource;
  C: TConfig;
begin
  S := TShortStream.Create(Payload);
  try
    Env := TDotEnv.Create;
    Env.LoadFromStreamStrict(S, Length(Payload));
    S.Position := 0;
    Source := DotEnvStream(S, Length(Payload));
    S.Position := 0;
    try
      DotEnvStream(S, Length(Payload) - 1);
      Check(False, 'stream excess');
    except
      on EConfigLimitError do Check(S.Position = Length(Payload), 'BOM counts');
    end;
    S.Position := 0;
    S.FailAtEnd := True;
    try
      DotEnvStream(S, Length(Payload));
      Check(False, 'probe accepted');
    except
      on E: EConfigSourceError do Check((E.Failure = cfIO) and
        (Pos('private379', E.Message) = 0), 'safe probe failure');
    end;
  finally
    S.Free;
  end;
  C := TConfig.Create;
  try
    C.AddSource(Source);
    Check((C.GetString('app_db.port') = Env.Get('APP_DB__PORT')) and
      (C.GetString('app_title') = Env.Get('APP_TITLE')), 'strict stream equivalence');
  finally
    C.Free;
  end;
end;

procedure CheckExplicitLimit;
var
  Limits: TConfigLimits;
  Source: IConfigSource;
  S: TStringStream;
  C: TConfig;
begin
  Limits := TConfigLimits.Default;
  S := TStringStream.Create('#' + StringOfChar('x', Limits.MaxFileBytes) + #10'A=1');
  try
    Limits.MaxFileBytes := S.Size;
    Source := DotEnvStream(S, Limits.MaxFileBytes);
  finally
    S.Free;
  end;
  C := TConfig.Create(Limits);
  try
    C.AddSource(Source);
    Check(C.GetInteger('a') = 1, 'explicit cap above upstream stream default');
  finally
    C.Free;
  end;
end;

var
  C: TConfig;
begin
  CommonCases(@Factory, Valid, 'private379');
  C := TConfig.Create;
  try
    try
      C.AddSource(DotEnvFile('absent.cfg'));
      Check(False, 'missing required file');
    except
      on E: EConfigSourceError do
        Check((E.Failure = cfIO) and (E.NativeCode <> 0), 'native file error');
    end;
    C.AddSource(DotEnvFile(Input, cfRequired, 'APP_'));
    Check((C.SourceOf('city').Kind = cskFile) and
      (C.SourceOf('city').Location = 'APP_CITY'), 'file provenance');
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
  MemoryCases(@FromText, @FromStream, 'DotEnv', 'SERVER__PORT=8000', 'private379');
  Reject('A=one'#10'a=two');
  Reject('A___X=three');
  RejectLimited('A__B=1', 1, 10);
  RejectLimited('A=1'#10'B=2'#10'C=3', 3, 3);
  Reject(BOM + BOM + 'A=x', EConfigSourceError);
  SaveBytes(Input, 'A=x'#0'B=y');
  C := TConfig.Create;
  try
    C.AddSource(DotEnvFile(Input));
    Check(C.Contains('a'), 'historical file NUL behavior');
  finally
    C.Free;
  end;
  CheckMemory(False);
  CheckMemory(True);
  CheckStream;
  CheckExplicitLimit;
  Finish(68);
end.
