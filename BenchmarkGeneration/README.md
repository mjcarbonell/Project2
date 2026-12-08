# Grammar Generated, Mutated, and Injected Benchmark (GGMIB) Tool 

This tool provides a framework for specifying (1) the amount of files the user wishes to generate. Below the workflow of the framework is shown, displaying the important components as what they take in as input (either from the user or from another component) and what they output (either to a file(s) or to another component). 
## Procedure

```mermaid
flowchart TD
    U1[/"User Input: N files, M methods,<br/>genConfig(seed, maxDepth)"/]
    U2[/"User Input: genreName, nicadConfig, cpdMinTokens,<br/>scorpioMinNodes, scorpioCoverage, cloneworksSimilarity,<br/>duploMinLines (T1 only), withLayout (T2 only)"/]
    G["&lt;b&gt;Generation.rsc&lt;/b&gt;<br/>generates Gen1.java … GenN.java, each with M random methods<br/>derived from ReducedJavaGrammar,<br/>each method having a unique shape"]
    M["&lt;b&gt;Type1Mutator.rsc / Type2Mutator.rsc&lt;/b&gt;<br/>(uses Mutate.rsc)<br/> Iterates in pairs. (Gen1.java, Gen2.java)...(Gen[N-1].java, Gen[N].java). An original method is selected from the left file, is mutated into a clone of T-1/T-2, and is injected into the right file<br/>Reference Corpus #quot;ground truth#quot; is recorded in functions.csv and clones.csv"]
    D["<b>Detectors (WSL)</b><br/>NiCad · PMD CPD · CloneWorks · Scorpio<br/>Duplo (T1 only)"]
    E["&lt;b&gt;Evaluate.rsc&lt;/b&gt;<br/>parses detector output as #quot;reported#quot; variable containing candidate pairs to the ground truth #quot;truth#quot; variable<br/>Records the false negatives in #quot;missed#quot; and the false positives in #quot;extra#quot;<br/>Outputs recall and precision per CCD in results.txt"]
    F1[("CustomDataSet/default/<br/>Gen1.java … GenN.java")]
    F2[("CustomDataSet_T1 or T2/<br/>&lt;genreName&gt;/dataset/Gen1.java-GenN.java")]
    F3[("functions.csv, clones.csv<br/> Reference Corpus #quot;Ground Truth#quot;")]
    F4[("Raw detector output<br/>dataset_functions-*, cpd.xml, duplo.xml,<br/>cw.*, scorpio.tsv")]
    F5[("results.txt<br/>settings, recall, precision,<br/>missed &amp; extra pairs")]
    U1 --> G
    G --> F1
    F1 --> M
    U2 --> M
    M --> F2
    M --> F3
    F2 --> D
    M -->|"detector settings"| D
    D --> F4
    F4 --> E
    F3 --> E
    E --> F5
```

1. `Generation.rsc` writes `Gen1.java` … `GenN.java`, each holding a number of randomly generated methods. Methods with the same shape (identifiers and layout normalised) are rejected, so no two generated methods are Type-1 or identifier-renamed Type-2 clones of each other.
2. A mutator pairs the files (Gen1→Gen2, Gen3→Gen4, …), picks a method in the odd file, mutates it (Type-1: layout and comments; Type-2: identifiers, optionally layout) and injects it before the last brace of the even file. The ground truth is written in BigCloneBench format (`functions.csv`, `clones.csv`).
3. The mutator runs each detector in WSL, parses its output, and `evaluate` compares the reported pairs with the ground truth. A reported pair matches a ground-truth pair when both fragments are in the same files and their line ranges overlap.

## Requirements

| Component | Version used | Notes |
|---|---|---|
| Windows + WSL | Ubuntu 26.04 | Rascal runs on Windows; the detectors run in WSL |
| Rascal | 0.43.0 (from `pom.xml`) | Rascal VS Code extension, REPL started in this folder |
| Java (WSL) | OpenJDK 25 | For PMD, CloneWorks and Scorpio |
| TXL | FreeTXL 10.8b | Needed by NiCad and CloneWorks; download from https://www.txl.ca/ |
| NiCad | 6.2 | From https://www.txl.ca/; our configs in `tools/nicad-config/` |
| PMD CPD | 7.29.0 | |
| Duplo | 2.3.12 | Linux release binary |
| CloneWorks | git `4e9f55b` | https://github.com/jeffsvajlenko/CloneWorks |
| TinyPDG (Scorpio) | git `8f31cb6` + `tools/scorpio-method-coverage.patch` | https://github.com/YoshikiHigo/TinyPDG |

