unit Config.Document;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types, Config.Paths, fgl;

type
  TConfigValue = record
    Kind: TConfigValueKind;
    Text: string;
    Number: Int64;
    Flag: Boolean;
    RealValue: Double;
  end;

  TLookupResult = (lrFound, lrMissing, lrWrongType, lrInvalidText);
  TConfigDocument = class;

  { Borrowed builder handles. The document owns every child. Member names are
    literal and array elements are created in place, never adopted. }
  TConfigNode = class
  private
    FOwner: TConfigDocument;
    FDepth: Integer;
    FName: UTF8String;
    FValue: TConfigValue;
    FOrigin: TConfigOrigin;
    FChildren: array of TConfigNode;
    FIndex: specialize TFPGMap<UTF8String, TConfigNode>;
    function Find(const Key: UTF8String): TConfigNode;
    function Attach(const Key: UTF8String; Kind: TConfigValueKind): TConfigNode;
    function NewChild(const Key: UTF8String; Kind, ParentKind: TConfigValueKind): TConfigNode;
  public
    destructor Destroy; override;
    function AddString(const Key: UTF8String; const Value: string): TConfigNode;
    function AddInteger(const Key: UTF8String; Value: Int64): TConfigNode;
    function AddBoolean(const Key: UTF8String; Value: Boolean): TConfigNode;
    function AddFloat(const Key: UTF8String; Value: Double): TConfigNode;
    function AddNull(const Key: UTF8String): TConfigNode;
    function AddObject(const Key: UTF8String): TConfigNode;
    function AddArray(const Key: UTF8String): TConfigNode;
    function AppendString(const Value: string): TConfigNode;
    function AppendInteger(Value: Int64): TConfigNode;
    function AppendBoolean(Value: Boolean): TConfigNode;
    function AppendFloat(Value: Double): TConfigNode;
    function AppendNull: TConfigNode;
    function AppendObject: TConfigNode;
    function AppendArray: TConfigNode;
    { Optional safe key, line or argument position. Never pass the raw value. }
    procedure SetLocation(const Location: string);
  end;

  TConfigDocument = class
  private
    FLimits: TConfigLimits;
    FRoot: TConfigNode;
    FNodes: Integer;
    FSourceKind: TConfigSourceKind;
    function Locate(const Path: UTF8String; out Node: TConfigNode): TLookupResult;
    function RequireNode(const Path: UTF8String): TConfigNode;
    procedure Insert(const Parts: TConfigPath; const Value: TConfigValue;
      const Origin: TConfigOrigin; RejectDuplicates: Boolean);
  public
    constructor Create; overload;
    constructor Create(const Limits: TConfigLimits; SourceKind: TConfigSourceKind = cskCustom); overload;
    destructor Destroy; override;
    property Root: TConfigNode read FRoot;
    { Flat readers supply already split literal keys, without path parsing. }
    procedure PutText(const Segments: array of UTF8String; const Text: string;
      const Location: string = '');
    procedure Put(const Path: UTF8String; const Value: TConfigValue; IsDefault: Boolean);
    function Lookup(const Path: UTF8String; Expected: TConfigValueKind;
      out Value: TConfigValue; RaiseOnMismatch: Boolean = False): TLookupResult;
    function Keys(const Path: UTF8String): TConfigKeys;
    function Count(const Path: UTF8String): SizeInt;
    function Contains(const Path: UTF8String): Boolean;
    function KindOf(const Path: UTF8String): TConfigValueKind;
    function SourceOf(const Path: UTF8String): TConfigOrigin;
    function Merged(Layer: TConfigDocument; const LabelText: string): TConfigDocument;
  end;

  { Return a fresh document with clrLoaded or nil with clrSkipped. On failure
    dispose of any partial document. GetName must return a safe display label. }
  IConfigSource = interface
    function GetName: string;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

implementation

uses Math, SysUtils;

procedure CheckFinite(Value: Double);
begin
  if IsNan(Value) or IsInfinite(Value) then
    raise EConfigTypeError.Create('Expected a finite number');
end;

destructor TConfigNode.Destroy;
var
  Child: TConfigNode;
begin
  FIndex.Free;
  for Child in FChildren do Child.Free;
  if FOwner <> nil then Dec(FOwner.FNodes);
  inherited Destroy;
