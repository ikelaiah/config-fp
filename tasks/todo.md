# config-fp v1.2.0 implementation checklist

[Implementation plan](plan.md) · Released · API baseline `v1.1.0` · Automation baseline `858f3a9`

Tick a task after its acceptance criteria and verification pass. Put evidence in the review, including the revision, target, command and outcome. All boxes refer to v1.2.0 work. The existing Windows baseline is recorded separately in the plan.

## Assertion counts

Before changing a suite, record its total. Keep all prior assertions and increase each exact total by the number of additional checks executed. Reconcile any drift from `858f3a9` before proceeding. Never relax a count check to make a run pass.

| Suite | Starting checks |
| --- | --- |
| CoreSmoke / LayerSmoke / FileSmoke | 60 / 146 / 15 |
| DeploymentSmoke standalone / child | 51 / 61 |
| CustomSourceTest / Layered | 30 / 22 |
| JSONSmoke / INISmoke / TOMLSmoke | 34 / 20 / 21 |
| YAMLSmoke / DotEnvSmoke | 31 / 18 |

Check `Finish(N)` and `Checks <> N` in Pascal. If the deployment child changes, synchronize `PASS: 61 checks` in `tests/ci/check_core.py`. Verify affected counts in checked and optimized runs.

## M0 — Compatibility baseline

- [x] **01 · Capture compatibility fixtures** (small, no prerequisite). Use `v1.1.0` for public signatures and unchanged Basic, Deployment, Weather and external-source consumers. Confirm coverage of v1.0.0 callers. Compare the tagged `tests/ci/check_files.py` pins and CI checkout hashes with `tests/ci/parsers.json` at `858f3a9`. Record differences, counts and results from C1–C3. Keep the fixtures available offline.
- [x] **02 · Check API feasibility** (small, after 01). Use `tests/rtl/CoreSmoke.lpr` and `tests/adapters/json/JSONSmoke.lpr` to exercise proposed calls on 3.2.2. Verify literal overload resolution, chaining after `AddSource`, empty arrays, UTF-8 and exception cleanup. Use a temporary FCL probe to test the numeric cases in 12 with the existing strict reader in both locales. Record formatting versus reading failures and decide how to preserve precision. Remove the probe. Run C1 and C2 as each feature lands.
- [x] **Gate A** — Baseline results are recorded, original consumers remain unchanged, and there is a tested strategy for overloads and numeric fidelity on FPC 3.2.2.

## M1 — Fluent startup and validation

- [x] **03 · Chain writes** (medium, after 02). In `src/Config.pas` and `tests/rtl/{CoreSmoke,LayerSmoke}.lpr` test all four types per method, returned object identity, first-default wins, skip versus empty load, explicit override and a failing middle step. Assign the instance before chaining. Confirm later writes and loads never run, earlier values and origins survive, and `finally` frees the instance on failure. Compile unchanged procedural callers. Run C1.
- [x] **04 · Collect missing keys** (small, after 02). Update `src/Config.pas` and CoreSmoke. Test empty input, missing, null, repeated requests, indexed keys, empty string, false, zero, malformed paths and scalar parents. Compare `RequireKeys` exception type and ordered `Paths` with `MissingKeys`. Modify the returned list and repeat the call. Confirm no change to values, order, origins or default eligibility. Run C1.
- [x] **05 · Document troubleshooting** (small, after 04). Update `docs/API.md` with safe guidance for state, path, missing, null, type, conversion, limit, syntax and I/O errors. Distinguish conversion before type and show separate state causes. Defer `ConfigErrorHint`. Run C1 and C2 with secret markers to verify built-in diagnostics and sample output preserve existing behavior without leaking values.
- [x] **Gate B** — Original four-unit core, no FCL in restricted builds, FCL negative control still effective, no leaks or new compiler warnings. Rebuild the unchanged custom source.

## M2 — Shared bounded byte handling

