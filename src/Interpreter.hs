module Interpreter (execute, 
    Sequence(..), Statement(..), Context(..), Expr(..), Literal(..), 
    Type(..), BaseType(..), Constructor(..),
    Pattern(..),FunctionBody(..),
    ArithmeticOperation(..),
    TruthyOperation(..),
    Declaration(..), guess, exampleFactorialProgram, exampleContext) where

import Syntax
import Text.Megaparsec (errorBundlePretty)
import System.IO (hFlush, stdout)
import System.IO.Unsafe (unsafePerformIO)
import qualified Data.Text as Txt
import Data.Maybe (isJust)
import qualified Parser (parseExpr)
import Control.Monad (foldM)
import Control.Monad.State.Strict
import Control.Monad.Trans.Class (lift)

equality :: Maybe Result -> Maybe Result -> Context -> IO Bool
equality (Just (ResultLiteral l1)) (Just (ResultLiteral l2)) _ = pure (l1 == l2)
equality (Just (ResultConstruct n xs)) (Just (ResultConstruct m ys)) context
    | n /= m || length xs /= length ys = pure False
    | otherwise = do
        results <- mapM compareField (zip xs ys)
        pure (and results)
  where
    compareField (x, y) = do
        rx <- evaluate x context
        ry <- evaluate y context
        equality rx ry context

equality Nothing _ _ = pure False
equality _ Nothing _ = pure False
equality _ _ _ = pure False


type Substitution = [(String, Type)]

substitute :: Substitution -> Type -> Type
substitute sub t@(TypeVariable name) = 
    maybe t (substitute sub) (lookup name sub)

substitute sub (Defined name args) =
    Defined name (map (substitute sub) args)

substitute _ t@(Basic _) = t

unification :: Substitution -> Type -> Type -> Maybe Substitution
unification sub expected actual = 
    case (substitute sub expected, substitute sub actual) of
        (Basic Any, _) -> Just sub -- ignore, expects anything so will accept anything
        (_, Basic Any) -> Just sub -- hasn't been bound to anything and so we must accept

        (TypeVariable name, t) -> bind name t
        (t, TypeVariable name) -> bind name t

        (Basic exp, Basic act)
            | typeMatch (Basic act) (Basic exp) -> Just sub
            | otherwise -> Nothing
        -- basically, if the actual can be cast to the expected, we're happy, otherwise, we're unhappy.
        
        (Defined n xs, Defined m ys) 
            | n == m && length xs == length ys ->
                foldM (uncurry . unification) sub (zip xs ys)
            -- attempt to unify sub-constructors
        
        _ -> Nothing
    where
        bind name t 
            | t == TypeVariable name = Just sub
            | occurs name t = Nothing
            | otherwise = Just ((name, t) : sub)

        occurs name (TypeVariable other) = name == other
        occurs name (Defined _ args) = any (occurs name) args
        occurs _ (Basic _) = False
        
unifyFields :: [Type] -> [Type] -> Maybe Substitution
unifyFields expected actual
    | length expected /= length actual = Nothing
    | otherwise =
        foldM
            (\subst (e, a) -> unification subst e a)
            []
            (zip expected actual)


type InferM = StateT Int Maybe

freshen :: Int -> [String] -> [(String, Type)]
freshen n params =
    [ (param, TypeVariable ("$" ++ show n ++ ":" ++ param))
    | param <- params
    ]

inferType :: Context -> Expr -> InferM Type
inferType context (Literal lit) =
    pure (ltype lit)

inferType context (Call name _) = 
    case lookup name (functions context) of
        Just (returnType, _) -> pure returnType
        Nothing -> lift Nothing

inferType context (Variable name) =
    case variable name context of
        Just (t, _) -> pure t
        Nothing     -> lift Nothing

inferType context (Arithmetic (ArithmeticValue expr)) =
    inferType context expr

inferType _ (Arithmetic _) =
    pure (Basic Num)

inferType _ (Truth _) =
    pure (Basic Boolean)

inferType _ (Inhale _) = pure (Basic Any)

inferType context (Node expr capturedContext) =
    inferType capturedContext expr

