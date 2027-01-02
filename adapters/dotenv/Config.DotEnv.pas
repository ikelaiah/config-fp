unit Config.DotEnv;

{$mode objfpc}{$H+}{$J-}

interface

uses Classes, Config.Types, Config.Document;

{ Load one DotEnv file when AddSource is called. Optional skips only absent files. }
function DotEnvFile(const Path: string; Policy: TConfigFilePolicy = cfRequired; const Prefix: string = ''): IConfigSource;

{ Snapshot UTF-8 bytes now and validate the complete input on each load. }
function DotEnvText(const Data: RawByteString; const Prefix: string = ''): IConfigSource;
{ Borrow Input from its current cursor until EOF, with an explicit byte cap. }
function DotEnvStream(Input: TStream; MaxBytes: Int64; const Prefix: string = ''): IConfigSource;

implementation

uses Config.Files, Config.EnvKeys, DotEnv;

type
  TDotEnvSource = class(TInterfacedObject, IConfigSource)
    Kind: TConfigSourceKind;
    Name, Path: string;
    Bytes: RawByteString;
    Policy: TConfigFilePolicy;
    Prefix: string;
    procedure ReadPairs(Draft: TConfigDocument);
    function GetName: string;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

function DotEnvFile(const Path: string; Policy: TConfigFilePolicy; const Prefix: string): IConfigSource;
var
  Source: TDotEnvSource;
begin
  Source := TDotEnvSource.Create;
  Result := Source;
  Source.Kind := cskFile;
  Source.Name := 'DotEnv';
  Source.Path := Path;
  Source.Policy := Policy;
  Source.Prefix := Prefix;
end;

function MemorySource(const Data: RawByteString; const Prefix, Name: string): IConfigSource;
var
  Source: TDotEnvSource;
begin
  Source := TDotEnvSource.Create;
  Result := Source;
  Source.Kind := cskCustom;
  Source.Name := Name;
  Source.Bytes := Data;
  Source.Prefix := Prefix;
end;

function DotEnvText(const Data: RawByteString; const Prefix: string): IConfigSource;
begin
  Result := MemorySource(Copy(Data, 1, Length(Data)), Prefix, 'DotEnv text');
end;

function DotEnvStream(Input: TStream; MaxBytes: Int64; const Prefix: string): IConfigSource;
begin
  Result := MemorySource(SnapshotStream(Input, MaxBytes), Prefix, 'DotEnv stream');
end;

function TDotEnvSource.GetName: string;
begin
  Result := Name;
end;

procedure TDotEnvSource.ReadPairs(Draft: TConfigDocument);
var
  Options: TDotEnvOptions;
  Values: TDotEnv;
  Pair: TDotEnvPair;
  Key: string;
begin
  Options := TDotEnvOptions.Default;
  Options.Override := True;
  Options.Interpolate := False;
  Options.Verbose := False;
  Options.Prefix := '';
  Values := TDotEnv.CreateWithOptions(Options);
  if Kind = cskFile then
  begin
    { LoadRequired preserves historical file behavior for embedded NULs. }
    if not Values.LoadRequired(Path) then raise EConfigSourceError.CreateFailure(cfIO);
  end
  else
    { The strict parser validates UTF-8 and consumes the BOM exactly once. }
    Values.LoadFromStringStrict(Bytes);
  for Pair in Values.AsArray do
  begin
    Key := MapEnvironmentKey(Pair.Key, Prefix);
    if Key <> '' then Draft.PutText(EnvironmentSegments(Key), Pair.Value, Pair.Key);
  end;
end;

function TDotEnvSource.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
var
  Draft: TConfigDocument;
begin
  Document := nil;
  if Kind = cskFile then
  begin
    Result := PreflightConfigFile(Path, Policy, Limits.MaxFileBytes);
    if Result = clrSkipped then Exit;
  end
  else
  begin
    { dotenv-fp 1.4 uses Integer indexes with two bytes of lookahead. }
    if (Length(Bytes) > Limits.MaxFileBytes) or (Length(Bytes) > High(Integer) - 2) then
      raise EConfigLimitError.Create('DotEnv input exceeds byte limit');
    Result := clrLoaded;
  end;
  Draft := TConfigDocument.Create(Limits, Kind);
  try
    try
      ReadPairs(Draft);
    except
      on E: EDotEnvParseError do raise EConfigSourceError.CreateFailure(cfSyntax);
      on E: EDotEnvException do
        if Kind = cskFile then raise EConfigSourceError.CreateFailure(cfIO)
        else raise EConfigLimitError.Create('DotEnv input exceeds parser limit');
    end;
    Document := Draft;
    Draft := nil;
  finally
    Draft.Free;
  end;
end;

end.
