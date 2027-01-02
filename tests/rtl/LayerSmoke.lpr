program LayerSmoke;

{$mode objfpc}{$H+}{$J-}

uses SysUtils, Config.Document, Config;

const
  Secret = 'private-marker-31415';

var
  Checks: Integer;

procedure Check(OK: Boolean; const Name: string);
begin
  Inc(Checks);
  if not OK then
  begin
    WriteLn(StdErr, 'FAIL: ', Name);
    ExitCode := 1;
  end;
end;

type
  { Transfer a prebuilt document. Its own limits may differ from the caller's. }
  TLayer = class(TInterfacedObject, IConfigSource)
  private
    FLabel: string;
    FDraft: TConfigDocument;
  public
    constructor Create(const ALabel: string);
    destructor Destroy; override;
    function GetName: string; virtual;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult; virtual;
    property Draft: TConfigDocument read FDraft;
  end;

constructor TLayer.Create(const ALabel: string);
begin
  inherited Create;
  FLabel := ALabel;
  FDraft := TConfigDocument.Create;
end;

destructor TLayer.Destroy;
begin
  FDraft.Free;
  inherited Destroy;
end;

function TLayer.GetName: string;
begin
  Result := FLabel;
end;

function TLayer.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
begin
  Document := FDraft;
  FDraft := nil;
  Result := clrLoaded;
end;

procedure TestMerge;
var
  C: TConfig;
  Layer: TLayer;
  Items: TConfigNode;
  Keys: TConfigKeys;
begin
  C := TConfig.Create;
  try
    C.SetDefault('server.port', 8080);
    C.SetDefault('server.host', 'old');
    Check(C.SourceOf('server.host').Kind = cskDefault, 'default origin');
    Layer := TLayer.Create('shared');
    Layer.Draft.Root.AddObject('server').AddInteger('port', 8000);
    Items := Layer.Draft.Root.AddArray('items');
    Items.AppendInteger(1);
    Items.AppendInteger(2);
    Layer.Draft.Root.AddNull('maybe');
    C.AddSource(Layer);
    Check(C.GetInteger('server.port') = 8000, 'integer over integer');
    Check(C.GetString('server.host') = 'old', 'preserve sibling');
    Check(C.SourceOf('server.port').LabelText = 'shared', 'winning label');
    Check(C.SourceOf('server.host').Kind = cskDefault, 'untouched label');
    Check(C.SourceOf('items[1]').LabelText = 'shared', 'item origin');

    Layer := TLayer.Create('local');
    Layer.Draft.Root.AddObject('server');
    Layer.Draft.Root.AddArray('items').AppendString('new');
    Layer.Draft.Root.AddObject('maybe').AddBoolean('valid', True);
    Layer.Draft.Root.AddString('extra', '');
    C.AddSource(Layer);
    Keys := C.Keys;
    Check((Length(Keys) = 4) and (Keys[0] = 'server') and (Keys[1] = 'items')
      and (Keys[2] = 'maybe') and (Keys[3] = 'extra'), 'stable root order');
    Check((C.Count('server') = 2) and (C.SourceOf('server').LabelText = 'local'),
      'empty object updates only parent origin');
    Check(C.SourceOf('server.port').LabelText = 'shared', 'preserve child origin');
    Check((C.GetString('items[0]') = 'new') and not C.Contains('items[1]'),
      'replace complete array');
    Check(C.SourceOf('items[0]').LabelText = 'local', 'replace item origin');
    Check(C.GetBoolean('maybe.valid'), 'object over null');

    Layer := TLayer.Create('mask');
    Layer.Draft.Root.AddNull('server');
    Layer.Draft.Root.AddArray('items');
    Layer.Draft.Root.AddInteger('maybe', 10);
    C.AddSource(Layer);
    Check(C.Count('items') = 0, 'empty array clears');
    Check(C.GetInteger('maybe') = 10, 'scalar over object');
    Check(C.IsNull('server'), 'null over object');
    try
      C.GetString('server.host', 'fallback');
      Check(False, 'null ancestor');
    except
      on EConfigTypeError do Check(True, 'null ancestor');
    end;
    try
      C.RequireKeys(['missing', 'extra', 'server', 'other']);
      Check(False, 'required missing');
    except
      on E: EConfigValidationError do
        Check((Length(E.Paths) = 3) and (E.Paths[0] = 'missing') and
          (E.Paths[1] = 'server') and (E.Paths[2] = 'other'), 'ordered missing paths');
    end;
    Keys := C.MissingKeys(['server', 'items[0]', 'extra']);
    Check((Length(Keys) = 2) and (Keys[0] = 'server') and
      (Keys[1] = 'items[0]'), 'null and missing index');
    C.RequireKeys(['extra', 'items']);
    try
      C.RequireKeys(['absent', 'server.host']);
      Check(False, 'required null parent');
    except
      on EConfigTypeError do Check(True, 'required null parent');
    end;
    try
      C.RequireKeys(['absent', 'wrong..key']);
      Check(False, 'required malformed');
    except
      on EConfigPathError do Check(True, 'required malformed');
    end;
    C.SetValue('server', 0);
    Check(C.SourceOf('server').Kind = cskOverride, 'direct origin');
    try
      C.SourceOf('items[0]');
      Check(False, 'stale origin after array clear');
    except
      on EConfigMissingError do Check(True, 'discard old item origins');
    end;
    try
      C.KindOf('missing');
      Check(False, 'kind of missing');
    except
      on EConfigMissingError do Check(True, 'kind of missing');
    end;
    try
      C.IsNull('missing');
      Check(False, 'null check on missing');
    except
      on EConfigMissingError do Check(True, 'null check on missing');
    end;
    try
      C.SetValue('items[0]', 3);
      Check(False, 'array element write');
    except
      on EConfigPathError do Check(C.Count('items') = 0, 'no indexed writes');
    end;
    C.SetValue('items', 'now a string');
    Check(C.GetString('items') = 'now a string', 'replace array with scalar');
  finally
    C.Free;
  end;
end;

type
  TAction = (actAdd, actSet, actDefault, actFail, actUnexpected, actSkip);
  TCallback = class(TLayer)
    Target: TConfig;
    Action: TAction;
    DuringName: Boolean;
    procedure Invoke;
    function GetName: string; override;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult; override;
  end;

procedure TCallback.Invoke;
var
  I: Integer;
  Failure: EConfigSourceError;
begin
  Check(Target.GetInteger('a') = 5, 'callback sees last commit');
  case Action of
    actAdd: Target.AddSource(TLayer.Create('recursive'));
    actSet: Target.SetValue('a', 7);
    actDefault: Target.SetDefault('c', 8);
    actFail:
      begin
        for I := 1 to 1000 do Draft.Root.AddString(IntToStr(I), Secret);
        Failure := EConfigSourceError.CreateFailure(cfSyntax, 81, 4, 2);
        Failure.Message := 'bad token ' + Secret;
        raise Failure;
      end;
    actUnexpected: raise EInvalidOp.Create('programming error');
    actSkip: Exit;
  end;
end;

function TCallback.GetName: string;
begin
  if DuringName then Invoke;
  Result := inherited GetName;
end;

function TCallback.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
begin
  if not DuringName then Invoke;
  Document := nil;
  Result := clrSkipped;
end;

procedure TestTransactions;
var
  C: TConfig;
  Source: TCallback;
  Action: TAction;
  DuringName, Closed: Boolean;
  Names: TConfigKeys;
  Before: TConfigOrigin;
begin
  for Closed := False to True do
  begin
    C := TConfig.Create;
    try
      C.SetDefault('a', 5);
      C.SetDefault('b', 6);
      if Closed then C.SetValue('a', 5);
      Before := C.SourceOf('a');
      for DuringName := False to True do
        for Action := actAdd to actSkip do
        begin
          if DuringName and (Action > actDefault) then Continue;
          Source := TCallback.Create('safe');
          Source.Action := Action;
          Source.DuringName := DuringName;
          Source.Target := C;
          try
            C.AddSource(Source);
            Check(Action = actSkip, 'only skip returns');
          except
            on EConfigStateError do Check(Action <= actDefault, 'reentry rejected');
            on E: EConfigSourceError do
              Check((Action = actFail) and (E.Failure = cfSyntax) and
                (E.NativeCode = 81) and (E.Line = 4) and (E.Column = 2) and
                (E.SourceName = 'safe') and (Pos(Secret, E.Message) = 0), 'safe source error');
            on EInvalidOp do Check(Action = actUnexpected, 'unexpected error propagates');
          end;
          Names := C.Keys;
          Check((Length(Names) = 2) and (Names[0] = 'a') and (Names[1] = 'b')
            and (C.GetInteger('a') = 5) and (C.GetInteger('b') = 6)
            and (C.SourceOf('a').Kind = Before.Kind), 'rollback state');
        end;
      try
        C.SetDefault('b', 9);
        Check(not Closed, 'defaults remain open');
      except
        on EConfigStateError do Check(Closed, 'defaults stay closed');
      end;
      try
        C.AddSource(TLayer.Create('recovery')).WithValue('a', 7)
          .WithDefault('late', 8).WithValue('never', True);
        Check(False, 'late chained default');
      except
        on EConfigStateError do
          Check((C.GetInteger('a') = 7) and (C.SourceOf('a').Kind = cskOverride)
            and not C.Contains('never'), 'failed chain stops after committed prefix');
      end;
      C.SetValue('after', True);
      Check(C.GetBoolean('after'), 'guard cleared');
    finally
      C.Free;
    end;
  end;
end;

procedure TestLimits;
var
  Limits: TConfigLimits;
  C: TConfig;
  D: TConfigDocument;
  L: TLayer;
  Obj: TConfigNode;
  I: Integer;
begin
  for I := 0 to 2 do
  begin
    Limits := TConfigLimits.Default;
    case I of
      0: Limits.MaxFileBytes := 0;
      1: Limits.MaxDepth := -1;
      2: Limits.MaxNodes := 0;
    end;
    try
      TConfig.Create(Limits).Free;
      Check(False, 'positive limits');
    except
      on EConfigLimitError do Check(True, 'positive limits');
    end;
  end;
  Limits := TConfigLimits.Default;
  Limits.MaxNodes := 4;
  Limits.MaxDepth := 2;
  D := TConfigDocument.Create(Limits);
  try
    Obj := D.Root.AddArray('arr');
    Obj.AppendArray;
    try
      D.Root.AddObject('arr');
      Check(False, 'duplicate container');
    except
      on EConfigDuplicateError do Check(True, 'duplicate container');
    end;
    try
      D.Root.AddObject('unused').AddObject('b');
      Check(False, 'node budget');
    except
      on EConfigLimitError do Check(D.Count('') = 2, 'node budget');
    end;
    try
      Obj.AppendNull;
      Check(False, 'array budget');
    except
      on EConfigLimitError do Check(D.Count('arr') = 1, 'array budget');
    end;
  finally
    D.Free;
  end;
  C := TConfig.Create(Limits);
  try
    Limits.MaxNodes := 100;
    try
      C.SetValue('a.b.c', 3);
      Check(False, 'depth');
    except
      on EConfigLimitError do Check(C.Count = 0, 'depth preflight');
    end;
    C.SetDefault('a.b', 1);
    try
      C.SetDefault('missing.branch', 2);
      Check(False, 'default budget');
    except
      on EConfigLimitError do Check(not C.Contains('missing'), 'atomic path');
    end;
    C.SetDefault('a.c', 2);
    try
      C.SetValue('x', 3);
      Check(False, 'direct limit');
    except
      on EConfigLimitError do Check(C.Count = 1, 'direct limit');
    end;
    L := TLayer.Create('large union');
    L.Draft.Root.AddInteger('x', 3);
    try
      C.AddSource(L);
      Check(False, 'merged budget');
    except
      on EConfigLimitError do Check(C.GetInteger('a.c') = 2, 'rollback merge');
    end;
    L := TLayer.Create('deep');
    L.Draft.Root.AddObject('a').AddObject('b').AddNull('c');
    try
      C.AddSource(L);
      Check(False, 'source depth');
    except
      on EConfigLimitError do Check(C.GetInteger('a.b') = 1, 'custom source depth');
    end;
    L := TLayer.Create('large');
    for I := 1 to 4 do L.Draft.Root.AddNull(IntToStr(I));
    try
      C.AddSource(L);
      Check(False, 'oversized source');
    except
      on EConfigLimitError do Check(C.Count = 1, 'oversized source');
    end;
    C.SetDefault('a.c', 8);
    L := TLayer.Create('shrink');
    L.Draft.Root.AddInteger('x', 3);
    L.Draft.Root.AddNull('a');
    C.AddSource(L);
    Check(C.IsNull('a') and (C.GetInteger('x') = 3), 'final size only');
    C.SetValue('a', 4);
    C.SetValue('z', 0);
    Check(C.Count = 3, 'remaining capacity');
  finally
    C.Free;
  end;
end;

procedure TestText(DecimalPoint: Char);
const
  BadNumbers: array[0..6] of string =
    ('1,5', 'NaN', 'Infinity', '1e+', '1e9999', '$FF', '3.14x');
var
  Saved: Char;
  I: Int64;
  F: Double;
  B: Boolean;
  N: Integer;
  L: TLayer;
  C: TConfig;
begin
  Saved := DefaultFormatSettings.DecimalSeparator;
  C := TConfig.Create;
  try
    DefaultFormatSettings.DecimalSeparator := DecimalPoint;
    L := TLayer.Create('flat');
    L.Draft.PutText(['s', 'port'], '0080', 'APP_PORT');
    L.Draft.PutText(['s', 'enabled'], ' TrUe ');
    L.Draft.PutText(['off'], 'FaLsE');
    L.Draft.PutText(['one'], '1');
    L.Draft.PutText(['zero'], '0');
    L.Draft.PutText(['a.b'], #9'-1.25e+2 ');
    L.Draft.PutText(['empty'], '');
    L.Draft.PutText(['plus'], '+42');
    L.Draft.PutText(['max'], '9223372036854775807');
    L.Draft.PutText(['min'], '-9223372036854775808');
    L.Draft.PutText(['overflow'], '9223372036854775808');
    L.Draft.PutText(['underflow'], '-9223372036854775809');
    L.Draft.PutText(['sensitive'], Secret, 'line 12');
    L.Draft.Root.AddString('typed', '8080');
    for N := 0 to High(BadNumbers) do
      L.Draft.PutText(['bad' + IntToStr(N)], BadNumbers[N]);
    try
      L.Draft.PutText(['s'], 'conflict');
      Check(False, 'ancestor collision');
    except
      on EConfigDuplicateError do Check(True, 'ancestor collision');
    end;
    try
      L.Draft.PutText(['one', 'two'], 'conflict');
      Check(False, 'descendant collision');
    except
      on EConfigTypeError do Check(True, 'descendant collision');
    end;
    try
      L.Draft.PutText(['one'], 'again');
      Check(False, 'duplicate text');
    except
      on EConfigDuplicateError do Check(True, 'duplicate text');
    end;
    C.AddSource(L);
    Check((C.KindOf('s.port') = cvText) and (C.GetString('s.port') = '0080')
      and (C.GetInteger('s.port', 1) = 80), 'text read');
    Check((C.SourceOf('s.port').Location = 'APP_PORT') and
      (C.SourceOf('s.port').LabelText = 'flat'), 'source metadata');
    Check(C.GetBoolean('s.enabled') and not C.GetBoolean('off') and
      C.GetBoolean('one') and not C.GetBoolean('zero'), 'booleans');
    Check(C.GetFloat('a\.b') = -125, 'invariant float');
    Check(C.GetInteger('plus') = 42, 'positive sign');
    Check((C.GetInteger('max') = High(Int64)) and
      (C.GetInteger('min') = Low(Int64)), 'integer endpoints');
    Check(not C.TryGetInteger('overflow', I) and
      not C.TryGetInteger('underflow', I), 'integer overflow');
    Check((C.KindOf('typed') = cvString) and not C.TryGetInteger('typed', I),
      'typed strings stay strict');
    Check((C.GetString('empty') = '') and not C.TryGetBoolean('empty', B) and
      not C.TryGetInteger('empty', I), 'empty text');
    for N := 0 to High(BadNumbers) do
      Check(not C.TryGetFloat('bad' + IntToStr(N), F) and (F = 0), 'invalid float');
    try
      C.GetInteger('sensitive', 2);
      Check(False, 'invalid text fallback');
    except
      on E: EConfigConversionError do
      begin
        Check((Pos(Secret, E.Message) = 0) and
          (Pos(Secret, C.SourceOf('sensitive').LabelText) = 0), 'safe conversion error');
        Check((E.SourceName = 'flat') and (E.Location = 'line 12') and
          (E.Path = 'sensitive') and (E.ExpectedKind = cvInteger) and
          (E.ActualKind = cvText), 'conversion context');
      end;
    end;
    Check(DefaultFormatSettings.DecimalSeparator = DecimalPoint, 'locale unchanged');
  finally
    DefaultFormatSettings.DecimalSeparator := Saved;
    C.Free;
  end;
end;

procedure TestWideObjects;
var
  C: TConfig;
  I: Integer;
  Layer: TLayer;
  Names: TConfigKeys;
begin
  C := TConfig.Create;
  try
    for I := 100 downto 1 do C.SetDefault('group.k' + IntToStr(I), I);
    Check((C.GetInteger('group.k1') = 1) and (C.GetInteger('group.k100') = 100),
      'wide object edges');
    C.SetValue('group.K1', 77);
    Check(C.GetInteger('group.k1') = 1, 'wide object case');
    Layer := TLayer.Create('wide');
    Layer.Draft.PutText(['group', 'k1'], '42');
    Layer.Draft.PutText(['group', 'new'], '123');
    C.AddSource(Layer);
    Names := C.Keys('group');
    Check((Length(Names) = 102) and (Names[0] = 'k100') and (Names[99] = 'k1')
      and (Names[101] = 'new'), 'wide merge order');
    Check((C.GetInteger('group.k1') = 42) and (C.GetInteger('group.K1') = 77)
      and not C.Contains('group.absent'), 'wide merge replacement');
    C.SetValue('group', 8);
    Check(C.GetInteger('group') = 8, 'wide subtree replaced');
  finally
    C.Free;
  end;
end;

begin
  TestWideObjects;
  TestMerge;
  TestTransactions;
  TestLimits;
  TestText('.');
  TestText(',');
  if Checks <> 149 then
  begin
    WriteLn(StdErr, 'Unexpected check count: ', Checks);
    ExitCode := 1;
  end;
  if ExitCode = 0 then WriteLn('PASS: ', Checks, ' checks');
end.
