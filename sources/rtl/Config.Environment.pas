unit Config.Environment;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types, Config.Document;

{ Read matching variables at load time. Match a nonempty prefix ignoring
  ASCII case. APP_DB__POOL_SIZE with prefix APP_ sets db.pool_size. }
function Environment(const Prefix: string): IConfigSource; overload;
{ Copy explicit NAME=value entries instead of consulting the process. }
function Environment(const Prefix: string;
  const Entries: array of string): IConfigSource; overload;

implementation

uses SysUtils, fgl, Config.EnvKeys;

type
  TEnvironmentSource = class(TInterfacedObject, IConfigSource)
  private
    FPrefix: string;
    FSupplied: Boolean;
    FEntries: array of string;
  public
    constructor Create(const Prefix: string; const Entries: array of string;
      Supplied: Boolean);
    function GetName: string;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

constructor TEnvironmentSource.Create(const Prefix: string;
  const Entries: array of string; Supplied: Boolean);
var
  I: SizeInt;
begin
  inherited Create;
  if Prefix = '' then raise EConfigPathError.Create('Environment prefix is required');
  FPrefix := Prefix;
  FSupplied := Supplied;
  SetLength(FEntries, Length(Entries));
  for I := 0 to High(Entries) do FEntries[I] := Entries[I];
end;

function TEnvironmentSource.GetName: string;
begin
  Result := 'environment';
end;

function TEnvironmentSource.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
type
  TEntries = specialize TFPGMap<string, string>;
var
  Selected: TEntries;
  Entry, Name, Path: string;
  I, Count, Separator: SizeInt;
  Draft: TConfigDocument;
begin
  Document := nil;
  Selected := TEntries.Create;
  try
    Selected.Sorted := True;
    if FSupplied then Count := Length(FEntries)
    else Count := GetEnvironmentVariableCount;
    for I := 0 to Count - 1 do
    begin
      if FSupplied then Entry := FEntries[I]
      else Entry := GetEnvironmentString(I + 1);
      Separator := Pos('=', Entry);
      if Separator = 0 then Name := Entry else Name := Copy(Entry, 1, Separator - 1);
      Path := MapEnvironmentKey(Name, FPrefix);
      if Path = '' then Continue;
      if Separator = 0 then raise EConfigPathError.Create('Expected NAME=value');
      if Selected.IndexOf(Path) >= 0 then
        raise EConfigDuplicateError.Create('Duplicate normalized environment key');
      if Selected.Count >= Limits.MaxNodes - 1 then
        raise EConfigLimitError.Create('Environment exceeds configuration node limit');
      Selected.Add(Path, Entry);
    end;

    Draft := TConfigDocument.Create(Limits, cskEnvironment);
    try
      for I := 0 to Selected.Count - 1 do
      begin
        Entry := Selected.Data[I];
        Separator := Pos('=', Entry);
        Draft.PutText(EnvironmentSegments(Selected.Keys[I]), Copy(Entry, Separator + 1, MaxInt),
          Copy(Entry, 1, Separator - 1));
      end;
      Document := Draft;
      Draft := nil;
      Result := clrLoaded;
    finally
      Draft.Free;
    end;
  finally
    Selected.Free;
  end;
end;

function Environment(const Prefix: string): IConfigSource;
begin
  Result := TEnvironmentSource.Create(Prefix, [], False);
end;

function Environment(const Prefix: string; const Entries: array of string): IConfigSource;
begin
  Result := TEnvironmentSource.Create(Prefix, Entries, True);
end;

end.