inferType context (Construct constructorName fields) = do
    (owner, params, fieldTypes) <-
        case
            [ (typeName, typeParams, argTypes)
            | (typeName, (typeParams, constructors)) <- types context
            , Con name argTypes <- constructors
            , name == constructorName
            ] of
            found:_ -> pure found
            []      -> lift Nothing

    serial <- get
    put (serial + 1)

    let freshParams = freshen serial params
        instantiatedFields = map (substitute freshParams) fieldTypes
        resultType =
            Defined owner [substitute freshParams (TypeVariable p) | p <- params]

    actualTypes <- mapM (inferType context) fields

    subst <- foldM
        (\s (expected, actual) ->
            maybe (lift Nothing) pure (unification s expected actual))
        []
        (zip instantiatedFields actualTypes)

    pure (substitute subst resultType)



inferType _ _ =
    lift Nothing

inferTypeOf :: Context -> Expr -> Maybe Type
inferTypeOf context expr =
    evalStateT (inferType context expr) 0

typeMatch :: Type -> Type -> Bool
typeMatch (Basic Any) _ = True
typeMatch _ (Basic Any) = True
typeMatch (Basic Int)   (Basic Num) = True
typeMatch (Basic Float) (Basic Num) = True
typeMatch (Basic b1) (Basic b2) = b1 == b2
typeMatch (Defined n1 xs) (Defined n2 ys) =
    n1 == n2
    && length xs == length ys
    && and (zipWith typeMatch xs ys)
typeMatch _ _ = False

rtype :: Result -> Context -> Type
rtype (ResultLiteral (IntegerLiteral _)) _ = Basic Int
rtype (ResultLiteral (FloatLiteral _)) _ = Basic Float
rtype (ResultLiteral (StringLiteral _)) _ = Basic Str
rtype (ResultLiteral (BooleanLiteral _)) _ = Basic Boolean

ltype :: Literal -> Type
ltype (IntegerLiteral _) = Basic Int
ltype (FloatLiteral _) = Basic Float
ltype (StringLiteral _) = Basic Str
ltype (BooleanLiteral _) = Basic Boolean

cast :: Literal -> Type -> Maybe Literal
cast (IntegerLiteral i) (Basic Float) = Just (FloatLiteral (fromIntegral i))
cast (IntegerLiteral i) (Basic Str) = Just (StringLiteral (show i))
cast (FloatLiteral f) (Basic Str) = Just (StringLiteral (show f))
cast lit (Basic Any) = Just lit
cast lit _ = Just lit

cancast :: Type -> Type -> Bool
cancast (Basic Num) (Basic Int) = True
cancast (Basic Num) (Basic Float) = True
cancast (Basic Int) (Basic Float) = True
cancast (Basic Int) (Basic Str) = True
cancast (Basic Float) (Basic Str) = True
cancast (Basic Any) _ = True
cancast _ (Basic Any) = True
cancast _ _ = False


-- provides a sort of bound on what types an expression can have without evaluating?
guess :: Context -> Expr -> Type
guess context (Literal lit) = ltype lit
guess context (Variable name) = case variable name context of
    Just (t, _) -> t
    Nothing -> Basic Any
guess context (Call name _) = case lookup name (functions context) of
    Just (t, _) -> t
    Nothing -> Basic Any
-- figure this out properly later
guess context (Construct constructorName _) =
    case
        [ (typeName, typeVars)
        | (typeName, (typeVars, cons)) <- types context
        , Con declaredName _ <- cons
        , declaredName == constructorName
        ] of
        (typeName, typeVars) : _ ->
            Defined typeName (map TypeVariable typeVars)
        [] ->
            Basic Any
guess context (Arithmetic (ArithmeticValue v)) = guess context v
guess _ (Arithmetic _) = Basic Num
guess _ (Truth _) = Basic Boolean
guess _ _ = Basic Any

freeze :: Context -> Expr -> Expr
freeze _ node@(Node _ _) = node
freeze _ lit@(Literal l) = lit
freeze _ Empty = Empty
freeze _ inh@(Inhale input) = inh
freeze context expr = Node expr context

lookupInScopes :: String -> [[(String, (Type, Expr))]] -> Maybe (Type, Expr)
lookupInScopes _ [] = Nothing
lookupInScopes name (inner:outers) = 
    case lookup name inner of
        Just binding -> Just binding
        Nothing -> lookupInScopes name outers

