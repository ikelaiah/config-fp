unit Config.Paths;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types;

type
  { An empty Key denotes an array index. Empty object keys are illegal. }
  TPathPart = record
    Key: UTF8String;
    Index: SizeInt;
  end;
  TConfigPath = array of TPathPart;

{ Parse the complete path before attempting a lookup. }
function ParsePath(const Path: UTF8String; AllowIndexes: Boolean = True): TConfigPath;
function EscapeConfigKey(const Key: UTF8String): UTF8String;

implementation

const
  Reserved = ['.', '\', '[', ']'];

function EscapeConfigKey(const Key: UTF8String): UTF8String;
var
  I, N: SizeInt;
begin
  if Key = '' then
    raise EConfigPathError.Create('Empty configuration key');
  SetLength(Result, Length(Key) * 2);
  N := 0;
  for I := 1 to Length(Key) do
  begin
    if Key[I] in Reserved then
    begin
      Inc(N);
      Result[N] := '\';
    end;
    Inc(N);
    Result[N] := Key[I];
  end;
  SetLength(Result, N);
end;

function ParsePath(const Path: UTF8String; AllowIndexes: Boolean): TConfigPath;
var
  Part: UTF8String;
  I, N, Count, Index, Digit: SizeInt;

  procedure Invalid;
  begin
    raise EConfigPathError.CreateFmt('Invalid configuration path at byte %d', [I]);
  end;

  procedure AddPart(const Key: UTF8String; AIndex: SizeInt);
  begin
    if Count = Length(Result) then SetLength(Result, Count * 2 + 4);
    Result[Count].Key := Key;
    Result[Count].Index := AIndex;
    Inc(Count);
  end;

begin
  Result := nil;
  SetLength(Part, Length(Path));
  Count := 0;
  I := 1;
  repeat
    N := 0;
    while (I <= Length(Path)) and not (Path[I] in ['.', '[']) do
    begin
      case Path[I] of
        '\':
          begin
            Inc(I);
            if (I > Length(Path)) or not (Path[I] in Reserved) then Invalid;
          end;
        ']': Invalid;
      end;
      Inc(N);
      Part[N] := Path[I];
      Inc(I);
    end;
    if N = 0 then Invalid;
    AddPart(Copy(Part, 1, N), 0);
    while (I <= Length(Path)) and (Path[I] = '[') do
    begin
      if not AllowIndexes then Invalid;
      Inc(I);
      if (I > Length(Path)) or not (Path[I] in ['0'..'9']) then Invalid;
      Index := 0;
      while (I <= Length(Path)) and (Path[I] in ['0'..'9']) do
      begin
        Digit := Ord(Path[I]) - Ord('0');
        if Index > (High(SizeInt) - Digit) div 10 then Invalid;
        Index := Index * 10 + Digit;
        Inc(I);
      end;
      if (I > Length(Path)) or (Path[I] <> ']') then Invalid;
      Inc(I);
      AddPart('', Index);
    end;
    if I > Length(Path) then Break;
    if Path[I] <> '.' then Invalid;
    Inc(I);
  until False;
  SetLength(Result, Count);
end;

end.