- [x] **06 · Bound the byte reader** (medium, after 02). Update `sources/shared/Config.Files.pas` and `tests/rtl/FileCases.pas` and `tests/rtl/FileSmoke.lpr`. Test empty input, nonzero cursor, short positive reads, zero at EOF, non-seekable streams, BOM and malformed UTF-8. Check nil → `EConfigStateError`, nonpositive cap or overflow → `EConfigLimitError`, negative reads or I/O exceptions → sanitized `cfIO`. Run C2 for `files`.
- [x] **Gate C** — Check exact fit and one extra byte, including the BOM. Count reads to verify at most one probe byte. Try a tiny stream with a `High(Int64)` cap. Confirm bounded incremental allocation, safe arithmetic, no `Size` or `Position` queries, no seek and no close on any path. Pass C1 and the isolated files suite without extra dependencies. Document zero-as-EOF and the FPC 3.2.2 handle-stream limitation. Test only observable errors as failures.

## M3 — Memory adapters

- [x] **07 · JSON text and stream** (medium, after Gate C). Update `adapters/json/Config.JSON.pas`, `tests/adapters/AdapterCases.pas` and JSONSmoke. Check file parity, strict numeric syntax, duplicate keys, object roots, arrays, null, invalid escapes, depth and node limits. Keep a private working buffer for in-place normalization. Repeat escaped Unicode and surrogate-pair loads, compare the original bytes and retry after a limit failure. Run C2.
- [x] **08 · INI text and stream** (small, after 07). Update `adapters/ini/Config.INI.pas` and INISmoke. Verify sections, text conversion, duplicates and malformed lines retain file behavior. Run C2 for `ini`.
- [x] **09 · TOML text and stream** (small, after 07). Update `adapters/toml/Config.TOML.pas` and TOMLSmoke. Verify quoted keys, temporal values, table arrays, non-finite rejection and syntax errors. Run C2 for `toml`.
- [x] **10 · YAML text and stream** (small, after 07). Update `adapters/yaml/Config.YAML.pas` and YAMLSmoke. Verify aliases, cycles, duplicate keys, multiple documents, unsupported tags and collection limits. Run C2 for `yaml`.
- [x] **Gate D** — For INI, JSON, TOML and YAML, change the caller's text or free the stream after factory creation. Load twice, reject a smaller target limit, then succeed again. Verify BOM accounting, fixed `cskCustom` labels, file parity, atomic rollback and no implicit skips. Run C3 including existing strict dotenv file tests. M4 and M5 can proceed while D2 waits.

### Strict dotenv dependency and integration

- [x] **10a · Verify the released parser** (after stable dotenv-fp v1.4.0 or a reviewed compatible successor). Keep 1.3.0 until publication. Review the updater's separate dependency PR, tag commit, license, Lazarus package, documentation and both FPC 3.2.2 CI targets. Wait for maintainer merge. Sync the approved `tests/ci/parsers.json` pin and clean parser checkout. Do not use a prerelease, permissive fallback or unmerged branch.
- [x] Compile a small consumer against both released strict methods. Verify real signatures, byte ceilings, UTF-8 and BOM behavior, duplicate handling and exception categories. Compare equivalent complete input through the string and stream methods. Report discrepancies before changing the adapter.
- [x] **10b · Implement the two strict factories** (after 10a and Gate C). In `adapters/dotenv/Config.DotEnv.pas` add `DotEnvText(Data, Prefix)` and `DotEnvStream(Input, MaxBytes, Prefix)` as specified in the plan. Default the prefix to empty. Take immutable snapshots, require an explicit stream cap, enforce target and parser limits at load time and pass original bytes to `LoadFromStringStrict`. Use a fresh parser per load. Never parse twice, reopen a stream or apply dotenv-fp's default stream cap to an existing snapshot.
- [x] Extend `tests/adapters/dotenv/DotEnvSmoke.lpr` and shared cases. Preserve the original 18 checks and adjust the exact count. Reuse the Gate D matrix. Exercise caller mutation, immediate stream disposal, short reads, failed probes, exact and excess bytes including BOM, malformed UTF-8, duplicate BOM, embedded NUL, Unicode and repeated failure then success. Check syntax, I/O and limit errors separately.
- [x] Test both factories with and without `APP_`. Keep upstream prefix empty, override enabled, interpolation and verbose output disabled. Verify case-insensitive filtering, `APP_DB__PORT` → `db.port`, `cvText`, typed reads, empty values, literal references and OS independence. Cover exact duplicates, normalized collisions, invalid segments, a malformed line outside the prefix and depth and node limits.
- [x] Confirm `cskCustom`, labels `DotEnv text` and `DotEnv stream` and original key locations. Check secret markers stay out of diagnostics. Test rollback after a valid overwrite followed by a syntax or mapping failure. Verify values, ordering, origins and default eligibility. Empty and fully filtered valid documents must close defaults.
- [x] **10c · Verify file compatibility** (after 10b). Rebuild unchanged `DotEnvFile` consumers. Compare existing and proposed single-read paths on valid input, malformed bytes, NUL, duplicate BOM, missing optional and required files, access failures and directories. Check original file origin, key location, limits, native codes and prefix behavior. Use checked raw bytes with one BOM owner only if behavior is compatible. Otherwise keep the existing strict file path and document the preflight limitation. Preserve the existing shared helper contracts.
- [x] **Gate D2** — Run C1–C5 with the merged pin, including isolated `dotenv`, combined layering in `tests/integration/Layered.lpr`, Weather, Lazarus and both ZIPs on Windows and Linux. Verify precedence from defaults through dotenv, environment and CLI. Recheck Core without vendor sources. Keep D2 open until results are recorded. A scope change needs explicit maintainer approval.

