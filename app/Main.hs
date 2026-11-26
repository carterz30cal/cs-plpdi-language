{-# LANGUAGE OverloadedStrings #-}

module Main (main) where

import qualified Data.Text.IO as TIO
import Parser (parseProgram)
import Loader (loadProgram)
import Text.Megaparsec (errorBundlePretty)
import Interpreter (execute, exampleContext)

main :: IO ()
main = do
    source <- loadProgram "program.otwo"
    case parseProgram source of
        Left err  -> putStrLn (errorBundlePretty err)
        Right ast -> do
            -- putStrLn (show ast) -- this was just for me debugging simple programs, output is way too large and complicated now for anything useful
            _ <- execute ast exampleContext
            pure ()
