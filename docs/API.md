# Configuration API

Import `Config`. The application owns each `TConfig.Create` result and must call `Free` in a `finally` block. Construction performs no process or file reads. One thread owns the instance. Finish configuration and copy the required settings before handing work to other threads.

## Writing and layering

- `SetDefault(Path, Value)` and `SetValue(Path, Value)` accept string, Boolean, Int64 and Double values. Non-finite numbers fail. The first default at an exact path wins. Incompatible parent shapes fail.
- `AddSource(Source)` loads once, synchronously, and returns the same instance. Pass an `IConfigSource` from an imported factory. Use defaults, shared and local files, dotenv, environment and CLI in that order for a conventional deployment.
- A successful explicit write or loaded source closes defaults, even when the document is empty. A skip or failure leaves default eligibility unchanged. Use a fresh instance to rebuild without a layer.
- Two objects merge recursively. Every other combination replaces the earlier value, including arrays and null. Empty objects preserve existing children of objects. Replacements retain key position and new keys append. An individual write creates missing parent objects and cannot traverse a scalar, array or null.
- A failed layer leaves earlier layers, origins and ordering intact. A source cannot modify its target during loading. Reads during loading see the previous committed document.

## Paths and collections

Keys are case-sensitive UTF-8 without Unicode normalization. Separate members with dots and index arrays from zero, as in `services[0].host`. Use `a\.b` for a single key named `a.b`. Escape literal brackets as `\[` and `\]` and a backslash as `\\`. `EscapeConfigKey` escapes one literal name. Empty keys, empty segments, unknown escapes and invalid or overflowing indexes fail. Indexed writes are rejected.

`Keys` returns a copy of the immediate object keys in insertion order. `Count` counts immediate object members or array elements. Omit the path for the root. `Contains` includes null and returns false for absence. `KindOf` and `IsNull` require a present value. `RequireKeys` raises one `EConfigValidationError` whose `Paths` array lists missing and null targets in request order. Empty text counts as present.

`SourceOf(Path)` returns a copy of `TConfigOrigin`. Its `Kind` distinguishes default, override, custom, file, environment and command line. `LabelText` contains a safe label, such as the file format. `Location` can contain a variable name, line or argument number. A merged object has the last contributing origin while each retained child keeps its own.

## Reads

Use `GetString`, `GetInteger`, `GetFloat` and `GetBoolean`. Each has a required form and a second form with a fallback. The corresponding `TryGet*` methods take an output parameter.

| Condition | Required | With fallback | Try |
|---|---|---|---|
| Compatible | Value | Value | True and value |
| Missing member or out-of-range index | Missing error | Fallback | False and cleared output |
| Null, wrong type, invalid conversion or wrong parent | Type or conversion error | Same error | False and cleared output |
| Invalid path | Path error | Path error | Path error |

Cleared outputs are empty string, zero or false. A path is validated in full before lookup. `cvInteger` widens to Double with possible loss above 2^53. `cvFloat` never rounds to an integer. `cvString` stays a string, even for quoted digits. `cvText` preserves the input text and also permits conversion. Only conversion trims surrounding ASCII whitespace. Use signed decimal integers, finite decimal floats with a dot and optional exponent, or case-insensitive `true`, `false`, `1` and `0`. The other kinds are `cvBoolean`, `cvObject`, `cvArray` and `cvNull`.

## Limits and errors

Pass a modified `TConfigLimits.Default` to `TConfig.Create(Limits)`. Positive defaults are 8 MiB per file, 64 levels and 100,000 nodes. Count the root once at depth zero. Each scalar, null, object, array and expanded alias occurrence counts. Keys and origin records do not. Construction and merged results are checked separately. See [parser limits](Adapters.md) for allocations made before conversion.

Catch `EConfigError` for expected configuration errors. Specific classes include `EConfigPathError`, `EConfigMissingError`, `EConfigTypeError`, `EConfigConversionError`, `EConfigDuplicateError`, `EConfigStateError`, `EConfigValidationError`, `EConfigLimitError` and `EConfigSourceError`. Source errors have `Failure` (`cfIO` or `cfSyntax`), `NativeCode`, `Line` and `Column` where available. Zero denotes unavailable detail. Type errors can carry `Path`, `ExpectedKind`, `ActualKind` and `Location`. Built-in readers omit values, raw arguments and parser snippets from error messages. Treat path names and custom source diagnostics as application data.