## M4 — JSON export

- [x] **11 · Write the effective tree** (small, after Gate D). In `adapters/json/Config.JSON.pas` and JSONSmoke verify empty root, multiple merged layers, nested arrays and objects, key order, null, escaped dots, brackets, backslashes and type mapping. Check nil handling. Run C2.
- [x] **12 · Check fidelity and safety** (medium, after 11). Extend JSONSmoke and `tests/integration/Layered.lpr`. Reparse under sufficient limits in dot and comma locales. Restore the locale after each test. Check signed Int64 extremes, integers around 2^53, adjacent Doubles near 1, smallest positive normal and subnormal, largest finite Double, fractional and integral doubles. Require exact recovery, preserving float kind and normalizing negative zero to `0.0`.
- [x] **Encoding and privacy for task 12.** Test escaped keys, Unicode and controls. Reject invalid UTF-8 in keys and values with sanitized `EConfigConversionError`. Check quoted `cvText` becomes a string, provenance stays out of JSON and settings, order and origins survive success and failure. Keep secret markers out of logs and exceptions. Run C2 and C3.
- [x] **Gate E** — Strict reparse and checked heap runs pass. Use a separate optimized JSON consumer for five fresh processes each at 1,000 and 10,000 equal-width keys with equal-size values. Record median export time, output bytes and peak heap growth above the loaded tree. Investigate ratios over 20× before accepting. Keep timing advisory. Recheck C1 for isolation.

## M5 — Examples and distribution

- [x] **13 · Startup example** (small, after Gates B and E). Add `examples/Startup/Startup.lpr` and register the consumer and expected output in `tests/ci/check_core.py`. Exercise both validation outcomes. Pass C1 with `-Fusrc` alone for project units.
- [x] **14 · Lazarus example** (small, after Gates B and E). Add `examples/LazarusSettings/LazarusSettings.lpi` and its `.lpr`. Build a local Full ZIP with the first command in C4. Extract it, copy in the project, link `config_fp_full.lpk` in a new Lazarus profile and build with `lazbuild`. Free the stream before loading. Verify the headless run prints a safe summary.
- [x] **15a · Package examples** (small, after 13–14). Update `tests/ci/build_dist.py` and `tests/ci/check_dist.py`. Check both archives include Startup, only Full includes LazarusSettings, and neither contains generated units, IDE state or test output. Run both examples from fresh extractions with spaces in their paths, without copying examples or reusing profiles. Verify Core compiles without adapters or vendor sources. Run C4.
- [x] After 10b, include a Full-only smoke consumer for both strict factories and check the bundled parser and license against the approved pin. Run C4 again after 10c.
- [x] **15b · Update guides** (medium, after 15a). Edit `README.md`, `docs/index.md`, `docs/API.md` and `docs/Adapters.md`. Derive snippets from compiled examples and verify them in context. Keep stable links working, mark preview APIs and confirm the weekly updater still recognizes the parser rows and clone commands. Check dependency requirements, PowerShell quoting, stream ownership, dotenv limits, provenance and privacy warnings. Run C5.
- [x] After 10c, add tested dotenv text and stream examples. Document the manual parser upgrade, prefix, ownership, EOF behavior, required stream cap and verified file behavior. Check the published v1.1.0 instructions still work. Rerun C5.
- [x] **Gate F** — Follow both guides using only fresh ZIPs. Verify Full remains primary, existing parser update tests still locate their edit targets and old examples still work.
- [x] Repeat Gate F after integrating the approved dotenv update.

