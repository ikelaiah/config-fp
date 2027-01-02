unit Config;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types, Config.Document;

type
  TConfigKeys = Config.Types.TConfigKeys;
  EConfigError = Config.Types.EConfigError;
  EConfigPathError = Config.Types.EConfigPathError;
  EConfigMissingError = Config.Types.EConfigMissingError;
  EConfigTypeError = Config.Types.EConfigTypeError;
  EConfigStateError = Config.Types.EConfigStateError;

  TConfigValueKind = Config.Types.TConfigValueKind;
  TConfigLimits = Config.Types.TConfigLimits;
  TConfigOrigin = Config.Types.TConfigOrigin;
  TConfigSourceKind = Config.Types.TConfigSourceKind;
  TConfigFilePolicy = Config.Types.TConfigFilePolicy;
  TConfigLoadResult = Config.Types.TConfigLoadResult;
  EConfigLimitError = Config.Types.EConfigLimitError;
  EConfigDuplicateError = Config.Types.EConfigDuplicateError;
  EConfigConversionError = Config.Types.EConfigConversionError;
  EConfigValidationError = Config.Types.EConfigValidationError;
  EConfigSourceError = Config.Types.EConfigSourceError;
  TConfigFailure = Config.Types.TConfigFailure;
  IConfigSource = Config.Document.IConfigSource;

const
  cvObject = Config.Types.cvObject;
  cvString = Config.Types.cvString;
  cvInteger = Config.Types.cvInteger;
  cvBoolean = Config.Types.cvBoolean;
  cvFloat = Config.Types.cvFloat;
  cvNull = Config.Types.cvNull;
  cvArray = Config.Types.cvArray;
  cvText = Config.Types.cvText;
  clrLoaded = Config.Types.clrLoaded;
  clrSkipped = Config.Types.clrSkipped;
  cskDefault = Config.Types.cskDefault;
  cskOverride = Config.Types.cskOverride;
  cskCustom = Config.Types.cskCustom;
  cskFile = Config.Types.cskFile;
  cskEnvironment = Config.Types.cskEnvironment;
  cskCommandLine = Config.Types.cskCommandLine;
  cfRequired = Config.Types.cfRequired;
  cfOptional = Config.Types.cfOptional;
  cfIO = Config.Types.cfIO;
  cfSyntax = Config.Types.cfSyntax;