scope :: Context -> Context
scope context = context {variables = [] : variables context}

descope :: Context -> Context
descope context = context {
    variables = case variables context of
        [] -> []
        _:outers -> outers
}


variable :: String -> Context -> Maybe (Type, Expr)
variable name context =
    case lookup name (immutables context) of
        Just binding -> Just binding
        Nothing      -> lookupInScopes name (variables context)

executeScope :: Sequence -> Context -> IO Context
executeScope statements context = do
    after <- execute statements (scope context)
    pure (descope after)

add :: Result -> Result -> Maybe Result
add (ResultLiteral left) (ResultLiteral right) = do
    if typeMatch (ltype left) (ltype right) then do
        case (left, right) of
            (IntegerLiteral l, IntegerLiteral r) ->
                Just (ResultLiteral (IntegerLiteral (l + r)))
            (FloatLiteral l, FloatLiteral r) ->
                Just (ResultLiteral (FloatLiteral (l + r)))
            _ -> Nothing
    else do
        let cleft = cast left (ltype right)
        let cright = cast right (ltype left)
        case (cleft, cright) of
            (Just l, Just r) -> add (ResultLiteral l) (ResultLiteral r)
            _ -> Nothing
add _ _ = Nothing

sub :: Result -> Result -> Maybe Result
sub (ResultLiteral left) (ResultLiteral right) = do
    if typeMatch (ltype left) (ltype right) then do
        case (left, right) of
            (IntegerLiteral l, IntegerLiteral r) ->
                Just (ResultLiteral (IntegerLiteral (l - r)))
            (FloatLiteral l, FloatLiteral r) ->
                Just (ResultLiteral (FloatLiteral (l - r)))
            _ -> Nothing
    else do
        let cleft = cast left (ltype right)
        let cright = cast right (ltype left)
        case (cleft, cright) of
            (Just l, Just r) -> sub (ResultLiteral l) (ResultLiteral r)
            _ -> Nothing
sub _ _ = Nothing

mult :: Result -> Result -> Maybe Result
mult (ResultLiteral left) (ResultLiteral right) = do
    if typeMatch (ltype left) (ltype right) then do
        case (left, right) of
            (IntegerLiteral l, IntegerLiteral r) ->
                Just (ResultLiteral (IntegerLiteral (l * r)))
            (FloatLiteral l, FloatLiteral r) ->
                Just (ResultLiteral (FloatLiteral (l * r)))
            _ -> Nothing
    else do
        let cleft = cast left (ltype right)
        let cright = cast right (ltype left)
        case (cleft, cright) of
            (Just l, Just r) -> mult (ResultLiteral l) (ResultLiteral r)
            _ -> Nothing
mult _ _ = Nothing

divide :: Result -> Result -> Maybe Result
divide (ResultLiteral left) (ResultLiteral right) = do
    if typeMatch (ltype left) (ltype right) then do
        case (left, right) of
            (IntegerLiteral l, IntegerLiteral r) ->
                if r == 0
                    then Nothing
                    else Just (ResultLiteral (IntegerLiteral (div l r)))
            (FloatLiteral l, FloatLiteral r) ->
                if r == 0
                    then Nothing
                    else Just (ResultLiteral (FloatLiteral (l / r)))
            _ -> Nothing
    else do
        let cleft = cast left (ltype right)
        let cright = cast right (ltype left)
        case (cleft, cright) of
            (Just l, Just r) -> divide (ResultLiteral l) (ResultLiteral r)
            _ -> Nothing
divide _ _ = Nothing

power :: Result -> Result -> Maybe Result
power (ResultLiteral left) (ResultLiteral right) = do
    if typeMatch (ltype left) (ltype right) then do
        case (left, right) of
            (IntegerLiteral l, IntegerLiteral r) ->
                Just (ResultLiteral (IntegerLiteral (l ^ r)))
            (FloatLiteral l, FloatLiteral r) ->
                Just (ResultLiteral (FloatLiteral (l ** r)))
            _ -> Nothing
    else do
        let cleft = cast left (ltype right)
        let cright = cast right (ltype left)
        case (cleft, cright) of
            (Just l, Just r) -> power (ResultLiteral l) (ResultLiteral r)
            _ -> Nothing
