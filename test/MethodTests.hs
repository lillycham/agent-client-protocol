{-# LANGUAGE AllowAmbiguousTypes #-}

module MethodTests (methodTests) where

import ACP.Method
import Data.Aeson (Object, Value (..), eitherDecodeFileStrict)
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.List (nub, sort)
import Data.Maybe (isNothing)
import Data.Text (Text)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (Assertion, assertBool, assertFailure, testCase, (@?=))

methodTests :: TestTree
methodTests =
  testGroup
    "ACP.Method"
    [ testCase "the wire names" $ do
        methodName Initialize @?= "initialize"
        methodName NewSession @?= "session/new"
        methodName Prompt @?= "session/prompt"
        methodName RequestPermission @?= "session/request_permission"
        methodName ReadTextFile @?= "fs/read_text_file"
        methodName WriteTextFile @?= "fs/write_text_file"
        notificationName Cancel @?= "session/cancel"
        notificationName Update @?= "session/update"
    , testCase "the agent's names are agent methods in meta.json" $
        namesOf @'Agent `allIn` "agentMethods"
    , testCase "the client's names are client methods in meta.json" $
        namesOf @'Client `allIn` "clientMethods"
    , testCase "KnownSide lists every method of each side" $ do
        sort (methodNames @'Agent) @?= ["initialize", "session/new", "session/prompt"]
        sort (methodNames @'Client) @?= ["fs/read_text_file", "fs/write_text_file", "session/request_permission"]
        notificationNames @'Agent @?= ["session/cancel"]
        notificationNames @'Client @?= ["session/update"]
    , testCase "no name is listed twice" $ do
        let ns = namesOf @'Agent <> namesOf @'Client
        nub ns @?= ns
    , testCase "parseMethod finds every method of its side" $ do
        roundTrip @'Agent
        roundTrip @'Client
    , testCase "parseMethod does not find a method of the other side" $ do
        assertBool "agent parsed session/request_permission" (isNothing (parseMethod @'Agent "session/request_permission"))
        assertBool "client parsed session/prompt" (isNothing (parseMethod @'Client "session/prompt"))
        assertBool "agent parsed session/update" (isNothing (parseNotification @'Agent "session/update"))
        assertBool "client parsed session/cancel" (isNothing (parseNotification @'Client "session/cancel"))
    , testCase "an unknown name is Nothing" $
        assertBool "parsed" (isNothing (parseMethod @'Agent "session/frobnicate"))
    , testCase "a notification name is not a method, and the reverse" $ do
        assertBool "parsed session/cancel as a method" (isNothing (parseMethod @'Agent "session/cancel"))
        assertBool "parsed session/prompt as a notification" (isNothing (parseNotification @'Agent "session/prompt"))
    ]

methodNames :: forall s. KnownSide s => [Text]
methodNames = [methodName m | SomeMethod m <- methods @s]

notificationNames :: forall s. KnownSide s => [Text]
notificationNames = [notificationName n | SomeNotification n <- notifications @s]

namesOf :: forall s. KnownSide s => [Text]
namesOf = methodNames @s <> notificationNames @s

roundTrip :: forall s. KnownSide s => Assertion
roundTrip = do
  [fmap someName (parseMethod @s n) | n <- methodNames @s] @?= map Just (methodNames @s)
  [fmap someNotName (parseNotification @s n) | n <- notificationNames @s] @?= map Just (notificationNames @s)
  where
    someName (SomeMethod m) = methodName m
    someNotName (SomeNotification n) = notificationName n

-- | Every name is one of the values under this key of schema/v1/meta.json.
allIn :: [Text] -> Text -> Assertion
allIn names key = do
  meta <- eitherDecodeFileStrict "schema/v1/meta.json" >>= either assertFailure pure
  wire <- case KeyMap.lookup (Key.fromText key) (meta :: Object) of
    Just (Object o) -> pure [t | String t <- KeyMap.elems o]
    _ -> assertFailure ("meta.json has no object " <> show key)
  [n | n <- names, n `notElem` wire] @?= []
