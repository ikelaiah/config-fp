unit AdapterCases;

{$mode objfpc}{$H+}{$J-}

interface

uses SysUtils, Config, FileCases;

const
  Input = 'input.cfg';

type
  TFactory = function(const Path: string; Policy: TConfigFilePolicy): IConfigSource;

procedure CommonCases(Factory: TFactory; const Valid, Invalid: RawByteString);
procedure Reject(const Bytes: RawByteString; ErrorClass: ExceptClass = nil);
procedure RejectLimited(const Bytes: RawByteString; Depth, Nodes: Integer);

implementation

uses Classes, Config.Files{$ifdef unix}, BaseUnix{$endif};

var
  Reader: TFactory;

procedure ExpectFailure(const Path: string; Policy: TConfigFilePolicy;
  const Limits: TConfigLimits; ErrorClass: ExceptClass);
var
  C: TConfig;
begin
  C := TConfig.Create(Limits);
  try
    C.SetDefault('before', 42);
    try
      C.AddSource(Reader(Path, Policy));
      Check(False, 'accepted invalid source');
    except
      on E: EConfigError do
      begin
        if (ErrorClass <> nil) and not E.InheritsFrom(ErrorClass) then raise;
        Check((Pos('private379', E.Message + E.SourceName) = 0) and
          (C.Count = 1) and (C.GetInteger('before') = 42) and
          (C.SourceOf('before').Kind = cskDefault), 'safe failure and rollback');
      end;
    end;
    C.SetDefault('before', 43);
  finally
    C.Free;
  end;
end;

procedure Reject(const Bytes: RawByteString; ErrorClass: ExceptClass);
begin
  SaveBytes(Input, Bytes);
  ExpectFailure(Input, cfOptional, TConfigLimits.Default, ErrorClass);
end;

procedure RejectLimited(const Bytes: RawByteString; Depth, Nodes: Integer);
var
  Limits: TConfigLimits;
begin
  Limits := TConfigLimits.Default;
  Limits.MaxDepth := Depth;
  Limits.MaxNodes := Nodes;
  SaveBytes(Input, Bytes);
  ExpectFailure(Input, cfRequired, Limits, EConfigLimitError);
end;

procedure CommonCases(Factory: TFactory; const Valid, Invalid: RawByteString);
var
  C: TConfig;
  Limits: TConfigLimits;
  Data: RawByteString;
  Stamp: Int64;
  {$ifdef windows}Lock: TFileStream;{$endif}
begin
  Reader := Factory;
  Limits := TConfigLimits.Default;
  ExpectFailure('absent.cfg', cfRequired, Limits, EConfigSourceError);
  ExpectFailure('.', cfOptional, Limits, EConfigSourceError);
  C := TConfig.Create;
  try
    C.AddSource(Reader('absent.cfg', cfOptional));
    C.SetDefault('before', 1);
    Check((C.Count = 1) and not FileExists('absent.cfg'), 'skip missing');
    Reject(#$FF, EConfigSourceError);
    Reject(Invalid, EConfigSourceError);
    SaveBytes(Input, Valid);
    Limits.MaxFileBytes := Length(Valid) - 1;
    ExpectFailure(Input, cfOptional, Limits, EConfigLimitError);
    Limits.MaxFileBytes := Length(Valid);
    {$ifdef windows}
    Lock := TFileStream.Create(Input, fmOpenRead or fmShareExclusive);
    try
      ExpectFailure(Input, cfOptional, Limits, EConfigSourceError);
    finally
      Lock.Free;
    end;
    {$else}
    if fpGetEUid = 0 then
      ExpectFailure('/dev/null', cfOptional, Limits, EConfigSourceError)
    else
    begin
      if fpChmod(Input, 0) <> 0 then RaiseLastOSError;
      try
        ExpectFailure(Input, cfOptional, Limits, EConfigSourceError);
      finally
        if fpChmod(Input, &600) <> 0 then RaiseLastOSError;
      end;
    end;
    {$endif}
    SaveBytes('bom.cfg', #$EF#$BB#$BF + Valid);
    C.AddSource(Reader('bom.cfg', cfRequired));
    Check(C.Count > 1, 'leading BOM');
    Stamp := FileAge(Input);
    C.AddSource(Reader(Input, cfRequired));
    Check((C.Count > 1) and (FileAge(Input) = Stamp) and
      (ReadConfigFile(Input, cfRequired, Length(Valid), Data) = clrLoaded)
      and (Data = Valid), 'read only');
  finally
    C.Free;
  end;
end;

end.
