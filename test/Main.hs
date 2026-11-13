module Main (main) where

import ClientTests (clientTests)
import ConnectionTests (connectionTests)
import JsonRpcTests (jsonRpcTests)
import MethodTests (methodTests)
import Test.Tasty (defaultMain, localOption, mkTimeout, testGroup)
import TypesTests (typesTests)

main :: IO ()
main =
  defaultMain
    -- Every test gets 5 seconds. A connection bug usually shows up as a
    -- deadlock, and a timeout is a better failure than a hung test run.
    . localOption (mkTimeout 5_000_000)
    $ testGroup
      "agent-client-protocol"
      [ jsonRpcTests
      , typesTests
      , methodTests
      , connectionTests
      , clientTests
      ]
