-- | Helpers for the JSON fixtures in test/fixtures.
module Fixtures
  ( fixture
  , decodesTo
  , roundTrips
  , encodesWithout
  )
where

import Data.Aeson (FromJSON, ToJSON, Value (..), eitherDecode, encode, toJSON)
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString.Lazy qualified as BL
import Data.Text (Text)
import Test.Tasty.HUnit (Assertion, assertFailure, (@?=))

-- | Read a fixture by its file name.
fixture :: FilePath -> IO BL.ByteString
fixture name = BL.readFile ("test/fixtures/" <> name)

-- | The fixture decodes to the expected value, and that value survives a
-- round trip through JSON.
decodesTo :: (FromJSON a, ToJSON a, Eq a, Show a) => FilePath -> a -> Assertion
decodesTo name expected = do
  bytes <- fixture name
  case eitherDecode bytes of
    Left err -> assertFailure ("cannot decode " <> name <> ": " <> err)
    Right actual -> do
      actual @?= expected
      roundTrips actual

-- | @decode . encode@ gives the value back.
roundTrips :: (FromJSON a, ToJSON a, Eq a, Show a) => a -> Assertion
roundTrips x = eitherDecode (encode x) @?= Right x

-- | The encoded object has none of these keys (at its top level). For
-- 'Nothing' fields, which must be absent and not null.
encodesWithout :: ToJSON a => a -> [Text] -> Assertion
encodesWithout x keys = case toJSON x of
  Object o ->
    [k | k <- keys, KeyMap.member (Key.fromText k) o] @?= []
  other -> assertFailure ("expected an object, got " <> show other)