power _ _ = Nothing

modulo :: Result -> Result -> Maybe Result
modulo (ResultLiteral (IntegerLiteral l)) (ResultLiteral (IntegerLiteral r)) =
    if r == 0
        then Nothing
        else Just (ResultLiteral (IntegerLiteral (mod l r)))
modulo _ _ = Nothing

negation :: Result -> Maybe Result
negation (ResultLiteral (IntegerLiteral v)) = Just (ResultLiteral (IntegerLiteral (-v)))
negation (ResultLiteral (FloatLiteral v)) = Just (ResultLiteral (FloatLiteral (-v)))
negation _ = Nothing

arithmetic :: ArithmeticOperation Expr -> Context -> IO (Maybe Result)
arithmetic (ArithmeticValue expr) context = evaluate expr context
arithmetic (AddOp left right) context = do
    left <- arithmetic left context
    right <- arithmetic right context
    pure $ case (left, right) of
        (Just l, Just r) -> add l r
        _ -> Nothing
arithmetic (SubOp left right) context = do
    left <- arithmetic left context
    right <- arithmetic right context
    pure $ case (left, right) of
        (Just l, Just r) -> sub l r
        _ -> Nothing
arithmetic (MultiplyOp left right) context = do
    left <- arithmetic left context
    right <- arithmetic right context
    pure $ case (left, right) of
        (Just l, Just r) -> mult l r
        _ -> Nothing
arithmetic (DivideOp left right) context = do
    left <- arithmetic left context
    right <- arithmetic right context
    pure $ case (left, right) of
        (Just l, Just r) -> divide l r
        _ -> Nothing
arithmetic (PowOp left right) context = do
    left <- arithmetic left context
    right <- arithmetic right context
    pure $ case (left, right) of
        (Just l, Just r) -> power l r
        _ -> Nothing
arithmetic (ModuloOp left right) context = do
    left <- arithmetic left context
    right <- arithmetic right context
    pure $ case (left, right) of
        (Just l, Just r) -> modulo l r
        _ -> Nothing
arithmetic (NegateOp expr) context = do
    unit <- arithmetic expr context
    pure $ case unit of
        Nothing -> Nothing
        Just u -> negation u

truth :: TruthyOperation Expr -> Context -> IO (Maybe Result)
truth (TruthyValue e) context = evaluate e context
truth (NotOp expr) context = do
    result <- truth expr context
    pure $ case result of
        Just (ResultLiteral (BooleanLiteral v)) -> Just (ResultLiteral (BooleanLiteral (not v)))
        _ -> Nothing

truth (EqualOp left right) context = do
    l <- evaluate left context
    r <- evaluate right context
    eq <- equality l r context
    pure $ if eq
        then Just (ResultLiteral (BooleanLiteral True))
        else Just (ResultLiteral (BooleanLiteral False))

truth (NotEqualOp left right) context = do
    l <- evaluate left context
    r <- evaluate right context
    eq <- equality l r context
    pure $ if eq
        then Just (ResultLiteral (BooleanLiteral False))
        else Just (ResultLiteral (BooleanLiteral True))

truth (AndOp left right) context = do
    l <- truth left context
    case l of
        Just (ResultLiteral (BooleanLiteral False)) -> pure l
        Just (ResultLiteral (BooleanLiteral True))  -> do
            r <- truth right context
            pure $ case r of
                Just (ResultLiteral (BooleanLiteral _)) -> r
                _ -> Nothing
        _ -> pure Nothing

truth (OrOp left right) context = do
    l <- truth left context
    case l of
        Just (ResultLiteral (BooleanLiteral True))  -> pure l
        Just (ResultLiteral (BooleanLiteral False)) -> do
            r <- truth right context
            pure $ case r of
                Just (ResultLiteral (BooleanLiteral _)) -> r
                _ -> Nothing
        _ -> pure Nothing

