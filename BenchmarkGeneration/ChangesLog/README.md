# Changes to the clone detectors

What we changed or added around each detector, and where. Images show the diffs; the patches themselves are in
`tools/` and are applied by `tools/setup-wsl.sh`.

| Detector | Version | Change | Affects detection? | Files |
|---|---|---|---|---|
| NiCad | 6.2 | Custom configs: `minsize=1`, `rename=none` (T1) / `consistent` (T2) | Settings only | `tools/nicad-config/t1small.cfg`, `tools/nicad-config/t2small.cfg` |
| PMD CPD | 7.29.0 | Method-level filter on CPD's output: keep a duplication only if it covers ≥ 70% of the tokens of the smallest method on its lines | Post-processing only, tool unchanged | `src/main/rascal/Evaluate.rsc` (`readCpd`, lines 50–57; `methodTokens`) |
| Duplo | 2.3.12 | None | No | – |
| CloneWorks | 4e9f55b | None (configs `type1`, `type2systematic`) | No | – |
| Scorpio (TinyPDG) | 8f31cb6 | Source patch: method-coverage threshold, a pair is kept only if it covers ≥ `scorpio.methodCoverage` of the smaller method's PDG nodes (default 0 = upstream behaviour) | **Yes** (results are not those of the stock tool) | `tools/scorpio-method-coverage.patch` → `src/main/java/yoshikihigo/tinypdg/scorpio/CloneDetection.java` |
| Tamer | fc54257 | Source patch: input dir, threshold and output file from system properties; method id read with `File.getName()` (upstream splits on `\`, so on Linux every file was skipped); pairs written to a file. Input split into one method per file, which is Tamer's expected format | No (detection algorithm and 0.65 threshold unchanged) | `tools/tamer-portable.patch` → `sourcecode/src/main/java/org/example/main.java`, `Func.java`; splitting and reading in `Evaluate.rsc` (`splitMethods`, `readTamer`) |
| StoneDetector | de8a5eb | None to the source. Built with a portable JDK 11 (its Gradle 6.3 needs Java ≤ 14). Each run copies its `config/` and sets `MINFUNCTIONSIZE=1` (default 15 lines would skip our short methods) and `THRESHOLD` (default 0.3) | Settings only | `tools/setup-wsl.sh`; run block in `Type1Mutator.rsc` / `Type2Mutator.rsc`; reader `readStone` in `Evaluate.rsc` |

## Scorpio

![Scorpio patch](scorpio-method-coverage.svg)

## Tamer

![Tamer patch](tamer-portable.svg)

## PMD CPD (our filter, not a change to CPD)

![CPD filter](cpd-method-filter.svg)
