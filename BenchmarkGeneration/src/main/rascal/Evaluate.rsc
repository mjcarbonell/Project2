module Evaluate

import IO;
import List;
import String;
import Set;
import util::ShellExec;
import util::SystemAPI;

alias Frag = tuple[str dir, str file, int s, int e];
alias Pair = tuple[Frag a, Frag b];

// Linux path of BenchmarkGeneration, used by the CCD commands in the mutators. In Docker GGMIB_ROOT is set (/work);
// on Windows it is the WSL path of the repo. Change the default if the repo moves.
public str wslRoot = getSystemEnvironment()["GGMIB_ROOT"] ? "/mnt/j/CloneBenchmarks/BenchmarkGeneration";

// Runs a bash command where the detectors are installed: directly on Linux (Docker), through WSL on Windows.
str sh(str cmd) = startsWith(getSystemProperty("os.name"), "Windows")
    ? exec("wsl", args=["bash", "-lc", cmd])
    : exec("bash", args=["-lc", cmd]);

// NiCad's output names depend on the config (rename adds "-consistent" or "-blind", the threshold sets the
// "0.00" suffix), so look the clone pairs XML up instead of assuming it. The "-classes" XML is skipped.
loc nicadXml(loc run) {
    list[loc] found = [run + d + f | d <- listEntries(run), startsWith(d, "dataset_"), endsWith(d, "-clones"),
        f <- listEntries(run + d), /-clones-[0-9]+\.[0-9]+\.xml$/ := f];
    if (size(found) != 1) throw "Expected one NiCad clone XML in <run>, found <found>. Check the config name.";
    return found[0];
}

// NiCad pairs XML -> list of pairs (each <clone> has two <source .../> lines)
list[Pair] readNicad(loc xml) {
    list[Frag] srcs = [];
    // <Name: Regex> pattern https://www.rascal-mpl.org/docs/Rascal/Patterns/Regular/
    for (/\<source file="<p:[^"]*>" startline="<s:[0-9]+>" endline="<e:[0-9]+>"/ := readFile(xml)) { 
        list[str] parts = split("/", p);
        srcs += [<parts[size(parts)-2], parts[size(parts)-1], toInt(s), toInt(e)>];  // lists concatenate in rascal [] + [x]  → [x] 
    }
    return [<srcs[i], srcs[i+1]> | i <- [0, 2 .. size(srcs) - 1]]; // 0, 2,... 19 ... Thus, it stops at 18. This is because gen20.java does not have another file to be paired with 
}

// PMD CPD XML -> list of pairs. Each <duplication> lists 2 or more <file .../> tags
// (attribute order varies), so every combination of its files becomes one pair.
list[Pair] readCpd(loc xml) {
    list[Pair] out = [];
    for (str dup <- tail(split("\<duplication ", readFile(xml)))) { 
        // Grab each duplicate... With 2 <file> tags (usually the case), you get 2 fragments, which make 1 pair.
        // With 3 <file> tags, the same code is in 3 places, which make 3 pairs. That's what line 35 is for.
        list[Frag] fs = [];
        for (/\<file <attrs:[^\>]*>\/\>/ := dup) {
            str at = " " + attrs;
            // <Name: Regex> pattern https://www.rascal-mpl.org/docs/Rascal/Patterns/Regular/
            if (/ path="<p:[^"]*>"/ := at, / line="<s:[0-9]+>"/ := at, / endline="<e:[0-9]+>"/ := at) {
                list[str] parts = split("/", p);
                fs += [<parts[size(parts)-2], parts[size(parts)-1], toInt(s), toInt(e)>];
            }
        }
        // Method-level filter: keep the duplication only if, in every file, it covers at least 70% of
        // the smallest method on its lines. Short shared runs inside methods, e.g. "( boolean ID , boolean ID ...",
        // are dropped instead of counted as false positives.
        int dupTokens = /tokens="<n:[0-9]+>"/ := dup ? toInt(n) : 0;
        loc ds = xml.parent + "dataset";
        if (all(f <- fs, list[int] ms := methodTokens(ds + f.file, f.s, f.e), ms != [], dupTokens * 10 >= 7 * min(ms))) {
            out += [<fs[i], fs[j]> | i <- [0..size(fs)], j <- [i+1..size(fs)]];
        }
    }
    return out;
}

// Token counts of the methods that overlap lines s..e of a dataset file. A method runs from its "void" line
// to the line with its "}" (the grammar has no nested blocks), whether it is on one line or several.
// Generated code is space-separated, so after dropping the Type-1 comments a token is any word.
list[int] methodTokens(loc file, int s, int e) {
    list[str] lines = readFileLines(file);
    return [size([w | i <- [r.s - 1 .. r.e], w <- split(" ", replaceAll(lines[i], "/* t1 */", "")), w != ""])
           | r <- methodRanges(lines), r.s <= e, r.e >= s];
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
