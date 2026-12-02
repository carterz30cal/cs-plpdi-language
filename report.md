# Inhale - A lazyish typed interpreted language
[github link](https://github.com/carterz30cal/cs-plpdi-language)

hash: (latest, will provide a concrete hash in final report)

## Description
Inhale is a blend between functional and imperative languages that takes heavy inspiration from Haskell, whilst providing C-style syntax. Inhale intends to provide pure functions by ensuring arguments to functions are immutable.
Inhale features basic literal types, type constructors, functions, partially applied functions and a rudimentary form of input/output. Programs may be written in a style close to C, or a style close to Haskell, depending on user preference, and may be mix and matched at any time.
It has pattern matching! I was very happy with that, as it's probably my favourite feature of Haskell!

You could consider Inhale to be an extension of IMP, but I think there's enough separation for it to be its own thing, especially with the pattern matching. If we compare the two, my language adds pattern-matching, partially applied functions, types, call-by-name laziness and type checking, which is quite the expansion!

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
Here is the context, the judgement forms and a couple of the semantics defined. The rest may be found in the appendix at the bottom of the page, or in `operational-semantics.md`.

Context is the record of the local variables, immutable function parameters, function definitions, type definitions and constructors.
Formally:
$$
C = (\mathit{vars}, \mathit{imm}, \mathit{funcs}, \mathit{cons}, \mathit{types})
$$
where
- $vars$: a stack of frames, with the innermost frame first, that each map a name to a type-expression pair
- $imms$: the passed-in function parameters, which are immutable, which also map a name to a type-expression pair
- $funcs$: given a name, return the function's type and pattern clauses
- $cons$: constructor declarations
- $types$: type declarations

To lookup an expression in the context, I'll write $C(x)$, which first returns $imms(x)$, if present, otherwise it'll return the variable binding in the first frame of $vars$ that contains $x$. 
Stored expressions are closed, either by being a literal value, or through a closure $\langle e, C'\rangle$, which freezes the context so that the expression may be evaluated correctly.

### Judgement forms
- $C \vdash e \to e'$: given the context $C$, expression $e$ evaluates one step to $e`$. Context is read-only here.
- $\langle{S,C}\rangle \to \langle{S',C'}\rangle$: given a statement $S$, execute one step to the next statement $S`$ and update the context to $C'$

When we get to $\langle \epsilon, C\rangle$, the program is finished. 
Unsteppable expressions that aren't values are erroneous. In the interpreter, this evaluates to `Nothing`.

$$
\textnormal{(Var)}\quad C \vdash x \to e \quad \textnormal{if }C(x)=(T,e)
$$

$$
\textnormal{(Clo)}\quad \dfrac{C'\vdash e \to e'}{C\vdash \langle{e,C'}\rangle{} \to \langle{e',C'}\rangle{}}
$$

$$
\textnormal{(Clo-Val)}\quad C \vdash \langle{v, C'}\rangle{}\to v
$$

$$
\textnormal{(Call)}\quad C \vdash f(e_1..e_n) \to \{S_b; \texttt{return}\ e_r\}_{Cf}
\qquad 
\textnormal{if } n = arity(f)\ \textnormal{using the first appropriate clause in source order with n patterns}
$$
A call with more than $arity(f)$ arguments is stuck and fails.
Similarly, if no pattern match can be found, we're also stuck.

$$
\textnormal{(Call-Partial)}\quad C \vdash f(e_1..e_n) \to f\langle freeze(e_1)..freeze(e_n)\rangle
\qquad
\textnormal{if}\ f \in funcs \textnormal{and}\ n < arity(f)
$$

$$
\textnormal{(Partial-App)}\quad C \vdash f(e_1..e_n) \to g(c_1..c_k, freeze(e_1)..freeze(e_n))
\qquad
\textnormal{if}\ f \notin funcs \textnormal{ and the types match}
$$

$$
\textnormal{(If-True)}\quad \langle \texttt{if }(\texttt{true}) \{S_1\} \texttt{else } \{S_2\};S,C\rangle \to \langle S_1\cdot (pop;S), push(C)\rangle
$$

$$
\textnormal{(Emit)}\quad \langle \texttt{emit "s"}\,e;S,C \rangle \to \langle S,C\rangle \textnormal{if }C \vdash e \to v
$$

$$
\textnormal{(Err)}\quad \langle s;S,C\rangle \to_{err} \langle S,C\rangle
\qquad \textnormal{if no other rule can be applied}
$$

The implementation matches the semantics if you follow the small steps defined to the conclusion, as the interpreter would be closer to a big-step style. 
There is a clear mapping, like this:
- Var, Clo, Clo-Va: `evaluate (Variable _)`, `evaluate (Node e c) _ = evaluate e c`
- Op, Neg, Comp: `arithmetic`, `add`/`sub`/..., `truth`
- Not, And, Or, Eq: `truth`, `equality`
- Cons: `evaluate (Construct ...)`
- Call, Call-Partial, Partial-App: `evaluate (Call ...)`
- pattern matching: `matchPattern`
- Body, Return: `invoke`, `execute`, `evaluate`
- statements: `execute`, `scope`/`descope`, `freeze`
- Err: anywhere that errors (mostly type checking, emitting)

## Implementation Details
The interpreter is written in Haskell, which seemed like a natural fit given both the similar style of the language I wanted to make and also how easily it works for making ASTs. I also found Cabal very nice to work with when developing the parser!

For the interpreter implementation, I made two main types: `Expr` and `Statement`, `Expr` holds all the different flavours of expression that can be evaluated to a value. `Statement` is the traditional imperative command, which executes and returns an updated `Context` object, which as stated earlier holds everything the program needs to run. When combined together, these are all that are needed to create a manner of reasonably expressive programs. 

Now the parser, which is also written in Haskell but uses a library to handle the heavy details, is what converts a `String` into a `Sequence`, which is essentially just a list of `Statement`s. The parser uses megaparsec with backtracking, and my initial design decisions have forced syntactic separation between functions and constructors, which is why the syntax is a bit clunky.

To run the current implementation, `cabal run` will suffice in the main working directory, assuming of course both Cabal and Haskell are installed on the machine. 

On a more useful level, integers and floats are defined as Haskell unbounded `Integer`s and `Double`s respectively. Strings use, well, `String`. Standard Haskell limitations to those types apply here too. One other limitation is that `^` on `int` types will error, due to an implementation error. 

## Example Code
Please see `list.otwo`, `maybe.otwo`, and `program.otwo` for a basic implementation of several common functions, a generic list type, and a generic maybe type.
Also included are rough examples of a dictionary type, a pair type and a few basic maths functions; but these are limited mostly to trivial implementations.

## AI
This project was made with some AI usage! 
My original syntax.txt file was written entirely by hand, as I wanted to structure my proposal in my head before getting an agent involved. The final report syntax was drafted by an AI using my existing syntax.txt and the interpreter code, then revised by me, as my original proposal in full Backus-Naur form was quite hard to read.

The operational semantics were produced with some AI assistance, as there ended up being quite a few different operations necessary to define/explain the language owing to its complexity. The Latex was painstakingly handwritten despite me wanting to tear my hair out.

The interpreter and syntax haskell files were mostly handwritten, with some help debugging issues as I went through it. This excludes the type inference code, as the original solution I implemented for this was somewhat naive and didn't work especially well, so I decided to see what claude could come up with. This worked out very well, and I'm happy with my attempt at implementing it before letting an AI take a crack at it.

The parser had some level of involvement from the beginning, mostly to give me a tutorial on Megaparsec and a refresher on monads, not to mention I implemented it before we covered it in the module, which may not have been the best move but here we are. The preprocessor/loader was mostly AI generated, as its not even slightly necessary and I just thought it would be a fun addition.

The wording of the report is my own and entirely hand written, but the final syntax and operational semantics had some AI involvement.

## Collaboration
I did not discuss my project with any current PLPDI students. I did, however, send a very excited message to several current & former students when my parser worked for the first time and then a further message when I thought it was bugged when it actually turned out that I had just coded the fibonacci sequence in my language wrong. 



# Appendix

## Inhale small-step operational semantics
Firstly, the notation I'll use for this bit.
- types $T$
- type variables $t$
- literals $l$
- numbers $n$
- functions $f$
- constructors $K$

## Context
Context is the record of the local variables, immutable function parameters, function definitions, type definitions and constructors.
Formally:
$$
C = (\mathit{vars}, \mathit{imm}, \mathit{funcs}, \mathit{cons}, \mathit{types})
$$
where
- $vars$: a stack of frames, with the innermost frame first, that each map a name to a type-expression pair
- $imms$: the passed-in function parameters, which are immutable, which also map a name to a type-expression pair
- $funcs$: given a name, return the function's type and pattern clauses
- $cons$: constructor declarations
- $types$: type declarations

To lookup an expression in the context, I'll write $C(x)$, which first returns $imms(x)$, if present, otherwise it'll return the variable binding in the first frame of $vars$ that contains $x$. 
Stored expressions are closed, either by being a literal value, or through a closure $\langle e, C'\rangle$, which freezes the context so that the expression may be evaluated correctly.

## Syntax
$$
\begin{array}{lrcl}
\textnormal{Closures} & c & ::= & \langle e, C \rangle \\
\textnormal{Values} & v & ::= & l \mid K\langle c_1, \dots, c_n \rangle \mid f\langle c_1, \dots, c_k \rangle \quad (k < arity(f)) \\
\textnormal{Expressions} & e & ::= & \dots \mid c \mid \{S;\ \texttt{return}\ e\}_C \\
\textnormal{Statements} & s & ::= & \dots \mid \texttt{pop} \mid \texttt{loop}(e,s,S) \\
\end{array}
$$
Notes:
- $\{S; \texttt{return}\ e\}$ is a function body, still within its context $C$. 
- $\texttt{pop}$ closes up a block scope

### Helpers
- $arity(f)$ tells us the number of patterns on $f$.
- $push(C)$ adds an empty outer frame to $vars$, $pop(C)$ removes the innermost frame
- $declare(C,x,b)$ binds $x \to b$ in the innermost frame, replacing an existing binding of $x$ if one exists.
- $freeze_C(e)$ returns $e$ if e is a literal or closure, and otherwise returns $\langle e,C\rangle$. 
- $update(C,x,b)$ 



## Judgement forms
- $C \vdash e \to e'$: given the context $C$, expression $e$ evaluates one step to $e`$. Context is read-only here.
- $\langle{S,C}\rangle \to \langle{S',C'}\rangle$: given a statement $S$, execute one step to the next statement $S`$ and update the context to $C'$

When we get to $\langle \epsilon, C\rangle$, the program is finished. 
Unsteppable expressions that aren't values are erroneous. In the interpreter, this evaluates to `Nothing`.

## Expressions

### Variables
$$
\textnormal{(Var)}\quad C \vdash x \to e \quad \textnormal{if }C(x)=(T,e)
$$

### Closures
$$
\textnormal{(Clo)}\quad \dfrac{C'\vdash e \to e'}{C\vdash \langle{e,C'}\rangle{} \to \langle{e',C'}\rangle{}}
$$

$$
\textnormal{(Clo-Val)}\quad C \vdash \langle{v, C'}\rangle{}\to v
$$

### Arithmetic
I'm defining $\oplus \in \{+,-,*,/,\%,\hat{}\,\}$, to be concise and avoid repetition. Also use Op-L, Op-R for the comparisons in the next section
$$
\textnormal{(Op-L)}\quad \dfrac{C \vdash e_1 \to e_1'}{C \vdash e_1 \oplus e_2 \to e_1' \oplus e_2}
\qquad
\textnormal{(Op-R)}\quad \dfrac{C \vdash e_2 \to e_2'}{C \vdash v_1 \oplus e_2 \to v_1 \oplus e_2'}
$$
$$
\textnormal{(Op)}\quad C \vdash n_1 \oplus n_2 \to n \quad \textnormal{where } n = n_1 \oplus n_2
$$
Notes on op:
- combining an integer with a float implicitly casts the integer to a float
- / on integers is floor divison
- % only works on integers
- expression gets stuck if you try dividing by 0 and i will cry

$$
\textnormal{(Neg-Exp)}\quad \dfrac{C \vdash e \to e'}{C \vdash -e \to -e'}
\qquad
\textnormal{(Neg-Num)}\quad C \vdash -n \to (-n)
$$

### Comparison/Booleans
$$
\textnormal{(Not-E)}\quad \dfrac{C \vdash e \to e'}{C \vdash !e \to !e'}
\qquad
\textnormal{(Not-True)}\quad !\texttt{true} \to \texttt{false}
\qquad
\textnormal{(Not-False)}\quad !\texttt{false} \to \texttt{true}
$$

$$
\textnormal{(And-L)}\quad \dfrac{C \vdash e_1 \to e'_1}{C \vdash e_1 \&\& e_2 \to e'_1 \&\& e_2}
\qquad 
\textnormal{(And-False)}\quad C \vdash \texttt{false} \&\& e_2 \to \texttt{false}
$$
$$
\textnormal{(And-R)}\quad \dfrac{C \vdash e_2 \to e'_2}{C \vdash \texttt{true} \&\& e_2 \to \texttt{true} \&\& e'_2}
\qquad
\textnormal{(And-True)}\quad C \vdash \texttt{true} \&\& b \to b
$$

$$
\textnormal{(Or-L)}\quad \dfrac{C \vdash e_1 \to e'_1}{C \vdash e_1 \mid\mid e_2 \to e'_1 \mid\mid e_2}
\qquad 
\textnormal{(Or-True)}\quad C \vdash \texttt{true} \mid\mid e_2 \to \texttt{true}
$$
$$
\textnormal{(Or-R)}\quad \dfrac{C \vdash e_2 \to e'_2}{C \vdash \texttt{false} \mid\mid e_2 \to \texttt{false} \mid\mid e'_2}
\qquad
\textnormal{(Or-False)}\quad C \vdash \texttt{false} \mid\mid b \to b
$$

Both of these are short circuiting

#### Ordering
Here $\oplus$ becomes $\oplus \in \{<, \leq, >, \geq\}$. Step with Op-L, Op-R.
$$
\textnormal{(Comp)}\quad C \vdash n_1 \oplus n_2 \to b
\qquad
\textnormal{where}\, n_1,n_2\, \textnormal{are either both integers or floats, and }\, b = (n_1 \oplus n_2)
$$

$$
\textnormal{(Eq)}\quad C \vdash v_1 == v_2 \to
\begin{cases}
\texttt{true} & \textnormal{if } v_1 \equiv_C v_2 \\
\texttt{false} & \textnormal{otherwise}
\end{cases}
\qquad
\textnormal{Not-Eq is the same with inverted results}
$$

### Inhale
$$
\textnormal{(Inhale)}\quad C \vdash \texttt{inhale "s"} \to e
\qquad
\textnormal{showing a prompt and assuming the response is parsed correctly}
$$

### Constructors
$$
\textnormal{(Con)}\quad C \vdash K[e_1,\dots,e_n] \to K \langle \langle e_1,C\rangle,\dots,\langle e_n,C\rangle \rangle
\qquad
\textnormal{if K is declared with n fields}
$$

## Functions
Pattern matching is written as $C \vdash p \lhd c \Rightarrow \sigma$
$$
\textnormal{(Match-Wildcard)}\quad C \vdash \_ \lhd c \Rightarrow \emptyset
\qquad
\textnormal{(Match-Bind)}\quad C \vdash x \lhd c \Rightarrow \{x \to (guess_C(c), c)\}
$$

$$
\textnormal{(Match-Literal)}\quad \dfrac{C \vdash c \to^* l}{C \vdash l \lhd c \Rightarrow \emptyset}
\qquad
\textnormal{(Match-Cons)}\quad \dfrac{C \vdash c \to^* K\langle c_1..c_n\rangle\quad C \vdash p_i \lhd c_i \Rightarrow \sigma_i (1 \leq i \leq n)}
{C \vdash K[p_1..p_n] \lhd c \Rightarrow \sigma_1 \cup \dots \cup \sigma_n}
$$
Note: Literal and constructor patterns force an evaluation of their argument.

### Calls
$$
\textnormal{(Call)}\quad C \vdash f(e_1..e_n) \to \{S_b; \texttt{return}\ e_r\}_{Cf}
\qquad 
\textnormal{if } n = arity(f)\ \textnormal{using the first appropriate clause in source order with n patterns}
$$
A call with more than $arity(f)$ arguments is stuck and fails.
Similarly, if no pattern match can be found, we're also stuck.

$$
\textnormal{(Call-Partial)}\quad C \vdash f(e_1..e_n) \to f\langle freeze(e_1)..freeze(e_n)\rangle
\qquad
\textnormal{if}\ f \in funcs \textnormal{and}\ n < arity(f)
$$

$$
\textnormal{(Partial-App)}\quad C \vdash f(e_1..e_n) \to g(c_1..c_k, freeze(e_1)..freeze(e_n))
\qquad
\textnormal{if}\ f \notin funcs \textnormal{ and the types match}
$$

### Function body
$$
\textnormal{(Body)}\quad \dfrac{\langle S,C_f\rangle \to \langle S',C'_f\rangle}
{C \vdash \{S; \texttt{return}\ e\}_{Cf} \to \{S'; \texttt{return}\ e\}_{C'_f}}
\qquad
\textnormal{(Return)}\quad C \vdash \{\epsilon ; \texttt{return}\ e\}_{C_f} \to \langle e, C_f\rangle
$$

## Statements
$$
\textnormal{(Pass)}\quad \langle \texttt{pass};\,S,\,C \rangle \to \langle S,C\rangle
\qquad
\textnormal{(Pop)}\quad \langle \texttt{pop};\,S,C\rangle \to \langle S, pop(C)\rangle
$$

$$
\textnormal{(Let)}\quad \langle \texttt{let}\,T\,x;\,S,C\rangle \to \langle S,declare(C,x,(T,null))\rangle
$$

$$
\textnormal{(Let-Assign)}\quad \langle \texttt{let}\,T\,x=e;\,S,C\rangle \to \langle S,declare(C,x,(T, freeze_c(e)))\rangle
\qquad \textnormal{if the inferred type of e can be coerced to T}
$$

$$
\textnormal{(Assign)}\quad \langle x=e;S,C\rangle \to \langle S, update(C,x,(T_x,\langle e,C\rangle))\rangle
\qquad \textnormal{if the guessed type of e can be coerced to }T_x
$$
### Output
$$
\textnormal{(Emit)}\quad \langle \texttt{emit "s"}\,e;S,C \rangle \to \langle S,C\rangle \textnormal{if }C \vdash e \to v
$$
### Conditionals
$$
\textnormal{(If-Exp)}\quad \dfrac{C \vdash e \to e'}{\langle \texttt{if }(e) \{S_1\} \texttt{else } \{S_2\};S,C\rangle \to \langle \texttt{if }(e')\{S_1\} \texttt{else }\{S_2\};S,C\rangle}
$$
$$
\textnormal{(If-True)}\quad \langle \texttt{if }(\texttt{true}) \{S_1\} \texttt{else } \{S_2\};S,C\rangle \to \langle S_1\cdot (pop;S), push(C)\rangle
$$
$$
\textnormal{(If-False)}\quad \langle \texttt{if }(\texttt{false}) \{S_1\} \texttt{else } \{S_2\};S,C\rangle \to \langle S_2\cdot (pop;S), push(C)\rangle
$$

### Function & Type Definition
$$
\textnormal{(Fun)}\quad \langle T\ \texttt{function}\ f\ \bar p = \{S_b\ \texttt{return}\ e;\};S,C\rangle
\to \langle S,C[\ funcs(f) := (T, cl \cdot [(\bar p , S_b, e)])\ ]\rangle
$$
This works if $f$ is a new function or if pattern clauses already exist in the context. New definitions go at the end to assure source-order matches. 

$$
\textnormal{(Type)}\quad \langle \texttt{type}\ D\ \bar t = K_1(\bar T_1)\ \texttt{or}\ \dots \ K_m(\bar T_m);S,C\rangle 
\to \langle S,C'\rangle
\qquad
\textnormal{if } D \notin types
$$
This adds $D$ to the types list in the context, and $K$ to the constructors list also in the context.

### Error
$$
\textnormal{(Err)}\quad \langle s;S,C\rangle \to_{err} \langle S,C\rangle
\qquad \textnormal{if no other rule can be applied}
$$
Basically the program just skips the statement and carries on (not best practice i know). 