## Docker

The image contains Rascal, Java and the detectors (NiCad, CloneWorks, Tamer, StoneDetector, and PMD/Duplo/Scorpio),
built by the same `tools/setup-wsl.sh`. It runs on Linux, macOS and Windows; no WSL setup or `wslRoot` edit is needed.

1. **Get TXL and NiCad.** txl.ca has no direct download links, so download them by hand from https://www.txl.ca/ and put
   them in `tools/vendor/` (git-ignored):
   - FreeTXL for Linux 64-bit (any `*txl*.tar.gz` file name; it must contain `bin/` and `lib/`)
   - `NiCad-6.2.tar.gz`
2. **Build** (about 10 minutes the first time):
   ```bash
   docker build -t ggmib .
   ```
3. **Run** from this folder; results are written to the mounted folder (`CustomDataSet_T1/`, `CustomDataSet_T2/`):
   ```bash
   # Rascal REPL: paste the lines from "Running Experiments"
   docker run --rm -it -v "$PWD:/work" ggmib
   # or one module with command-line options (Windows PowerShell: use ${PWD})
   docker run --rm -v "$PWD:/work" ggmib Type1Mutator --genreName Shallow --injections 1
   ```
   `Generation::main(cfg = genConfig(...))` takes a Rascal value, so genres are generated from the REPL.
   Give Docker at least 6 GB of memory (StoneDetector uses 3 GB).

**VS Code Dev Containers.** With the Dev Containers extension, open this folder and choose *Reopen in Container*.
`.devcontainer/devcontainer.json` builds the same image, opens the project at `/work` and installs the Rascal
extension; start a Rascal terminal and run the experiments as below. Step 1 (tools/vendor) is still needed.

- MAKE SURE to have     "dev.containers.mountWaylandSocket": false" in preferences: open user settings JSON 

**Sharing.** Share the repository (with the Dockerfile), not a built image: Tamer has no licence, and NiCad and TXL are
distributed by txl.ca, so each user downloads and builds them from their sources.

## Setup (without Docker: Windows + WSL)

1. **Install TXL** in WSL: download FreeTXL for Linux 64-bit from https://www.txl.ca/, unpack it and run its `InstallTxl` script. Check with `txl -V`.
2. **Download NiCad 6.2** from https://www.txl.ca/ and put `NiCad-6.2.tar.gz` in your WSL home folder.
3. **Install the detectors** from this folder, in WSL:
   ```bash
   bash tools/setup-wsl.sh
   ```
   It builds NiCad, installs our `t1small`/`t2small` configs, downloads PMD and Duplo, builds CloneWorks, and clones, patches and builds TinyPDG. Everything goes into `~`, where the mutators expect it.
4. **Point Rascal at the repo from WSL.** In `src/main/rascal/Evaluate.rsc`, set `wslRoot` to this folder's WSL path, for example:
   ```rascal
   public str wslRoot = "/mnt/j/CloneBenchmarks/BenchmarkGeneration";
   ```
### Generator
All options in one call (leave out any you want at its default):
```rascal
Generation::main(
    files   = 100,                 // default 100
    methods = 3,                   // default 3, per file
    cfg     = genConfig(
        seed        = 42,          
        maxDepth    = 10,
        rules       = (
            "if":  rule(weight = 4, maxUses = 2),  // favoured, at most 2 per method
            "mul": rule(weight = 2),
            "NumType.FloatType": rule(veto = true) // no float or double
        ),
        forcedOrder = ["exprStm", "if"],  // default [] (none)
        forcedBoost = 10,
        debug       = false
    )
);
Type1Mutator::main(genreName = "IfSteered");
```

Generation overwrites `CustomDataSet/default/`, so run the mutators before generating the next genre.

### Mutators

Each run writes to `CustomDataSet_T1/<genreName>/` or `CustomDataSet_T2/<genreName>/`. An existing folder with the same genreName will be deleted.

All options in one call (leave out any you want at its default):

