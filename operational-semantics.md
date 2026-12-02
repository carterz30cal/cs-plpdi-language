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