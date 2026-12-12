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


// GenAI: Influenced our search for the function "stringChar()" that enables conversion of an intger to a character. 
// Here we utilize 97 as the base to start at the lowercase "a", following the ASCII table. The arbInt(26) yields 25 at the highest, 
// stopping at "z". Thus, we get possible characters "a" to "z".
str randomName() {
    str s = ""; 
    int firstLetter = arbInt(26); // an arbitrary integer b/w 0 to 25 https://www.rascal-mpl.org/docs/Library/util/Math/#util-Math-arbInt
    int secondLetter = arbInt(26); 
    int thirdLetter = arbInt(26); 
    s = stringChar(97 + firstLetter) + stringChar(97 + secondLetter) + stringChar(97 + thirdLetter); // assembling 3 letter sequence 
    return s; // and returning the 3 character string
}

// GenAI: Influenced an error we made previosuly in not recognizing how unique keywords could be not be in fileBIDs, but could still technically be invalid 
// since they would be intefering with java keywords... there are more keywords such as "void" but we only need to worry about the 3 character ones.
set[str] keywords = {"for", "int", "new", "try" };
str freshName(set[str] fileBIDs) {
    while (true) { 
        str s = randomName();   // s will be a random 3 character sequence. 
        if (s notin fileBIDs && s notin keywords) {  // we accept the 3 character sequence if it is not in fileBIDs and not in keywords. 
            return s;
        }
    }
}

// GenAI: Influenced our use of the dictionary, namely utilizing the format of the type "map" with a key (string) and value (string). 
// tuple[Tree tree, map[str, str] ren] renameIds(MethodDec m, set[str] fileBIDs) {
Tree renameIds(MethodDec methodNode, set[str] fileBIDs) {
    // dictionary of old identifiers and their new identifiers that are guranteed to be unique in file b and not in keywords. 
    map[str, str] ren = (); // insightful example utilizing "map" to map a str key to a value of int (example of animals being mapped to legs) https://www.rascal-mpl.org/docs/Library/Set/
    for(/Id iDTreeNode := methodNode){ // for every identifer "i" in the method node 
        if ("<iDTreeNode>" notin ren){ // if the identifier is not in renamed dictionary
            // range(ren) yields the values in the dictionary. https://www.rascal-mpl.org/docs/Library/Map/#Map-range
            // thus, we grab a fresh name that is not in file B and that is also not in the list of previous fresh names.
            // print("RENAMED IS :     <ren>"); 
            // print("RANGE is:    <range(ren)>"); 
            // we insert the old identifier "iDTreeNode" and assign it a new 
            ren["<iDTreeNode>"] = freshName(fileBIDs + range(ren)); // name(that is not present in file B and not present in the old fresh names) freshName()
        }
    }
    Tree mutated = visit(methodNode){
        // same node construction from mutateLayout(), this time it is an ID node. 
        case Id iDTreeNode => appl(iDTreeNode.prod, [char(c) | c <- chars(ren["<iDTreeNode>"])])
    };
    return mutated; 
}