```rascal
Type1Mutator::main(
    genreName            = "NestedIf",
    nicadConfig          = "t1small",  // NiCad
    cpdMinTokens         = 10,         // PMD CPD
    duploMinLines        = 1,          // Duplo (Type-1 only)
    cloneworksSimilarity = 1.0,        // CloneWorks
    scorpioMinNodes      = 1,          // Scorpio
    scorpioCoverage      = 0.5         // Scorpio
);
```

For `Type2Mutator::main`, drop `duploMinLines`, use `nicadConfig = "t2small"`, and set `withLayout` = True if you want the to do a type 2 clone that also has type 1 characters (e.g. type 1 comments and layout changes). 

## Detector settings

Values shown are the defaults. **Arguments** can be passed to the mutator's `main` as shown previosuly. **Hardcoded** settings can only be changed by editing the file directly.

| Detector (technique) | Setting | Type-1 | Type-2 | How to change |
|---|---|---|---|---|
| NiCad 6.2 (text, normalisation) | config | `t1small`: `minsize=1`, `rename=none` | `t2small`: `minsize=1`, `rename=consistent` | argument `nicadConfig` |
| PMD CPD (token) | `--minimum-tokens` | 10 | 10 | argument `cpdMinTokens` |
| | `--ignore-identifiers` | off | on | hardcoded: CPD command in the mutator |
| | method-level filter (share of the smallest method's tokens) | ≥ 70% | ≥ 70% | hardcoded: `readCpd` in `Evaluate.rsc` |
| Duplo (text, line-based) | `-ml` minimum lines | 1 | not run | argument `duploMinLines` |
| CloneWorks (token) | `-s` similarity | 1.0 | 1.0 | argument `cloneworksSimilarity` |
| | `-c` config | `type1` | `type2systematic` | hardcoded: CloneWorks command in the mutator |
| | `-mil` minimum lines | 1 | 1 | hardcoded: CloneWorks command in the mutator |
| Scorpio (PDG graph) | `-s` minimum nodes | 1 | 1 | argument `scorpioMinNodes` |
| | method coverage | 0.5 | 0.5 | argument `scorpioCoverage` |

`withLayout` (Type-2 only, default `true`) is an argument that changes the injected clones rather than a detector.

**Scorpio patch.**
We added **one extra rule** to Scorpio's code for deciding whether a match counts as a clone.

Scorpio turns each method into a graph (nodes are roughly statements and conditions, edges are dependencies between them) and looks for parts that two graphs share.

- **Before:** a match counted if the shared part had at least `-s` nodes. Two different methods that happened to share a few nodes were reported, giving 21,973 pairs when only 50 were real.
- **After:** the shared part must also be a large enough fraction of the smaller method. That fraction is the coverage.

For example, with coverage 0.5 and a smaller method of 8 nodes:

|Shared nodes|Reported?|
|---|---|
|2|no|
|4 or more|yes|

The mutators use 0.7 Setting it to 0 gives the original Scorpio behaviour. It's a trade-off: higher values remove more false matches but also miss more real clones.

| coverage | reported | recall | precision |
|---|---|---|---|
| 0.3 | 1,929 | 100% | 2% |
| 0.4 | 214 | 96% | 22% |
| 0.5 | 46 | 76% | 82% |
| 0.6 | 23 | 46% | 100% |
| 0.7 | 11 | 22% | 100% |
This was done in by editing one existing Scorpio file which was saved below: 

| What                          | Where                                                                     |
| ----------------------------- | ------------------------------------------------------------------------- |
| Edited source file            | `~/TinyPDG/src/main/java/yoshikihigo/tinypdg/scorpio/CloneDetection.java` |
| Patch to apply to source file | tools/scorpio-method-coverage.patch                                       |
Running tools/setup_tools.sh will apply this change. 

**NiCad configs.** `nicadConfig` names a `.cfg` file (default `t1small` or `t2small`) can be configured via `tools/setup-wsl.sh`)

They're located below: 

