# Mutation
Time Spent: 500 mins 

To build the Mutation portion of the project, we knew we could rely on the previously designed generator "Generation.rsc". It provided files Gen1.java, Gen2.java,...GenN.java within the "BenchmarkGeneration/CustomDataSet/default" folder. That said, the only role that our mutator had to play was to simply digest the dataset in pairs, namey (Gen1.java, Gen2.java),...(GenN-1.java,GenN.java). Thus, the odd(left) file is responsible for providing an original fragment that is to be mutated and injected into the even(right) file. 


## Properties 
1."isLayout" is a property that takes in a tree 't' as an input to output a boolean. The boolean will be "true" if the pattern of the 't' matches the layout node of the shape node appl(prod(\layouts(_), _, _), _). If the pattern is outside the bounds of the pattern, e.g. a MethodDecHead it will return "false". 

Sources that helped for this design can be found below:  
1. https://www.rascal-mpl.org/docs/Rascal/Expressions/Values/Boolean/Match/ (helped with pattern matching utilizing ":=" 
2. https://www.rascal-mpl.org/docs/Library/analysis/grammars/LOC/ (main source, provided an example if "isLayout" 
3. GenAI was used to inform us on a way to pattern match a tree node to a layout node. This brought more clarification on the shape of a layout node. 


   

