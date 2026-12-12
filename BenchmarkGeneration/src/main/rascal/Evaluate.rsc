module Evaluate

import IO;
import List;
import String;
import Set;
import util::ShellExec;
import util::SystemAPI;
import lang::java::\syntax::Java15;
import ParseTree; 



// GenAI: Influenced our search for a way to define utilize 'alias' to simplify our custom types. Otherwise, we would have had to place 
// tuple[tuple[str dir, str file, int s, int e] a, tuple[str dir, str file, int s, int e]  b] in every instance of "Pair"
alias Frag = tuple[str dir, str file, int s, int e]; // fragment is <filePath, file name, startline, endline> ... alias https://www.rascal-mpl.org/docs/Rascal/Declarations/Alias/
alias Pair = tuple[Frag a, Frag b]; // Pair is a tuple of 2 fragment pair e.g. <<dir,fileName,s,e>, <dir,fileName,s,e>>

public str root = "/work";


// GenAI: Influenced our search for the exists() function which allows us to check if particular directories or files exist. Useful it verifying that the 
// output of a detector (in this case NiCad) actually outputs the report to read. 
// the run is |cwd:///CustomDataSet_T1/<genreName>/| ; 
loc nicadXml(loc run, str cloneType) {
    loc found = run; 
    if (cloneType == "type1"){
        found = run +  "dataset_functions-clones/dataset_functions-clones-0.00.xml";
    }
    if (cloneType == "type2"){
        found = run + "dataset_functions-consistent-clones/dataset_functions-consistent-clones-0.00.xml";
    }
    // print("FOUND IS <found>"); 
    if (!exists(found) ){
        throw "Expected one NiCad clone XML in <run>, found <found>. Check the config name.";
    }
    return found; 
}

//GenAI: Was used to utilize this framework for separating the file path, startline, and endline in digestable components 
// The <name: regex> pattern proved to be immensely useful. 
list[Pair] readNicad(loc nicadReport) {
    list[Frag] srcs = [];
    // <Name: Regex> pattern https://www.rascal-mpl.org/docs/Rascal/Patterns/Regular/
    // the / ... / marks start and end of regex. we use "\" to mark a literal <source file="" that we are looking for. 
    // Thereafter <p:[^"]*> captures the regex pattern into variable p. Translates to any characters except for ". The abc negation example here accomplishes the same thing. https://docs.oracle.com/javase/8/docs/api/java/util/regex/Pattern.html
    // we also use "\" in front of the "<" in front of source file because we want to interpret it literally instead of as a variable. 
    // Thus, we use a for loop, similar to a descendant pattern match on a tree, obtaining every "source file...endline=..." match in the string contents of the nicad report. 
    for (/\<source file="<p:[^"]*>" startline="<s:[0-9]+>" endline="<e:[0-9]+>"/ := readFile(nicadReport)) { 
        // print("\nP IS <p> S IS <s> E IS <e>"); 
        list[str] parts = split("/", p); // splitting the path p by the "/". Thus, we get a list. https://www.rascal-mpl.org/docs/Library/String/#String-split
        // print("\nPARTS ARE: <parts>"); 
        // <dir, filename, startline, endline> ... dir will always be dataset so doesn't really matter. But filename will change, and s and e will change. 
        srcs += [<parts[size(parts)-2], parts[size(parts)-1], toInt(s), toInt(e)>];  // so this is the first 
    }
    // print("\nSOURCES are: <srcs>"); 
    list[Pair] res = []; 
    for(int i <-[0,2..size(srcs)-1]){ // Defining a range from 0 up to size(srcs) - 1, going by 2. https://www.rascal-mpl.org/docs/Rascal/Expressions/Values/Range/ 
        res += <srcs[i], srcs[i+1]>; 
    }
    // NiCad reports in pairs so we can specifically iterate going by pairs.
    return res; 
}

// CloneWorks: cw.clones has lines "fileId,start,end,fileId,start,end" (comments start with #);
// cw.files maps each fileId to its path.
list[Pair] readCloneWorks(loc cwClones, loc cwFiles) {
    map[str, str] name = (); // we first read cw.files to write the dictionary, assigning the id to the name of the file. 
    for(/<id:[0-9]+>[\t]+<filePath:[^\n]*>/ := readFile(cwFiles)){ // regex is used to match the first 1 (1 or more) integers to "id", then 1 or more spaces/tabs, and the 
    // rest of the text that includes all characters except for the newline is is recorded in "filePath"
        // print("\nID is <id>");
        list[str] parts = split("/", filePath); // splitting the path p by the "/". Thus, we get a list. https://www.rascal-mpl.org/docs/Library/String/#String-split
        // print("\n File name  is <parts[size(parts)-1]>");
        name["<id>"] = "<parts[size(parts)-1]>"; 
    }
    // print("\nNAMES ARE <name>"); 
    // now that we have labelled the ID to the filename, we can read the cloneWorks cwClones report "cw.clones" and organize it in our reported pairs format 
    // [<<dir, filename,s,e>,<dir, filename,s,e>>] which is list[Pair] 
    list[Pair] out = []; 
    for(/<fileAID:[0-9]+>,<fileAStartLine:[0-9]+>,<fileAEndLine:[0-9]+>,<fileBID:[0-9]+>,<fileBStartLine:[0-9]+>,<fileBEndLine:[0-9]+>/:= readFile(cwClones )){
        // print("\nFILE A: <fileAID> fileAStartLine: <fileAStartLine> fileAEndLine: <fileAEndLine> fileBID: <fileBID> fileBStartLine: <fileBStartLine> fileBEndLine: <fileBEndLine> ");
        out += [< <"dataset", name["<fileAID>"], toInt("<fileAStartLine>"), toInt("<fileAEndLine>")>, <"dataset", name["<fileBID>"], toInt("<fileBStartLine>"), toInt("<fileBEndLine>")>>]; 
    }
    // print("\nOUT IS <out>"); 
    return out;
}