type
  { Caller-owned settings. Paths are case-sensitive UTF-8 names separated by dots. }
  TConfig = class
  private type
    TReadMode = (rmRequired, rmFallback, rmTry);
  private
    FDocument: TConfigDocument;
    FDefaultsClosed: Boolean;
    FLoading: Boolean;
    FLimits: TConfigLimits;
    procedure CheckMutable;
    procedure WriteValue(const Path: UTF8String; const Value: TConfigValue; IsDefault: Boolean);
    function ReadValue(const Path: UTF8String; Expected: TConfigValueKind;
      Mode: TReadMode; out Data: TConfigValue): Boolean;
  public
    constructor Create; overload;
    constructor Create(const Limits: TConfigLimits); overload;
    { Synchronous and atomic. A skipped source leaves even default eligibility intact. }
    function AddSource(Source: IConfigSource): TConfig;
    function Count(const Path: UTF8String = ''): SizeInt;
    function Contains(const Path: UTF8String): Boolean;
    function KindOf(const Path: UTF8String): TConfigValueKind;
    function IsNull(const Path: UTF8String): Boolean;
    function SourceOf(const Path: UTF8String): TConfigOrigin;
    { Collect absent and null paths without raising for absence. }
    function MissingKeys(const Paths: array of UTF8String): TConfigKeys;
    { Report all missing or null paths, preserving request order. }
    procedure RequireKeys(const Paths: array of UTF8String);
    destructor Destroy; override;

    { Repeated defaults leave the first value intact. A successful override
      closes defaults for the entire instance. }
    procedure SetDefault(const Path: UTF8String; const Value: string); overload;
    procedure SetDefault(const Path: UTF8String; Value: Int64); overload;
    procedure SetDefault(const Path: UTF8String; Value: Boolean); overload;
    procedure SetDefault(const Path: UTF8String; Value: Double); overload;

    procedure SetValue(const Path: UTF8String; const Value: string); overload;
    procedure SetValue(const Path: UTF8String; Value: Int64); overload;
    procedure SetValue(const Path: UTF8String; Value: Boolean); overload;
    procedure SetValue(const Path: UTF8String; Value: Double); overload;

    { Immediate writes returning Self. Each successful step commits separately. }
    function WithDefault(const Path: UTF8String; const Value: string): TConfig; overload;
    function WithDefault(const Path: UTF8String; Value: Int64): TConfig; overload;
    function WithDefault(const Path: UTF8String; Value: Boolean): TConfig; overload;
    function WithDefault(const Path: UTF8String; Value: Double): TConfig; overload;
    function WithValue(const Path: UTF8String; const Value: string): TConfig; overload;
    function WithValue(const Path: UTF8String; Value: Int64): TConfig; overload;
    function WithValue(const Path: UTF8String; Value: Boolean): TConfig; overload;
    function WithValue(const Path: UTF8String; Value: Double): TConfig; overload;

    { Fallbacks handle absence only. TryGet also handles type mismatches and
      clears its output on False. Invalid paths always raise. }
    function GetString(const Path: UTF8String): string; overload;
    function GetString(const Path: UTF8String; const Fallback: string): string; overload;
    function TryGetString(const Path: UTF8String; out Value: string): Boolean;
    function GetInteger(const Path: UTF8String): Int64; overload;
    function GetInteger(const Path: UTF8String; Fallback: Int64): Int64; overload;
    function TryGetInteger(const Path: UTF8String; out Value: Int64): Boolean;
    function GetBoolean(const Path: UTF8String): Boolean; overload;
    function GetBoolean(const Path: UTF8String; Fallback: Boolean): Boolean; overload;
    function TryGetBoolean(const Path: UTF8String; out Value: Boolean): Boolean;
    function GetFloat(const Path: UTF8String): Double; overload;
    function GetFloat(const Path: UTF8String; Fallback: Double): Double; overload;
    function TryGetFloat(const Path: UTF8String; out Value: Double): Boolean;

    { Copy the immediate literal keys in insertion order. Omit Path for the root. }
    function Keys(const Path: UTF8String = ''): TConfigKeys;
  end;

{ Escape one literal member name for use in a dotted path. }
function EscapeConfigKey(const Key: UTF8String): UTF8String;

implementation

uses Config.Paths;

function EscapeConfigKey(const Key: UTF8String): UTF8String;
begin
  Result := Config.Paths.EscapeConfigKey(Key);
end;

constructor TConfig.Create;
begin
  Create(TConfigLimits.Default);
end;

constructor TConfig.Create(const Limits: TConfigLimits);
begin
  inherited Create;
  FLimits := Limits;
  FDocument := TConfigDocument.Create(Limits);
end;

destructor TConfig.Destroy;
begin
  FDocument.Free;
  inherited Destroy;
end;

procedure TConfig.CheckMutable;
begin
  if FLoading then
    raise EConfigStateError.Create('Cannot modify configuration during a source load');
end;

function TConfig.AddSource(Source: IConfigSource): TConfig;
var
  Incoming, Candidate, Previous: TConfigDocument;
  LabelText: string;
  Status: TConfigLoadResult;
begin
  CheckMutable;
  if Source = nil then raise EConfigStateError.Create('Missing configuration source');
  Result := Self;
  Incoming := nil;
  FLoading := True;
  try
    try
      LabelText := Source.GetName;
      Status := Source.Load(FLimits, Incoming);
      if (Status = clrSkipped) and (Incoming = nil) then Exit;
      if (Status <> clrLoaded) or (Incoming = nil) then
        raise EConfigStateError.Create('Invalid source outcome');
      Candidate := FDocument.Merged(Incoming, LabelText);
      Previous := FDocument;
      FDocument := Candidate;
      FDefaultsClosed := True;
      Previous.Free;
    except
      on E: EConfigError do
      begin
        { A parser may have included an entire input line in its message. }
        if E is EConfigSourceError then
          E.Message := EConfigSourceError(E).SafeMessage;
        E.SourceName := LabelText;
        raise;
      end;
    end;
  finally
    try
      Incoming.Free;
      Source := nil;
    finally
      FLoading := False;
    end;
  end;
