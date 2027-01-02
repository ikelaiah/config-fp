unit Config.YAML;

{$mode objfpc}{$H+}{$J-}

interface

uses Classes, Config.Types, Config.Document;

{ Load one YAML file when AddSource is called. Optional skips only absent files. }
function YAMLFile(const Path: string; Policy: TConfigFilePolicy = cfRequired): IConfigSource;

{ Snapshot UTF-8 bytes now, parse on each AddSource. The caller owns Input. }
function YAMLText(const Data: RawByteString): IConfigSource;
function YAMLStream(Input: TStream; MaxBytes: Int64): IConfigSource;

implementation

uses Config.Files, SysUtils, YAML, YAML.Types;

type
  TYAMLSource = class(TConfigInput, IConfigSource)
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

function YAMLFile(const Path: string; Policy: TConfigFilePolicy): IConfigSource;
begin
  Result := TYAMLSource.CreateFile('YAML', Path, Policy);
end;

function YAMLText(const Data: RawByteString): IConfigSource;
begin
  Result := TYAMLSource.CreateText('YAML', Data);
end;

function YAMLStream(Input: TStream; MaxBytes: Int64): IConfigSource;
begin
  Result := TYAMLSource.CreateStream('YAML', Input, MaxBytes);
end;

procedure ValidateTag(Node: TYAMLNode);
begin
  if Node.Tag = '' then Exit;
  if (Node is TYAMLScalar) and (Node.Tag = YAMLTagStr) then Exit;
  raise EConfigSourceError.CreateFailure(cfSyntax, 0, Node.Line, Node.Column);
end;

function MappingKey(Node: TYAMLNode): UTF8String;
begin
  ValidateTag(Node);
  if not (Node is TYAMLScalar) or (Node.AsScalar.ScalarKind <> yskString) then
    raise EConfigSourceError.CreateFailure(cfSyntax, 0, Node.Line, Node.Column);
  Result := Node.AsScalar.Value;
  if (Result = '<<') and (Node.AsScalar.Style = yssPlain) then
    raise EConfigSourceError.CreateFailure(cfSyntax, 0, Node.Line, Node.Column);
end;

procedure CopyScalar(Item: TYAMLScalar; Parent: TConfigNode;
  const Key: UTF8String; InSequence: Boolean);
begin
  case Item.ScalarKind of
    yskNull:
      if InSequence then Parent.AppendNull else Parent.AddNull(Key);
    yskBoolean:
      if InSequence then Parent.AppendBoolean(Item.AsBoolean) else Parent.AddBoolean(Key, Item.AsBoolean);
    yskInteger:
      if InSequence then Parent.AppendInteger(Item.AsInteger) else Parent.AddInteger(Key, Item.AsInteger);
    yskFloat:
      if InSequence then Parent.AppendFloat(Item.AsFloat) else Parent.AddFloat(Key, Item.AsFloat);
    yskString:
      if InSequence then Parent.AppendString(Item.Value) else Parent.AddString(Key, Item.Value);
  end;
end;

procedure Convert(Container: TYAMLNode; Parent: TConfigNode; Active: TFPList);
var
  Item: TYAMLNode;
  Child: TConfigNode;
  Key: UTF8String;
  InSequence: Boolean;
  I, Count: Integer;
begin
  { Only ancestors are active. Sibling aliases consume their own node budgets. }
  if Active.IndexOf(Container) >= 0 then raise EConfigSourceError.CreateFailure(cfSyntax);
  Active.Add(Container);
  try
    InSequence := Container is TYAMLSequence;
    if InSequence then Count := Container.AsSequence.Count
    else Count := Container.AsMapping.Count;
    for I := 0 to Count - 1 do
    begin
      if InSequence then Item := Container.AsSequence.Items[I]
      else
      begin
        Key := MappingKey(Container.AsMapping.Keys[I]);
        Item := Container.AsMapping.Values[I];
      end;
      if Item is TYAMLAlias then Item := TYAMLAlias(Item).Target;
      if Item = nil then raise EConfigSourceError.CreateFailure(cfSyntax);
      ValidateTag(Item);
      if Item is TYAMLScalar then
      begin
        CopyScalar(Item.AsScalar, Parent, Key, InSequence);
        Continue;
      end;
      if Item is TYAMLSequence then
      begin
        if InSequence then Child := Parent.AppendArray else Child := Parent.AddArray(Key);
      end
      else if Item is TYAMLMapping then
      begin
        if InSequence then Child := Parent.AppendObject else Child := Parent.AddObject(Key);
      end
      else raise EConfigSourceError.CreateFailure(cfSyntax);
      Convert(Item, Child, Active);
    end;
  finally
    Active.Delete(Active.Count - 1);
  end;
end;

function TYAMLSource.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
var
  Draft: TConfigDocument;
  Data: RawByteString;
  Options: TYAMLParseOptions;
  Tree: TYAMLDocument;
  Active: TFPList;
begin
  Document := nil;
  Result := ReadInput(Limits.MaxFileBytes, Data);
  if Result = clrSkipped then Exit;
  Draft := TConfigDocument.Create(Limits, InputKind);
  try
    try
      Options := DefaultYAMLParseOptions;
      Options.Schema := ysCore;
      Options.MergeKeys := False;
      Options.AllowDuplicateKeys := False;
      Options.MaxInputBytes := Limits.MaxFileBytes;
      Options.MaxDepth := Limits.MaxDepth;
      { The composer counts the root collection as level one. }
      if Options.MaxDepth < High(Integer) then Inc(Options.MaxDepth);
      Tree := ParseYAML(Data, Options);
      try
        if not (Tree.Root is TYAMLMapping) then raise EConfigSourceError.CreateFailure(cfSyntax);
        ValidateTag(Tree.Root);
        Active := TFPList.Create;
        try
          Convert(Tree.Root, Draft.Root, Active);
        finally
          Active.Free;
        end;
      finally
        Tree.Free;
      end;
    except
      on E: EYAMLParserException do
      begin
        { yaml-fp 1.1.5 has no distinct exception class for nesting limits. }
        if Pos('collections are nested deeper than the limit of ', E.Reason) = 1 then
          raise EConfigLimitError.Create('YAML depth exceeded');
        raise EConfigSourceError.CreateFailure(cfSyntax, 0, E.Line, E.Column);
      end;
      on E: EYAMLException do raise EConfigSourceError.CreateFailure(cfSyntax);
      on E: EMathError do raise EConfigSourceError.CreateFailure(cfSyntax);
    end;
    Document := Draft;
    Draft := nil;
  finally
    Draft.Free;
  end;
end;

end.