## M6 — Release readiness

- [x] **16 · Verify the release candidate** (after Gates A–F, including D2). Run C1–C5, the unchanged v1.1.0 callers and the complete Windows and Linux matrix. Compare results with 01. Check all expected assertion totals including runner literals. Investigate every new warning, leak, unexpected compiled unit or performance regression. Record any unverified environment.
- [x] **17 · Prepare notes** (after 16). Review `CHANGELOG.md`, `.github/workflows/ci.yml` and generated `build/dist/notes.md`. Call out the strict dotenv dependency for manual installs and unchanged Core requirements. Once the first changelog entry is 1.2.0, run `python -B tests/ci/build_dist.py --deps .. --tag v1.2.0` with the correct checkout parent, then rerun `python -B tests/ci/check_dist.py`. Verify the previous version fails the tag guard.
- [x] **Gate G** — Attach evidence for A–F including D2 and the tag guard. Confirm Full remains primary, download links work for the published version and no new automatic merge, tag or release step was added. Stop for maintainer review.

## After a separately authorized release

- [x] **18 · Verify publication** (only after Gate G and maintainer release). Confirm both ZIPs and `SHA256SUMS` are available, then switch versioned links and remove preview labels. Check live README and DocSprout links, release notes and public download hashes. Rebuild the examples from the actual downloads. Keep the previous working links if publication is incomplete.

## Independent milestone verification

Checked items cover the independent work on Windows x86-64 with FPC 3.2.2 and Lazarus 4.8 through `f46b4d7` and the accompanying preview guides. See the implementation PR for Windows and Linux Actions results. The integrated results below supersede these initial counts.

- C1–C3 passed in checked and optimized test modes with unchanged v1.1.0 examples and external source. The three parser hashes match the v1.1.0 runner. All eight individual Lazarus packages passed. The four core units still build with RTL alone.
- CoreSmoke 67, LayerSmoke 149, FileSmoke 27, DeploymentSmoke child 61, CustomSourceTest 30, Layered 23, JSONSmoke 100, INISmoke 43, TOMLSmoke 38, YAMLSmoke 68, DotEnvSmoke 18.
- The numeric probe and export tests preserved the target Doubles in both locales. Five optimized processes per size gave median export times of 4.93 ms and 43.10 ms for 1,000 and 10,000 keys, producing 19,001 and 190,001 bytes with peak growth of 39,584 and 386,720 bytes respectively.
- C4 passed for fresh Full and Core extractions in paths with spaces. C5 passed with six updater tests and four rendered pages, zero audit errors or warnings. Stable download links remain on v1.1.0.

## Integrated prerelease verification

