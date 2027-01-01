unit FileCases;

{$mode objfpc}{$H+}{$J-}

interface

uses SysUtils, Config.Types;

{ Run only in a fresh temporary directory. }
procedure SaveBytes(const Path, Data: RawByteString);
procedure Check(Condition: Boolean; const CaseName: string);
procedure Finish(Expected: Integer);

implementation

uses Classes;

var
  Checks: Integer;

procedure SaveBytes(const Path, Data: RawByteString);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(Path, fmCreate);
  try
    if Data <> '' then Stream.WriteBuffer(Data[1], Length(Data));
  finally
    Stream.Free;
  end;
end;

procedure Check(Condition: Boolean; const CaseName: string);
begin
  if not Condition then raise Exception.Create('Failed ' + CaseName);
  Inc(Checks);
end;

procedure Finish(Expected: Integer);
begin
  if Expected <> Checks then
    raise Exception.CreateFmt('Expected %d checks, got %d', [Expected, Checks]);
  WriteLn('PASS: ', Checks, ' checks');
end;

end.