end;

function TConfigNode.Find(const Key: UTF8String): TConfigNode;
const
  IndexThreshold = 64;
var
  Child: TConfigNode;
begin
  { Keep insertion order in the owning array. Only wide objects need a
    secondary index. Children append between lookups, even during a merge. }
  if Length(FChildren) >= IndexThreshold then
  begin
    if FIndex = nil then
    begin
      FIndex := specialize TFPGMap<UTF8String, TConfigNode>.Create;
      FIndex.Sorted := True;
    end;
    while FIndex.Count < Length(FChildren) do
    begin
      Child := FChildren[FIndex.Count];
      FIndex.Add(Child.FName, Child);
    end;
    if not FIndex.TryGetData(Key, Result) then Result := nil;
    Exit;
  end;
  for Child in FChildren do
    if Child.FName = Key then Exit(Child);
  Result := nil;
end;

function TConfigNode.Attach(const Key: UTF8String; Kind: TConfigValueKind): TConfigNode;
begin
  if FDepth >= FOwner.FLimits.MaxDepth then
    raise EConfigLimitError.Create('Configuration depth limit exceeded');
  if FOwner.FNodes >= FOwner.FLimits.MaxNodes then
    raise EConfigLimitError.Create('Configuration node limit exceeded');
  Result := TConfigNode.Create;
  try
    Result.FName := Key;
    Result.FDepth := FDepth + 1;
    Result.FValue.Kind := Kind;
    SetLength(FChildren, Length(FChildren) + 1);
    FChildren[High(FChildren)] := Result;
    Result.FOwner := FOwner;
    Inc(FOwner.FNodes);
  except
    Result.Free;
    raise;
  end;
end;

function TConfigNode.NewChild(const Key: UTF8String; Kind, ParentKind: TConfigValueKind): TConfigNode;
begin
  if FValue.Kind <> ParentKind then
    raise EConfigTypeError.Create('Invalid configuration container');
  if ParentKind = cvObject then
  begin
    if Key = '' then raise EConfigPathError.Create('Empty configuration key');
    if Find(Key) <> nil then raise EConfigDuplicateError.Create('Duplicate configuration key');
  end;
  Result := Attach(Key, Kind);
end;

procedure TConfigNode.SetLocation(const Location: string);
begin
  FOrigin.Location := Location;
end;

function TConfigNode.AddString(const Key: UTF8String; const Value: string): TConfigNode;
begin
  Result := NewChild(Key, cvString, cvObject);
  Result.FValue.Text := Value;
end;

function TConfigNode.AppendString(const Value: string): TConfigNode;
begin
  Result := NewChild('', cvString, cvArray);
  Result.FValue.Text := Value;
end;

function TConfigNode.AddInteger(const Key: UTF8String; Value: Int64): TConfigNode;
begin
  Result := NewChild(Key, cvInteger, cvObject);
  Result.FValue.Number := Value;
end;

function TConfigNode.AppendInteger(Value: Int64): TConfigNode;
begin
  Result := NewChild('', cvInteger, cvArray);
  Result.FValue.Number := Value;
end;

function TConfigNode.AddBoolean(const Key: UTF8String; Value: Boolean): TConfigNode;
begin
  Result := NewChild(Key, cvBoolean, cvObject);
  Result.FValue.Flag := Value;
end;

function TConfigNode.AppendBoolean(Value: Boolean): TConfigNode;
begin
  Result := NewChild('', cvBoolean, cvArray);
  Result.FValue.Flag := Value;
end;

function TConfigNode.AddFloat(const Key: UTF8String; Value: Double): TConfigNode;
begin
  CheckFinite(Value);
  Result := NewChild(Key, cvFloat, cvObject);
  Result.FValue.RealValue := Value;
end;

function TConfigNode.AppendFloat(Value: Double): TConfigNode;
begin
  CheckFinite(Value);
  Result := NewChild('', cvFloat, cvArray);
  Result.FValue.RealValue := Value;
end;

function TConfigNode.AddNull(const Key: UTF8String): TConfigNode;
begin
  Result := NewChild(Key, cvNull, cvObject);
end;

function TConfigNode.AppendNull: TConfigNode;
begin
  Result := NewChild('', cvNull, cvArray);
end;

