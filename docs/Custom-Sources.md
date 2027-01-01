# Implementing a source

The [independent source](https://github.com/ikelaiah/config-fp/blob/main/tests/external-source/CustomSource.pas) imports only `Config.Types` and `Config.Document`. Its [consumer](https://github.com/ikelaiah/config-fp/blob/main/tests/external-source/CustomSourceTest.lpr) uses `Config` and the new unit. This is the extension contract exercised by the core CI job.

Implement `IConfigSource` on a `TInterfacedObject`. Return a safe display label from `GetName`. In `Load`, initialize `Document` to nil, use the incoming limits and construct a private `TConfigDocument`. Its root is already an object. For a successful load the ownership transfer looks like this excerpt from the test source.

```pascal
Document := nil;
Draft := TConfigDocument.Create(Limits);
try
  Servers := Draft.Root.AddArray('servers');
  Server := Servers.AppendObject;
  Server.AddString('host', 'localhost');
  Server.AddInteger('port', 8080);
  Document := Draft;
  Draft := nil;
  Result := clrLoaded;
finally
  Draft.Free;
end;
```

The document owns every node. `Servers` and `Server` are borrowed `TConfigNode` handles. Never free them, adopt children from another document or retain them after transfer. Object methods take literal names and arrays have `Append*` methods. `PutText` accepts a sequence of literal segments, text and an optional safe location for flat readers. It rejects duplicates and ancestor conflicts.

Release parser objects in a nested `finally` before transferring a successfully converted draft. `clrSkipped` requires a nil document. Return it only when the input may legitimately be absent. An empty but loaded document closes defaults. The caller owns a returned document and releases its copy of the source interface after the call.

For recognized input problems raise an appropriate `EConfigError`. Translate expected parser errors into `EConfigSourceError.CreateFailure` with numeric details where possible. Keep secrets, raw input and upstream exception messages out of labels and errors. Propagate unexpected exceptions after cleanup. Never mutate the target from a source callback.

Build and run `python -B tests/ci/check_core.py --suite core` from the project root to check the contract in both build modes.
