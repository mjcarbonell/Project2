module Type1Mutator
import ParseTree;
import IO;
import List;
import String;
import util::Math;
import vis::Text;
import util::ShellExec;
import Evaluate;
import Mutate;
import lang::java::\syntax::Java15;




void injectT1(loc src, loc out, str a, str name, str b, int idA, int idB, list[int] earlier = []) {
    Tree treeA = parse(#start[CompilationUnit], src + a, allowAmbiguity=true); // Parsing the contents of a file with the Java15 grammar. "Compilation Unit" as the root.  Parse Tree https://www.rascal-mpl.org/docs/Library/ParseTree/#ParseTree-parse
    MethodDec m = findMethod(treeA, name); // Checks every node. returns the node with the given name 
    // println(prettyTree(m, \layout=true, literals=true));  // "in between the Symbols that define a syntax non-terminal the locally defined layout non-terminal will be interleaved." https://www.rascal-mpl.org/docs/Rascal/Declarations/SyntaxDefinition/
    Tree mutated = visit (m) {
        case Tree t => mutateLayout(t) when isLayout(t) // Use of when https://www.rascal-mpl.org/docs/Rascal/Patterns/Concrete
    };
    str mutant = unparse(mutated); // Unparse https://www.rascal-mpl.org/docs/Library/ParseTree/#ParseTree-unparse
    int s1 = m.src.begin.line; // src  https://www.rascal-mpl.org/docs/Library/ParseTree/
    int e1 = m.src.end.line; // Start and end line https://www.rascal-mpl.org/docs/Rascal/Locations/
    // Java files go in their own subfolder: NiCad writes its output next to the folder it scans
    loc dst = out + "dataset/";


    // b already holds earlier mutants when injections > 1, so read the copy in dst, not the clean one in src
    loc bIn = exists(dst + b) ? dst + b : src + b;
    tuple[str text, int s, int e] r = injectBeforeLastBrace(readFile(bIn), mutant); // Reading a file https://www.rascal-mpl.org/docs/Library/IO/#IO-readFile
    writeFile(dst + a, readFile(src + a));
    writeFile(dst + b, r.text);

    // rows for our bcb.h2.db, following BigCloneBench column order https://www.rascal-mpl.org/docs/Library/IO/#IO-writeFile
    // Only the columns BigCloneEval reads by default are filled; sizes, tokens and judges are 0
    // (they are only read with filters like -mil, -mit, -mij).
    // functions.csv: NAME,TYPE,STARTLINE,ENDLINE,ID,NORMALIZED_SIZE,PROJECT,TOKENS,INTERNAL
    if (earlier == []) appendToFile(out + "functions.csv","<a>,default,<s1>,<e1>,<idA>,0,custom,0,FALSE\n"); // the original is registered once
    appendToFile(out + "functions.csv","<b>,default,<r.s>,<r.e>,<idB>,0,custom,0,FALSE\n");
    // mutants of the same original are also clones of each other
    for (int m <- earlier) appendToFile(out + "clones.csv","<m>,<idB>,0,mutant-mutant,1,1.0,1.0,0,0,0,0,0,0,0,0,FALSE\n");
    
    // By definition similarity line and similarity token are equal to 1. After normalising layout and comments, and a Type-1 mutation only changes layout and comments.
    // So the original and the mutant are 100% similar on both measures. FunctionalityID is always zero.  
    // 0, original-mutant,1,1.0,1.0 means functionalityID, type, syntactic type, similartiy line, similarity token
    appendToFile(out + "clones.csv","<idA>,<idB>,0,original-mutant,1,1.0,1.0,0,0,0,0,0,0,0,0,FALSE\n"); // only record id of fragments, functionality (classID), Type, Syntactic Type, Sim line, Sim token, 
    println("injected <name> from <a> (<s1>-<e1>) into <b> (<r.s>-<r.e>)");
}

// GenAI: Influenced our search for working with file locations/directories as well as the IO library. 
void main(str genreName = "UnsteeredBaseline", real cloneworksSimilarity = 1.0, str nicadConfig = "t1small", real tamerThreshold = 0.99, real stoneThreshold = 0.01, int stoneMinLines = 1, int injections = 1) {
    // a genreName is the name that we attached to the configuration of the generation, our "steer". Other parameters set the cnfigurations for the detectors themselves, mostly similarity thresholds and minimum lines. 
    loc src = |cwd:///CustomDataSet/default/|; //"src" is where we read the generated files from Generation.rsc https://www.rascal-mpl.org/docs/Rascal/Locations/
    loc run = |cwd:///CustomDataSet_T1/| + "<genreName>/";  // "run" is where we the genre folder lives, thus we insert genreName at the end
    str genreDataset = root + "/CustomDataSet_T1/<genreName>"; // genreDataset is the full path to the genre's folder. Useful for shell commands.
    
    if (exists(run)){ // if the genre's folder exists, we delete it to ensure a fresh run. 
        remove(run);
    }

    writeFile(run + "functions.csv", "NAME,TYPE,STARTLINE,ENDLINE,ID,NORMALIZED_SIZE,PROJECT,TOKENS,INTERNAL\n"); // Writing functions.csv file at the genreFolder. first values are the csv headers, following the bigCloneEval format. 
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
            injectT1(src, run, fileA, methodA, fileB, idA, nextId, earlier = mutants);
            mutants += [nextId];
        }
        nextId += 1;
    }
    // NiCad in WSL (Type-1 config with minsize=1); it writes dataset_functions* next to dataset/
    println(sh("cd ~/NiCad-6.2 && ./nicad6 functions java <genreDataset>/dataset <nicadConfig>"));
    list[Pair] ps = readNicad(nicadXml(run));

    // [CloneWorks] TOKEN based (normalised fragments). cwbuild extracts every function with the "type1" config;
    // cwdetect reports pairs at 100% similarity. -mil 1: one-line methods count. Must run from its install dir.
    println(sh("cd ~/CloneWorks && ./cwbuild -i <genreDataset>/dataset -f <genreDataset>/cw.files -b <genreDataset>/cw.fragments -l java -g function -c type1 -mil 1 \>/dev/null 2\>&1 && ./cwdetect -i <genreDataset>/cw.fragments -o <genreDataset>/cw.clones -s <cloneworksSimilarity> -mil 1 -ps \>/dev/null 2\>&1"));
    list[Pair] cw = readCloneWorks(run + "cw.clones", run + "cw.files");

    // [Tamer] TREE based (javaparser ASTs, n-gram filter + subtree verification). It expects one method per file,
    // so the dataset is split first; our patch (tools/tamer-portable.patch) reads paths and threshold from -D options.
    splitMethods(run + "dataset", run + "tamer_input", run + "tamer_ids.csv");
    println(sh("cd ~/Tamer/sourcecode && java -Dfiledir=<genreDataset>/tamer_input -Doutputpath=<genreDataset>/tamer.csv -Dtamer.threshold=<tamerThreshold> -cp build:lib/javaparser-core-3.24.4.jar org.example.main 2\>/dev/null | tail -1"));
    list[Pair] tm = readTamer(run + "tamer.csv", run + "tamer_ids.csv");

    // [StoneDetector] GRAPH based (Spoon CFG to dominator trees, path comparison). It reads config/ from the working
    // directory, so each run gets a copy with our settings; MINFUNCTIONSIZE (default 15 lines) is lowered for our short methods.
    println(sh("rm -rf <genreDataset>/stone && mkdir -p <genreDataset>/stone && cp -r ~/StoneDetector/config <genreDataset>/stone/ && sed -i -e \'s/^MINFUNCTIONSIZE=.*/MINFUNCTIONSIZE=<stoneMinLines>/\' -e \'s/^THRESHOLD=.*/THRESHOLD=<stoneThreshold>f/\' <genreDataset>/stone/config/default.properties && cd <genreDataset>/stone && java -Xms3G -Xmx3G -jar ~/StoneDetector/build/libs/StoneDetector.jar -x --directory=<genreDataset>/dataset --error-file=<genreDataset>/stone/errors.txt \> <genreDataset>/stone.txt 2\>/dev/null"));
    list[Pair] st = readStone(run + "stone.txt");

    println("\n== NiCad ==");
    str nicadReport = evaluate(run, ps);
    println("\n== CloneWorks ==");
    str cloneworksReport = evaluate(run, cw);
    println("\n== Tamer ==");
    str tamerReport = evaluate(run, tm);
    println("\n== StoneDetector ==");
    str stoneReport = evaluate(run, st);

    // Same report, saved next to clones.csv so each run folder documents itself
    writeFile(run + "results.txt",
        "genre: <genreName>\n"
        + "injections per original: <injections>\n"
        + "NiCad: config <nicadConfig>\n"
        + "CloneWorks: config type1, similarity <cloneworksSimilarity>\n"
        + "Tamer: threshold <tamerThreshold> (one method per file, tools/tamer-portable.patch)\n"
        + "StoneDetector: threshold <stoneThreshold>, minimum function size <stoneMinLines> lines\n"
        + "\n== NiCad ==\n" + nicadReport
        + "\n== CloneWorks ==\n" + cloneworksReport
        + "\n== Tamer ==\n" + tamerReport
        + "\n== StoneDetector ==\n" + stoneReport);
    println("\nwrote <run + "results.txt">");
}