function TConfigNode.AddObject(const Key: UTF8String): TConfigNode;
begin
  Result := NewChild(Key, cvObject, cvObject);
end;

function TConfigNode.AppendObject: TConfigNode;
begin
  Result := NewChild('', cvObject, cvArray);
end;

function TConfigNode.AddArray(const Key: UTF8String): TConfigNode;
begin
  Result := NewChild(Key, cvArray, cvObject);
end;

function TConfigNode.AppendArray: TConfigNode;
begin
  Result := NewChild('', cvArray, cvArray);
end;

constructor TConfigDocument.Create;
begin
  Create(TConfigLimits.Default);
end;

constructor TConfigDocument.Create(const Limits: TConfigLimits; SourceKind: TConfigSourceKind);
begin
  inherited Create;
  Limits.Validate;
  FLimits := Limits;
  FSourceKind := SourceKind;
  FRoot := TConfigNode.Create;
  FRoot.FOwner := Self;
  FRoot.FValue.Kind := cvObject;
  FNodes := 1;
end;

destructor TConfigDocument.Destroy;
begin
  FRoot.Free;
  inherited Destroy;
end;

procedure TConfigDocument.Insert(const Parts: TConfigPath; const Value: TConfigValue;
  const Origin: TConfigOrigin; RejectDuplicates: Boolean);
var
  Parent, Child, FirstNew, Item: TConfigNode;
  Ancestors: array of TConfigNode;
  I, J: SizeInt;
begin
  if Length(Parts) > FLimits.MaxDepth then
    raise EConfigLimitError.Create('Configuration depth limit exceeded');
  if Value.Kind = cvFloat then CheckFinite(Value.RealValue);
  Parent := FRoot;
  SetLength(Ancestors, Length(Parts));
  for I := 0 to High(Parts) do
  begin
    Ancestors[I] := Parent;
    Child := Parent.Find(Parts[I].Key);
    if Child = nil then
    begin
      if Length(Parts) - I > FLimits.MaxNodes - FNodes then
        raise EConfigLimitError.Create('Configuration node limit exceeded');
      FirstNew := Parent.Attach(Parts[I].Key, cvObject);
      try
        Child := FirstNew;
        for J := I + 1 to High(Parts) do
        begin
          Ancestors[J] := Child;
          Child := Child.Attach(Parts[J].Key, cvObject);
        end;
      except
        { Roll back the entire new branch, including its node count. }
        FreeAndNil(Parent.FIndex);
        SetLength(Parent.FChildren, Length(Parent.FChildren) - 1);
        FirstNew.Free;
        raise;
      end;
      Break;
    end;
    if I = High(Parts) then
    begin
      if RejectDuplicates then
        raise EConfigDuplicateError.Create('Duplicate or conflicting configuration key');
      if Origin.Kind = cskDefault then
      begin
        if Child.FValue.Kind = cvObject then
          raise EConfigTypeError.Create('Cannot replace an object with a default');
        Exit;
      end;
      for Item in Child.FChildren do Item.Free;
      FreeAndNil(Child.FIndex);
      Child.FChildren := nil;
      Break;
    end;
    if Child.FValue.Kind <> cvObject then
      raise EConfigTypeError.Create('Expected an object in configuration path');
    Parent := Child;
  end;
  Child.FValue := Value;
  Child.FOrigin := Origin;
  for Parent in Ancestors do Parent.FOrigin := Origin;
end;

procedure TConfigDocument.Put(const Path: UTF8String; const Value: TConfigValue;
  IsDefault: Boolean);
var
  Origin: TConfigOrigin;
begin
  if IsDefault then
  begin
    Origin.Kind := cskDefault;
    Origin.LabelText := 'default';
  end
  else
  begin
    Origin.Kind := cskOverride;
    Origin.LabelText := 'override';
  end;
  Insert(ParsePath(Path, False), Value, Origin, False);
end;

procedure TConfigDocument.PutText(const Segments: array of UTF8String;
  const Text: string; const Location: string);
var
  Parts: TConfigPath;
  Value: TConfigValue;
  Origin: TConfigOrigin;
  I: SizeInt;
