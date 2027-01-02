program JSONSmoke;

{$mode objfpc}{$H+}{$J-}{$codepage utf8}

uses Config, Config.JSON, FileCases, AdapterCases;

const
  Valid = '{"server":{"port":8000,"quoted":"8000"},"a.b":[[true,null],{},[]],'+
    '"lo":-9223372036854775808,"hi":9223372036854775807,"x":1.25e2,"\u00e9":"ok"}';

procedure TestUnicode;
const
  Literal: UTF8String = 'x测';
  Face: UTF8String = '😀';
  JsonText: UTF8String = '{"\u00e9":"ok","x测":"\u6d4b","\uD83D\uDE00":"\\u00e9"}';
var
  C: TConfig;
  Value: string;
  {$ifdef windows}Saved: TSystemCodePage;{$endif}
begin
  {$ifdef windows}
  Saved := DefaultSystemCodePage;
  SetMultiByteConversionCodePage(1252);
  {$endif}
  try
    SaveBytes(Input, JsonText);
    C := TConfig.Create;
    try
      C.AddSource(JSONFile(Input));
      Check(C.GetString(UTF8Encode(WideChar($E9))) = 'ok', 'escaped key');
      Value := C.GetString(Literal);
      Check((Length(Value) = 3) and (CompareByte(Value[1], Literal[2], 3) = 0), 'literal key and escaped value');
      Check((C.Keys[2] = Face) and (C.GetString(C.Keys[2]) = '\u00e9'),
        'surrogate pair and literal backslash');
    finally
      C.Free;
    end;
  finally
    {$ifdef windows}
    SetMultiByteConversionCodePage(Saved);
    {$endif}
  end;
end;

var
  C: TConfig;
  N: Int64;
begin
  CommonCases(@JSONFile, Valid, '{"private379":}');
  MemoryCases(@JSONText, @JSONStream, 'JSON', Valid, '{"private379":}');
  C := TConfig.Create;
  try
    C.AddSource(JSONFile(Input));
    Check(C.GetInteger('server.port') = 8000, 'integer');
    Check((C.KindOf('server.quoted') = cvString) and
      not C.TryGetInteger('server.quoted', N), 'quoted string');
    Check(C.GetBoolean('a\.b[0][0]') and C.IsNull('a\.b[0][1]'), 'nested array');
    Check((C.Count('a\.b[1]') = 0) and (C.Count('a\.b[2]') = 0), 'empty');
    Check((C.GetInteger('lo') = Low(Int64)) and
      (C.GetInteger('hi') = High(Int64)), 'integer endpoints');
    Check(C.GetFloat('x') = 125, 'decimal exponent');
    Check(C.GetString(UTF8Encode(WideChar($E9))) = 'ok', 'Unicode key');
  finally
    C.Free;
  end;
  Reject('{"a":1,"a":2}');
  Reject('{"a":1/*comment*/}');
  Reject('{} {}');
  Reject('[]');
  Reject('{"a":9223372036854775808}');
  Reject('{"a":-9223372036854775809}');
  Reject('{"a":18446744073709551616}');
  Reject('{"a":1e9999}');
  Reject('{"a":1,}');
  RejectLimited('{"a":[[1]]}', 1, 20);
  TestUnicode;
  Reject('{"x":"\uD800"}', EConfigSourceError);
  Reject('{"x":"\uDC00"}', EConfigSourceError);
  Reject('{"x":"\uD800\u0061"}', EConfigSourceError);
  Reject('{"x":"\u12GG"}', EConfigSourceError);
  Reject(UTF8String('{"é":1,"\u00e9":2}'));
  Finish(45);
end.
