program JSONSmoke;

{$mode objfpc}{$H+}{$J-}{$codepage utf8}

uses SysUtils, Config, Config.JSON, FileCases, AdapterCases;

const
  Valid = '{"server":{"port":8000,"quoted":"8000"},"a.b":[[true,null],{},[]],'+
    '"lo":-9223372036854775808,"hi":9223372036854775807,"x":1.25e2,"\u00e9":"ok"}';

procedure TestExport;
const
  Patterns: array[0..6] of QWord = (1, $0010000000000000, $3fefffffffffffff,
    $3ff0000000000000, $3ff0000000000001, $7fefffffffffffff, QWord($bff8000000000000));
var
  C, D: TConfig;
  Bits: QWord;
  X: Double;
  Saved, Separator: Char;
  Payload, BadKey: UTF8String;
  BadValue: string;
begin
  try
    ConfigToJSON(nil);
    Check(False, 'nil export');
  except
    on EConfigStateError do Check(True, 'nil rejected');
  end;
  C := TConfig.Create;
  try
    Check(ConfigToJSON(C) = '{}', 'empty root');
    C.AddSource(JSONText(Valid));
    C.SetValue('server.port', 8081);
    C.SetValue('q\[a\]\\', 'a'#0#9#10'"\');
    C.AddSource(JSONText('{"ab":true,"a\u0000b":"\\u0000"}'));
    C.SetValue('zero', -0.0);
    Payload := ConfigToJSON(C);
    Check((Pos('{"server":{"port":8081,"quoted":"8000"}', Payload) = 1) and
      (Pos('"zero":0.0', Payload) > 0), 'order, compact and zero');
    D := TConfig.Create;
    try
      D.AddSource(JSONText(Payload));
      Check((D.GetInteger('lo') = Low(Int64)) and
        (D.GetInteger('hi') = High(Int64)), 'exact Int64');
      Check(D.GetBoolean('a\.b[0][0]') and D.IsNull('a\.b[0][1]') and
        (D.Count('a\.b[1]') = 0) and (D.KindOf('a\.b[2]') = cvArray), 'nested shapes');
      Check(D.GetString('q\[a\]\\') = 'a'#0#9#10'"\', 'controls and escaped names');
      Check(D.GetBoolean('ab') and (D.GetString('a'#0'b') = '\u0000'), 'NUL key and literal escape');
      Check((C.SourceOf('server.port').Kind = cskOverride) and
        (D.SourceOf('server.port').Kind = cskCustom), 'origins excluded');
    finally
      D.Free;
    end;
    Saved := DefaultFormatSettings.DecimalSeparator;
    try
      for Separator in ['.', ','] do
      begin
        DefaultFormatSettings.DecimalSeparator := Separator;
        for Bits in Patterns do
        begin
          Move(Bits, X, SizeOf(X));
          C.SetValue('number', X);
          D := TConfig.Create;
          try
            D.AddSource(JSONText(ConfigToJSON(C)));
            Check((D.KindOf('number') = cvFloat) and
              (D.GetFloat('number') = X), 'double round trip');
          finally
            D.Free;
          end;
        end;
      end;
    finally
      DefaultFormatSettings.DecimalSeparator := Saved;
    end;
    BadValue := 'private379!';
    BadValue[Length(BadValue)] := #$FF;
    C.SetValue('bad', BadValue);
    try
      ConfigToJSON(C);
      Check(False, 'invalid utf8 value');
    except
      on E: EConfigConversionError do
        Check((Pos('private379', E.Message) = 0) and
          (C.GetString('bad') = BadValue), 'safe failed export');
    end;
    C.SetValue('bad', '');
    SetString(BadKey, PAnsiChar(BadValue), Length(BadValue));
    C.SetValue(BadKey, True);
    try
      ConfigToJSON(C);
      Check(False, 'invalid utf8 key');
    except
      on E: EConfigConversionError do
        Check(Pos('private379', E.Message) = 0, 'safe invalid key');
    end;
  finally
    C.Free;
  end;
end;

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
      C.AddSource(Config.JSON.JSONText(ConfigToJSON(C)));
      Check((C.Keys[2] = Face) and (C.GetString(Literal) = Value), 'Unicode export');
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
  TestExport;
  TestUnicode;
  Reject('{"x":"\uD800"}', EConfigSourceError);
  Reject('{"x":"\uDC00"}', EConfigSourceError);
  Reject('{"x":"\uD800\u0061"}', EConfigSourceError);
  Reject('{"x":"\u12GG"}', EConfigSourceError);
  Reject(UTF8String('{"é":1,"\u00e9":2}'));
  Finish(100);
end.