end;

function TConfig.Count(const Path: UTF8String): SizeInt;
begin
  Result := FDocument.Count(Path);
end;

function TConfig.Contains(const Path: UTF8String): Boolean;
begin
  Result := FDocument.Contains(Path);
end;

function TConfig.KindOf(const Path: UTF8String): TConfigValueKind;
begin
  Result := FDocument.KindOf(Path);
end;

function TConfig.IsNull(const Path: UTF8String): Boolean;
begin
  Result := KindOf(Path) = cvNull;
end;

function TConfig.SourceOf(const Path: UTF8String): TConfigOrigin;
begin
  Result := FDocument.SourceOf(Path);
end;

function TConfig.WithDefault(const Path: UTF8String; const Value: string): TConfig;
begin
  SetDefault(Path, Value);
  Result := Self;
end;

function TConfig.WithDefault(const Path: UTF8String; Value: Int64): TConfig;
begin
  SetDefault(Path, Value);
  Result := Self;
end;

function TConfig.WithDefault(const Path: UTF8String; Value: Boolean): TConfig;
begin
  SetDefault(Path, Value);
  Result := Self;
end;

function TConfig.WithDefault(const Path: UTF8String; Value: Double): TConfig;
begin
  SetDefault(Path, Value);
  Result := Self;
end;

function TConfig.WithValue(const Path: UTF8String; const Value: string): TConfig;
begin
  SetValue(Path, Value);
  Result := Self;
end;

function TConfig.WithValue(const Path: UTF8String; Value: Int64): TConfig;
begin
  SetValue(Path, Value);
  Result := Self;
end;

function TConfig.WithValue(const Path: UTF8String; Value: Boolean): TConfig;
begin
  SetValue(Path, Value);
  Result := Self;
end;

function TConfig.WithValue(const Path: UTF8String; Value: Double): TConfig;
begin
  SetValue(Path, Value);
  Result := Self;
end;

function TConfig.MissingKeys(const Paths: array of UTF8String): TConfigKeys;
var
  N: SizeInt;
  Path: UTF8String;
begin
  Result := nil;
  SetLength(Result, Length(Paths));
  N := 0;
  for Path in Paths do
    if not Contains(Path) or IsNull(Path) then
    begin
      Result[N] := Path;
      Inc(N);
    end;
  SetLength(Result, N);
end;

procedure TConfig.RequireKeys(const Paths: array of UTF8String);
var
  Missing: TConfigKeys;
begin
  Missing := MissingKeys(Paths);
  if Length(Missing) > 0 then
    raise EConfigValidationError.CreateMissing(Missing);
end;

procedure TConfig.WriteValue(const Path: UTF8String; const Value: TConfigValue;
  IsDefault: Boolean);
begin
  CheckMutable;
  if IsDefault and FDefaultsClosed then
    raise EConfigStateError.Create('Defaults are closed after an override');
  FDocument.Put(Path, Value, IsDefault);
  if not IsDefault then FDefaultsClosed := True;
end;

function TConfig.ReadValue(const Path: UTF8String; Expected: TConfigValueKind;
  Mode: TReadMode; out Data: TConfigValue): Boolean;
var
  Status: TLookupResult;
begin
  Status := FDocument.Lookup(Path, Expected, Data, Mode <> rmTry);
  if (Status = lrMissing) and (Mode = rmRequired) then
    raise EConfigMissingError.CreateFmt('Missing setting "%s"', [Path]);
  Result := Status = lrFound;
end;

procedure TConfig.SetDefault(const Path: UTF8String; const Value: string);
var
  Data: TConfigValue;
begin
  Data.Kind := cvString;
  Data.Text := Value;
  WriteValue(Path, Data, True);
end;

procedure TConfig.SetDefault(const Path: UTF8String; Value: Int64);
var
  Data: TConfigValue;
begin
  Data.Kind := cvInteger;
  Data.Number := Value;
  WriteValue(Path, Data, True);
end;

procedure TConfig.SetDefault(const Path: UTF8String; Value: Boolean);
var
  Data: TConfigValue;
begin
  Data.Kind := cvBoolean;
  Data.Flag := Value;
  WriteValue(Path, Data, True);
end;

procedure TConfig.SetDefault(const Path: UTF8String; Value: Double);
var
  Data: TConfigValue;
