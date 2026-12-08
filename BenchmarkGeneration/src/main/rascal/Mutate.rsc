module Mutate
// Helpers shared by the mutators (Type1Mutator, Type2Mutator, ...)
import ParseTree;
import IO;
import List;
import String;
import util::Math;
import lang::java::\syntax::Java15;
import vis::Text;

// GenAI: Influenced our search for a rascal example(link provided), where they constructed
// the pattern of a layout node.
bool isLayout(Tree t){
    if (appl(prod(\layouts(_), _, _), _) := t){ // https://www.rascal-mpl.org/docs/Library/analysis/grammars/LOC/
        // print("     ISLAYOUT HERE       "); 
        // print("t is: <t>"); 
        // println("pretty tree is" + prettyTree(t, \layout=true, literals=true));
        return true; 
    }
    return false; 
}

// Replace a layout node with a random choice; appl(rule, chars) builds the new node.
Tree mutateLayout(Tree t) { // make sure every option of a layout e.g. removinng a space
    str old = "<t>";
    if (old == "") return t; // keep empty gaps, so ++ isn't split into + +
    list[str] choices = [old + "  ", old + "/* t1 */ ", old]; // widen, add comment, keep; never removes a line break
    // Creating a replacement node. t.prod is the rule we want, namely LAYOUTLIST.
    // chars gives us something like [32, 47, 42, 32, 116, 49, 32, 42, 47, 32]
    // grabbing each integer representation and making a list  [char(32), char(47), char(42), …] for the tree node
    return appl(t.prod, [char(c) | c <- chars(choices[arbInt(size(choices))])]);  // https://www.rascal-mpl.org/docs/Library/ParseTree/
}

// GenAI: Influenced our approach in using a nonTerminal within a grammar to also be used as a type to match (within a descent pattern match). This led us to utilize the MethodDec nonterminal to be used as a 
// pattern to match. Also was informed on how to use the .args value of a tree to retrieve the direct children only. 
str methodName(MethodDec m) {
    for (/MethodDecHead h := m){
        // print("         HEREEEE       "); 
        // print("     methodDecHead is:        <h>"); 
        // println("pretty tree is:" + prettyTree(h, \layout=true, literals=true));
        list[str] ids = ["<i>" | Id i <- h.args];
        if(size(ids) > 0){
            // print("the id is: " + ids[0]); 
            return ids[0]; 
        }
    }
    return "";
}
MethodDec findMethod(Tree fileTree, str name) {
    for (/MethodDec m := fileTree){ // for every method declaration "m" in the file tree: example here https://www.rascal-mpl.org/docs/Rascal/Patterns/Descendant/
        if (methodName(m) == name){ // descendant pattern on a tree with a condition. For every method declaration within the tree, if it matches the name
            return m; 
        }
    }
    throw "method <name> not found"; // In the event that a methoDec with the name appears... We throw https://www.rascal-mpl.org/docs/Rascal/Statements/Throw/
}

int countLines(str s){  // findAll returns the indices of a character within a string. https://www.rascal-mpl.org/docs/Library/String/#String-findAll
    return size(findAll(s, "\n")); // size of such indices list will be the amount of times "\n" appears https://www.rascal-mpl.org/docs/Library/List/#List-size
}

// Insert mutant before the class's last "}" (other ranges stay valid); return text, start, end line.
tuple[str text, int s, int e] injectBeforeLastBrace(str b, str mutant) {
    int cut = findLast(b, "}"); // Find the index of the last closing bracket. For 85.java this is 6090. https://www.rascal-mpl.org/docs/Library/String/#String-findLast
    str before = substring(b, 0, cut); // gets everything between indices 0 and 6090 https://www.rascal-mpl.org/docs/Library/String/#String-substring
    str after = substring(b, cut); // gets everything between 6090 and last index of the file.
    int s = countLines(before) + 2; // Startline. we want a newline before and after the mutant.  "\n" + mutant + "\n"
    int e = s + countLines(mutant); // Endline. In special cases s and e will be equal. This is if the mutant itself has no line breaks e.g. void /* t1 */ iys ( char   qtc /* t1 */ ,   char /* t1 */ gij , /* t1 */ short   yel ) {   int   lbc /* t1 */ ; }
    return <before + "\n    " + mutant + "\n" + after, s, e>;
}

// Pick a random .java file from the folder
str pickFileAtRandom(loc dir) {
    // endsWith https://www.rascal-mpl.org/docs/Library/String/#String-endsWith
    list[str] files = [f | f <- listEntries(dir), endsWith(f, ".java")]; // listEntries https://www.rascal-mpl.org/docs/Library/IO/#IO-listEntries
    return files[arbInt(size(files))];
}

// Pick a random method name from a file
str pickMethodAtRandom(loc file) {
    // descendant pattern matching https://www.rascal-mpl.org/docs/Rascal/Patterns/Descendant/ where we specify a node by type
    Tree fileTree =  parse(#start[CompilationUnit], file, allowAmbiguity=true);
    list[str] names = [methodName(m) | /MethodDec m := fileTree]; // list comprehension. Uses "methodName" to convert each method declaration into just its name as a string. 
    return names[arbInt(size(names))];
}