// GenAI: Influenced our search in understanding the tamer format, 
// genreDataset = |cwd:///CustomDataSet_T1/<genreName>/dataset|;
// genreTamerInput = |cwd:///CustomDataSet_T1/<genreName>/tamer_input|;
// genreFuncIDs = |cwd:///CustomDataSet_T1/<genreName>/tamer_ids.csv|; 
void splitMethods(loc genreDataset, loc genreTamerInput, loc genreFuncIDs) {
    if (exists(genreTamerInput)){ // if the tamper_input exists, we clear it
        remove(genreTamerInput);
    }
    mkDirectory(genreTamerInput); // we make the directory for tamer_input/ after deleting it.
    int currentID = 0; // currentID begins at 0
    list[str] generatedFiles = listEntries(genreDataset); // We retrieve the files within the genre dataset. https://www.rascal-mpl.org/docs/Library/IO/#IO-listEntries
    // print("\n GENERATED FILES ARE: <generatedFiles>"); 
    for(fileName <- generatedFiles){ // for each file in the generatedFiles in the dataset.
        // print("\nFILE NAME: <fileName>");
        Tree fileTree = parse(#start[CompilationUnit], genreDataset + "/" + "<fileName>"); // we parse the file as a tree 
        for(/MethodDec methodFragment := fileTree){ // For each method in the file 
            currentID += 1;  // make the id unique, starting at 1. 
            writeFile(genreTamerInput + "/" + "<currentID>.java", "<methodFragment>\n"); // give the method fragment it's own file, named by it's unique id "<currentId>.java" in tamer_input/
            if(currentID == 1){
                writeFile(genreFuncIDs, "<currentID>,<fileName>,<methodFragment.src.begin.line>,<methodFragment.src.end.line>\n"); // the first fragment will write the first line of the ref. corpus via writeFile()
            }
            else{ // subsequent writes to the ref. corpus via appendToFile()
                appendToFile(genreFuncIDs,"<currentID>,<fileName>,<methodFragment.src.begin.line>,<methodFragment.src.end.line>\n"); 
            }
        }
    }
}

// Tamer (our patch writes "id1,id2" per pair) + the id map from splitMethods -> list of pairs
// tamerOut = (raw text of tamer stdout) ... {} 
// genreFuncIDs = |cwd:///CustomDataSet_T2/<genreName>/tamer_ids.csv"| 
list[Pair] readTamer(str tamerOut, loc genreFuncIDs) {
    map[str, Frag] IDToFragment = (); // First we make a dictionary to map the IDs to the fragment tuple e..g ("1":<"dataset","Gen1.java",3,8>,...)
    for(/<funcID:[0-9]+>,<fileName:[^,]+>,<startLine:[0-9]+>,<endLine:[0-9]+>/ := readFile(genreFuncIDs)){
        IDToFragment[funcID] = <"dataset", fileName, toInt(startLine), toInt(endLine)>; 
    }
    // print("\n FRAG IS <IDToFragment>"); // IDToFragment is now a dictionary of ID: fragment tuple... derived from tamer_ids.csv
    list[Pair] out = [];
    // we know using a regex pattern with the name: value convention to parse 
    // something like tamerOut = {1=[3, 4], 3=[4]}
    for(/<a:[0-9]+>=\[<bs:[^\]]+>/ := tamerOut){ // tamerOut is not iterated through 
        // print("\nA IS: <a> BS IS: <bs>"); // A is a clone of the fragments in BS. A and BS come in the form of IDs. 
        for(str b <- split(", ", bs)){
            out += [<IDToFragment[a], IDToFragment[b]>]; // Converting IDs to fragment tuples
        }
    }
    // print("\n OUT IS: <out>");
    return out; // we return out in a detector report format of list[Pairs] e.g. [<<dir,fileName,s,e>, <dir,filename,s,e>>,...]
}

// readStone() parses the stdout of the StoneDetector. 
// stoneOut = dataset,Gen1.java,3,8,dataset,Gen2.java,11,16.... 
list[Pair] readStone(str stoneOut) {
    res = [];
    for (/<dataSetName1:[^,]+>,<fragment1:[^,]+>,<startLine1:[0-9]+>,<endLine1:[0-9]+>,<dataSetName2:[^,]+>,<fragment2:[^,]+>,<startLine2:[0-9]+>,<endLine2:[0-9]+>/ := stoneOut){
        // print("D1 IS: <d1> F1 IS: <f1> S1 IS: <s1> E1 IS: <e1> D2 IS: <d2> F2 IS <f2> S2 IS: <s2> E2 IS: <e2> "); 
        // D1 is always dataset(the folder name it is reading from), F1 is the filename, s1 is the startline and endline is the 
        clonePair = <<dataSetName1, fragment1, toInt(startLine1), toInt(endLine1)>, <dataSetName2, fragment2, toInt(startLine2), toInt(endLine2)>>;
        res += clonePair; 
        // print("\n CLONE PAIR IS: <clonePair>"); 
    }
    // print("\n RES IS: <res>"); 
    return res;
}


// functions.csv + clones.csv -> ground-truth pairs
list[Pair] readTruth(loc dataset) {
    map[int, Frag] frags = ();
    for (line <- tail(readFileLines(dataset + "functions.csv"))) { // each function. 
        list[str] c = split(",", line);   // NAME,TYPE,STARTLINE,ENDLINE,ID,...
        frags[toInt(c[4])] = <c[1], c[0], toInt(c[2]), toInt(c[3])>;
    }
    // The 0th index of c is the first fragment, 1th index is the second fragment. 
    // We then convert these indices to Ints and search the valid functions by their ID.  
    return [<frags[toInt(c[0])], frags[toInt(c[1])]>| 
    line <- tail(readFileLines(dataset + "clones.csv")), list[str] c := split(",", line)];
}

// Same file and line ranges intersect
bool overlaps(Frag x, Frag y){
    // An overlap between two fragments means that their file is the same AND 
    // the line rangers intersect. E.g. 3-8 would intersect with 8-12
    return x.file == y.file && x.s <= y.e && y.s <= x.e; 
} 
bool matches(Pair t, Pair r){
    // T and R are two pairs. T is from the truth, while R is from the reported pairs list.
    // T and R match if both left pairs overlap and both right pairs overlap OR if the left fragment of the true pair overlaps with the right fragment of the reported pair 
    // AND the right fragment of the ttrue pair overlaps with the left fragment of the reported pair
    return (overlaps(t.a, r.a) && overlaps(t.b, r.b)) || (overlaps(t.a, r.b) && overlaps(t.b, r.a));
}
str show(Pair p){ // for printing each pair. 
    return "<p.a.file>:<p.a.s>-<p.a.e> \<-\> <p.b.file>:<p.b.s>-<p.b.e>";
} 
// dataset = |cwd:///CustomDataSet_T2/<genreName>/|;
// reported = [<<fileDir, filePath, startLine, endLine>, <fileDir, filePath, startLine, endLine>>] 
str evaluate(loc dataset, list[Pair] reported) {
    list[Pair] truth = readTruth(dataset); // First, we gather the ref. corpus, providing the ground truth pairs in the same format 
    // as the reported pairs. [<<fd, fp, s, e>, <fd, fp, s, e>>] 
    list[Pair] missed = [] ; 
    for(t<-truth){ // for every true clone pair
        bool found = false;  
        for(r <- reported){ // for every reported clone pair
            // if the true and reported clone pair match, then the detector has succesfully found the clone. 
            if (matches(t, r)){ 
                found = true; // If T and R match, then we mark found = true.
            }
        }
        if(!found){ // if found is false, we have not found a matching true pair in the reported pairs.
            missed += t;  // so we mark it as missed.
        }
    }
    // list[Pair] missed = [t | t <- truth, !any(r <- reported, matches(t, r))]; // False negatives (FN): injected clones the CCD did not report.
    list[Pair] extra  = [r | r <- reported, !any(t <- truth, matches(t, r))];     // False positives (FP): reported pairs that match no injected clone, under the assumption
    
    int tp = size(truth) - size(missed);   // True positives (TP): injected pairs that were found
    int fp = size(reported) - tp;          // False positives (FP)
    int fn = size(missed);                 // False negatives (FN)

    // Recall = TP / (TP + FN): of the injected clones, how many were found?
    // Precision = TP / (TP + FP): of the reports, how many are injected clones?
    str report = "ground truth pairs: <size(truth)>\n"
               + "reported pairs:     <size(reported)>\n"
               + "recall:             <tp>/<tp + fn> = <tp + fn == 0 ? 0 : tp * 100 / (tp + fn)>%\n"
               + "precision:          <tp>/<tp + fp> = <tp + fp == 0 ? 0 : tp * 100 / (tp + fp)>%\n";

    report += "Injected pairs that the CCD did not report. False negatives (FN): <fn>\n";
    for (m <- missed){ // every false negative (FN) pair
        report += "  missed <show(m)>\n";
    }
    report += "Reported pairs that are not a new injected clone. False positives (FP): <fp>\n";
    for (x <- extra){ // every false positive (FP) pair
        report += "  extra  <show(x)>\n";
    } 
    print(report);
    return report;
}
