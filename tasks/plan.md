# config-fp v1.2.0 implementation plan

**Revised proposal** · API baseline `v1.1.0` · Automation baseline [858f3a9](https://github.com/ikelaiah/config-fp/commit/858f3a9906a1aeca70166185e208c25bade8b437) · [Implementation checklist](todo.md)

The goal is to let an application build, validate, inspect and export settings with fewer steps. A project that only imports `Config` must still compile with `-Fusrc` and the Free Pascal 3.2.2 RTL. No third-party unit, FCL package, Lazarus component, network access or extra setup may become mandatory for that project.

## Release contract

| User need | Proposed change | Boundary |
| --- | --- | --- |
| Chain defaults, sources and overrides | Add `WithDefault` and `WithValue` to `TConfig`. Reuse `AddSource`. | Same caller-owned instance, immediate operations |
| Show missing fields in a form | Add `MissingKeys` and keep `RequireKeys` | No schema system or new validation rules |
| Explain a configuration failure | Document common failures and safe recovery steps | Preserve exception types, messages and fields. Defer the public hint API. |
| Read in-memory data | Add text and stream factories to INI, JSON, TOML, YAML and strict dotenv | Optional adapters only. Dotenv requires the reviewed stable dotenv-fp v1.4.0 update in 10a. |
| Export the effective configuration | Add `ConfigToJSON` to `Config.JSON` | Full ZIP or standalone JSON adapter, never Core |
| Adopt the APIs | Ship an RTL-only startup example and a Lazarus project using JSON | Verify from the actual downloads |

Treat these names as proposals until the first FPC 3.2.2 consumers compile. Maintain **source and behavioral compatibility** for v1.0 and v1.1 callers. Rebuild units and packages together. No promise of binary compatibility for previously compiled PPUs.

### Intended usage

Illustrative Pascal inside a caller that imports `Config` and `Config.JSON`. The caller owns `Settings`, `Missing` is a `TConfigKeys` array, and `Payload` is a UTF-8 string.

```pascal
Settings := TConfig.Create;
try
  Settings.WithDefault('server.port', 8080)
          .AddSource(JSONText('{"server":{"host":"localhost"}}'))
          .WithValue('server.port', 9000);
  Missing := Settings.MissingKeys(['server.host', 'server.port']);
  if Length(Missing) = 0 then
    Payload := ConfigToJSON(Settings);
finally
  Settings.Free;
end;
```

The resulting object has host `localhost` and integer port `9000`. Assign the instance **before** chaining so an exception cannot strand it. Exported data may include credentials. This example never logs the payload.

## Implementation order

M0 establishes compatibility and probes FPC behavior. M1 and M2 can proceed independently after Gate A. M3 starts after Gate C. Gate D covers the first four adapters, allowing M4 and M5 to proceed while waiting for dotenv-fp. Tasks 10a–10c are a separate part of M3. Gate D2 is required before the full v1.2.0 release candidate in M6. Keep pending tasks open if the dependency is delayed. Any decision to omit strict dotenv from this release requires explicit scope review.

### M0 — Freeze the compatibility baseline

**01 · Preserve existing consumers.** Use the `v1.1.0` tag for the API, Basic, Deployment, Weather and external-source callers. The core, examples and external-source fixtures match `v1.0.0`. Rebuild unchanged callers against the candidate in clean directories with the original flags and compare output, errors and ownership. Keep fixtures available locally. Restricted RTL tests must work offline without Git history.

Use `858f3a9` for automation and `tests/ci/parsers.json`. The manifest was introduced after v1.1.0. Compare its hashes with `PINS` in the tagged `tests/ci/check_files.py` and checkout revisions in the tagged `.github/workflows/ci.yml`. Record the starting compiler target, package versions, test counts and benchmarks. Preserve every existing assertion. For each extended suite, add the new checks to its exact expected total and synchronize any runner expectations. See the [count inventory](todo.md#assertion-counts).

**02 · Exercise risky API shapes early.** In the existing smoke programs, try the intended chains and plain procedural calls with integer literals, typed Int64, Boolean, Double, string, UTF-8 keys and empty arrays. Test under `{$mode objfpc}{$H+}` with FPC 3.2.2. Keep the original procedure declarations, overload ordering, interfaces, enum ordinals and public records. Avoid changing `IConfigSource`, helper classes, implicit conversions and new compiler-mode requirements. If a new name collides, change the proposed name before publishing it.

Probe the installed FCL writer and the existing strict JSON reader before designing export. Use a temporary consumer with the numeric cases in task 12, including a comma decimal separator. Record whether errors arise in formatting or reading. If existing file-reader behavior prevents a lossless round trip, resolve the design before committing to export. Do not loosen input validation. These probes need no new public API.

**Gate A.** Original consumers pass. The proposed overloads and numeric strategy have evidence from 3.2.2. Verify new calls with temporary prototypes, then remove the prototypes. Keep intermediate commits buildable by landing each new test with its implementation.

### M1 — Make startup and validation simpler

**03 · Fluent writes.** In `src/Config.pas` add four overloads apiece for `WithDefault` and `WithValue`, matching the exact parameter types of `SetDefault` and `SetValue`. Delegate to those procedures and return `Self` after success. There is no separate builder, delayed evaluation or `Build` call. Keep the existing lifecycle, guards and ordering. Each successful step commits individually. A failing step leaves prior steps intact, and later steps do not run. A skipped optional file leaves defaults open. A loaded empty object closes them. Test a failing middle call inside `try/finally`, observing the committed state before cleanup. Verify later writes and source loads never execute and the checked run reports no leaks. Avoid relying on side effects in argument expressions.

**04 · Non-raising missing-key collection.** Extract the loop in `RequireKeys` into `MissingKeys(const Paths: array of UTF8String): TConfigKeys`. Return a fresh array of absent and null paths in request order, including repeats. Empty input and complete input return length zero. Empty strings, zero and false count as present. Invalid syntax and wrong parent types still raise their existing exceptions. Have `RequireKeys` delegate and raise the same `EConfigValidationError.CreateMissing` only for a nonempty result. Mutating the returned list must not affect future results. Verify values, key order, origins and the ability to add defaults are unchanged.

**05 · Document troubleshooting.** In `docs/API.md` map missing, null, invalid path, conversion, state, limit, syntax and I/O failures to checks users can perform. Handle `EConfigConversionError` before its parent `EConfigTypeError`. Distinguish closed defaults, a nil source and reentrant modification by operation. Preserve existing messages and fields. Defer `ConfigErrorHint`. Use a sentinel secret to test that built-in errors and sample output never expose raw values or parser snippets. Treat user-supplied paths and custom diagnostics as sensitive.

**Gate B.** Pass both RTL suites with the original four-unit core allowance, the FCL negative control, external-source consumer, checked builds and heap checks intact.

### M2 — Share bounded byte handling

**06 · Share byte handling.** In `sources/shared/Config.Files.pas` factor out the file reader's UTF-8 validation and leading BOM handling. Keep file opening, missing-file policy, the existing preflight API and native error handling unchanged. Task 10c separately reviews the dotenv call site. Add a bounded `TStream` snapshot helper here. `Classes` belongs on this optional path. Verify it under the restricted RTL search path on both targets. No stream unit enters `src/`.

Snapshot memory input at factory time because `AddSource` supplies the target limits later. Use the following contract for all five memory adapters, with a single owner for BOM handling in each format.

| Stage | Required behavior |
| --- | --- |
| Text factory | Retain an independent byte snapshot. No parsing, file access or code-page conversion. The caller already allocated the string. |
| Stream factory | Require a positive `MaxBytes`. Read forward from the current cursor using bounded chunks. Never query `Size` or `Position`, seek, rewind, close or retain the caller's stream. Continue after a short positive read. Zero means EOF. |
| Stream failure | Before reading, reject nil with `EConfigStateError` and nonpositive limits with `EConfigLimitError`. Map negative or oversized read counts and observable stream I/O exceptions, including during the final probe, to sanitized `EConfigSourceError` with `cfIO`. The cursor may advance on failure. Propagate unrelated failures after cleanup. |
| Capacity | Grow incrementally without allocating the cap up front. Bound each read by remaining capacity and check `Int64` and `SizeInt` arithmetic before allocation. At the cap, probe one separate byte for EOF. Accept exact fits. Reject excess or unrepresentable sizes with `EConfigLimitError`. Never compute `MaxBytes + 1`. |
| Source load | Check the original length including the BOM against the target limit. Process the leading BOM once, reject malformed UTF-8 and merge atomically. For dotenv, pass original bytes to the released strict parser as specified in 10b. |
| Reuse | Allow the caller to free the stream before loading. Reuse one source against different limits without consuming it again or changing its bytes. |

**Gate C.** Pass the isolated files suite and restricted RTL suites with unchanged package allowances. Cover empty input, short and failed reads, exact fit, one excess byte, nonzero cursor, BOM, malformed UTF-8 and a tiny stream with `High(Int64)` as its cap. Confirm caller ownership on success and failure. Document that zero means EOF. On FPC 3.2.2 a handle stream can mask a read failure as EOF. Require a reliable synchronous stream for complete-input integrity. Use checked file reads for paths.

### M3 — Add memory sources to the adapters

**07 · Deliver JSON first.** Add `JSONText(const Data: RawByteString): IConfigSource` and `JSONStream(Input: TStream; MaxBytes: Int64): IConfigSource`. Use the same signatures for INI, TOML and YAML. Pass `Limits.MaxFileBytes` as the usual stream cap.

Treat the stored bytes as immutable. On each load, validate the original length first. Before any in-place edit, make a private working copy, including before `NormalizeUnicodeEscapes`, which writes with `Move`. Never pass the stored snapshot as a mutable argument. Test escaped Unicode and surrogate pairs twice, then retry a source after a failed small-limit load. Assert the snapshot and the caller's string remain unchanged.

Keep raw acquisition separate from format parsing. Share conversion for all three input forms. For dotenv, keep the file compatibility decision in 10c separate from memory parsing. Do not run BOM handling twice. Memory input has no `cfOptional` policy. An empty payload follows the selected parser’s grammar. Use `cskCustom` and fixed labels such as `JSON text` and `JSON stream`, preserving safe line and column metadata. File origins stay unchanged. Failed loads preserve the complete previous document, origin metadata, key order and default eligibility.

**08 · INI.** Add `INIText` and `INIStream`. Preserve section, key and text semantics and existing line diagnostics.

**09 · TOML.** Add `TOMLText` and `TOMLStream`. Retain temporal conversion and rejection of non-finite values.

**10 · YAML.** Add `YAMLText` and `YAMLStream`. Retain one mapping document, alias limits and duplicate-key rules.

For each adapter, compare identical bytes through file, text and stream paths, allowing only intentional origin differences. Keep adapter-specific code in its existing unit. Share only byte handling and test fixtures.

**Gate D.** INI, JSON, TOML and YAML each pass in isolation without sibling adapters. Test exact limit, one byte over, short reads, non-seekable and failing streams, non-ASCII input, invalid bytes, BOM, empty data, repeated loads and rollback. Confirm no new FCL dependency in shared paths.

#### Strict dotenv after the upstream release

**10a · Verify the dependency before coding.** At the planning baseline, `tests/ci/parsers.json` pins dotenv-fp 1.3.0. Its permissive memory loaders bypass `CheckSyntax`. Leave the pin and `DotEnvFile` unchanged until a stable [dotenv-fp release](https://github.com/ikelaiah/dotenv-fp/releases) of v1.4.0 or a reviewed compatible successor is published. Let the weekly updater propose the pinned commit in a separate PR, or run it manually. Check the release tag’s resolved commit, bundled MIT license, package paths and Windows and Linux FPC 3.2.2 results. After maintainer merge, bring that pin into the implementation branch and verify the clean parser checkout matches it. No beta, development branch, permissive fallback or bundled parser copy in Git.

Compile a small consumer of the released `LoadFromStringStrict` and `LoadFromStreamStrict` methods. Verify actual parameter types, byte ceiling, BOM handling, safe error classes, duplicate behavior and UTF-8 round trips. Treat upstream proposals as provisional. If a required behavior is missing, record the mismatch and keep D2 open. Only the optional dotenv adapter may require the newer parser. Preserve source compatibility for existing `DotEnvFile` callers and document any parser upgrade needed by manual installations.

**10b · Expose strict memory sources.** After 10a and Gate C, add these factories in `adapters/dotenv/Config.DotEnv.pas` using the existing `IConfigSource` interface.

```pascal
function DotEnvText(const Data: RawByteString;
  const Prefix: string = ''): IConfigSource;
function DotEnvStream(Input: TStream; MaxBytes: Int64;
  const Prefix: string = ''): IConfigSource;
```

For example, `Settings.AddSource(DotEnvText('APP_DB__PORT=5432', 'APP_'))` makes `GetInteger('db.port')` return 5432. The empty prefix selects all keys. Memory inputs have no file policy. `DotEnvStream` takes the same explicit factory cap as the other adapters. It uses the shared snapshot helper so the caller may free the stream immediately. Do not parse during acquisition, retain the stream or impose a second default stream limit.

Both factories feed the same strict string loader on each `AddSource`. Enforce the target byte limit and the verified parser ceiling before conversion. Give dotenv-fp the original bytes, including any BOM, for strict validation and removal exactly once. No intermediate system-code-page conversion. Compare the snapshot path with the released strict stream method in tests. Calling it again on a second stream in production would duplicate acquisition and complicate reuse.

Create fresh `TDotEnv` state per load. Set `Override=True`, `Interpolate=False`, `Verbose=False` and the upstream prefix to empty. Validate the entire input before filtering. Reuse `AsArray`, `MapEnvironmentKey`, `EnvironmentSegments` and `PutText`. Keep values as `cvText`, preserve the original key as the location and assign `cskCustom` with fixed labels `DotEnv text` or `DotEnv stream`. Exact duplicate keys use the final upstream value. Distinct keys that collapse to the same path still fail. Never query OS values to fill missing keys.

Catch `EDotEnvParseError` before `EDotEnvException`. Map malformed input to sanitized `EConfigSourceError` with `cfSyntax`, acquisition failures to `cfIO` and byte, node or depth violations to `EConfigLimitError`. Preserve mapping, duplicate and path errors. Verify any remaining upstream exception categories against the released API before mapping them. Never infer categories from exception strings or copy snippets into diagnostics. Commit the draft only after parsing and mapping succeed. A failed layer preserves earlier values, key order, origins and default eligibility. A valid empty or fully filtered document is loaded and closes defaults.

**10c · Review the existing file path separately.** Compare old and candidate `DotEnvFile(Path, Policy, Prefix)` behavior. Prefer a single checked read followed by the same strict string conversion when compatible. Factor raw acquisition out of `ReadConfigFile` if needed, preserving the existing helper’s signature and behavior for its callers. Count bytes before stripping a BOM. The raw dotenv path must retain it for strict parsing. Keep native errors, regular-file checks, `cfOptional` skips only for confirmed absence, `cskFile`, label `DotEnv` and original key locations. Never use an unchecked handle stream or temporary file as a substitute.

Check malformed bytes, embedded NUL, double BOM and historical file-only edge cases against the released baseline. If the new parser would break existing file semantics, retain the existing preflight plus `LoadRequired` path and document its reopening limitation. Record the result, keep shared compatibility APIs and test memory loading independently.

**Gate D2.** Tasks 10a–10c have evidence on both FPC 3.2.2 targets. Pass isolated dotenv, Lazarus, combined precedence, Weather, updater and distribution tests. Verify no dependency or unit-path changes for Core or unrelated adapters. Record any documented file-path differences. This gate can close after M4 and M5 but must close before task 16.

### M4 — Export merged JSON explicitly

**11 · Serialize through public reads.** Implement `ConfigToJSON(Settings: TConfig): UTF8String` inside `adapters/json/Config.JSON.pas`. Borrow the instance, reject nil with `EConfigStateError` and return a complete compact UTF-8 root object. Use `Keys` plus `EscapeConfigKey` for literal members and `Count` plus indexed paths for arrays. Inspect `KindOf` before selecting a getter. Keep the private document private. Prefer the existing FCL JSON facilities, freeing partially built objects on failure.

| Input | JSON contract |
| --- | --- |
| Object or array | Preserve insertion and element order, nesting and empty containers |
| `cvString` or `cvText` | String, even for `001`, `true` or text supplied by the environment |
| `cvInteger` | Signed decimal with exact Int64 precision, including values above 2^53 |
| `cvFloat` | Finite, locale-independent decimal with a dot or exponent even for integral values. Recover the exact Double value. Normalize negative zero to `0.0` and retain float kind. |
| Boolean or null | Native JSON literal |

**12 · Prove fidelity.** Reparse with `JSONText` under limits sufficient for the emitted bytes. Compare values, kinds, shapes, order and escaped keys. Include Int64 endpoints, integers around 2^53, adjacent Doubles around 1, the smallest positive normal and subnormal Double, the largest finite Double, signed zeros, integral and fractional values. Compare exactly except for the zero-sign rule. Run in dot and comma locales and restore settings in `finally`. If FCL formatting loses precision, isolate numeric formatting inside the JSON adapter and retest. No silent rounding or fallback to strings.

Test an empty root, empty containers, Unicode, quotes, backslashes, control characters and escaped path punctuation. Reject invalid UTF-8 in either keys or values with a sanitized `EConfigConversionError` and no partial result. Verify success and failure leave values, order and origins intact. A round trip intentionally loses origins and `cvText` conversion privileges. The caller receives all effective values, including secrets. Never automatically write or log the payload.

**Performance check.** Keep the existing core benchmark RTL-only. Measure export separately in an optimized JSON consumer using 1,000 and 10,000 fixed-width keys with equal-size values. Take five fresh-process samples per size on the same host. Report median export time, output bytes and peak heap growth above the loaded tree. Batch repeated exports if timer resolution requires it. Require successful reparse, zero leaks and documented investigation if 10× the keys takes over 20× the time or peak growth. This is a proposed review threshold, not a CI timing cutoff. Keep public traversal unless measurements justify a separate design review.

**Gate E.** Strict reparse and checked heap runs pass. Failures do not mutate source settings. Record performance results and resolve flagged regressions. Core and other adapters still compile without JSON.

### M5 — Ship useful examples and documentation

**13 · Startup example.** Add `examples/Startup/Startup.lpr` with fluent defaults, a typed override, missing-key collection and a safe recovery message. Exercise success and missing fields without platform-specific inputs. Register it in `tests/ci/check_core.py` using the exact existing `CORE` set and expected output. Keep Basic and Deployment unchanged as compatibility examples.

**14 · Lazarus settings example.** Add a small console `.lpi` and `.lpr` under `examples/LazarusSettings/`. Depend on the Full ZIP's `config_fp_full` package. Demonstrate importing JSON from a memory stream, freeing the stream, validating required paths and exporting a non-sensitive sample. Print a safe summary. Before adding the example to the archive, build a local Full ZIP, extract it to a temporary directory and copy the example there. Link its generated `config_fp_full.lpk` in a fresh Lazarus profile, build with `lazbuild` and run headlessly. Document the IDE steps and the individual `config_fp_json` alternative. No LCL dependency or display server is needed.

**15a · Distribution.** Extend explicit archive allowlists in `tests/ci/build_dist.py` and test clean extractions in `tests/ci/check_dist.py`. Include Startup in both, LazarusSettings only in Full. Confirm `config-fp.cfg` and existing packages find the same units. Repeat the builds from fresh archives with no copied files, external parser paths or prelinked packages. Keep the compiler audit strict. Once 10a–10c land, compile and run a Full-only consumer of both dotenv factories from the extracted archive and confirm its parser sources and license match the approved pin. Core must still build with no vendor directory.

**15b · Documentation.** Update README, DocSprout home, API and adapter pages with ownership, origins, exceptions, input limits, export privacy and a format capability table. Preserve the exact parser-version and clone patterns consumed by `update_parsers.py`. Base snippets on the compiled examples and verify each excerpt in its documented context. DocSprout checks presentation and links only. Label unreleased APIs clearly and keep the current stable links until replacement assets exist. Add strict dotenv examples only after 10b. Explain the manual version requirement, prefix filtering, explicit stream cap, borrowed lifetime, EOF limitation, literal interpolation syntax, safe diagnostics and the actual file behavior selected in 10c. Keep existing released ZIP instructions distinct from preview features.

**Gate F.** A clean Windows or Linux user can follow the documented Core and Full examples from extracted directories with spaces. No sibling repositories, Git or Python are required to use the ZIPs.

### M6 — Review and release readiness

**16 · Run the complete matrix.** Require Gates A–F including D2. Recheck the final combined tree even if earlier milestones passed before the dependency update. Use the [checklist commands](todo.md) from the repository root. Compare benchmark results on the same target and compiler against the baseline. Investigate new warnings, leaks, dependency growth and material regressions. Record platform, toolchain, revision and CI links in the review. Local baseline at `858f3a9` passed all nine consumer suites on Windows x86-64 with FPC 3.2.2. This does not establish results for the proposed changes.

**17 · Prepare a maintainer handoff.** When preparing the release, make `1.2.0` the first version section in `CHANGELOG.md` so the existing tag guard and release notes agree. Document unchanged Core requirements, both new dotenv factories, the optional parser version requirement for manual builds and any remaining limitations. Keep Full primary. Review the generated notes and verify checksums and both artifacts before recommending a tag. Merging, tagging and publishing remain separate maintainer decisions.

**Gate G.** Every prerelease item has evidence. Stop for maintainer review. If a gate fails, fix it or obtain explicit approval to change scope, update the release promises and rerun affected tests. Preserve the previous release and never move an existing tag.

**18 · After a separately authorized release only.** Confirm GitHub serves both ZIPs and `SHA256SUMS` before switching versioned download links and removing preview labels. Verify the live README, DocSprout pages, release notes, downloaded hashes and extracted examples. If deployment fails, retain the last working links until corrected.

## Scope control

- Keep the existing source interface and package boundaries. Avoid reflection, new parser dependencies, a second configuration tree API and auto-discovery.
- Defer schemas, profiles, interpolation, watchers, reload, concurrent access, general serialization and secret redaction. JSON export needs an explicit caller decision.
- If a parser update lands during development, rerun its isolated, package, integration and archive tests. Keep parser upgrades in their own PRs.
- Retain default limits, case sensitivity, path grammar, text conversion, null handling and exception behavior. A change to any of these requires a separate compatibility decision.