truth (GreaterThanOp left right) context = do
    l <- arithmetic left context
    r <- arithmetic right context
    pure $ case (l, r) of
        (Just (ResultLiteral (IntegerLiteral lv)), Just (ResultLiteral (IntegerLiteral rv))) ->
            Just (ResultLiteral (BooleanLiteral (lv > rv)))
        (Just (ResultLiteral (FloatLiteral lv)), Just (ResultLiteral (FloatLiteral rv))) ->
            Just (ResultLiteral (BooleanLiteral (lv > rv)))
        _ -> Nothing
truth (GreaterThanEqualOp left right) context = do
    l <- arithmetic left context
    r <- arithmetic right context
    pure $ case (l, r) of
        (Just (ResultLiteral (IntegerLiteral lv)), Just (ResultLiteral (IntegerLiteral rv))) ->
            Just (ResultLiteral (BooleanLiteral (lv >= rv)))
        (Just (ResultLiteral (FloatLiteral lv)), Just (ResultLiteral (FloatLiteral rv))) ->
            Just (ResultLiteral (BooleanLiteral (lv >= rv)))
        _ -> Nothing
truth (LessThanOp left right) context = do
    l <- arithmetic left context
    r <- arithmetic right context
    pure $ case (l, r) of
        (Just (ResultLiteral (IntegerLiteral lv)), Just (ResultLiteral (IntegerLiteral rv))) ->
            Just (ResultLiteral (BooleanLiteral (lv < rv)))
        (Just (ResultLiteral (FloatLiteral lv)), Just (ResultLiteral (FloatLiteral rv))) ->
            Just (ResultLiteral (BooleanLiteral (lv < rv)))
        _ -> Nothing
truth (LessThanEqualOp left right) context = do
    l <- arithmetic left context
    r <- arithmetic right context
    pure $ case (l, r) of
        (Just (ResultLiteral (IntegerLiteral lv)), Just (ResultLiteral (IntegerLiteral rv))) ->
            Just (ResultLiteral (BooleanLiteral (lv <= rv)))
        (Just (ResultLiteral (FloatLiteral lv)), Just (ResultLiteral (FloatLiteral rv))) ->
            Just (ResultLiteral (BooleanLiteral (lv <= rv)))
        _ -> Nothing


matchPattern
    :: Context
    -> Pattern
    -> Expr
    -> IO (Maybe [(String, (Type, Expr))])
matchPattern _ Wildcard _ = pure (Just [])

matchPattern context (Binding name) expr =
    pure (Just [(name, (guess context expr, freeze context expr))])

matchPattern context (LiteralPattern expected) expr = do
    eval <- evaluate expr context
    pure $ case eval of
        Just (ResultLiteral actual) | expected == actual -> Just []
        _ -> Nothing

matchPattern context (ConstructorPattern expected subpatterns) expr = do
    eval <- evaluate expr context
    case eval of 
        Just (ResultConstruct actual fields)
            | expected == actual ->
                matchPatterns context subpatterns fields
        _ -> pure Nothing

matchPatterns
    :: Context
    -> [Pattern]
    -> [Expr]
    -> IO (Maybe [(String, (Type, Expr))])
matchPatterns _ [] [] = pure (Just [])
matchPatterns context (p:ps) (e:es) = do
    bindings <- matchPattern context p e
    case bindings of
        Nothing -> pure Nothing
        Just bs -> do
            moreBindings <- matchPatterns context ps es
            pure ((bs ++) <$> moreBindings)
matchPatterns _ _ _ = pure Nothing

body :: Context -> String -> [Expr] -> IO (Maybe (FunctionBody, Context))
body context name args =
    case lookup name (functions context) of
        Nothing -> pure Nothing
        Just (_, clauses) -> select clauses
  where
    suspendedArgs = map (freeze context) args

    select [] = pure Nothing
    select ((patterns, functionBody):clauses)
        | length patterns /= length args = select clauses
        | otherwise = do
            match <- matchPatterns context patterns suspendedArgs
            case match of
                Just bindings ->
                    pure (Just
                        ( functionBody
                        , context { immutables = bindings, variables = [] }
                        )
                    )
                Nothing -> select clauses


funclength :: String -> Context -> Maybe Int
funclength name context = case lookup name (functions context) of
    Just (_, (patterns, _):_) -> Just (length patterns)
    _ -> Nothing

