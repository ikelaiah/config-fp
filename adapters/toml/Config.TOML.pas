unit Config.TOML;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types, Config.Document;

{ Load one TOML file when AddSource is called. Optional skips only absent files. }
function TOMLFile(const Path: string; Policy: TConfigFilePolicy = cfRequired): IConfigSource;

implementation

uses Config.Files, TOML, TOML.Types;

type
  TTOMLSource = class(TInterfacedObject, IConfigSource)
    Path: string;
    Policy: TConfigFilePolicy;
    function GetName: string;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

function TOMLFile(const Path: string; Policy: TConfigFilePolicy): IConfigSource;
var
  Source: TTOMLSource;
begin
  Source := TTOMLSource.Create;
  Result := Source;
  Source.Path := Path;
  Source.Policy := Policy;
end;

function TTOMLSource.GetName: string;
begin
  Result := 'TOML';
end;

procedure Convert(Container: TTOMLValue; Parent: TConfigNode);
var
  Item: TTOMLValue;
  Child: TConfigNode;
  Key: UTF8String;
  Text: string;
  I, Count: Integer;
  IsArray: Boolean;
begin
  IsArray := Container.ValueType = tvtArray;
  if IsArray then Count := Container.AsArray.Count else Count := Container.AsTable.Count;
  for I := 0 to Count - 1 do
  begin
    if IsArray then Item := Container.AsArray.GetItem(I)
    else
    begin
      Key := Container.AsTable.Keys[I];
      Item := Container.AsTable.Values[I];
    end;
    case Item.ValueType of
      tvtTable, tvtInlineTable, tvtArray:
        begin
          if Item.ValueType = tvtArray then
          begin
            if IsArray then Child := Parent.AppendArray else Child := Parent.AddArray(Key);
          end
          else if IsArray then Child := Parent.AppendObject else Child := Parent.AddObject(Key);
          Convert(Item, Child);
        end;
      tvtString, tvtDateTime:
        begin
          if Item.ValueType = tvtDateTime then Text := TTOMLDateTime(Item).CanonicalText
          else Text := Item.AsString;
          if IsArray then Parent.AppendString(Text) else Parent.AddString(Key, Text);
        end;
      tvtInteger:
        if IsArray then Parent.AppendInteger(Item.AsInteger) else Parent.AddInteger(Key, Item.AsInteger);
      tvtFloat:
        if IsArray then Parent.AppendFloat(Item.AsFloat) else Parent.AddFloat(Key, Item.AsFloat);
      tvtBoolean:
        if IsArray then Parent.AppendBoolean(Item.AsBoolean) else Parent.AddBoolean(Key, Item.AsBoolean);
    end;
  end;
end;

function TTOMLSource.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
var
  Draft: TConfigDocument;
  Data: RawByteString;
  Root: TTOMLTable;
begin
  Document := nil;
  Result := ReadConfigFile(Path, Policy, Limits.MaxFileBytes, Data);
  if Result = clrSkipped then Exit;
  Draft := TConfigDocument.Create(Limits, cskFile);
  try
    try
      Root := ParseTOML(Data);
      try
        Convert(Root, Draft.Root);
      finally
        Root.Free;
      end;
    except
      on E: ETOMLParserException do raise EConfigSourceError.CreateFailure(cfSyntax);
    end;
    Document := Draft;
    Draft := nil;
  finally
    Draft.Free;
  end;
end;

end.
