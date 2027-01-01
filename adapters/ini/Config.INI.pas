unit Config.INI;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types, Config.Document;

{ Load one INI file when AddSource is called. Optional skips only absent files. }
function INIFile(const Path: string; Policy: TConfigFilePolicy = cfRequired): IConfigSource;

implementation

uses Config.Files, Classes, SysUtils, IniFiles;

type
  TINISource = class(TInterfacedObject, IConfigSource)
    Path: string;
    Policy: TConfigFilePolicy;
    function GetName: string;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

function INIFile(const Path: string; Policy: TConfigFilePolicy): IConfigSource;
var
  Source: TINISource;
begin
  Source := TINISource.Create;
  Result := Source;
  Source.Path := Path;
  Source.Policy := Policy;
end;

function TINISource.GetName: string;
begin
  Result := 'INI';
end;

procedure ReadSections(const Data: RawByteString; Draft: TConfigDocument);
var
  Stream: TStringStream;
  Ini: TIniFile;
  Lines, Sections: TStringList;
  Line, Section, Key, Value: string;
  I, P: Integer;
begin
  if Pos(#0, Data) > 0 then raise EConfigSourceError.CreateFailure(cfSyntax);
  Stream := TStringStream.Create(Data);
  try
    Ini := TIniFile.Create(Stream, [ifoCaseSensitive, ifoStripComments]);
    try
      Lines := TStringList.Create;
      try
        Sections := TStringList.Create;
        try
          Sections.CaseSensitive := True;
          Lines.Text := Data;
          Section := '';
          { IniFiles silently skips malformed lines. Check each entry against
            the original text before accepting the parser's value. }
          for I := 0 to Lines.Count - 1 do
          begin
            Line := Trim(Lines[I]);
            if (Line = '') or (Line[1] = ';') then Continue;
            if Line[1] = '[' then
            begin
              Section := Copy(Line, 2, Length(Line) - 2);
              if (Line[Length(Line)] <> ']') or (Trim(Section) = '') or
                 (Pos(']', Section) > 0) or (Sections.IndexOf(Section) >= 0) then
                raise EConfigSourceError.CreateFailure(cfSyntax, 0, I + 1);
              Sections.Add(Section);
              Continue;
            end;
            P := Pos('=', Line);
            Key := Trim(Copy(Line, 1, P - 1));
            if (Section = '') or (P <= 1) or (Key = '') then
              raise EConfigSourceError.CreateFailure(cfSyntax, 0, I + 1);
            Value := Ini.ReadString(Section, Key, #0);
            if Value <> Trim(Copy(Line, P + 1, MaxInt)) then
              raise EConfigSourceError.CreateFailure(cfSyntax, 0, I + 1);
            Draft.PutText([Section, Key], Value, 'line ' + IntToStr(I + 1));
          end;
        finally
          Sections.Free;
        end;
      finally
        Lines.Free;
      end;
    finally
      Ini.Free;
    end;
  finally
    Stream.Free;
  end;
end;

function TINISource.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
var
  Draft: TConfigDocument;
  Data: RawByteString;
begin
  Document := nil;
  Result := ReadConfigFile(Path, Policy, Limits.MaxFileBytes, Data);
  if Result = clrSkipped then Exit;
  Draft := TConfigDocument.Create(Limits, cskFile);
  try
    try
      ReadSections(Data, Draft);
    except
      on E: EStreamError do raise EConfigSourceError.CreateFailure(cfIO);
    end;
    Document := Draft;
    Draft := nil;
  finally
    Draft.Free;
  end;
end;

end.
