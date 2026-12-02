# Inhale small-step operational semantics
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
- $imm$: the passed-in function parameters, which are immutable, which also map a name to a type-expression pair
- $funcs$: given a name, return the function's type and pattern clauses
- $cons$: constructor declarations
- $types$: type declarations

To lookup an expression in the context, I'll write $C(x)$, which first returns $imms(x)$, if present, otherwise it'll return the variable binding in the first frame of $vars$ that contains $x$. 
Stored expressions are closed, either by being a literal value, or through a closure $\langle{e, C'}\rangle$, which freezes the context so that the expression may be evaluated correctly.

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



## Judgement forms
- $C \vdash e \to e'$: given the context $C$, expression $e$ evaluates one step to $e`$. Context is read-only here.
- $\langle{S,C}\rangle \to \langle{S',C'}\rangle$: given a statement $S$, execute one step to the next statement $S`$ and update the context to $C'$

When we get to $\langle{\epsilon, C}\rangle$, the program is finished. 
Unsteppable expressions that aren't values are erroneous. In the interpreter, this evaluates to `Nothing`.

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
I'm defining $\oplus \in \{+,-,*,/,\%,\hat{}\,\}$, to be concise and avoid repetition.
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