begin
  if Length(Segments) = 0 then raise EConfigPathError.Create('Empty path');
  SetLength(Parts, Length(Segments));
  for I := 0 to High(Segments) do
  begin
    if Segments[I] = '' then raise EConfigPathError.Create('Empty configuration key');
    Parts[I].Key := Segments[I];
  end;
  Origin.Kind := FSourceKind;
  Origin.Location := Location;
  Value.Kind := cvText;
  Value.Text := Text;
  Insert(Parts, Value, Origin, True);
end;

function TConfigDocument.Locate(const Path: UTF8String; out Node: TConfigNode): TLookupResult;
var
  Part: TPathPart;
begin
  Node := FRoot;
  for Part in ParsePath(Path) do
    if Part.Key = '' then
    begin
      if Node.FValue.Kind <> cvArray then Exit(lrWrongType);
      if Part.Index >= Length(Node.FChildren) then Exit(lrMissing);
      Node := Node.FChildren[Part.Index];
    end
    else
    begin
      if Node.FValue.Kind <> cvObject then Exit(lrWrongType);
      Node := Node.Find(Part.Key);
      if Node = nil then Exit(lrMissing);
    end;
  Result := lrFound;
end;

function TConfigDocument.RequireNode(const Path: UTF8String): TConfigNode;
begin
  case Locate(Path, Result) of
    lrMissing: raise EConfigMissingError.CreateFmt('Missing setting "%s"', [Path]);
    lrWrongType: raise EConfigTypeError.CreateFmt('Invalid parent at "%s"', [Path]);
  end;
end;

function TConfigDocument.Contains(const Path: UTF8String): Boolean;
var
  Node: TConfigNode;
begin
  case Locate(Path, Node) of
    lrFound: Result := True;
    lrMissing: Result := False;
    else raise EConfigTypeError.CreateFmt('Invalid parent at "%s"', [Path]);
  end;
end;

function TConfigDocument.KindOf(const Path: UTF8String): TConfigValueKind;
begin
  Result := RequireNode(Path).FValue.Kind;
end;

function TConfigDocument.SourceOf(const Path: UTF8String): TConfigOrigin;
begin
  Result := RequireNode(Path).FOrigin;
end;

function TConfigDocument.Count(const Path: UTF8String): SizeInt;
var
  Node: TConfigNode;
begin
  if Path = '' then Node := FRoot else Node := RequireNode(Path);
  if not (Node.FValue.Kind in [cvObject, cvArray]) then
    raise EConfigTypeError.Create('Expected a collection');
  Result := Length(Node.FChildren);
end;

function TConfigDocument.Keys(const Path: UTF8String): TConfigKeys;
var
  Node: TConfigNode;
  I: SizeInt;
begin
  if Path = '' then Node := FRoot else Node := RequireNode(Path);
  if Node.FValue.Kind <> cvObject then
    raise EConfigTypeError.Create('Expected a configuration object');
  Result := nil;
  SetLength(Result, Length(Node.FChildren));
  for I := 0 to High(Result) do Result[I] := Node.FChildren[I].FName;
end;

