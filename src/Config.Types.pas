unit Config.Types;

{$mode objfpc}{$H+}{$J-}
{$modeswitch advancedrecords}

interface

uses SysUtils;

type
  TConfigKeys = array of UTF8String;
  TConfigValueKind = (cvObject, cvString, cvInteger, cvBoolean, cvFloat,
    cvNull, cvArray, cvText);
  TConfigFilePolicy = (cfRequired, cfOptional);
  TConfigLoadResult = (clrLoaded, clrSkipped);
  TConfigSourceKind = (cskDefault, cskOverride, cskCustom, cskFile,
    cskEnvironment, cskCommandLine);

  { Metadata is copied with each value. Labels and locations must be safe to log. }
  TConfigOrigin = record
    Kind: TConfigSourceKind;
    LabelText: string;
    Location: string;
  end;

  TConfigLimits = record
    MaxFileBytes: Int64;
    MaxDepth: Integer;
    MaxNodes: Integer;
    class function Default: TConfigLimits; static;
    procedure Validate;
  end;

  EConfigError = class(Exception)
  public
    SourceName: string;
  end;
  EConfigPathError = class(EConfigError);
  EConfigMissingError = class(EConfigError);
  EConfigTypeError = class(EConfigError)
  public
    Path: UTF8String;
    Location: string;
    ExpectedKind, ActualKind: TConfigValueKind;
    constructor CreateMismatch(const APath: UTF8String; Expected, Actual: TConfigValueKind;
      const Origin: TConfigOrigin);
  end;
  EConfigConversionError = class(EConfigTypeError);
  EConfigStateError = class(EConfigError);
  EConfigDuplicateError = class(EConfigError);
  EConfigLimitError = class(EConfigError);
  EConfigValidationError = class(EConfigError)
  public
    Paths: TConfigKeys;
    constructor CreateMissing(const Missing: TConfigKeys);
  end;

  { Adapters translate only known input errors and omit raw parser messages. }
  TConfigFailure = (cfIO, cfSyntax);
  EConfigSourceError = class(EConfigError)
  public
    Failure: TConfigFailure;
    NativeCode, Line, Column: Integer;
    function SafeMessage: string;
    constructor CreateFailure(AFailure: TConfigFailure; ACode: Integer = 0;
      ALine: Integer = 0; AColumn: Integer = 0);
  end;

implementation

class function TConfigLimits.Default: TConfigLimits;
begin
  Result.MaxFileBytes := 8 * 1024 * 1024;
  Result.MaxDepth := 64;
  Result.MaxNodes := 100000;
end;

procedure TConfigLimits.Validate;
begin
  if (MaxFileBytes <= 0) or (MaxDepth <= 0) or (MaxNodes <= 0) then
    raise EConfigLimitError.Create('Configuration limits must be positive');
end;

constructor EConfigTypeError.CreateMismatch(const APath: UTF8String;
  Expected, Actual: TConfigValueKind; const Origin: TConfigOrigin);
begin
  inherited CreateFmt('Incompatible value at "%s"', [APath]);
  Path := APath;
  ExpectedKind := Expected;
  ActualKind := Actual;
  SourceName := Origin.LabelText;
  Location := Origin.Location;
end;

constructor EConfigValidationError.CreateMissing(const Missing: TConfigKeys);
begin
  inherited CreateFmt('%d required settings are missing or null', [Length(Missing)]);
  Paths := Copy(Missing);
end;

function EConfigSourceError.SafeMessage: string;
begin
  case Failure of
    cfIO: Result := 'Cannot read configuration source';
    cfSyntax: Result := 'Invalid configuration syntax';
  end;
end;

constructor EConfigSourceError.CreateFailure(AFailure: TConfigFailure;
  ACode: Integer; ALine: Integer; AColumn: Integer);
begin
  Failure := AFailure;
  inherited Create(SafeMessage);
  NativeCode := ACode;
  Line := ALine;
  Column := AColumn;
end;

end.