invoke :: String -> [Expr] -> Context -> IO (Maybe Result)
invoke name args context = do
    select <- body context name args
    case select of 
        Nothing -> pure Nothing
        Just (FunctionBody _ statements rexpr, callContext) -> do
            let context' = scope callContext
            fcontext <- execute statements context'
            evaluate rexpr fcontext

partial :: Maybe Result -> [Expr] -> Context -> IO (Maybe Result)
partial (Just (ResultPartialFunc name pargs)) args context = 
    case funclength name context of
        Just flen
            | length combined < flen ->
                pure (Just (ResultPartialFunc name combined))
            | length combined == flen ->
                invoke name combined context
            | otherwise ->
                pure Nothing
        where
            combined = pargs ++ map (freeze context) args
partial _ _ _ = pure Nothing

unsafeInhale :: String -> String
unsafeInhale prompt = unsafePerformIO $ do
    putStr prompt
    hFlush stdout
    getLine

evaluate :: Expr -> Context -> IO (Maybe Result)
evaluate Empty _ = pure Nothing
evaluate (Literal lit) _ = pure (Just (ResultLiteral lit))
evaluate (Arithmetic op) context = arithmetic op context
evaluate (Variable name) context = do
    case variable name context of
        Just (t, expr) -> evaluate expr context
        Nothing -> pure Nothing
evaluate (Truth op) context = truth op context
evaluate (Node expr c) _ = evaluate expr c
evaluate (Inhale label) context = 
    let v = Txt.pack (unsafeInhale label)
    in case Parser.parseExpr v of
        Left err -> error (errorBundlePretty err)
        Right expr -> evaluate expr context

evaluate (Call name args) context = 
    case funclength name context of
        Nothing -> do
            -- basically just checking if we've stored a partial call
            case variable name context of
                Just(_, expr) -> do
                    val <- evaluate expr context
                    case val of
                        Just (ResultPartialFunc _ _) -> partial val args context
                        _ -> pure Nothing
                _ -> pure Nothing
        Just flen
            | length args < flen ->
                pure (Just (ResultPartialFunc name (map (freeze context) args)))
            | length args > flen -> 
                pure Nothing
            | otherwise ->
                invoke name args context

-- doesn't actually evaluate anything, it just type checks with best guess!
evaluate expr@(Construct name fields) context =
    case lookup name (constructors context) of
        Nothing -> pure Nothing
        Just (Con _ expectedTypes)
            | length expectedTypes /= length fields ->
                reportMismatch expectedTypes
            | otherwise ->
                case inferTypeOf context expr of
                    Just _ ->
                        let capturedFields = map (`Node` context) fields
                        in pure (Just (ResultConstruct name capturedFields))
                    Nothing -> do
                        putStrLn $ "field unification: "
                            ++ show (unifyFields expectedTypes actualTypes)
                        putStrLn $ "constructor inference: "
                            ++ show (inferTypeOf context expr)
                        reportMismatch expectedTypes
  where
    actualTypes = map (guess context) fields

    reportMismatch expectedTypes = do
        putStrLn $ unlines
            [ "Type mismatch in constructor: " ++ name
            , "  expected: " ++ show expectedTypes
            , "  inferred: " ++ show actualTypes
            ]
        pure Nothing


evaluate _ _ = undefined


update :: String -> (Type, Expr) -> Context -> Context
update name (t, expr) context =
    context { variables = go (variables context) }
  where
    storedExpr = Node expr context

    go [] = []
    go (frame:frames)
        | any ((== name) . fst) frame = replace frame : frames
        | otherwise = frame : go frames

    replace [] = []
    replace ((key, oldValue):rest)
        | key == name = (key, (t, storedExpr)) : rest
        | otherwise = (key, oldValue) : replace rest

updatefunction :: String -> (Type, [([Pattern], FunctionBody)]) -> Context -> Context
updatefunction name (t, bodies) context =
    context { functions = go (functions context) }
  where
    go [] = []
    go ((key, oldValue) : rest)
        | key == name = (key, (t, bodies)) : rest
        | otherwise   = (key, oldValue) : go rest

