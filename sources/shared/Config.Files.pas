unit Config.Files;

{$mode objfpc}{$H+}{$J-}

interface

uses Classes, Config.Types;

type
  { Keep file reads lazy and memory input reusable across different target limits. }
  TConfigInput = class(TInterfacedObject)
  private
    FName, FPath: string;
    FPolicy: TConfigFilePolicy;
    FBytes: RawByteString;
    FKind: TConfigSourceKind;
  protected
    function ReadInput(MaxBytes: Int64; out Data: RawByteString): TConfigLoadResult;
    property InputKind: TConfigSourceKind read FKind;
  public
    constructor CreateFile(const AName, Path: string; Policy: TConfigFilePolicy);
    constructor CreateText(const AName: string; const Data: RawByteString);
    constructor CreateStream(const AName: string; Input: TStream; MaxBytes: Int64);
    function GetName: string;
  end;

{ Borrow a synchronous stream until EOF. Count one probe byte at the boundary. }
function SnapshotStream(Input: TStream; MaxBytes: Int64): RawByteString;
{ Raises a sanitized syntax error if Data is not well-formed UTF-8. }
procedure ValidateUTF8(const Data: RawByteString);

{ Read raw UTF-8 bytes, counting an optional leading BOM towards MaxBytes.
  Only confirmed absence with cfOptional skips a source. }
function ReadConfigFile(const Path: string; Policy: TConfigFilePolicy;
  MaxBytes: Int64; out Data: RawByteString): TConfigLoadResult;
{ Path-only parsers must still require a successful second open. }
function PreflightConfigFile(const Path: string; Policy: TConfigFilePolicy;
  MaxBytes: Int64): TConfigLoadResult;

implementation

uses SysUtils{$ifdef unix}, BaseUnix{$endif};

procedure ValidateUTF8(const Data: RawByteString);
var
  I, Remaining: SizeInt;
  B, MinByte, MaxByte: Byte;
begin
  I := 1;
  while I <= Length(Data) do
  begin
    B := Ord(Data[I]);
    Inc(I);
    MinByte := $80;
    MaxByte := $BF;
    case B of
      0..$7F: Continue;
      $C2..$DF: Remaining := 1;
      $E0..$EF:
        begin
          Remaining := 2;
          if B = $E0 then MinByte := $A0;
          if B = $ED then MaxByte := $9F;
        end;
      $F0..$F4:
        begin
          Remaining := 3;
          if B = $F0 then MinByte := $90;
          if B = $F4 then MaxByte := $8F;
        end;
      else raise EConfigSourceError.CreateFailure(cfSyntax);
    end;
    while Remaining > 0 do
    begin
      if (I > Length(Data)) or (Ord(Data[I]) < MinByte) or
         (Ord(Data[I]) > MaxByte) then
        raise EConfigSourceError.CreateFailure(cfSyntax);
      Inc(I);
      Dec(Remaining);
      MinByte := $80;
      MaxByte := $BF;
    end;
  end;
end;

procedure PrepareBytes(var Data: RawByteString);
begin
  ValidateUTF8(Data);
  if Copy(Data, 1, 3) = #$EF#$BB#$BF then Delete(Data, 1, 3);
end;

function SnapshotStream(Input: TStream; MaxBytes: Int64): RawByteString;
var
  Buffer: array[0..16383] of Byte;
  Used, Capacity: SizeInt;
  N, Wanted: LongInt;
begin
  if Input = nil then raise EConfigStateError.Create('Missing input stream');
  if MaxBytes <= 0 then raise EConfigLimitError.Create('Invalid stream byte limit');
  Result := '';
  Used := 0;
  repeat
    Wanted := SizeOf(Buffer);
    if MaxBytes = Used then Wanted := 1
    else if MaxBytes - Used < Wanted then Wanted := MaxBytes - Used;
    try
      N := Input.Read(Buffer, Wanted);
    except
      on EStreamError do raise EConfigSourceError.CreateFailure(cfIO);
      on EInOutError do raise EConfigSourceError.CreateFailure(cfIO);
    end;
    if (N < 0) or (N > Wanted) then raise EConfigSourceError.CreateFailure(cfIO);
    if N = 0 then Break;
    if (N > MaxBytes - Used) or (Used > High(SizeInt) - N) then
      raise EConfigLimitError.Create('Stream exceeds byte limit');
    if Used + N > Length(Result) then
    begin
      Capacity := Length(Result);
      if Capacity < SizeOf(Buffer) then Capacity := SizeOf(Buffer)
      else if Capacity <= High(SizeInt) div 2 then Capacity := Capacity * 2
      else Capacity := Used + N;
      if Capacity > MaxBytes then Capacity := MaxBytes;
      SetLength(Result, Capacity);
    end;
    Move(Buffer, Result[Used + 1], N);
    Inc(Used, N);
  until False;
  SetLength(Result, Used);
