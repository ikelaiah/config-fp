program FileSmoke;

{$mode objfpc}{$H+}{$J-}{$codepage utf8}

uses Classes, SysUtils, Config.Types, Config.Files, FileCases;

const
  { Use the same string overload for file creation, reads and deletion. }
  Path: string = 'café.txt';
var
  Data: RawByteString;

procedure Reject(const Bytes: RawByteString);
begin
  SaveBytes(Path, Bytes);
  try
    ReadConfigFile(Path, cfOptional, 100, Data);
    Check(False, 'invalid UTF-8');
  except
    on E: EConfigSourceError do Check(E.Failure = cfSyntax, 'encoding');
  end;
end;

procedure ExpectIO(const Name: string; Policy: TConfigFilePolicy);
begin
  try
    ReadConfigFile(Name, Policy, 64, Data);
    Check(False, 'unreadable input');
  except
    on E: EConfigSourceError do
      Check((E.Failure = cfIO) and (E.NativeCode <> 0), 'OS error');
  end;
end;

type
  TFragmented = class(TStream)
    Bytes: RawByteString;
    Offset, Failure: Integer;
    function Read(var Buffer; Count: LongInt): LongInt; override;
    function Seek(const AOffset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

function TFragmented.Read(var Buffer; Count: LongInt): LongInt;
begin
  if Offset = Length(Bytes) then
    case Failure of
      1: Exit(-1);
      2: Exit(Count + 1);
      3: raise EReadError.Create('private379');
      4: raise EInvalidOp.Create('not an IO error');
      else Exit(0);
    end;
  Inc(Offset);
  Move(Bytes[Offset], Buffer, 1);
  Result := 1;
end;

function TFragmented.Seek(const AOffset: Int64; Origin: TSeekOrigin): Int64;
begin
  Result := 0;
  raise Exception.Create('unexpected seek');
end;

procedure TestStream;
var
  S: TFragmented;
  Large: TStringStream;
  Data: RawByteString;
  I: Integer;
begin
  try
    SnapshotStream(nil, 1);
    Check(False, 'nil stream');
  except
    on EConfigStateError do Check(True, 'nil stream');
  end;
  Data := StringOfChar('a', 16384) + StringOfChar('b', 16384) + 'end';
  Large := TStringStream.Create(Data);
  try
    Check(SnapshotStream(Large, Length(Data)) = Data, 'multiple chunks at exact limit');
    Large.Position := 0;
    Check(SnapshotStream(Large, High(Int64)) = Data, 'multiple chunks with large cap');
  finally
    Large.Free;
  end;
  S := TFragmented.Create;
  try
    Check(SnapshotStream(S, High(Int64)) = '', 'empty large cap');
    S.Bytes := 'xabcde';
    S.Offset := 1;
    for I := -1 to 0 do
      try
        SnapshotStream(S, I);
        Check(False, 'invalid limit');
      except
        on EConfigLimitError do Check(S.Offset = 1, 'limit before read');
      end;
    try
      SnapshotStream(S, 2);
      Check(False, 'oversize');
    except
      on EConfigLimitError do Check(S.Offset = 4, 'only one extra byte');
    end;
    Check(SnapshotStream(S, 2) = 'de', 'short reads at current cursor');
    for I := 1 to 3 do
    begin
      S.Offset := 0;
      S.Failure := I;
      try
        SnapshotStream(S, Length(S.Bytes));
        Check(False, 'failed probe');
      except
        on E: EConfigSourceError do
          Check((E.Failure = cfIO) and (Pos('private379', E.Message) = 0), 'safe probe error');
      end;
    end;
    S.Failure := 4;
    try
      SnapshotStream(S, 5);
      Check(False, 'unexpected exception swallowed');
    except
      on EInvalidOp do Check(True, 'unrelated exception');
    end;
  finally
    S.Free;
  end;
end;

begin
  TestStream;
  Check(ReadConfigFile(Path, cfOptional, 1, Data) = clrSkipped, 'absent');
  ExpectIO(Path, cfRequired);
  ExpectIO('.', cfOptional);
  Check(not FileExists(Path), 'no creation');
  SaveBytes(Path, '');
  Check((ReadConfigFile(Path, cfRequired, 1, Data) = clrLoaded) and (Data = ''), 'empty');
  SaveBytes(Path, #$EF#$BB#$BF'a'#10'b'#13#10);
  Check((ReadConfigFile(Path, cfRequired, 8, Data) = clrLoaded) and
    (Data = 'a'#10'b'#13#10), 'BOM and line endings');
  try
    ReadConfigFile(Path, cfOptional, 7, Data);
    Check(False, 'too large');
  except
    on E: EConfigLimitError do Check(True, 'byte budget');
  end;
  Reject(#$80);
  Reject(#$C0#$80);
  Reject(#$ED#$A0#$80);
  Reject(#$F4#$90#$80#$80);
  Reject(#$F0#$90);
  SaveBytes(Path, #$F0#$90#$80#$80);
  Check(PreflightConfigFile(Path, cfOptional, 4) = clrLoaded, 'preflight');
  Check(DeleteFile(Path), 'removed after preflight');
  ExpectIO(Path, cfRequired);
  Finish(27);
end.
