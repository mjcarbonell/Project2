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



//Gen AI: Influenced our search in retrieving the "prettyTree()" function for debugging as well as for accessing certain properties in a tree such as src
// Also influenced our usage of the Java15 grammar from "useTheSource".  https://github.com/usethesource/rascal/blob/main/src/org/rascalmpl/library/lang/java/syntax/Java15.rsc
void injectT1(loc src, loc out, str a, str name, str b, int idA, int idB, list[int] earlier = []) {
    Tree treeA = parse(#start[CompilationUnit], src + a, allowAmbiguity=true); // parsing fileA w/ Java15 grammar(CompilationUnit) as the root. https://www.rascal-mpl.org/docs/Library/ParseTree/#ParseTree-parse
    MethodDec m = findMethod(treeA, name); // From Mutate.rsc, we retreieve the methodDeclaration of the specified name. 
    // println(prettyTree(m, \layout=true, literals=true));  // For debugging a tree https://www.rascal-mpl.org/docs/Library/vis/Text/#vis-Text-prettyTree
    
    Tree mutated = visit (m) { // "mutated" is the mutation of the original method "m". 
        // This example provides a good way to  https://www.rascal-mpl.org/docs/Rascal/Patterns/Concrete
        case Tree t => mutateLayout(t) when isLayout(t)  // in combination with mutateLayout from Mutate.rsc to insert the replace node based on the old 't'
    };
    str mutant = unparse(mutated); // the raw string. unparsed method with comments, spaces injected  https://www.rascal-mpl.org/docs/Library/ParseTree/#ParseTree-unparse
    // print("MUTANT looks like <mutant>");
    
    int s1 = m.src.begin.line; // startline of original method m. Retrieving the src property  https://www.rascal-mpl.org/docs/Library/ParseTree/
    int e1 = m.src.end.line; // endline of original method m. Retrieving the begin.line and end.line from a src property https://www.rascal-mpl.org/docs/Rascal/Expressions/Values/Location/
    
    // the destination folder  |cwd:///CustomDataSet_T1/| + "<genreName>/"... we place the new files in the dataset/ folder.
    loc dst = out + "dataset/";

    // the location of file B is initially in the src directory, |cwd:///CustomDataSet/default/|. After one injection however, we must read from the dst = "CustomDataSet_T1/<genreName>/dataset "
    loc bIn = src + b; 
    if (exists(dst + b) ){
        bIn = dst + b; 
    }

    tuple[str text, int s, int e] r = injectBeforeLastBrace(readFile(bIn), mutant); // readFile to give the raw string to InjectBeforeLastBrace() in Mutate.rsc https://www.rascal-mpl.org/docs/Library/IO/#IO-readFile
    writeFile(dst + a, readFile(src + a)); // file A can be brought to the genre's dataset as is. 
    writeFile(dst + b, r.text); // file B is brought into the genre's dataset with the injection (in the form of r.text)

    // at this point both file A and file B are in the genre dataset. Thus, we can construct the reference corpus. 
    // if this was the first injection, we can can write fileA to genre's dataset once. 
    if (earlier == []){
        // If there were no earlier mutants, we know that this is the first iteration.
        appendToFile(out + "functions.csv","<a>,default,<s1>,<e1>,<idA>\n"); // Thus, we log the original fragment once in functioncs.csv NAME,TYPE,STARTLINE,ENDLINE,ID https://www.rascal-mpl.org/docs/Library/IO/#IO-writeFile
    }
    // label the NAME, TYPE, STARTLINE, ENDLINE, and ID for the mutated method. 
    appendToFile(out + "functions.csv","<b>,default,<r.s>,<r.e>,<idB>\n"); // accessing the start and endline from the tuple r. 
    
    
    appendToFile(out + "clones.csv","<idA>,<idB>\n"); // reference corpus. original fragment is a clone by construction with the type-2 injection we just made.
    
    // we labelled the original method to be a clone of the new mutated method. BUT there is transitivity. Previous mutants are also clones of this current mutant
    for (int mutantID <- earlier){
        appendToFile(out + "clones.csv","<mutantID>,<idB>\n");
    }
    
    print("Original method <name> from <a> at (<s1>-<e1>) and injected into <b> at (<r.s>-<r.e>)");
}


// GenAI: Influenced our search for working with file locations/directories as well as the IO library. Also w/ viewing possible ways 
// to run the detector tools with certain configurations... such as nicad's "t1small" configuration. 
void main(str genreName = "UnsteeredBaseline", real cloneworksSimilarity = 1.0, str nicadConfig = "t1small", real tamerThreshold = 0.99, real stoneThreshold = 0.01, int stoneMinLines = 1, int injections = 2) {
    // a genreName is the name that we attached to the configuration of the generation, our "steer". Other parameters set the cnfigurations for the detectors themselves, mostly similarity thresholds and minimum lines. 
    loc src = |cwd:///CustomDataSet/default/|; //"src" is where we read the generated files from Generation.rsc https://www.rascal-mpl.org/docs/Rascal/Locations/
    loc run = |cwd:///CustomDataSet_T1/| + "<genreName>/";  // "run" is where we the genre folder lives, thus we insert genreName at the end
    str genreDataset = root + "/CustomDataSet_T1/<genreName>"; // genreDataset is the full path to the genre's folder. Useful for shell commands. 
    
    if (exists(run)){ // if the genre's folder exists, we delete it to ensure a fresh run. 
        remove(run);
    }
    //  Writing functions.csv and clones.csv file at the genreFolder. These serve as the "reference corpus". 
    // First values are the column headers, following the bigCloneEval format. 
    writeFile(run + "functions.csv", "NAME,TYPE,STARTLINE,ENDLINE,ID\n"); // https://www.rascal-mpl.org/docs/Library/IO/#IO-writeFile
    writeFile(run + "clones.csv", "FUNCTION_ID_ONE,FUNCTION_ID_TWO\n"); 

    list[str] generatedFiles = listEntries(src); // https://www.rascal-mpl.org/docs/Library/IO/#IO-listEntries
    int files = size(generatedFiles);  // This is N. The amount of files depends on the size of the dataset.
    // print("LIST FILES IS: <generatedFiles>" );
    // print("FILES EQUAL TO: <files>");

    // going pair by pair with odd and even numbered files. (Gen1, Gen2),... (GenN-1, GenN)
    int currentID = 1; // currentID begins at 1. We ensure each fragment is unique by adding 1 before we assign currentID to them.
    for (i <- [1..files/2 + 1]) {
        str fileA = "Gen<2*i - 1>.java"; // multiplying by 2 here such that we go in pairs. File A = Gen1.java, Gen3.java, Gen5.java,....GenN-1.java
        str fileB = "Gen<2*i>.java"; // File B is the one in front. File B = Gen2.java, Gen4.java,... GenN.java
        str methodA = pickMethodAtRandom(src + fileA); // utilize pickMethodAtRandom from Mutate.rsc 
        int idA = currentID; // idA gets the first currentID 
        list[int] mutants = []; // list of ids of them mutant fragments 
        for (_ <- [0..injections]) {
            currentID += 1; // adding one for idB 
            injectT1(src, run, fileA, methodA, fileB, idA, currentID, earlier = mutants); // idB gets the id in front of the currentID 
            mutants += [currentID]; // record the mutant we injected by id
        }
        currentID += 1; // we increase the currentID for the new file A
    }

    // ********** Evaluation **********
    // Nicad(text-based) is ran with function/method granularity, java language, reading from the genreDataset file path, using the t1small config.
    // The "t1small" configuration is a duplicate of their existing type1.cfg, just with minLines=1, since have the possibility of generating 
    // tiny methods. 
    // We utilize Rascal's exec(), where "bash" is the process command to serve as our shell. It returns its output as a string.  
    // -c is used to invoke bash on the string commands themselves. https://www.gnu.org/software/bash/manual/bash.html#Invoking-Bash
    // This is effectively running bash -lc "cd ~/NiCad-6.2 && ./nicad6 functions java /work/CustomDataSet_T1/UnsteeredBaseline/dataset t1small" in the terminal
    println(exec("bash", args=["-c","cd ~/NiCad-6.2 && ./nicad6 functions java <genreDataset>/dataset <nicadConfig>"]));
    // Now the goal is to obtain a common format for the report and ground truth. Namely, a list clone pair fragments [<<dir, file, s, e>, <dir, file, s, e>>,...]
    list[Pair] ps = readNicad(nicadXml(run, "type1")); // we use nicadXml() to read the run |cwd:///CustomDataSet_T1/| + "<genreName>/"; 

    // CloneWorks(token-based) is ran similar to how NiCad is ran. We first cd into the CloneWorks directory to run 
    // the tool. Thereafter, we extract and normalise the methods via "./cwbuild"
    // -i is the input folder, -f is the outfile list every source file with an id, -b is the output fole with every extract fragment 
    // -l sets the source language (java), -g function sets a method granularity, -c type1 is the configuration for type 1 (normalising layout and comments),
    // -mil 1 sets the min. fragment size of 1 line (short methods are considered). CloneWorks README provides robust information https://github.com/jeffsvajlenko/CloneWorks
    println(exec("bash", args=["-lc", "cd ~/CloneWorks && ./cwbuild -i <genreDataset>/dataset -f <genreDataset>/cw.files -b <genreDataset>/cw.fragments -l java -g function -c type1 -mil 1 && ./cwdetect -i <genreDataset>/cw.fragments -o <genreDataset>/cw.clones -s <cloneworksSimilarity> -mil 1"]));
    list[Pair] cw = readCloneWorks(run + "cw.clones", run + "cw.files");

    // Tamer(tree-based) expects one method per file... Thus, we first need to call splitMethods() to create the formatted benchmark for Tamer.
    // It will read from the genreDataset folder, write the new dataset with methods belonging to files in genre/tamer_input, and write the new ref. corpus to genre/tamer_ids.csv
    splitMethods(run + "dataset", run + "tamer_input", run + "tamer_ids.csv");
    // Upon running the actual tamer detector, we utilize java and set the "filedir" property to genreDataset/tamer_input in combination with the provided snapshot. 
    // Instead of specifying an output file, we collect the stdOut in "tamerOut", delivering a dictionary of clones by ID "{1=[3, 4], 3=[4]}". 
    str tamerOut = exec("bash", args=["-lc", "java -Dfiledir=<genreDataset>/tamer_input -jar ~/Tamer/sourcecode/target/finals-1.0-SNAPSHOT.jar"]);    
    print("\n TAMER OUT IS: <tamerOut>"); // the stdout of tamer will be the files it considers and the dictionary of clones it reports e.g. ... {1=[3, 4], 3=[4]}
    list[Pair] tm = readTamer(tamerOut, run + "tamer_ids.csv"); // We extract the dictionary of clones, formatting it in our report format [<<dir,fileName,s,e>, <dir,filename,s,e>>]

    // StoneDetector(graph-based). Upon running the detector, we first ensure that the genereDataset/stone folder is deleted, and that we make a fresh one 
    // Thereafter, we move into the source code of StoneDetector and run it with Java. We specify the direectory to read from (genreDataset/dataset) and the error file to write to. 
    // Lastly, the stdout is recorded in the string "stoneOut", containing the clone pairs reported by StoneDetector. The README provides information here: https://github.com/StoneDetector/StoneDetector
    str stoneDir = "<genreDataset>/stone"; 
    str stoneOut = exec("bash", args=["-lc", "mkdir -p <stoneDir> && cd ~/StoneDetector && java -Xms3G -Xmx3G -jar build/libs/StoneDetector.jar -x --directory=<genreDataset>/dataset --error-file=<stoneDir>/errors.txt"]);
    print("\n STONE OUT IS: <stoneOut>");
    list[Pair] st = readStone(stoneOut); // We use readStone() to format the reported pairs in the standard report format [<<dir,fileName,s,e>, <dir,filename,s,e>>,...]


    println("\n== NiCad ==");
    str nicadReport = evaluate(run, ps);
    println("\n== CloneWorks ==");
    str cloneworksReport = evaluate(run, cw);
    println("\n== Tamer ==");
    str tamerReport = evaluate(run, tm);
    println("\n== StoneDetector ==");
    str stoneReport = evaluate(run, st);

    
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
