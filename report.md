# Inhale - A lazyish typed interpreted language
[github link](https://github.com/carterz30cal/cs-plpdi-language)

hash: (latest, will provide a concrete hash in final report)

## Description
Inhale is a blend between functional and imperative languages that takes heavy inspiration from Haskell, whilst providing C-style syntax. Inhale intends to provide pure functions by ensuring arguments to functions are immutable.
Inhale features basic literal types, type constructors, functions, partially applied functions and a rudimentary form of input/output. Programs may be written in a style close to C, or a style close to Haskell, depending on user preference, and may be mix and matched at any time.
It has pattern matching! I was very happy with that, as it's probably my favourite feature of Haskell!

The language has several gaps in it's functionality, and a couple limitations. It does not feature while loops and lacks much in the way of syntactic sugar, although we do have the +=, -= family of the syntactic sugars available. It does allow for generics, although they may not be constrained by type (yet!). A Haskell-style prelude is included in the `examples` folder, to show how a couple basic data structures may be formed using type constructors and functions. Another limitation is that the language *guesses* the types of expressions, which forms only a very loose bound in most cases which may limit how expressive it can be. The language is also currently missing any form of string manipulation, so it's limited to using them as just literal labels - this is due to an initial design decision which has made operations too constrained in what type they may be, I might fix this in the future.

Variables are statically typed, but you can approximate dynamic typing by just assigning the variable as the `any` type, which accepts any other type. You could consider the `any` type as the base type for all subtypes, like `num` is for `int` and `float`, or alternatively you could consider it to the be the equivalent of the `Object` base class in Java. Variables may also be hidden by same-name variables in deeper scopes.

There is no built-in error handling, beyond type mismatch and emission failure, which barely qualifies in my opinion. This makes debugging rather difficult!

## Syntax
The language writes like a blend between functional and imperative languages. Most programs would begin as a list of type definitions and functions definitions, and then a series of imperative statements that utilise those definitions and any imported definitions. 

Statements are semi-colon separated and whitespace-agnostic, functions are called (or partially called) using round brackets and constructors can be utilised using square brackets. Calling a function creates a new variable scope within the global `Context` object, which allows for local variable use without leakage or affecting the outer scopes. It also passes in the parameters of the function as immutables, which are pattern matched to allow for some nice Haskell-style functions whilst keeping them immutable to ensure the purity of the functions. The `Context` also stores function definitions, types and type constructors - which allow for the instantiation of types. To ensure correctness whilst keeping the evaluation lazy, the expression creation 'freezes' the context of non-literal lazy expressions when necessary, which ensures that lazy expressions will evaluate correctly when reliant on variables that may change later on. This does consume a fair amount of memory, but optimisation is not in the scope of the project and it's a workable solution to the problem. 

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

As you can see, comments are done in C-style, so double slash for a single line comment. Multi-line comments are also supported, using classic /* */ syntax.

Variables and functions must be given typing, which can be one of the language's base types (`any`, `num`, `str`, `bool`, `int`, or `float`), or may be a user-defined type, constructed using the following syntax:

```inhale
// this is the definition for a generic list type. In this instance, a is an unbound type variable (so it can take any type passed in). 
// it does require all elements within the list to be of type a, so the list cannot contain nums and strings at the same time.
type list a = Empty or Cons(a, list[a]);
// a mix-match list could be constructed like so:
type mmlist any = MMEmpty or MMCons(any, mmlist[any]);

// due to lazy-evaluation, we can then create the infinite list of 1s like so
list[int] function ones = Cons[1, ones()];
// this will work perfectly fine for any function as long as it doesn't try and evaluate the whole list.
```

This shows that we can write programs in a functional style, but functions may also be formed in an imperative style as well, which may be more useful in some cases.
```inhale
num function fibontwo n = {
    let num r;
    if (n == 0) {r = 0;}
    else {
        if (n == 1) {r = 1;}
        else {
            r = fibontwo(n - 2) + fibontwo(n - 1);
        }
    }
    return r;
}
// the main constraint here is the return *must* be the last line of the function, which normally requires the use of a local result variable
// some may argue that this is the correct way to write a function anyway, but personally I think early-exit is fine in most cases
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
Expressions      e ::= l | x | null 
                    | f(e...)             this is a function call, which may be partial if there aren't enough arguments passed
                    | K[e...]             constructor, cannot be partial
                    | inhale "s"          read an expression from an input using this label "s", pretty insecure!
                    | (e)                 bracketed expression (implicit in AST)
                    | -e                  negation
                    | e + e               addition
                    | e - e               subtraction
                    | e * e               multiplication
                    | e / e               division, integer if both e's evaluate to an integer type, float division otherwise
                    | e % e               modulo, using default Haskell ruleset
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
                    Not sorted in evaluation order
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
                    | type D t... = K_1(T...) or ... or K_n(T...)   type declaration (Note: uses round brackets rather than square)
Sequence         S ::= ε | s; S
```
A program is just the outermost `Sequence`.
`...` abbreviates a set of the prefix letter, so `e...` is a list of expressions.

*I haven't got round to the operational semantics yet, i spent too long working on the interpreter and parser.*

## Implementation Details
The interpreter is written in Haskell, which seemed like a natural fit given both the similar style of the language I wanted to make and also how easily it works for making ASTs. I also found Cabal very nice to work with when developing the parser!

Within the interpreter implementation, we have two main types: `Expr` and `Statement`. `Expr` essentially holds all manner of expression with a resulting value, which could be a literal, a variable, a constructed type, a function call, anything really. `Statement`, on the other hand, is the traditional imperative command - it executes and returns a new `Context`, which in my language holds the variables, the immutable arguments, the types, and the constructors.
When combined together, `Expr` and `Statement` are all that the interpreter needs to create a manner of reasonably expressive programs. 

Now the parser, which is also written in Haskell but uses a library to handle the heavy details, is what converts a `String` into a `Sequence`, which is essentially just a list of `Statement`s. This is a mostly context-free parser, which is why the syntax is a little clunky as there cannot be ambiguity within the types and my initial design decisions made constructors and functions different objects (that's the first thing i'd change in a version 2!)

## Example Code
Please see `list.otwo`, `maybe.otwo`, and `program.otwo` for a basic implementation of several common functions, a generic list type, and a generic maybe type.
Also included are rough examples of a dictionary type, a pair type and a few basic maths functions; but these are limited mostly to trivial implementations.

## AI
This project was made with some AI usage! The syntax was written entirely by hand, with some AI assistance in discovering typos and inconsistencies. 

The interpreter has some AI involvement, as I got further into the insanity of monads I found myself debugging with GPT-6 a fair bit. However the code was still majority written by myself, besides some smaller helper functions.

The parser had the most involvement, as it also delves into monad use a fair bit and I'll admit I didn't have the best understanding of this section of Haskell, as well as using an entirely new library for the first time! 

The preprocessor/loader was mostly AI generated, as it's not at all required for the coursework and I just thought it'd be fun.

The wording of the report is my own and hand written, but the syntax and operational semantics had some AI involvement in production. 

## Collaboration
I did not discuss my project with any current PLPDI students. I did, however, send a very excited message to several current & former students when my parser worked for the first time and then a further message when I thought it was bugged when it actually turned out that I had just coded the fibonacci sequence in my language wrong. 





