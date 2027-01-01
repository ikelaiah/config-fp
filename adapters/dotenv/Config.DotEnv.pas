unit Config.DotEnv;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types, Config.Document;

{ Load one DotEnv file when AddSource is called. Optional skips only absent files. }
function DotEnvFile(const Path: string; Policy: TConfigFilePolicy = cfRequired; const Prefix: string = ''): IConfigSource;

implementation

uses Config.Files, Config.EnvKeys, DotEnv;

type
  TDotEnvSource = class(TInterfacedObject, IConfigSource)
    Path: string;
    Policy: TConfigFilePolicy;
    Prefix: string;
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
  Source.Path := Path;
  Source.Policy := Policy;
  Source.Prefix := Prefix;
end;

function TDotEnvSource.GetName: string;
begin
  Result := 'DotEnv';
end;

procedure ReadPairs(const Path, Prefix: string; Draft: TConfigDocument);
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
  { Strict loading in dotenv-fp 1.3 requires reopening the path. }
  if not Values.LoadRequired(Path) then raise EConfigSourceError.CreateFailure(cfIO);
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
  Result := PreflightConfigFile(Path, Policy, Limits.MaxFileBytes);
  if Result = clrSkipped then Exit;
  Draft := TConfigDocument.Create(Limits, cskFile);
  try
    try
      ReadPairs(Path, Prefix, Draft);
    except
      on E: EDotEnvParseError do raise EConfigSourceError.CreateFailure(cfSyntax);
      on E: EDotEnvException do raise EConfigSourceError.CreateFailure(cfIO);
    end;
    Document := Draft;
    Draft := nil;
  finally
    Draft.Free;
  end;
end;

end.