function TrimASCII(const S: string): string;
const
  Space = [#9..#13, ' '];
var
  First, Last: SizeInt;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and (S[First] in Space) do Inc(First);
  while (Last >= First) and (S[Last] in Space) do Dec(Last);
  Result := Copy(S, First, Last - First + 1);
end;

{ Val uses a decimal point independently of the process locale. Check the
  grammar first because Pascal also accepts hexadecimal and special numbers. }
function DecimalSyntax(const S: string; AllowFloat: Boolean): Boolean;
var
  I: SizeInt;
  HasDigits: Boolean;

  procedure SkipSign;
  begin
    if (I <= Length(S)) and (S[I] in ['+', '-']) then Inc(I);
  end;

  function Digits: Boolean;
  var
    Start: SizeInt;
  begin
    Start := I;
    while (I <= Length(S)) and (S[I] in ['0'..'9']) do Inc(I);
    Result := I > Start;
  end;

begin
  I := 1;
  SkipSign;
  HasDigits := Digits;
  if AllowFloat and (I <= Length(S)) and (S[I] = '.') then
  begin
    Inc(I);
    HasDigits := Digits or HasDigits;
  end;
  if not HasDigits then Exit(False);
  if AllowFloat and (I <= Length(S)) and (S[I] in ['e', 'E']) then
  begin
    Inc(I);
    SkipSign;
    if not Digits then Exit(False);
  end;
  Result := I > Length(S);
end;

function ConvertText(const Raw: string; Expected: TConfigValueKind;
  out Value: TConfigValue): Boolean;
var
  S: string;
  Code: Integer;
begin
  Value.Kind := Expected;
  if Expected = cvString then
  begin
    Value.Text := Raw;
    Exit(True);
  end;
  S := TrimASCII(Raw);
  case Expected of
    cvBoolean:
      begin
        S := LowerCase(S);
        Value.Flag := (S = 'true') or (S = '1');
        Result := Value.Flag or (S = 'false') or (S = '0');
      end;
    cvInteger:
      begin
        if not DecimalSyntax(S, False) then Exit(False);
        Val(S, Value.Number, Code);
        Result := Code = 0;
      end;
    cvFloat:
      begin
        if not DecimalSyntax(S, True) then Exit(False);
        try
          Val(S, Value.RealValue, Code);
          Result := (Code = 0) and not IsInfinite(Value.RealValue)
            and not IsNan(Value.RealValue);
        except
          on EOverflow do Result := False;
        end;
      end;
    else Result := False;
  end;
end;

function TConfigDocument.Lookup(const Path: UTF8String; Expected: TConfigValueKind;
  out Value: TConfigValue; RaiseOnMismatch: Boolean): TLookupResult;
var
  Node: TConfigNode;
begin
  Result := Locate(Path, Node);
  if Result = lrMissing then Exit;
  if Result = lrWrongType then
  begin
    if RaiseOnMismatch then
      raise EConfigTypeError.CreateFmt('Invalid parent at "%s"', [Path]);
    Exit;
  end;
  if Node.FValue.Kind = Expected then
    Value := Node.FValue
  else if Node.FValue.Kind = cvText then
  begin
    if not ConvertText(Node.FValue.Text, Expected, Value) then
      Result := lrInvalidText;
  end
  else if (Expected = cvFloat) and (Node.FValue.Kind = cvInteger) then
  begin
    Value.Kind := cvFloat;
    Value.RealValue := Node.FValue.Number;
  end
  else
    Result := lrWrongType;
  if RaiseOnMismatch then
    case Result of
      lrWrongType: raise EConfigTypeError.CreateMismatch(Path, Expected,
        Node.FValue.Kind, Node.FOrigin);
      lrInvalidText: raise EConfigConversionError.CreateMismatch(Path, Expected,
        Node.FValue.Kind, Node.FOrigin);
    end;
end;

function TConfigDocument.Merged(Layer: TConfigDocument; const LabelText: string): TConfigDocument;

  { Copy only the winners into a fresh tree. A transient union of both layers
    could exceed the budget even when the final result fits. }
  procedure Combine(Target, OldNode, NewNode: TConfigNode);
  var
    Winner, Child, Replacement: TConfigNode;
  begin
    if NewNode <> nil then Winner := NewNode else Winner := OldNode;
    Target.FValue := Winner.FValue;
    Target.FOrigin := Winner.FOrigin;
    if NewNode <> nil then
    begin
      Target.FOrigin.Kind := Layer.FSourceKind;
      Target.FOrigin.LabelText := LabelText;
    end;
    if (OldNode <> nil) and (NewNode <> nil) and
       (OldNode.FValue.Kind = cvObject) and (NewNode.FValue.Kind = cvObject) then
    begin
      for Child in OldNode.FChildren do
      begin
        Replacement := NewNode.Find(Child.FName);
        Combine(Target.Attach(Child.FName, cvObject), Child, Replacement);
      end;
      for Child in NewNode.FChildren do
        if OldNode.Find(Child.FName) = nil then
          Combine(Target.Attach(Child.FName, cvObject), nil, Child);
    end
    else
      for Child in Winner.FChildren do
        if NewNode <> nil then
          Combine(Target.Attach(Child.FName, cvObject), nil, Child)
        else
          Combine(Target.Attach(Child.FName, cvObject), Child, nil);
  end;

begin
  if Layer.FNodes > FLimits.MaxNodes then
    raise EConfigLimitError.Create('Source exceeds node limit');
  Result := TConfigDocument.Create(FLimits);
  try
    Combine(Result.FRoot, FRoot, Layer.FRoot);
  except
    Result.Free;
    raise;
  end;
end;

end.
