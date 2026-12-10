module Evaluate

import IO;
import List;
import String;
import Set;
import util::ShellExec;
import util::SystemAPI;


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

// Line ranges (1-based, inclusive) of the methods in a dataset file: from the "void" line to the next line with "}".
list[tuple[int s, int e]] methodRanges(list[str] lines) {
    list[tuple[int s, int e]] out = [];
    int begin = 0; // first line of the current method, 0 = outside a method
    for (i <- [0..size(lines)]) {
        if (begin == 0 && contains(lines[i], "void")) begin = i + 1;
        if (begin > 0 && contains(lines[i], "}")) {
            out += [<begin, i + 1>];
            begin = 0;
        }
    }
    return out;
}

// Tamer expects one method per file, named by an integer id. Writes dataset methods to out/<id>.java and
// idMap (id,file,start,end) so Tamer's id pairs can be mapped back to file and lines.
void splitMethods(loc dataset, loc out, loc idMap) {
    if (exists(out)) remove(out, recursive=true);
    mkDirectory(out);
    str rows = "";
    int id = 0;
    for (str f <- sort([f | f <- listEntries(dataset), endsWith(f, ".java")])) {
        list[str] lines = readFileLines(dataset + f);
        for (r <- methodRanges(lines)) {
            id += 1;
            writeFile(out + "<id>.java", intercalate("\n", lines[r.s - 1 .. r.e]) + "\n");
            rows += "<id>,<f>,<r.s>,<r.e>\n";
        }
    }
    writeFile(idMap, rows);
}

// Tamer (our patch writes "id1,id2" per pair) + the id map from splitMethods -> list of pairs
list[Pair] readTamer(loc pairs, loc idMap) {
    map[str, Frag] frag = ();
    for (str l <- readFileLines(idMap), list[str] c := split(",", l), size(c) == 4) {
        frag[c[0]] = <"dataset", c[1], toInt(c[2]), toInt(c[3])>;
    }
    return [<frag[c[0]], frag[c[1]]> | str l <- readFileLines(pairs), list[str] c := split(",", trim(l)), size(c) == 2];
}

// StoneDetector: one pair per line, "dir1,file1,start1,end1,dir2,file2,start2,end2". Duplicates dropped.
list[Pair] readStone(loc txt) {
    set[Pair] out = {};
    for (str l <- readFileLines(txt), list[str] c := split(",", trim(l)), size(c) == 8) {
        out += {<<"dataset", c[1], toInt(c[2]), toInt(c[3])>, <"dataset", c[5], toInt(c[6]), toInt(c[7])>>};
    }
    return toList(out);
}

// Duplo XML -> list of pairs. Each <set> lists 2 or more <block .../> tags (one per location of the
// duplicated lines), so every combination of its blocks becomes one pair.
list[Pair] readDuplo(loc xml) {
    list[Pair] out = [];
    for (str dupSet <- tail(split("\<set ", readFile(xml)))) {
        list[Frag] fs = [];
        for (/\<block SourceFile="<p:[^"]*>" StartLineNumber="<s:[0-9]+>" EndLineNumber="<e:[0-9]+>"/ := dupSet) {
            list[str] parts = split("/", p);
            fs += [<parts[size(parts)-2], parts[size(parts)-1], toInt(s), toInt(e)>];
        }
        out += [<fs[i], fs[j]> | i <- [0..size(fs)], j <- [i+1..size(fs)]];
    }
    return out;
}

// CloneWorks: cw.clones has lines "fileId,start,end,fileId,start,end" (comments start with #);
// cw.files maps each fileId to its path.
list[Pair] readCloneWorks(loc clones, loc fileids) {
    map[str, str] name = ();
    for (str l <- readFileLines(fileids), /^<id:[0-9]+>[\t ]+<path:.*>$/ := l) {
        list[str] parts = split("/", trim(path));
        name[id] = parts[size(parts)-1];
    }
    list[Pair] out = [];
    for (str l <- readFileLines(clones), !startsWith(l, "#"), list[str] c := split(",", l), size(c) == 6) {
        out += [<<"dataset", name[c[0]], toInt(c[1]), toInt(c[2])>, <"dataset", name[c[3]], toInt(c[4]), toInt(c[5])>>];
    }
    return out;
}

// Scorpio (TinyPDG) TSV -> list of pairs: "fileA<tab>start<tab>end<tab>fileB<tab>start<tab>end<tab>-<tab>-".
// It can list the same pair more than once, so duplicates are dropped (a set keeps each pair once).
list[Pair] readScorpio(loc tsv) {
    set[Pair] out = {};
    for (str l <- readFileLines(tsv), list[str] c := split("\t", l), size(c) >= 6) {
        list[str] pa = split("/", c[0]);
        list[str] pb = split("/", c[3]);
        out += {<<"dataset", pa[size(pa)-1], toInt(c[1]), toInt(c[2])>, <"dataset", pb[size(pb)-1], toInt(c[4]), toInt(c[5])>>};
    }
    return toList(out);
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
    return x.file == y.file && x.s <= y.e && y.s <= x.e;
} 
bool matches(Pair t, Pair r){
    return (overlaps(t.a, r.a) && overlaps(t.b, r.b)) || (overlaps(t.a, r.b) && overlaps(t.b, r.a));
}
str show(Pair p){ // for printing each pair. 
    return "<p.a.file>:<p.a.s>-<p.a.e> \<-\> <p.b.file>:<p.b.s>-<p.b.e>";
} 
// Recall and precision of reported pairs against the ground truth in dataset.
// Prints the report and returns the same text, so main can also save it to results.txt.
str evaluate(loc dataset, list[Pair] reported) {
    list[Pair] truth = readTruth(dataset); 
    list[Pair] missed = [t | t <- truth, !any(r <- reported, matches(t, r))]; // False negatives (FN): injected clones the CCD did not report.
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
