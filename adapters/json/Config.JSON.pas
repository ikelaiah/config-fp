unit Config.JSON;

{$mode objfpc}{$H+}{$J-}

interface

uses Classes, Config, Config.Types, Config.Document;

{ Load one JSON file when AddSource is called. Optional skips only absent files. }
function JSONFile(const Path: string; Policy: TConfigFilePolicy = cfRequired): IConfigSource;

{ Snapshot UTF-8 bytes now, parse on each AddSource. The caller owns Input. }
function JSONText(const Data: RawByteString): IConfigSource;
function JSONStream(Input: TStream; MaxBytes: Int64): IConfigSource;

{ Export effective values, including secrets. No provenance or file writes. }
function ConfigToJSON(Settings: TConfig): UTF8String;

implementation

uses Config.Files, SysUtils, fpjson, jsonscanner, jsonparser;

type
  TJSONSource = class(TConfigInput, IConfigSource)
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

function JSONFile(const Path: string; Policy: TConfigFilePolicy): IConfigSource;
begin
  Result := TJSONSource.CreateFile('JSON', Path, Policy);
end;

function JSONText(const Data: RawByteString): IConfigSource;
begin
  Result := TJSONSource.CreateText('JSON', Data);
end;

function JSONStream(Input: TStream; MaxBytes: Int64): IConfigSource;
begin
  Result := TJSONSource.CreateStream('JSON', Input, MaxBytes);
end;

type
  TStrictParser = class(TJSONParser)
    Level, MaxDepth: Integer;
    procedure NumberValue(const AValue: TJSONStringType); override;
    procedure StartObject; override;
    procedure StartArray; override;
    procedure EndObject; override;
    procedure EndArray; override;
  end;

procedure TStrictParser.NumberValue(const AValue: TJSONStringType);
var
  Number: Int64;
begin
  { FPC otherwise falls back to a rounded float past QWord. }
  if (Pos('.', AValue) = 0) and (Pos('e', AValue) = 0) and (Pos('E', AValue) = 0)
    and not TryStrToInt64(AValue, Number) then
    raise EConfigSourceError.CreateFailure(cfSyntax);
  inherited NumberValue(AValue);
end;

procedure TStrictParser.StartObject;
begin
  if Level > MaxDepth then raise EConfigLimitError.Create('JSON depth exceeded');
  Inc(Level);
  inherited StartObject;
end;

procedure TStrictParser.StartArray;
begin
  if Level > MaxDepth then raise EConfigLimitError.Create('JSON depth exceeded');
  Inc(Level);
  inherited StartArray;
end;

procedure TStrictParser.EndObject;
begin
  inherited EndObject;
  Dec(Level);
end;

procedure TStrictParser.EndArray;
begin
  inherited EndArray;
  Dec(Level);
end;

function ReadHexUnit(const Data: RawByteString; Start: SizeInt): Word;
var
  I: SizeInt;
  Digit: Integer;
begin
  if Start + 3 > Length(Data) then raise EConfigSourceError.CreateFailure(cfSyntax);
  Result := 0;
  for I := Start to Start + 3 do
  begin
    case Data[I] of
      '0'..'9': Digit := Ord(Data[I]) - Ord('0');
      'A'..'F': Digit := Ord(Data[I]) - Ord('A') + 10;
      'a'..'f': Digit := Ord(Data[I]) - Ord('a') + 10;
      else raise EConfigSourceError.CreateFailure(cfSyntax);
    end;
    Result := (Result shl 4) or Digit;
  end;
end;

procedure NormalizeUnicodeEscapes(var Data: RawByteString);
var
  I, Used: SizeInt;
  First, Second: Word;
  Encoded: UTF8String;