| Location                                                           | Role                   |
| ------------------------------------------------------------------ | ---------------------- |
| `/home/code-dev/NiCad-6.2/config/t1small.cfg`, `t2small.cfg` (WSL) | The copies NiCad reads |
## Running Experiments 
Below are the sample experiments that we found interesting, but more combinations of configurations can be specified: 
```
// 1. DeepNestedIf: long if chains
Generation::main(files = 160, cfg = genConfig(seed = 42, maxDepth = 15, rules = ("if": rule(weight = 6))));
Type1Mutator::main(genreName = "DeepNestedIf", injections = 2);
Type2Mutator::main(genreName = "DeepNestedIf", injections = 2);
// 2. Shallow: very small trees
Generation::main(files = 160, cfg = genConfig(seed = 42, maxDepth = 3));
Type1Mutator::main(genreName = "Shallow", injections = 3);
Type2Mutator::main(genreName = "Shallow", injections = 3);
// 3. NoDecl: statements only, no local variables
Generation::main(files = 160, cfg = genConfig(seed = 42, maxDepth = 10,
rules = ("BlockStm.LocalVarDecStm": rule(veto = true))));
Type1Mutator::main(genreName = "NoDecl", injections = 3);
Type2Mutator::main(genreName = "NoDecl", injections = 3);
// 4. CompoundAssign: only +=, -=, *= among assignments
Generation::main(files = 160, cfg = genConfig(seed = 42, maxDepth = 10,
rules = ("StmExpr.Assign": rule(weight = 6), "assign": rule(veto = true))));
Type1Mutator::main(genreName = "CompoundAssign", injections = 3);
Type2Mutator::main(genreName = "CompoundAssign", injections = 3);
// 5. IncrDecrOrdered: only ++ and --, with ++x before x--
Generation::main(files = 160, cfg = genConfig(seed = 42, maxDepth = 10,
rules = ("StmExpr.Assign": rule(veto = true)),
forcedOrder = ["preIncr", "postDecr"]));
Type1Mutator::main(genreName = "IncrDecrOrdered", injections = 3);
Type2Mutator::main(genreName = "IncrDecrOrdered", injections = 3);
// 6. EqualityOnly: if conditions use only == and !=
Generation::main(files = 160, cfg = genConfig(seed = 42, maxDepth = 10,
rules = ("if": rule(weight = 4), "lt": rule(veto = true), "gt": rule(veto = true),
"ltEq": rule(veto = true), "gtEq": rule(veto = true))));
Type1Mutator::main(genreName = "EqualityOnly", injections = 3);
Type2Mutator::main(genreName = "EqualityOnly", injections = 3);
// 7. BooleanDecls: many declarations, boolean is the only type
Generation::main(files = 160, cfg = genConfig(seed = 42, maxDepth = 10,
rules = ("PrimType.NumType": rule(veto = true),
"BlockStm.LocalVarDecStm": rule(weight = 4))));
Type1Mutator::main(genreName = "BooleanDecls", injections = 3);
Type2Mutator::main(genreName = "BooleanDecls", injections = 3);
// 8. FewIfsLongExpr: one if at most, more multiplication
Generation::main(files = 160, cfg = genConfig(seed = 42, maxDepth = 10,
rules = ("if": rule(maxUses = 1), "mul": rule(weight = 2)),
forcedOrder = ["if"]));
Type1Mutator::main(genreName = "FewIfsLongExpr", injections = 3);
Type2Mutator::main(genreName = "FewIfsLongExpr", injections = 3);
```
## Experiment log

Sample Experiment results are shown below. (using the configuration shown in "Running Experiments")

| Run                                  | Mutator | Genre        | Precision | Recall |
| ------------------------------------ | ------- | ------------ | --------- | ------ |
| `CustomDataSet_T1/UnsteeredBaseline` | Type-1  | DeepNestedIf |           |        |
| `CustomDataSet_T2/NewDataset`        | Type-2  |              |           |        |

## Checking Progress 
Running the mutators can take quite a while, especially because they also run the CCDs... To check progress you can run 
```powershell
Get-ChildItem j:\CloneBenchmarks\BenchmarkGeneration\CustomDataSet_T2\DeepNestedIf | Sort-Object LastWriteTime | Select-Object -Last 3 Name, LastWriteTime
```
 
 to view the lastWriteTime. 
## Known limitations

- **Duplo reports a wrong line number** in one file of a clone pair when the matching lines sit at different positions in the two files, so its recall is underestimated. Minimal example: `A.java` line 3 and `B.java` line 5 are identical, and Duplo reports `A.java(5) ↔ B.java(5)`.
