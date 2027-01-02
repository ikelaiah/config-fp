unit AdapterCases;

{$mode objfpc}{$H+}{$J-}

interface

uses Classes, SysUtils, Config, FileCases;

const
  Input = 'input.cfg';

type
  TFactory = function(const Path: string; Policy: TConfigFilePolicy): IConfigSource;

  TTextFactory = function(const Data: RawByteString): IConfigSource;
  TStreamFactory = function(Input: TStream; MaxBytes: Int64): IConfigSource;

procedure MemoryCases(TextSource: TTextFactory; StreamSource: TStreamFactory;
  const FormatName: string; const Valid, Invalid: RawByteString);
procedure CommonCases(Factory: TFactory; const Valid, Invalid: RawByteString);
procedure Reject(const Bytes: RawByteString; ErrorClass: ExceptClass = nil);
procedure RejectLimited(const Bytes: RawByteString; Depth, Nodes: Integer);

implementation

uses Config.Files{$ifdef unix}, BaseUnix{$endif};

var
  Reader: TFactory;

procedure MemoryCases(TextSource: TTextFactory; StreamSource: TStreamFactory;
  const FormatName: string; const Valid, Invalid: RawByteString);
var
  Bytes: RawByteString;
  Text, Stream: IConfigSource;

  function Snapshot(const Payload: RawByteString): IConfigSource;
  var
    InputStream: TMemoryStream;
  begin
    InputStream := TMemoryStream.Create;
    try
      if Payload <> '' then InputStream.WriteBuffer(Payload[1], Length(Payload));
      InputStream.Position := 0;
      Result := StreamSource(InputStream, Length(Payload) + Ord(Payload = ''));
    finally
      InputStream.Free;
    end;
  end;

  procedure ExpectRollback(Source: IConfigSource; MaxBytes: Int64; ErrorClass: ExceptClass);
  var
    C: TConfig;
    Limits: TConfigLimits;
  begin
    Limits := TConfigLimits.Default;
    Limits.MaxFileBytes := MaxBytes;
    C := TConfig.Create(Limits);
    try
      C.SetDefault('initial', 42);
      try
        C.AddSource(Source);
        Check(False, 'invalid memory input');
      except
        on E: EConfigError do
        begin
          if not E.InheritsFrom(ErrorClass) then raise;
          Check((Pos('private379', E.Message + E.SourceName) = 0) and
            (C.Count = 1) and (C.GetInteger('initial') = 42) and
            (C.SourceOf('initial').Kind = cskDefault), 'memory rollback');
        end;
      end;
      C.SetDefault('after', 1);
    finally
      C.Free;
    end;
  end;

  function EmptyResult(Source: IConfigSource): string;
  var
    C: TConfig;
  begin
    C := TConfig.Create;
    try
      try
        C.AddSource(Source);
        if C.Count <> 0 then raise Exception.Create('unexpected empty payload content');
        C.SetDefault('late', 1);
        Result := 'skipped';
      except
        on EConfigStateError do Result := 'loaded';
        on E: EConfigError do Result := E.ClassName;
      end;
    finally
      C.Free;
    end;
  end;

  procedure RepeatLoad(Source: IConfigSource; const LabelText: string);
  var
    C: TConfig;
    Limits: TConfigLimits;
    I: Integer;
    Origin: TConfigOrigin;
  begin
    Limits := TConfigLimits.Default;
    Limits.MaxFileBytes := Length(Valid) + 3;
    for I := 1 to 2 do
    begin
      C := TConfig.Create(Limits);
      try
        C.AddSource(Source);
        Origin := C.SourceOf('server.port');
        Check((C.GetInteger('server.port') = 8000) and (Origin.Kind = cskCustom)
          and (Origin.LabelText = FormatName + LabelText), 'reusable source and origin');
      finally
        C.Free;
      end;
      if I = 1 then ExpectRollback(Source, Limits.MaxFileBytes - 1, EConfigLimitError);
    end;
  end;

begin
  SaveBytes('empty.cfg', '');
  Bytes := EmptyResult(Reader('empty.cfg', cfRequired));
  Check((Bytes <> 'skipped') and (EmptyResult(TextSource('')) = Bytes) and
    (EmptyResult(Snapshot('')) = Bytes), 'empty memory and file grammar');
  Bytes := #$EF#$BB#$BF + Valid;
  Text := TextSource(Bytes);
  Stream := Snapshot(Bytes);
  Bytes[4] := #0;
  RepeatLoad(Text, ' text');
  RepeatLoad(Stream, ' stream');
  ExpectRollback(TextSource(Invalid), 1024, EConfigSourceError);
  ExpectRollback(Snapshot(Invalid), 1024, EConfigSourceError);
  ExpectRollback(TextSource(#$FF), 1024, EConfigSourceError);
  ExpectRollback(Snapshot(#$FF), 1024, EConfigSourceError);
end;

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
