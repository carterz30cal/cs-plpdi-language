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
Stored expressions are closed, either by being a literal value, or through a closure $\langle{e, C`}\rangle$, which freezes the context so that the expression may be evaluated correctly.

### Syntax
$$
\textnormal{Closures  }c ::= \langle{e, C`}\rangle
$$
$$
\textnormal{Values    }v ::= l \;|\; K[c_1,...,c_n] \;|\; f\langle{c_1,...,c_k}\rangle\textnormal{  (k < arity of }f\textnormal{)}
$$

## Judgement forms
- $C \vdash e \to e`$: given the context $C$, expression $e$ evaluates one step to $e`$. Context is read-only here.
- $\langle{S,C}\rangle \to \langle{S`,C`}\rangle$: given a statement $S$, execute one step to the next statement $S`$ and update the context to $C'$

When we get to $\langle{\epsilon, C}\rangle$, the program is finished. 
Unsteppable expressions that aren't values are erroneous. In the interpreter, this evaluates to `Nothing`.

### Variables
$$
\textnormal{(Var)}\quad C \vdash x \to e \quad \textnormal{if }C(x)=(T,e)
$$
