module Type2Mutator
import ParseTree;
import IO;
import Set;
import Map;
import String;
import util::Math;
import util::ShellExec;
import Evaluate;
import Mutate;
import lang::java::\syntax::Java15;

// Type-2: syntactically identical, except for identifier names, literal values, white space, layout and comments.
// The generator makes no literals, so only identifiers are renamed. Types (boolean, int, ...) are keywords, not Ids, so they stay.

// A random 3-letter lowercase name, like the generator's names
str randomName() {
    str s = ""; // three letter identifier/word. 
    for (_ <- [0..3]){
        s += stringChar(97 + arbInt(26)); // 97 = 'a'
    }
    return s;
}

// A name not in taken that parses as an Id (so it is not a keyword like "int" or "for")
set[str] keywords = {"for", "int", "new", "try"};
str freshName(set[str] taken) {
    while (true) {
        str s = randomName();
        // New methodName is guranteed to not be in file B and not in keywords... 
        // could be the same name from earleir files but that does not matter since we ensure that the actual sequence of grammar is different. 
        if (s notin taken && s notin keywords) { 
            return s;
        }
    }
}
// Consistent renaming: every occurrence of the same identifier gets the same new name
tuple[Tree tree, map[str, str] ren] renameIds(MethodDec m, set[str] taken) {
    map[str, str] ren = (); // A dictionary of old identifiers and their new identifiers that are guranteed to be unique in file b and not in keywords. 
    Tree t = visit (m) { // go through the methodDeclation the original file A method. 
        case Id i: { // for every identifier i
            str old = "<i>"; // get the identifier in string form, namely i  
            if (old notin ren){ // if old string is not in the renamed dictionary... 
                ren[old] = freshName(taken + range(ren)); // then we assign that old identifier a new fresh name. Must not be in taken OR 
                // the values of the previous fresh names. Range(ren) yeilds the set of values of ren. 
            }
            // Insert https://www.rascal-mpl.org/docs/Rascal/Statements/Insert/
            insert parse(#Id, ren[old]); // Replace this Id node with a new Id node (parsed by the Id rule) spelled as the fresh name
        }
    };
    return <t, ren>;
}

// One injection = one Type-2 reference pair. out is the run folder (CustomDataSet_T2/<genreName>/)
// earlier: ids of the mutants of this original already injected into b (injections > 1); the new mutant is a clone of each
void injectT2(loc src, loc out, str a, str name, str b, int idA, int idB, bool withLayout, list[int] earlier = []) {
    Tree cuA = parse(#start[CompilationUnit], src + a, allowAmbiguity=true); // Compilation unit of file A.
    MethodDec m = findMethod(cuA, name);
    loc dst = out + "dataset/";
    // b already holds earlier mutants when injections > 1, so read the copy in dst, not the clean one in src
    loc bIn = exists(dst + b) ? dst + b : src + b;
    // names already used in file B (including earlier mutants): the mutant must not collide with them
    set[str] taken = {"<i>" | /Id i := parse(#start[CompilationUnit], bIn, allowAmbiguity=true)};
    <mutated, ren> = renameIds(m, taken); // 
    if (withLayout) {
        mutated = visit (mutated) {
            case Tree t => mutateLayout(t) when isLayout(t)
        };
    }
    str mutant = unparse(mutated);
    int s1 = m.src.begin.line;
    int e1 = m.src.end.line;
    tuple[str text, int s, int e] r = injectBeforeLastBrace(readFile(bIn), mutant);
    writeFile(dst + a, readFile(src + a));
    writeFile(dst + b, r.text);
    if (earlier == []) appendToFile(out + "functions.csv", "<a>,default,<s1>,<e1>,<idA>,0,custom,0,FALSE\n"); // the original is registered once
    appendToFile(out + "functions.csv", "<b>,default,<r.s>,<r.e>,<idB>,0,custom,0,FALSE\n");
    // syntactic type 2; similarity is 1.0 after Type-2 normalisation (identifiers and layout normalised)
    appendToFile(out + "clones.csv", "<idA>,<idB>,0,original-mutant,2,1.0,1.0,0,0,0,0,0,0,0,0,FALSE\n");
    // mutants of the same original are also Type-2 clones of each other (consistently renamed differently)
    for (int mid <- earlier) appendToFile(out + "clones.csv", "<mid>,<idB>,0,mutant-mutant,2,1.0,1.0,0,0,0,0,0,0,0,0,FALSE\n");
    println("injected <name> from <a> (<s1>-<e1>) into <b> (<r.s>-<r.e>), renamed <ren>");
}

void main(str genreName = "UnsteeredBaseline", int cpdMinTokens = 10, bool withLayout = false, int scorpioMinNodes = 1, real scorpioCoverage = 0.7, real cloneworksSimilarity = 1.0, str nicadConfig = "t2small", real tamerThreshold = 0.99, real stoneThreshold = 0.01, int stoneMinLines = 1, int injections = 1) {
    loc src = |cwd:///CustomDataSet/default/|;
    loc run = |cwd:///CustomDataSet_T2/| + "<genreName>/";
    // Clean previous run with the same name: the whole run folder
    if (exists(run)) remove(run, recursive=true);
    writeFile(run + "functions.csv", "NAME,TYPE,STARTLINE,ENDLINE,ID,NORMALIZED_SIZE,PROJECT,TOKENS,INTERNAL\n");
    writeFile(run + "clones.csv", "FUNCTION_ID_ONE,FUNCTION_ID_TWO,FUNCTIONALITY_ID,TYPE,SYNTACTIC_TYPE,SIMILARITY_LINE,SIMILARITY_TOKEN,MIN_SIZE,MAX_SIZE,MIN_PRETTY_SIZE,MAX_PRETTY_SIZE,MIN_JUDGES,MIN_CONFIDENCE,MIN_TOKENS,MAX_TOKENS,INTERNAL\n");

    // Pairs Gen1->Gen2, Gen3->Gen4, ...: a random method from the odd file is mutated into the even file
    int files = size([f | f <- listEntries(src), /^Gen[0-9]+\.java$/ := f]);
    // injections > 1: the same original is mutated again and each mutant goes into the even file
    int nextId = 1;
    for (i <- [1..files/2 + 1]) {
        str fileA = "Gen<2*i - 1>.java";
        str fileB = "Gen<2*i>.java";
        str methodA = pickMethodAtRandom(src + fileA);
        int idA = nextId;
        list[int] mutants = [];
        for (_ <- [0..injections]) {
            nextId += 1;
            injectT2(src, run, fileA, methodA, fileB, idA, nextId, withLayout, earlier = mutants);
            mutants += [nextId];
        }
        nextId += 1;
    }
    str wsl = wslRoot + "/CustomDataSet_T2/<genreName>";
    // NiCad Type-2 config with consistent renaming and minsize=1 (t2small)
    println(exec("wsl", args=["bash", "-lc", "cd ~/NiCad-6.2 && ./nicad6 functions java <wsl>/dataset <nicadConfig>"]));
    list[Pair] ps = readNicad(nicadXml(run));
    // CPD: --ignore-identifiers, otherwise renamed code counts as different
    // println(exec("wsl", args=["bash", "-lc", "~/pmd/bin/pmd cpd --language java --minimum-tokens <cpdMinTokens> --ignore-identifiers --dir <wsl>/dataset --format xml --no-fail-on-violation \> <wsl>/cpd.xml 2\>/dev/null"]));
    // list[Pair] cp = readCpd(run + "cpd.xml");
    // No Duplo here: it matches lines as text and cannot detect renamed identifiers (Type-1 only).

    // [CloneWorks] TOKEN based (normalised fragments). cwbuild extracts every function with the "type2systematic"
    // config (consistent renaming, literals abstracted); cwdetect reports pairs at 100% similarity. -mil 1: one-line
    // methods count; -ps: one term per fragment, so sorting can be skipped. Must run from its install dir.
    println(exec("wsl", args=["bash", "-lc", "cd ~/CloneWorks && ./cwbuild -i <wsl>/dataset -f <wsl>/cw.files -b <wsl>/cw.fragments -l java -g function -c type2systematic -mil 1 \>/dev/null 2\>&1 && ./cwdetect -i <wsl>/cw.fragments -o <wsl>/cw.clones -s <cloneworksSimilarity> -mil 1 -ps \>/dev/null 2\>&1"]));
    list[Pair] cw = readCloneWorks(run + "cw.clones", run + "cw.files");

    // [Scorpio] GRAPH based (program dependence graphs, isomorphic subgraphs). -s: minimum clone size in PDG nodes.
    // methodCoverage (our patch to TinyPDG, see README): keep a pair only if it covers this fraction of the smaller method
    // println(exec("wsl", args=["bash", "-lc", "SCORPIO_OPTS=-Dscorpio.methodCoverage=<scorpioCoverage> ~/TinyPDG/build/install/TinyPDG/bin/scorpio -d <wsl>/dataset -o <wsl>/scorpio.tsv -s <scorpioMinNodes> -t 4 \>/dev/null 2\>&1"]));
    // list[Pair] sc = readScorpio(run + "scorpio.tsv");

    // [Tamer] TREE based (javaparser ASTs, n-gram filter + subtree verification). It expects one method per file,
    // so the dataset is split first; our patch (tools/tamer-portable.patch) reads paths and threshold from -D options.
    splitMethods(run + "dataset", run + "tamer_input", run + "tamer_ids.csv");
    println(exec("wsl", args=["bash", "-lc", "cd ~/Tamer/sourcecode && java -Dfiledir=<wsl>/tamer_input -Doutputpath=<wsl>/tamer.csv -Dtamer.threshold=<tamerThreshold> -cp build:lib/javaparser-core-3.24.4.jar org.example.main 2\>/dev/null | tail -1"]));
    list[Pair] tm = readTamer(run + "tamer.csv", run + "tamer_ids.csv");

    // [StoneDetector] GRAPH based (Spoon CFG to dominator trees, path comparison). It reads config/ from the working
    // directory, so each run gets a copy with our settings; MINFUNCTIONSIZE (default 15 lines) is lowered for our short methods.
    println(exec("wsl", args=["bash", "-lc", "rm -rf <wsl>/stone && mkdir -p <wsl>/stone && cp -r ~/StoneDetector/config <wsl>/stone/ && sed -i -e \'s/^MINFUNCTIONSIZE=.*/MINFUNCTIONSIZE=<stoneMinLines>/\' -e \'s/^THRESHOLD=.*/THRESHOLD=<stoneThreshold>f/\' <wsl>/stone/config/default.properties && cd <wsl>/stone && java -Xms3G -Xmx3G -jar ~/StoneDetector/build/libs/StoneDetector.jar -x --directory=<wsl>/dataset --error-file=<wsl>/stone/errors.txt \> <wsl>/stone.txt 2\>/dev/null"]));
    list[Pair] st = readStone(run + "stone.txt");

    println("\n== NiCad ==");
    str nicadReport = evaluate(run, ps);
    // println("\n== CPD ==");
    // str cpdReport = evaluate(run, cp);
    println("\n== CloneWorks ==");
    str cloneworksReport = evaluate(run, cw);
    // println("\n== Scorpio ==");
    // str scorpioReport = evaluate(run, sc);
    println("\n== Tamer ==");
    str tamerReport = evaluate(run, tm);
    println("\n== StoneDetector ==");
    str stoneReport = evaluate(run, st);
    // Same report, saved next to clones.csv so each run folder documents itself
    writeFile(run + "results.txt",
        "genre: <genreName>\n"
        + "injections per original: <injections>\n"
        + "Type-2, layout changes: <withLayout>\n"
        + "NiCad: config <nicadConfig>\n"
        // + "CPD: minimum tokens <cpdMinTokens>, ignore identifiers\n"
        + "CloneWorks: config type2systematic, similarity <cloneworksSimilarity>\n"
        // + "Scorpio: minimum size <scorpioMinNodes> PDG nodes, method coverage <scorpioCoverage> (patched TinyPDG)\n"
        + "Tamer: threshold <tamerThreshold> (one method per file, tools/tamer-portable.patch)\n"
        + "StoneDetector: threshold <stoneThreshold>, minimum function size <stoneMinLines> lines\n"
        + "\n== NiCad ==\n" + nicadReport
        // + "\n== CPD ==\n" + cpdReport
        + "\n== CloneWorks ==\n" + cloneworksReport
        // + "\n== Scorpio ==\n" + scorpioReport
        + "\n== Tamer ==\n" + tamerReport
        + "\n== StoneDetector ==\n" + stoneReport);
    println("\nwrote <run + "results.txt">");
}