declare :: String -> (Type, Expr) -> Context -> Context
declare name binding context =
    case variables context of
        [] -> context { variables = [[(name, binding)]] }
        frame:frames ->
            context { variables = replace name binding frame : frames }
  where
    replace key value [] = [(key, value)]
    replace key value ((name', old):rest)
        | key == name' = (key, value) : rest
        | otherwise    = (name', old) : replace key value rest


execute :: Sequence -> Context -> IO Context
execute End context = pure context
execute (Seq Pass rest) context = execute rest context
execute (Seq (Emit name expr) rest) context = do
    eval <- evaluate expr context
    case eval of
        Just (ResultLiteral lit) -> putStrLn $ name ++ ": " ++ show lit
        Just (ResultConstruct con fields) ->
            putStrLn $ name ++ ": " ++ con ++ " (" ++ show (length fields) ++ " fields)"
        Just (ResultPartialFunc name' args) ->
            putStrLn $ name ++ ": partial function " ++ name' ++ " (" ++ show (length args) ++ " arguments supplied)"
        Nothing -> putStrLn $ name ++ ": " ++ "failed to emit expression"
    execute rest context -- not proper input/output but i think this is good enough as a demo
execute (Seq (Assignment name i@(Inhale _)) rest) context = do
    value <- evaluate i context
    let varch = guess context (Variable name)
    case value of
        Just (ResultLiteral lit)
            | typeMatch (ltype lit) varch || cancast (ltype lit) varch ->
                execute rest (update name (varch, Literal lit) context)
        _ -> do
            putStrLn $ "Invalid input for variable: " ++ name
            execute rest context

execute (Seq (Assignment name expr) rest) context = do
    let check = guess context expr
    let varch = guess context (Variable name)
    if typeMatch check varch || cancast check varch then execute rest (update name (varch, expr) context)
    else do
        putStrLn $ "Type mismatch in assignment to variable: " ++ name
        execute rest context



execute (Seq (FunctionDec t name patterns (FunctionBody parameters body returnExpr)) rest) context = do
    let check = lookup name (functions context)
    case check of 
        Just (existingType, existingBodies) -> do
            if typeMatch t existingType then do
                let context' = updatefunction name (t, existingBodies ++ [(patterns, FunctionBody parameters body returnExpr)]) context
                execute rest context'
            else do
                putStrLn $ "Type mismatch in function declaration: " ++ name
                execute rest context
        Nothing -> do
            let context' = context { functions = (name, (t, [(patterns, FunctionBody parameters body returnExpr)])) : functions context }
            execute rest context'

execute (Seq (Loop condition iterator (Seq f n)) _) context = do
    eval <- evaluate condition context
    case eval of
        Just (ResultLiteral (BooleanLiteral True)) -> do
            context' <- executeScope (Seq f n) context
            context'' <- execute (Seq iterator End) context'
            execute (Seq (Loop condition iterator (Seq f n)) End) context''
        Just (ResultLiteral (BooleanLiteral False)) -> return context
        _ -> do 
            putStrLn "Condition did not evaluate to a boolean"
            return context

execute (Seq (For (VariableDec t name assignment) condition iterator body) rest) context = do
    let context' = declare name (t, freeze context assignment) (scope context)
    context'' <- execute (Seq (Loop condition iterator body) rest) context'
    execute rest (descope context'')

execute (Seq (Declare (VariableDec t name (Inhale label))) rest) context = do
    value <- evaluate (Inhale label) context
    case value of
        Just (ResultLiteral lit) | typeMatch (ltype lit) t ->
            execute rest (declare name (t, Literal lit) context)
        _ -> do
            putStrLn ("Invalid input for " ++ name)
            execute rest context
execute (Seq (Declare (VariableDec t name assignment)) rest) context
    | isEmptyExpr assignment =
        execute rest (declare name (t, Empty) context)
    | otherwise = do
        case inferTypeOf context assignment of
            Just actual
                | isJust (unification [] t actual) ->
                    execute rest (declare name (t, freeze context assignment) context)
            actual -> do
                putStrLn $ "Type mismatch in declaration of " ++ name
                    ++ ": expected " ++ show t
                    ++ ", inferred " ++ show actual
                execute rest context
execute (Seq (Declare (TypeDec name typeVars cons)) rest) context = do
    case lookup name (types context) of
        Just _ -> do
            putStrLn $ "Type " ++ name ++ " already declared"
            execute rest context
        Nothing -> do
            let newContext = context { types = (name, (typeVars, cons)) : types context
                    ,constructors = [(cn, con) | con@(Con cn _) <- cons] ++ constructors context
                }
            execute rest newContext
execute (Seq (If condition thenExpr elseExpr) rest) context = do
    eval <- evaluate condition context
    case eval of
        Just (ResultLiteral (BooleanLiteral True)) -> do
            context' <- executeScope thenExpr context
            execute rest context'
        Just (ResultLiteral (BooleanLiteral False)) ->
            case elseExpr of
                Just elseSeq -> do
                    context' <- executeScope elseSeq context
                    execute rest context'
                Nothing ->
                    execute rest context
        _ -> do
            putStrLn "Condition did not evaluate to a boolean"
            execute rest context

exampleContext :: Context
exampleContext = Context
    { variables = []
    , immutables = []
    , functions = []
    , constructors = []
    , types = []
    }

exampleTree :: Expr
exampleTree = Arithmetic (AddOp
    (ArithmeticValue (Variable "test"))
    (ArithmeticValue (Literal (FloatLiteral 9.5))))


exampleProgram :: Sequence
exampleProgram =
    Seq
        (If
            (Truth (EqualOp
                (Arithmetic(MultiplyOp
                    (ArithmeticValue (Variable "test"))
                    (ArithmeticValue (Literal (IntegerLiteral 9)))))
                (Literal (IntegerLiteral 27))))
            (Seq (Emit "result" (Literal (IntegerLiteral 27))) End)
            Nothing)
        End

exampleAssignment = 
    Seq
        (
            Assignment "test" (Arithmetic (AddOp
            (ArithmeticValue (Variable "test"))
            (ArithmeticValue (Literal (IntegerLiteral 5)))))
        )
    End

exampleLoop = 
    Seq
        (For
            (VariableDec (Basic Int) "i" (Literal (IntegerLiteral 0)))
            (Truth (NotEqualOp
                (Variable "i")
                (Literal (IntegerLiteral 5))
            ))
            (Assignment "i" (Arithmetic (AddOp
                (ArithmeticValue (Variable "i"))
                (ArithmeticValue (Literal (IntegerLiteral 1))))))
            (
                Seq
                    (
                        Emit "i" (Variable "i")
                    )
                    End
            )
        )
    End

exampleFunctionProgram :: Sequence
exampleFunctionProgram =
    Seq
        (FunctionDec
            (Basic Int)
            "increment"
            [Binding "x"]
            (FunctionBody
                [Just "x"]
                End
                (Arithmetic (AddOp
                    (ArithmeticValue (Variable "x"))
                    (ArithmeticValue (Literal (IntegerLiteral 1)))))
            )
        )
        (Seq
            (Emit "sum"
                (Arithmetic (AddOp
                    (ArithmeticValue
                        (Call "increment" [Literal (IntegerLiteral 3)]))
                    (ArithmeticValue
                        (Call "increment" [Literal (IntegerLiteral 4)])))))
            End)

exampleFactorialProgram :: Sequence
exampleFactorialProgram =
    Seq
        (FunctionDec
            (Basic Int)
            "factorial"
            [LiteralPattern (IntegerLiteral 0)]
            (FunctionBody
                [Nothing]
                End
                (Literal (IntegerLiteral 1))
            )
        )
        (Seq
            (FunctionDec
                (Basic Int)
                "factorial"
                [Binding "n"]
                (FunctionBody
                    [Just "n"]
                    End
                    (Arithmetic (MultiplyOp
                        (ArithmeticValue (Variable "n"))
                        (ArithmeticValue (Call "factorial"
                            [Arithmetic (SubOp
                                (ArithmeticValue (Variable "n"))
                                (ArithmeticValue (Literal (IntegerLiteral 1)))
                            )])
                        )
                    ))
                )
            )
            (Seq
                (Emit "factorial of 5"
                    (Call "factorial" [Literal (IntegerLiteral 5)])
                )
                End
            )
        )