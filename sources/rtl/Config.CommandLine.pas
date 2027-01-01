unit Config.CommandLine;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types, Config.Document;

{ Read --set name=value or --set=name=value at load time. A bare -- ends
  processing. Locations count argv positions from 1, excluding the program.
  Only the first equals sign in name=value separates the key from its text. }
function CommandLine: IConfigSource; overload;
{ Supply arguments without the program name. The source copies the array. }
function CommandLine(const Args: array of string): IConfigSource; overload;

implementation

uses SysUtils, Config.Paths;

type
  TCommandLineSource = class(TInterfacedObject, IConfigSource)
  private
    FSupplied: Boolean;
    FArgs: array of string;
    function Argument(Index: Integer): string;
  public
    constructor Create(const Args: array of string; Supplied: Boolean);
    function GetName: string;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

constructor TCommandLineSource.Create(const Args: array of string; Supplied: Boolean);
var
  I: SizeInt;
begin
  inherited Create;
  FSupplied := Supplied;
  SetLength(FArgs, Length(Args));
  for I := 0 to High(Args) do FArgs[I] := Args[I];
end;

function TCommandLineSource.GetName: string;
begin
  Result := 'command line';
end;

function TCommandLineSource.Argument(Index: Integer): string;
begin
  if FSupplied then Result := FArgs[Index - 1]
  else Result := ParamStr(Index);
end;

procedure AddAssignment(Draft: TConfigDocument; const Assignment: string;
  Position: Integer);
var
  Separator, I: SizeInt;
  Location: string;
  Parts: TConfigPath;
  Keys: TConfigKeys;
begin
  Location := 'argument ' + IntToStr(Position);
  try
    Separator := Pos('=', Assignment);
    if Separator <= 1 then
      raise EConfigPathError.Create('Expected a name=value assignment');
    Parts := ParsePath(Copy(Assignment, 1, Separator - 1), False);
    SetLength(Keys, Length(Parts));
    for I := 0 to High(Parts) do Keys[I] := Parts[I].Key;
    Draft.PutText(Keys, Copy(Assignment, Separator + 1, MaxInt), Location);
  except
    on E: EConfigError do
    begin
      { Preserve the exception type without quoting any part of the input. }
      E.Message := 'Invalid --set assignment at ' + Location;
      raise;
    end;
  end;
end;

function TCommandLineSource.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
var
  Draft: TConfigDocument;
  Arg: string;
  I, Count: Integer;
begin
  Document := nil;
  Draft := TConfigDocument.Create(Limits, cskCommandLine);
  try
    if FSupplied then Count := Length(FArgs) else Count := ParamCount;
    I := 1;
    while I <= Count do
    begin
      Arg := Argument(I);
      if Arg = '--' then Break;
      if Arg = '--set' then
      begin
        if (I = Count) or (Copy(Argument(I + 1), 1, 2) = '--') then
          raise EConfigPathError.CreateFmt('Missing --set assignment at argument %d', [I]);
        Inc(I);
        AddAssignment(Draft, Argument(I), I);
      end
      else if Copy(Arg, 1, 6) = '--set=' then
        AddAssignment(Draft, Copy(Arg, 7, MaxInt), I);
      Inc(I);
    end;
    Document := Draft;
    Draft := nil;
    Result := clrLoaded;
  finally
    Draft.Free;
  end;
end;

function CommandLine: IConfigSource;
begin
  Result := TCommandLineSource.Create([], False);
end;

function CommandLine(const Args: array of string): IConfigSource;
begin
  Result := TCommandLineSource.Create(Args, True);
end;

end.