void injectT2(loc src, loc out, str a, str name, str b, int idA, int idB, list[int] earlier = []) {
    Tree treeA = parse(#start[CompilationUnit], src + a, allowAmbiguity=true); // treeA, the contents of fileA as a tree. 
    MethodDec methodNode = findMethod(treeA, name); // methodNode is the given method. The original fragment / method. 
    // println(prettyTree(methodNode, \layout=true, literals=true));  // For debugging a tree https://www.rascal-mpl.org/docs/Library/vis/Text/#vis-Text-prettyTree
    
    // the destination folder  |cwd:///CustomDataSet_T1/| + "<genreName>/"... we place the new files in the dataset/ folder.
    loc dst = out + "dataset/";

    // the location of file B is initially in the src directory, |cwd:///CustomDataSet/default/fileB.java|. 
    loc bIn = src + b; 
    if (exists(dst + b) ){
        // After one injection, we read from the existing file b in the genreDataset such that we add the new mutation below the recently injected one.
        bIn = dst + b;  // at dst = "CustomDataSet_T1/<genreName>/dataset/fileB.java "
    }

    // Names already used in file B... (including earlier mutants): the mutant must not collide with them
    Tree treeB =  parse(#start[CompilationUnit], bIn);  // treeB, the contents of fileB as a tree.

    set[str] fileBIDs = {} ; // utilizing a set to gather the unique ids used in file B https://www.rascal-mpl.org/docs/Library/Set/
    for(/Id i := treeB ){
        fileBIDs += "<i>"; 
    }
    // print("FileBIDs is:    <fileBIDs>"); 
    // "mutated" becomes the type-2 clone of the original method. 
    Tree mutated = renameIds(methodNode, fileBIDs); 
    set[str] renamedBIDs = {} ; // utilizing a set to gather the unique ids used in file B https://www.rascal-mpl.org/docs/Library/Set/
    for(/Id iDTreeNode := mutated ){
        renamedBIDs += "<iDTreeNode>"; 
    }
    // print("RENAMED:     <renamedBIDs>"); 

    str mutant = unparse(mutated); // raw text of the type-2 clone 
    int s1 = methodNode.src.begin.line; // retrieving start and end lines of original fragment/method, same as we did in InjectT1() 
    int e1 = methodNode.src.end.line;

    tuple[str text, int s, int e] r = injectBeforeLastBrace(readFile(bIn), mutant); // injecting mutant at the end of file B, same as IntectT1()
    writeFile(dst + a, readFile(src + a)); // we write fileA to the genre dataset
    writeFile(dst + b, r.text); // we write fileB to the genre dataset, w/ the new type-2 clone text (r.text)

    if (earlier == []){
        appendToFile(out + "functions.csv", "<a>,default,<s1>,<e1>,<idA>\n"); // If there were no earlier mutants, we know that this is the first iteration. Thus, we log the original fragment from fileA in functioncs.csv
    }
    appendToFile(out + "functions.csv", "<b>,default,<r.s>,<r.e>,<idB>\n"); // logging the current type-2 clone injection in fileB.
    // syntactic type 2; similarity is 1.0 after Type-2 normalisation (identifiers and layout normalised)
    appendToFile(out + "clones.csv", "<idA>,<idB>\n"); // reference corpus. original fragment is a clone by construction with the type-2 injection we just made.
    
    for (int mutantID <- earlier){ // for each mutantID of the previous injections
        appendToFile(out + "clones.csv", "<mutantID>,<idB>\n"); // by construction previous injections are also clones of the new injection. 
    }
    println("renamed <name> from <a> at (<s1>-<e1>) and injected into <b> at (<r.s>-<r.e>)");
}



// GenAI: Influenced our search in determining how the detector tools could be configured e.g. with nicad's "t1small" configuration. 
void main(str genreName = "UnsteeredBaseline", real cloneworksSimilarity = 1.0, str nicadConfig = "t2small", real tamerThreshold = 0.99, real stoneThreshold = 0.01, int stoneMinLines = 1, int injections = 2) {
    // same general location setup as Type-1 mutator. 
    loc src = |cwd:///CustomDataSet/default/|;
    loc run = |cwd:///CustomDataSet_T2/| + "<genreName>/";
    str genreDataset = root + "/CustomDataSet_T2/<genreName>";

    if (exists(run)){ // if the genre's folder exists, we delete it to ensure a fresh run. 
        remove(run);
    }

    //  Writing functions.csv and clones.csv file at the genreFolder. These serve as the "reference corpus". 
    // First values are the column headers, following the bigCloneEval format. 
    writeFile(run + "functions.csv", "NAME,TYPE,STARTLINE,ENDLINE,ID\n");
    writeFile(run + "clones.csv", "FUNCTION_ID_ONE,FUNCTION_ID_TWO\n");

    // going pair by pair with odd and even numbered files. (Gen1, Gen2),... (GenN-1, GenN)
    list[str] generatedFiles = listEntries(src); // https://www.rascal-mpl.org/docs/Library/IO/#IO-listEntries
    int files = size(generatedFiles);  // This is N. The amount of files depends on the size of the dataset.
    // print("LIST FILES IS: <generatedFiles>" );
    // print("FILES EQUAL TO: <files>");

    // Same pair by pair injection framework from Type1Mutator... Except this time we mutate and inject via the "InjectT2" method. 
    int currentID = 1;
    for (i <- [1..files/2 + 1]) {
        str fileA = "Gen<2*i - 1>.java";
        str fileB = "Gen<2*i>.java";
        str methodA = pickMethodAtRandom(src + fileA);
        int idA = currentID;
        list[int] mutants = [];
        for (_ <- [0..injections]) {
            currentID += 1;
            injectT2(src, run, fileA, methodA, fileB, idA, currentID, earlier = mutants);
            mutants += [currentID];
        }
        currentID += 1;
    }


    //Evaluation. We utilize Rascal's exec() function to execute the commands necessary to run the detectors. 
    // Nicad is ran with function/method granularity, java language, reading from the genreDataset file path, using the t2small config.
    // The "t2small" configuration is a duplicate of their existing type1.cfg, just with minLines=1, since have the possibility of generating 
    // tiny methods. 
    // println(("cd ~/NiCad-6.2 && ./nicad6 functions java <genreDataset>/dataset <nicadConfig>"));
    println(exec("bash", args=["-lc", "cd ~/NiCad-6.2 && ./nicad6 functions java <genreDataset>/dataset <nicadConfig>"]));
    list[Pair] ps = readNicad(nicadXml(run, "type2"));
    
    // [CloneWorks] TOKEN based (normalised fragments). cwbuild extracts every function with the "type2systematic"
    // config (consistent renaming, literals abstracted); cwdetect reports pairs at 100% similarity. -mil 1: one-line
    // methods count; -ps: one term per fragment, so sorting can be skipped. Must run from its install dir.
    println(exec("bash", args=["-lc", "cd ~/CloneWorks && ./cwbuild -i <genreDataset>/dataset -f <genreDataset>/cw.files -b <genreDataset>/cw.fragments -l java -g function -c type2systematic -mil 1 \>/dev/null 2\>&1 && ./cwdetect -i <genreDataset>/cw.fragments -o <genreDataset>/cw.clones -s <cloneworksSimilarity> -mil 1 -ps \>/dev/null 2\>&1"]));
    list[Pair] cw = readCloneWorks(run + "cw.clones", run + "cw.files");


    // Tamer(tree-based) expects one method per file... Thus, we first need to call splitMethods() to create the formatted benchmark for Tamer.
    // It will read from the genreDataset folder, write the new dataset with methods belonging to files in genre/tamer_input, and write the new ref. corpus to genre/tamer_ids.csv
    splitMethods(run + "dataset", run + "tamer_input", run + "tamer_ids.csv");
    // Upon running the actual tamer detector, we utilize java and set the "filedir" property to genreDataset/tamer_input in combination with the provided snapshot. 
    // Instead of specifying an output file, we collect the stdOut in "tamerOut", delivering a dictionary of clones by ID "{1=[3, 4], 3=[4]}". 
    str tamerOut = exec("bash", args=["-lc", "java -Dfiledir=<genreDataset>/tamer_input -jar ~/Tamer/sourcecode/target/finals-1.0-SNAPSHOT.jar"]);    
    print("\nTAMER OUT IS: <tamerOut>"); // the stdout of tamer will be the files it considers and the dictionary of clones it reports e.g. ... {1=[3, 4], 3=[4]}
    list[Pair] tm = readTamer(tamerOut, run + "tamer_ids.csv"); // We extract the dictionary of clones, formatting it in our report format [<<dir,fileName,s,e>, <dir,filename,s,e>>,...]
    print("\n TM IS <tm>"); 
    // StoneDetector(graph-based). Upon running the detector, we first ensure that the genereDataset/stone folder is deleted, and that we make a fresh one 
    // Thereafter, we move into the source code of StoneDetector and run it with Java. We specify the direectory to read from (genreDataset/dataset) and the error file to write to. 
    // Lastly, the stdout is recorded in the string "stoneOut", containing the clone pairs reported by StoneDetector. The README provides information here: https://github.com/StoneDetector/StoneDetector
    str stoneDir = "<genreDataset>/stone"; 
    str stoneOut = exec("bash", args=["-lc", "mkdir -p <stoneDir> && cd ~/StoneDetector && java -Xms3G -Xmx3G -jar build/libs/StoneDetector.jar -x --directory=<genreDataset>/dataset --error-file=<stoneDir>/errors.txt"]);
    print("\n STONE OUT IS: <stoneOut>");
    list[Pair] st = readStone(stoneOut); // We use readStone() to format the reported pairs in the standard report format [<<dir,fileName,s,e>, <dir,filename,s,e>>,...]

    // Now, all reports have been organized in our list[Pair] format and can now be parsed. 
    // We go detector by detector, call evaluate on the reported pairs it found. 
    // Additionally run is sent to locate the ground truth. loc run = |cwd:///CustomDataSet_T2/| + "<genreName>/";
    println("\n== NiCad ==");
    str nicadReport = evaluate(run, ps); // first we evaluate NiCad.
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
        + "Type-2\n"
        + "NiCad: config <nicadConfig>\n"
        + "CloneWorks: config type2systematic, similarity <cloneworksSimilarity>\n"
        + "Tamer: threshold <tamerThreshold> (one method per file, tools/tamer-portable.patch)\n"
        + "StoneDetector: threshold <stoneThreshold>, minimum function size <stoneMinLines> lines\n"
        + "\n== NiCad ==\n" + nicadReport
        + "\n== CloneWorks ==\n" + cloneworksReport
        + "\n== Tamer ==\n" + tamerReport
        + "\n== StoneDetector ==\n" + stoneReport);
    println("\nwrote <run + "results.txt">");
}