[PR #5](https://github.com/ikelaiah/config-fp/pull/5) at `16e995e` passed [all 19 release checks](https://github.com/ikelaiah/config-fp/actions/runs/53281378559) on Windows and Ubuntu 24.04 with FPC 3.2.2 x86-64. The tag-only publication job was skipped.

- **10a–10c and D2.** [PR #4](https://github.com/ikelaiah/config-fp/pull/4) pinned the MIT-licensed dotenv-fp v1.4.0 at `b2a0f4e`. A Windows probe confirmed identical UTF-8, BOM, duplicate and malformed-input behavior for both strict methods. The stream method rejected a one-byte-short limit. Source review confirmed the ceiling of `High(Integer) - 2`. The legacy file path accepted an embedded NUL rejected by both strict loaders. Retain preflight and reopening for file compatibility.
- **C1–C3.** All nine suites and eight individual Lazarus packages passed. DotEnvSmoke now runs 68 checks and Layered runs 28. The other totals above are unchanged. The original Basic, Deployment, Weather and external-source consumers are unchanged from v1.1.0. The core still builds with the RTL alone. Windows 10,000-key medians were 27.517 ms load, 13.082 ms merge and 20.850 ms reads, with unchanged peak byte counts.
- **C4 and F.** Built both ZIPs with `--tag v1.2.0`, checked SHA-256 and ran freshly extracted consumers. Full exercised both strict factories using FPC and Lazarus. Source, license and Lazarus package files matched approved parser checkouts. Core excluded parsers and adapters.
- **C5 and G.** Six updater tests passed. DocSprout checked, audited and built four pages without audit errors or warnings. The strict example compiled and ran without leaks on Windows. The published v1.1.0 ZIP and checksum links returned HTTP 200. Reviewed the generated notes and tag-only publication workflow. The guard rejected `--tag v1.1.0`. [PR #6](https://github.com/ikelaiah/config-fp/pull/6) subsequently upgraded the bundled parser to dotenv-fp v1.9.0. [Release CI](https://github.com/ikelaiah/config-fp/actions/runs/53292353834) passed on Windows and Linux at `38f198e`.

## Publication

The [v1.2.0 release](https://github.com/ikelaiah/config-fp/releases/tag/v1.2.0) includes both ZIPs and SHA256SUMS. Downloaded both archives, verified the published hashes and release notes, compared bundled sources and licenses with the approved pins, and rebuilt and ran the extracted consumers on Windows with FPC 3.2.2. The release links in README and DocSprout now target these assets.

## Verification commands

Run from the repository root. Use an empty build output area for each verification. Replace `DEPS` with the parent directory containing clean pinned `toml-fp`, `yaml-fp` and `dotenv-fp` Git checkouts. See [the adapter guide](../docs/Adapters.md) for checkout instructions. The examples below assume these repositories are siblings of config-fp.

### C1 — RTL and process sources

```sh
fpc -iV
fpc -iTP
fpc -iTO
python -B tests/ci/check_core.py
```

Require FPC 3.2.2, x86-64 and the intended OS. Keep checked and optimized runs, restricted paths, the standalone Basic build and heap checks.

### C2 — Focused file and adapter tests

```sh
python -B tests/ci/check_files.py --suite files
python -B tests/ci/check_files.py --suite json
```

Replace `json` with `ini`, `toml`, `yaml` or `dotenv` as needed. Add `--deps DEPS` for a different checkout parent. Run each adapter without unrelated parser paths.

After 10a, run the following from the project root with the approved parser checkouts. Use the actual dependency parent instead of `..` if needed.

```sh
python -B tests/ci/check_files.py --suite dotenv --deps ..
python -B tests/ci/check_packages.py --suite dotenv --deps ..
python -B tests/ci/check_files.py --suite combined --deps ..
```

### C3 — Integration and packages

```sh
python -B tests/ci/check_files.py --deps ..
lazbuild --version
python -B tests/ci/check_packages.py --deps ..
python -B tests/benchmarks/run.py
```

The file runner includes the combined suite. Check Lazarus 4.8 on Windows and 3.0 on Ubuntu 24.04 in CI. Keep local verification on Windows and Linux verification in CI.

### C4 — Clean distributions

```sh
python -B tests/ci/build_dist.py --deps ..
python -B tests/ci/check_dist.py --deps ..
```

Inspect `build/dist/SHA256SUMS`, Full and Core inventories, parser licenses and compiled outputs. Check both platforms consume the same Actions artifact.

### C5 — Documentation and updater

```sh
python -B tests/ci/test_update_parsers.py
python -B -m docsprout check
python -B -m docsprout audit
python -B -m docsprout build --release latest
```

Use the DocSprout version pinned by the Pages workflow. Inspect rendered text and links separately. An offline audit cannot establish that public downloads work.
