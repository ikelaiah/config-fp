unit CustomSource;

{$mode objfpc}{$H+}{$J-}

interface

uses Config.Types, Config.Document;

type
  TScenario = (scData, scEmpty, scSkip, scInvalidSkip, scInvalidLoad, scFail);

  TCustomSource = class(TInterfacedObject, IConfigSource)
  private
    FScenario: TScenario;
  public
    Calls: Integer;
    ReceivedLimits: TConfigLimits;
    constructor Create(Scenario: TScenario);
    function GetName: string;
    function Load(const Limits: TConfigLimits;
      out Document: TConfigDocument): TConfigLoadResult;
  end;

implementation

constructor TCustomSource.Create(Scenario: TScenario);
begin
  inherited Create;
  FScenario := Scenario;
end;

function TCustomSource.GetName: string;
begin
  Result := 'custom';
end;

function TCustomSource.Load(const Limits: TConfigLimits;
  out Document: TConfigDocument): TConfigLoadResult;
var
  Draft: TConfigDocument;
  Servers, Server: TConfigNode;
begin
  Inc(Calls);
  ReceivedLimits := Limits;
  Document := nil;
  if FScenario = scSkip then Exit(clrSkipped);
  if FScenario = scInvalidLoad then Exit(clrLoaded);
  Draft := TConfigDocument.Create(Limits);
  try
    if FScenario = scData then
    begin
      Servers := Draft.Root.AddArray('servers');
      Server := Servers.AppendObject;
      Server.AddString('host', 'localhost');
      Server.AddInteger('port', 8080);
      Servers.AppendArray.AppendBoolean(True);
      Servers.AppendNull;
      Draft.Root.AddArray('empty');
      Draft.Root.AddNull('unset');
      Draft.Root.AddFloat('a.b', 2.5);
    end;
    if FScenario = scFail then
    begin
      Draft.Root.AddInteger('bad', 1);
      Draft.Root.AddNull('bad');
    end;
    Document := Draft;
    Draft := nil;
    if FScenario = scInvalidSkip then Exit(clrSkipped);
    Result := clrLoaded;
  finally
    Draft.Free;
  end;
end;

end.
