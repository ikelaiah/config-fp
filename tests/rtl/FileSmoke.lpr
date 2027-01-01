program FileSmoke;

{$mode objfpc}{$H+}{$J-}{$codepage utf8}

uses SysUtils, Config.Types, Config.Files, FileCases;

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

begin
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
  Finish(15);
end.
