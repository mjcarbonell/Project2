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
// the pattern of a layout node. Was also useful in understanding how a node was constructed in the first place. Such as here in the "A" example https://www.rascal-mpl.org/docs/Library/ParseTree/
// where we became familiar with constructing a node by specifying an application node, production rule, and the children of that production rule. 
bool isLayout(Tree t){
    if (appl(prod(\layouts(_), _, _), _) := t){ // https://www.rascal-mpl.org/docs/Library/analysis/grammars/LOC/
        // print("     ISLAYOUT HERE       "); 
        // print("t is: <t>"); 
        // println("pretty tree is" + prettyTree(t, \layout=true, literals=true));
        return true; 
    }
    return false; 
}
Tree mutateLayout(Tree methodNode) { 
    str oldNode = "<methodNode>";
    if (oldNode == "") return methodNode; // keep empty gaps, so ++ isn't split into + +
    list[str] choices = [oldNode + "  ", oldNode + "/* t1 */ ", oldNode]; // can have the original + space, original + comment, or original. 
    // Creating a replacement node. methodNode.prod is the rule we want, namely LAYOUTLIST.
    str mutantChoice = choices[arbInt(size(choices))];  // arbitrary integer https://www.rascal-mpl.org/docs/Library/util/Math/#util-Math-arbInt
    // print("     mutantChoice: <mutantChoice>" ) ; 
    // print("CHARS    :" + chars(mutantChoice);
    // print("methodNode.prod   <methodNode.prod>"); 
    return appl(methodNode.prod, [char(c) | c <- chars(mutantChoice)]); //  the example with the grammar "A" being parsed with the content "a" proved to be immensely helpful. https://www.rascal-mpl.org/docs/Library/ParseTree/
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

int countLines(str s){   
    list[int] newLines = findAll(s, "\n");  // findAll returns the indices of the specified character that occur in a given string. https://www.rascal-mpl.org/docs/Library/String/#String-findAll
    return size(newLines); // the size() of the list equates to the amount of lines https://www.rascal-mpl.org/docs/Library/List/#List-size
}

// GenAI: Influenced our search in finding the "findLast" method and others in the "String" Rascal library. 
tuple[str text, int s, int e] injectBeforeLastBrace(str b, str mutant) { 
    int lastBracketIndex = findLast(b, "}"); // Find the index of the last closing bracket.  https://www.rascal-mpl.org/docs/Library/String/#String-findLast
    // substring() method proved to be immensely helpful in organizing the two components required for an injection, "before" the closing bracket and "after". 
    
    str before = substring(b, 0, lastBracketIndex); // this is "class Gen...." https://www.rascal-mpl.org/docs/Library/String/#String-substring
    str after = substring(b, lastBracketIndex); // This is "}..."
    // print("BEFORE IS " + before); 
    // print("AFTER IS " + after); 
    
    int s = countLines(before) + 2; // startline is equal to the existing newlines plus 2 new ones.  "\n" + mutant + "\n"
    int e = s + countLines(mutant); // endline is equal to the existing newlines plus the mutant newlines in the mutant. 
    tuple[str text, int s, int e] result =  <before + "\n    " + mutant + "\n" + after, s, e> ; // tuple declarations https://www.rascal-mpl.org/docs/Rascal/Expressions/Values/Tuple/
    // print("STARTLINE IS : <s>"); 
    // print("ENDLINE IS : <e>"); 
    // print("result is: <result>" ); 
    return result;
}

str pickMethodAtRandom(loc file) {
    // descendant pattern matching https://www.rascal-mpl.org/docs/Rascal/Patterns/Descendant/ where we specify a node by type
    Tree fileTree =  parse(#start[CompilationUnit], file);
    list[str] names = []; 
    for(/MethodDec m := fileTree){ // descendant pattern matching for method declarations, appending the name of each one to names
        names += methodName(m); 
    }
    return names[arbInt(size(names))]; // arbitrary integer up to size of names to return a random index within names.... returning a name
}
