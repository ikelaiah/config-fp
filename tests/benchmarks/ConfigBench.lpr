program ConfigBench;

{$mode objfpc}{$H+}{$J-}

uses SysUtils, Config.Types, Config.Document, Config{$ifdef windows}, Windows{$endif};

type
  TLayer = class(TInterfacedObject, IConfigSource)
    Size: Integer;
    Replace: Boolean;
    function GetName: string;
    function Load(const Limits: TConfigLimits; out Document: TConfigDocument): TConfigLoadResult;
  end;

function TLayer.GetName: string;
begin
  Result := 'bench';
end;

function Key(I: Integer): UTF8String;
begin
  Result := 'key' + IntToStr(I);
  if Odd(I) then Result := 'nested.' + Result;
end;

function TLayer.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
var
  I: Integer;
  Value: TConfigValue;
  Draft: TConfigDocument;
begin
  Document := nil;
  Draft := TConfigDocument.Create(Limits);
  try
    Value.Kind := cvInteger;
    for I := 0 to Size - 1 do
    begin
      if Replace and (I mod 20 > 1) then Continue;
      Value.Number := I;
      if Replace then Inc(Value.Number, Size);
      Draft.Put(Key(I), Value, False);
    end;
    Document := Draft;
    Draft := nil;
    Result := clrLoaded;
  finally
    Draft.Free;
  end;
end;

function Layer(Size: Integer; Replace: Boolean): IConfigSource;
var
  Source: TLayer;
begin
  Source := TLayer.Create;
  Source.Size := Size;
  Source.Replace := Replace;
  Result := Source;
end;

function Ticks: Int64;
begin
  {$ifdef windows}
  if not QueryPerformanceCounter(Result) then RaiseLastOSError;
  {$else}
  Result := GetTickCount64;
  {$endif}
end;

var
  Size, I, Index, Expected: Integer;
  Start, Loaded, Merged, Reads, Frequency: Int64;
  Peak, BeforeMerge: QWord;
  C: TConfig;
  Paths: array of UTF8String;
begin
  Size := StrToInt(ParamStr(1));
  if (Size < 100) or (Size > 10000) or (Size mod 20 <> 0) then
    raise Exception.Create('Expected a multiple of 20 from 100 to 10000');
  {$ifdef windows}
  if not QueryPerformanceFrequency(Frequency) then RaiseLastOSError;
  {$else}
  Frequency := 1000;
  {$endif}
  SetLength(Paths, Size);
  for I := 0 to Size - 1 do Paths[I] := Key(I);
  C := TConfig.Create;
  try
    Start := Ticks;
    C.AddSource(Layer(Size, False));
    Loaded := Ticks - Start;
    if C.GetInteger(Paths[0]) <> 0 then raise Exception.Create('Initial layer failed');
    BeforeMerge := GetFPCHeapStatus.MaxHeapUsed;
    Start := Ticks;
    C.AddSource(Layer(Size, True));
    Merged := Ticks - Start;
    Peak := GetFPCHeapStatus.MaxHeapUsed;
    Start := Ticks;
    for I := 0 to 9999 do
    begin
      Index := I mod Size;
      Expected := Index;
      if Index mod 20 < 2 then Inc(Expected, Size);
      if C.GetInteger(Paths[Index]) <> Expected then raise Exception.Create('Wrong value');
    end;
    Reads := Ticks - Start;
    WriteLn(Size, ' ', Loaded, ' ', Merged, ' ', Reads, ' ', Frequency, ' ', BeforeMerge, ' ', Peak);
  finally
    C.Free;
  end;
end.
