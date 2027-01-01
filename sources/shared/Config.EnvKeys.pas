unit Config.EnvKeys;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types;

{ Return a lowercase dotted path, or an empty string for unrelated names.
  An empty prefix selects all names for readers such as dotenv. }
function MapEnvironmentKey(const Name, Prefix: string): string;

{ Split a nonempty, normalized path produced by MapEnvironmentKey. }
function EnvironmentSegments(const Path: string): TConfigKeys;

implementation

uses SysUtils;

function EnvironmentSegments(const Path: string): TConfigKeys;
var
  Parts: TStringArray;
  I: SizeInt;
begin
  Parts := Path.Split('.');
  Result := nil;
  SetLength(Result, Length(Parts));
  for I := 0 to High(Parts) do Result[I] := Parts[I];
end;

function FoldASCII(C: Char): Char;
begin
  if C in ['A'..'Z'] then
    Result := Chr(Ord(C) + Ord('a') - Ord('A'))
  else
    Result := C;
end;

function MapEnvironmentKey(const Name, Prefix: string): string;
var
  I, N: SizeInt;
  C: Char;
  NeedWord: Boolean;
begin
  Result := '';
  if Length(Name) < Length(Prefix) then Exit;
  for I := 1 to Length(Prefix) do
    if FoldASCII(Name[I]) <> FoldASCII(Prefix[I]) then Exit;

  SetLength(Result, Length(Name) - Length(Prefix));
  I := Length(Prefix) + 1;
  N := 0;
  NeedWord := True;
  while I <= Length(Name) do
  begin
    C := FoldASCII(Name[I]);
    if C in ['a'..'z', '0'..'9'] then
      NeedWord := False
    else if (C = '_') and not NeedWord then
    begin
      NeedWord := True;
      if (I < Length(Name)) and (Name[I + 1] = '_') then
      begin
        C := '.';
        Inc(I);
      end;
    end
    else
      raise EConfigPathError.Create('Invalid environment key');
    Inc(N);
    Result[N] := C;
    Inc(I);
  end;
  if NeedWord then raise EConfigPathError.Create('Incomplete environment key');
  SetLength(Result, N);
end;

end.
