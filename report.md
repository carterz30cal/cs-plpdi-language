# Inhale - A lazyish typed interpreted language
[github link](https://github.com/carterz30cal/cs-plpdi-language)

hash: (latest, will provide a concrete hash in final report)

## Description
Inhale is a blend between functional and imperative languages that takes heavy inspiration from Haskell, whilst providing C-style syntax. Inhale intends to provide pure functions by ensuring arguments to functions are immutable.
Inhale features basic literal types, type constructors, functions, partially applied functions and a rudimentary form of input/output. Programs may be written in a style close to C, or a style close to Haskell, depending on user preference, and may be mix and matched at any time.
It has pattern matching! I was very happy with that, as it's probably my favourite feature of Haskell!

You could consider Inhale to be an extension of IMP, but I think there's enough separation for it to be its own thing, especially with the pattern matching. If we compare the two, my language adds pattern-matching, partial functions, types, laziness and type checking, which is quite the expansion!

The language has several gaps in its functionality, and a couple limitations. It does not feature while loops and lacks much in the way of syntactic sugar, although we do have the +=, -= family of the syntactic sugars available. It does allow for generics, although they may not be constrained by type (yet!). A Haskell-style prelude is included in the `examples` folder, to show how a couple basic data structures may be formed using type constructors and functions. Another limitation is that the language *guesses* the types of expressions, which forms only a very loose bound in most cases which may limit how expressive it can be. The language is also currently missing any form of string manipulation, so it's limited to using them as just literal labels - this is due to an initial design decision which has made operations too constrained in what type they may be, I might fix this in the future.

Variables are type-checked at runtime when declared and assigned to, which may be ignored by using the `any` type, which essentially acts as the base type for all other types. Type mismatch results in an error message being printed, but does not end the program. Variables are hidden by same-name variables in deeper scopes. 

There is no built-in error handling, beyond type mismatch and emission failure, which barely qualifies in my opinion. This makes debugging rather difficult!
Failed statements due to erroneous expressions will simply be skipped, which may cause cascading errors! This would be changed in a version 2. 

## Informal Syntax Discussion
Inhale writes like a blend between a functional and imperative language. Most programs would begin as a list of type and function definitions, which are typically functional in style; and then a series of imperative statements that utilise those definitions. There is also a very basic preprocessor that allows for C-style `#import`s. 

Statements are semi-colon separated and whitespace-agnostic, making it very similar to other C-family languages in that respect. This similarity continues with functions, which are called using round brackets and parameters, but Inhale differs in that you can partially call a function, by supplying only some of the parameters, and then that partial call may be passed as an expression to another part of the program. This allows for functional style statements like a `map` operation. 

Scoping is done using a passed-down `Context` object, which stores parameters, defined functions and constructors, and local variables. Laziness is achieved by 'freezing' the context, more formally known as a closure, which ensures that variable references are faithfully kept correct even when an expression is passed out of the original scope. The laziness also allows for infinite lists, which are near-trivial to define using a recursive function and will not halt the program when accessed appropriately. This manner of achieving laziness does consume a large amount of memory, as the context can grow quite large, but memory optimisation is out of the scope of this project.

Comments may also be included in programs, using either `//` or `/* */` blocks, as in C. They're simply ignored by the parser. 

Below is a basic example of an inefficient fibonacci implementation done in Inhale. I have also included a Haskell-style prelude in the `examples` folder of this repository, which contains a `list` implementation, as well as a rough `maybe` and `dict` implementation; which shows that generics can be faithfully produced in my language, which I think is pretty nice!
```inhale
// a simple fibonacci implementation
num function fibonacci 0 = 0;
num function fibonacci 1 = 1;
num function fibonacci n = fibonacci (n - 2) + fibonacci (n - 1);

// you could then call it and double it
let num result = fibonacci(8) * 2;
// which could then be output to the console
emit "fibonacci result" result;
```

## Formal Syntax
For starters, we have several metavariables:
- `x` for variable identifiers
- `f` for function identifiers
- `K` for constructor names
- `D` for type names (like the Defined constructor in the AST)
- `t` for type variables
- `n` for integer numbers
- `r` for reals
- `s` for strings
```
Types            T ::= num | int | float | str | bool | any | t | D[T...]
Literals         l ::= n | r | "s" | true | false
Patterns         p ::= _ | x | l | K[p...]
Expressions      e ::= l | x
                    | null                evaluation fails, used as a placeholder or sanity check
                    | f(e...)             this is a function call, which may be partial if there aren't enough arguments passed
                    | K[e...]             constructor, cannot be partial
                    | inhale "s"          read an expression from an input using this label "s", pretty insecure!
                    | -e                  negation
                    | e + e               addition
                    | e - e               subtraction
                    | e * e               multiplication
                    | e / e               division, integer if both e's evaluate to an integer type, float division otherwise
                    | e % e               integer modulo, using default Haskell ruleset
                    | e ^ e               to the power of
                    | !e                  not
                    | e == e              equality
                    | e != e              inequality
                    | e >= e              greater than or equal
                    | e > e               greater than
                    | e <= e              less than or equal
                    | e < e               less than
                    | e && e              and (short circuiting)
                    | e || e              or (short circuiting)
Statements       s ::= pass
                    | let T x                                       declaration
                    | let T x = e                                   declaration & assignment
                    | x = e                                         assignment (checks type)
                    | emit "s" e                                    output, with label
                    | if (e) {S}                                    if statement
                    | if (e) {S} else {S}                           if-else statement
                    | for (let T x = e, e, x = e) {S}               for loop
                    | T function f p... = {S return e;}             block function declaration with pattern
                    | T function f p... = e                         one line function declaration with pattern
                    | type D t... = K_1(T...) or ... or K_m(T...)   type declaration (Note: uses round brackets rather than square)
Sequence         S ::= ε | s; S
```
A program is just the outermost `Sequence`.
`...` abbreviates a set of the prefix letter, so `e...` is a possibly empty list of expressions, which is comma-separated for expressions and space-separated for the function patterns. 

## Operational Semantics
For the full operational semantics, please see `operational-semantics.md`.

## Implementation Details
The interpreter is written in Haskell, which seemed like a natural fit given both the similar style of the language I wanted to make and also how easily it works for making ASTs. I also found Cabal very nice to work with when developing the parser!

For the interpreter implementation, I made two main types: `Expr` and `Statement`, `Expr` holds all the different flavours of expression that can be evaluated to a value. `Statement` is the traditional imperative command, which executes and returns an updated `Context` object, which as stated earlier holds everything the program needs to run. When combined together, these are all that are needed to create a manner of reasonably expressive programs.

Now the parser, which is also written in Haskell but uses a library to handle the heavy details, is what converts a `String` into a `Sequence`, which is essentially just a list of `Statement`s. The parser uses megaparsec with backtracking, and my initial design decisions have forced syntactic separation between functions and constructors, which is why the syntax is a bit clunky.

To run the current implementation, `cabal run` will suffice in the main working directory, assuming of course both Cabal and Haskell are installed on the machine. 

## Example Code
Please see `list.otwo`, `maybe.otwo`, and `program.otwo` for a basic implementation of several common functions, a generic list type, and a generic maybe type.
Also included are rough examples of a dictionary type, a pair type and a few basic maths functions; but these are limited mostly to trivial implementations.

## AI
This project was made with some AI usage! 
My original syntax.txt file was written entirely by hand, as I wanted to structure my proposal in my head before getting an agent involved. The final report syntax was drafted by an AI using my existing syntax.txt and the interpreter code, then revised by me, as my original proposal in full Backus-Naur form was quite hard to read.

The operational semantics were produced with some AI assistance, as there ended up being quite a few different operations necessary to define/explain the language owing to its complexity. The Latex was painstakingly handwritten despite me wanting to tear my hair out.

The interpreter and syntax haskell files were mostly handwritten, with a small bit of help debugging issues as I went through it. This excludes the type inference code, as the original solution I implemented for this was somewhat naive and didn't work especially well, so I decided to see what claude could come up with. This worked out very well, and I'm happy with my attempt at implementing it before letting an AI take a crack at it.

The parser had some level of involvement from the beginning, mostly to give me a tutorial on Megaparsec and a refresher on monads, not to mention I implemented it before we covered it in the module, which may not have been the best move but here we are. The preprocessor/loader was mostly AI generated, as its not even slightly necessary and I just thought it would be a fun addition.

The wording of the report is my own and entirely hand written, but the final syntax and operational semantics had some AI involvement.

## Collaboration
I did not discuss my project with any current PLPDI students. I did, however, send a very excited message to several current & former students when my parser worked for the first time and then a further message when I thought it was bugged when it actually turned out that I had just coded the fibonacci sequence in my language wrong. 