begin
  Data.Kind := cvFloat;
  Data.RealValue := Value;
  WriteValue(Path, Data, True);
end;

procedure TConfig.SetValue(const Path: UTF8String; const Value: string);
var
  Data: TConfigValue;
begin
  Data.Kind := cvString;
  Data.Text := Value;
  WriteValue(Path, Data, False);
end;

procedure TConfig.SetValue(const Path: UTF8String; Value: Int64);
var
  Data: TConfigValue;
begin
  Data.Kind := cvInteger;
  Data.Number := Value;
  WriteValue(Path, Data, False);
end;

procedure TConfig.SetValue(const Path: UTF8String; Value: Boolean);
var
  Data: TConfigValue;
begin
  Data.Kind := cvBoolean;
  Data.Flag := Value;
  WriteValue(Path, Data, False);
end;

procedure TConfig.SetValue(const Path: UTF8String; Value: Double);
var
  Data: TConfigValue;
begin
  Data.Kind := cvFloat;
  Data.RealValue := Value;
  WriteValue(Path, Data, False);
end;

function TConfig.GetString(const Path: UTF8String): string;
var
  Data: TConfigValue;
begin
  ReadValue(Path, cvString, rmRequired, Data);
  Result := Data.Text;
end;

function TConfig.GetString(const Path: UTF8String; const Fallback: string): string;
var
  Data: TConfigValue;
begin
  if ReadValue(Path, cvString, rmFallback, Data) then
    Result := Data.Text
  else
    Result := Fallback;
end;

function TConfig.TryGetString(const Path: UTF8String; out Value: string): Boolean;
var
  Data: TConfigValue;
begin
  Result := ReadValue(Path, cvString, rmTry, Data);
  if Result then Value := Data.Text else Value := '';
end;

function TConfig.GetInteger(const Path: UTF8String): Int64;
var
  Data: TConfigValue;
begin
  ReadValue(Path, cvInteger, rmRequired, Data);
  Result := Data.Number;
end;

function TConfig.GetInteger(const Path: UTF8String; Fallback: Int64): Int64;
var
  Data: TConfigValue;
begin
  if ReadValue(Path, cvInteger, rmFallback, Data) then
    Result := Data.Number
  else
    Result := Fallback;
end;

function TConfig.TryGetInteger(const Path: UTF8String; out Value: Int64): Boolean;
var
  Data: TConfigValue;
begin
  Result := ReadValue(Path, cvInteger, rmTry, Data);
  if Result then Value := Data.Number else Value := 0;
end;

function TConfig.GetBoolean(const Path: UTF8String): Boolean;
var
  Data: TConfigValue;
begin
  ReadValue(Path, cvBoolean, rmRequired, Data);
  Result := Data.Flag;
end;

function TConfig.GetBoolean(const Path: UTF8String; Fallback: Boolean): Boolean;
var
  Data: TConfigValue;
begin
  if ReadValue(Path, cvBoolean, rmFallback, Data) then
    Result := Data.Flag
  else
    Result := Fallback;
end;

function TConfig.TryGetBoolean(const Path: UTF8String; out Value: Boolean): Boolean;
var
  Data: TConfigValue;
begin
  Result := ReadValue(Path, cvBoolean, rmTry, Data);
  if Result then Value := Data.Flag else Value := False;
end;

function TConfig.GetFloat(const Path: UTF8String): Double;
var
  Data: TConfigValue;
begin
  ReadValue(Path, cvFloat, rmRequired, Data);
  Result := Data.RealValue;
end;

function TConfig.GetFloat(const Path: UTF8String; Fallback: Double): Double;
var
  Data: TConfigValue;
begin
  if ReadValue(Path, cvFloat, rmFallback, Data) then
    Result := Data.RealValue
  else
    Result := Fallback;
end;

function TConfig.TryGetFloat(const Path: UTF8String; out Value: Double): Boolean;
var
  Data: TConfigValue;
begin
  Result := ReadValue(Path, cvFloat, rmTry, Data);
  if Result then Value := Data.RealValue else Value := 0.0;
end;

function TConfig.Keys(const Path: UTF8String): TConfigKeys;
begin
  Result := FDocument.Keys(Path);
end;

end.