end;

constructor TConfigInput.CreateFile(const AName, Path: string; Policy: TConfigFilePolicy);
begin
  inherited Create;
  FName := AName;
  FKind := cskFile;
  FPath := Path;
  FPolicy := Policy;
end;

constructor TConfigInput.CreateText(const AName: string; const Data: RawByteString);
begin
  inherited Create;
  FName := AName + ' text';
  FKind := cskCustom;
  FBytes := Copy(Data, 1, Length(Data));
end;

constructor TConfigInput.CreateStream(const AName: string; Input: TStream; MaxBytes: Int64);
begin
  inherited Create;
  FName := AName + ' stream';
  FKind := cskCustom;
  FBytes := SnapshotStream(Input, MaxBytes);
end;

function TConfigInput.GetName: string;
begin
  Result := FName;
end;

function TConfigInput.ReadInput(MaxBytes: Int64; out Data: RawByteString): TConfigLoadResult;
begin
  if FKind = cskFile then Exit(ReadConfigFile(FPath, FPolicy, MaxBytes, Data));
  if Length(FBytes) > MaxBytes then
    raise EConfigLimitError.Create('Memory input exceeds byte limit');
  { Parsers may normalize escapes in place. Never expose the saved bytes. }
  Data := Copy(FBytes, 1, Length(FBytes));
  PrepareBytes(Data);
  Result := clrLoaded;
end;

function ReadConfigFile(const Path: string; Policy: TConfigFilePolicy;
  MaxBytes: Int64; out Data: RawByteString): TConfigLoadResult;
var
  Handle: THandle;
  Code, N, Wanted: Integer;
  Buffer: array[0..16383] of Byte;
  Used: SizeInt;
  {$ifdef unix}Info: Stat;{$endif}
begin
  Data := '';
  if MaxBytes <= 0 then raise EConfigLimitError.Create('Invalid file byte limit');
  if (Path = '') or (Pos(#0, Path) > 0) then
    raise EConfigPathError.Create('Invalid file path');
  {$ifdef unix}
  { SysUtils.FileOpen rejects directories without reliably setting errno. }
  Handle := fpOpen(PChar(Path), O_RDONLY or O_NONBLOCK);
  {$else}
  Handle := FileOpen(Path, fmOpenRead or fmShareDenyNone);
  {$endif}
  if Handle = feInvalidHandle then
  begin
    Code := GetLastOSError;
    if (Policy = cfOptional) and
       {$ifdef unix}(Code = ESysENOENT){$else}(Code in [2, 3]){$endif} then
      Exit(clrSkipped);
    raise EConfigSourceError.CreateFailure(cfIO, Code);
  end;
  try
    {$ifdef unix}
    if fpFStat(Handle, Info) <> 0 then
      raise EConfigSourceError.CreateFailure(cfIO, GetLastOSError);
    if not fpS_ISREG(Info.st_mode) then
      raise EConfigSourceError.CreateFailure(cfIO, ESysEINVAL);
    {$endif}
    Used := 0;
    repeat
      Wanted := SizeOf(Buffer);
      if MaxBytes - Used < Wanted then Wanted := MaxBytes - Used + 1;
      N := FileRead(Handle, Buffer, Wanted);
      if N < 0 then raise EConfigSourceError.CreateFailure(cfIO, GetLastOSError);
      if N = 0 then Break;
      if N > MaxBytes - Used then
        raise EConfigLimitError.Create('Configuration file exceeds byte limit');
      SetLength(Data, Used + N);
      Move(Buffer, Data[Used + 1], N);
      Inc(Used, N);
    until False;
  finally
    FileClose(Handle);
  end;
  PrepareBytes(Data);
  Result := clrLoaded;
end;

function PreflightConfigFile(const Path: string; Policy: TConfigFilePolicy;
  MaxBytes: Int64): TConfigLoadResult;
var
  Data: RawByteString;
begin
  Result := ReadConfigFile(Path, Policy, MaxBytes, Data);
end;

end.