## Troubleshooting startup failures

Handle configuration errors at the application boundary. Display only paths and labels you know are safe. Avoid logging input, parser snippets or a complete exported configuration.

| Symptom | Check |
| --- | --- |
| Missing key or validation failure | Check spelling, case and layer order. A required key may be null. A getter fallback only covers absence. |
| Invalid path | Escape literal dots, brackets and backslashes. Use zero-based indexes for reads and object keys for writes. |
| Conversion failure | Check the spelling of a text value. Handle `EConfigConversionError` before its parent `EConfigTypeError`. |
| Wrong type | Check the value and its parents. A quoted number from JSON stays a string. |
| State error | Set defaults before overrides or successful loads. Pass a real source and avoid modifying the target from a source callback. |
| Limit exceeded | Check byte size, nesting and total nodes, including the merged result. Review input before increasing limits. |
| Source failure | For `cfIO`, check permissions, the path or the stream reader. For `cfSyntax`, check UTF-8 and format syntax at the reported location when available. |

## Chaining and validation (unreleased v1.2.0 preview)

These calls require the development sources. `WithDefault(Path, Value)` and `WithValue(Path, Value)` accept the same four types as `SetDefault` and `SetValue`. Each write runs immediately and returns the same `TConfig`. Assign the instance before chaining so that `finally` can free it even if a step fails. A failure stops later calls and leaves earlier successful steps in place.

```pascal
program Startup;

{$mode objfpc}{$H+}{$J-}

uses Config;

var
  Settings: TConfig;
  Missing: TConfigKeys;
begin
  Settings := TConfig.Create;
  try
    Settings.WithDefault('server.port', 8080).WithDefault('server.tls', False);
    Missing := Settings.MissingKeys(['server.host', 'server.port']);
    if Length(Missing) > 0 then
    begin
      WriteLn('Missing ', Missing[0], '. Using the local interface.');
      Settings.SetDefault('server.host', 'localhost');
    end;
    Settings.WithValue('server.port', 9000).RequireKeys(['server.host', 'server.port']);
    WriteLn('Ready on ', Settings.GetString('server.host'), ':',
      Settings.GetInteger('server.port'));
  finally
    Settings.Free;
  end;
end.
```

`MissingKeys(const Paths: array of UTF8String): TConfigKeys` returns a separate array of absent and null paths in request order, including repeats. Zero, false and empty strings count as present. An empty request returns an empty array. Invalid paths and traversal through incompatible parents still raise errors. Calling it leaves default eligibility and origins unchanged. `RequireKeys` reports the same list via `EConfigValidationError.Paths`.

## Strict dotenv inputs (unreleased v1.2.0 preview)

Import `Config.DotEnv` and pass `DotEnvText(Data, Prefix)` or `DotEnvStream(Input, MaxBytes, Prefix)` to `AddSource`. The prefix defaults to empty. Acquisition reads the stream immediately. Parsing and prefix filtering happen on each load. A valid empty or fully filtered input closes defaults. See [stream ownership and dotenv validation](Adapters.md).

## JSON export (unreleased v1.2.0 preview)

Import `Config.JSON` for `ConfigToJSON(Settings: TConfig): UTF8String`. It writes the merged root object in key order, preserving arrays, nulls, booleans, Int64 and finite Double values. Both signs of floating zero become `0.0`. Both `cvText` and `cvString` produce JSON strings, so reloading loses the automatic conversions available to `cvText`. Ensure the reader's limits accommodate the exported document.

The function leaves settings and origins unchanged. A nil instance raises `EConfigStateError`. Invalid UTF-8 in names or values raises `EConfigConversionError`. Output omits provenance and **includes secrets without redaction**. Keep it out of logs. See the [Lazarus example](Adapters.md) for a safe size summary.