begin
  { FPC 3.2.2's scanner appends escaped characters through the system
    code page. Replace only non-ASCII escapes with their shorter UTF-8
    bytes. Let the strict parser handle quotes, controls and backslashes. }
  if Pos('\u', Data) = 0 then Exit;
  I := 1;
  Used := 0;
  while I <= Length(Data) do
  begin
    if (Data[I] = '\') and (I < Length(Data)) then
    begin
      if Data[I + 1] = 'u' then
      begin
        First := ReadHexUnit(Data, I + 2);
        { FPC 3.2.2 drops U+0000 as its pending-escape sentinel. $FF cannot
          occur in validated UTF-8. Carry it through the raw scanner only. }
        if First = 0 then
        begin
          Inc(Used);
          Data[Used] := #$FF;
          Inc(I, 6);
          Continue;
        end;
        if First >= $80 then
        begin
          Inc(I, 6);
          if (First >= $D800) and (First <= $DBFF) then
          begin
            if Copy(Data, I, 2) <> '\u' then raise EConfigSourceError.CreateFailure(cfSyntax);
            Second := ReadHexUnit(Data, I + 2);
            if (Second < $DC00) or (Second > $DFFF) then
              raise EConfigSourceError.CreateFailure(cfSyntax);
            Encoded := UTF8Encode(WideChar(First) + WideChar(Second));
            Inc(I, 6);
          end
          else
          begin
            if (First >= $DC00) and (First <= $DFFF) then
              raise EConfigSourceError.CreateFailure(cfSyntax);
            Encoded := UTF8Encode(WideChar(First));
          end;
          Move(Encoded[1], Data[Used + 1], Length(Encoded));
          Inc(Used, Length(Encoded));
          Continue;
        end;
      end;
      Inc(Used);
      Data[Used] := Data[I];
      Inc(I);
    end;
    Inc(Used);
    Data[Used] := Data[I];
    Inc(I);
  end;
  SetLength(Data, Used);
end;

{ Keep the UTF-8 bytes when passing values through the string API. }
function StringBytes(const Value: UTF8String): string;
begin
  SetString(Result, PAnsiChar(Value), Length(Value));
end;

function TokenBytes(const Token: UTF8String): UTF8String;
var
  I: SizeInt;
begin
  Result := Token;
  for I := 1 to Length(Result) do
    if Result[I] = #$FF then Result[I] := #0;
end;

procedure Convert(Container: TJSONData; Parent: TConfigNode);
var
  I: Integer;
  Item: TJSONData;
  Key: UTF8String;
  IsArray: Boolean;
  Child: TConfigNode;
begin
  IsArray := Container.JSONType = jtArray;
  for I := 0 to Container.Count - 1 do
  begin
    Item := Container.Items[I];
    if not IsArray then Key := TokenBytes(TJSONObject(Container).Names[I]);
    case Item.JSONType of
      jtObject, jtArray:
        begin
          if Item.JSONType = jtArray then
          begin
            if IsArray then Child := Parent.AppendArray else Child := Parent.AddArray(Key);
          end
          else if IsArray then Child := Parent.AppendObject else Child := Parent.AddObject(Key);
          Convert(Item, Child);
        end;
      jtNumber:
        if Item is TJSONFloatNumber then
        begin
          if IsArray then Parent.AppendFloat(Item.AsFloat) else Parent.AddFloat(Key, Item.AsFloat);
        end
        else if IsArray then Parent.AppendInteger(Item.AsInt64) else Parent.AddInteger(Key, Item.AsInt64);
      jtString:
        if IsArray then Parent.AppendString(StringBytes(TokenBytes(Item.AsString)))
        else Parent.AddString(Key, StringBytes(TokenBytes(Item.AsString)));
      jtBoolean:
        if IsArray then Parent.AppendBoolean(Item.AsBoolean) else Parent.AddBoolean(Key, Item.AsBoolean);
      jtNull:
        if IsArray then Parent.AppendNull else Parent.AddNull(Key);
      else raise EConfigSourceError.CreateFailure(cfSyntax);
    end;
  end;
end;

function TJSONSource.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
var
  Draft: TConfigDocument;
  Data: RawByteString;
  Parser: TStrictParser;
  Root: TJSONData;
begin
  Document := nil;
  Result := ReadInput(Limits.MaxFileBytes, Data);
  if Result = clrSkipped then Exit;
  Draft := TConfigDocument.Create(Limits, InputKind);
  try
    try
      if Pos(#0, Data) <> 0 then raise EConfigSourceError.CreateFailure(cfSyntax);
      NormalizeUnicodeEscapes(Data);
      { Config.Files already validated UTF-8. After normalization use the
        scanner's raw tokens. In FPC 3.2.2 joUTF8 decodes values a second
        time through the platform Unicode manager, which can lose data. }
      Parser := TStrictParser.Create(Data, [joStrict]);
      try
        Parser.MaxDepth := Limits.MaxDepth;
        Root := Parser.Parse;
        try
          if not (Root is TJSONObject) then raise EConfigSourceError.CreateFailure(cfSyntax);
          Convert(Root, Draft.Root);
        finally
          Root.Free;
        end;
      finally
        Parser.Free;
      end;
    except
      on E: EParserError do raise EConfigSourceError.CreateFailure(cfSyntax);
      on E: EJSON do raise EConfigSourceError.CreateFailure(cfSyntax);
      on E: EMathError do raise EConfigSourceError.CreateFailure(cfSyntax);
    end;
    Document := Draft;
    Draft := nil;
  finally
    Draft.Free;
  end;
end;

function ConfigToJSON(Settings: TConfig): UTF8String;
var
  Output: TMemoryStream;

  procedure Emit(const Bytes: UTF8String);
  begin
    if Bytes <> '' then Output.WriteBuffer(Bytes[1], Length(Bytes));
  end;

  procedure Quoted(const Bytes: RawByteString);
  var
    Text: UTF8String;
  begin
    try
      ValidateUTF8(Bytes);
    except
      on EConfigSourceError do
        raise EConfigConversionError.Create('JSON export requires valid UTF-8');
    end;
    SetString(Text, PAnsiChar(Bytes), Length(Bytes));
    Emit('"' + StringToJSONString(Text) + '"');
  end;

  procedure WriteNode(const Path: UTF8String; Kind: TConfigValueKind);
  var
    Names: TConfigKeys;
    Child, Number: UTF8String;
    I: SizeInt;
    X: Double;
  begin
    case Kind of
      cvObject:
        begin
          Emit('{');
          Names := Settings.Keys(Path);
          for I := 0 to High(Names) do
          begin
            if I > 0 then Emit(',');
            Quoted(Names[I]);
            Emit(':');
            Child := EscapeConfigKey(Names[I]);
            if Path <> '' then Child := Path + '.' + Child;
            WriteNode(Child, Settings.KindOf(Child));
          end;
          Emit('}');
        end;
      cvArray:
        begin
          Emit('[');
          for I := 0 to Settings.Count(Path) - 1 do
          begin
            if I > 0 then Emit(',');
            Child := Path + '[' + IntToStr(I) + ']';
            WriteNode(Child, Settings.KindOf(Child));
          end;
          Emit(']');
        end;
      cvText, cvString: Quoted(Settings.GetString(Path));
      cvInteger: Emit(IntToStr(Settings.GetInteger(Path)));
      cvFloat:
        begin
          X := Settings.GetFloat(Path);
          if X = 0 then Emit('0.0')
          else
          begin
            { As in fpjson's float writer, Str retains precision and uses a dot. }
            Str(X, Number);
            if Number[1] = ' ' then Delete(Number, 1, 1);
            Emit(Number);
          end;
        end;
      cvBoolean: if Settings.GetBoolean(Path) then Emit('true') else Emit('false');
      cvNull: Emit('null');
    end;
  end;

begin
  if Settings = nil then raise EConfigStateError.Create('Missing configuration');
  Output := TMemoryStream.Create;
  try
    WriteNode('', cvObject);
    SetString(Result, PAnsiChar(Output.Memory), Output.Size);
  finally
    Output.Free;
  end;
end;

end.
