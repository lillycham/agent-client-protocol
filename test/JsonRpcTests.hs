module JsonRpcTests (jsonRpcTests) where

import ACP.JsonRpc
import Data.Aeson (Value (..), object, toJSON, (.=))
import Data.Aeson qualified as Aeson
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BS8
import Data.ByteString.Lazy qualified as BL
import Data.ByteString.Lazy.Char8 qualified as BL8
import Data.Either (isLeft)
import Data.Text qualified as T
import Fixtures (encodesWithout)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, testCase, (@?=))
import Test.Tasty.QuickCheck
  ( Arbitrary (..)
  , Gen
  , counterexample
  , elements
  , oneof
  , testProperty
  , (.&&.)
  , (===)
  )

jsonRpcTests :: TestTree
jsonRpcTests =
  testGroup
    "ACP.JsonRpc"
    [ errorCodeTests
    , requestIdTests
    , rpcErrorTests
    , messageTests
    , framingTests
    ]

------------------------------------------------------------------------------

errorCodeTests :: TestTree
errorCodeTests =
  testGroup
    "error codes"
    [ testCase "the named codes" $
        map errorCodeToInt named
          @?= [-32700, -32600, -32601, -32602, -32603, -32800, -32000, -32002]
    , testProperty "toInt . fromInt = id" $ \n ->
        errorCodeToInt (errorCodeFromInt n) === n
    , testCase "fromInt gives the named constructor, not OtherError" $
        map (errorCodeFromInt . errorCodeToInt) named @?= named
    , testCase "an unknown code is OtherError" $
        errorCodeFromInt 42 @?= OtherError 42
    ]
  where
    named =
      [ ParseError
      , InvalidRequest
      , MethodNotFound
      , InvalidParams
      , InternalError
      , RequestCancelled
      , AuthRequired
      , ResourceNotFound
      ]

------------------------------------------------------------------------------

requestIdTests :: TestTree
requestIdTests =
  testGroup
    "request ids"
    [ testCase "a number" $ toJSON (IdNumber 3) @?= Number 3
    , testCase "a string" $ toJSON (IdText "a") @?= String "a"
    , testCase "null" $ toJSON IdNull @?= Null
    , testProperty "round trip" $ \i ->
        Aeson.fromJSON (toJSON i) === Aeson.Success (i :: RequestId)
    , testCase "a fractional id is rejected" $
        assertBool "1.5 decoded" (isError (Aeson.fromJSON @RequestId (Number 1.5)))
    ]

------------------------------------------------------------------------------

rpcErrorTests :: TestTree
rpcErrorTests =
  testGroup
    "error objects"
    [ testCase "rpcError has no data" $
        toJSON (rpcError MethodNotFound "no such method")
          @?= object ["code" .= (-32601 :: Int), "message" .= ("no such method" :: String)]
    , testCase "a Nothing data is absent, not null" $
        rpcError InternalError "x" `encodesWithout` ["data", "data_"]
    , testCase "data is written under the key data" $
        toJSON (RpcError InvalidParams "bad" (Just (Number 1)))
          @?= object ["code" .= (-32602 :: Int), "message" .= ("bad" :: String), "data" .= (1 :: Int)]
    , testProperty "round trip" $ \e ->
        Aeson.fromJSON (toJSON e) === Aeson.Success (e :: RpcError)
    ]

------------------------------------------------------------------------------

messageTests :: TestTree
messageTests =
  testGroup
    "messages"
    [ testCase "a request" $
        toJSON (MsgRequest (IdNumber 1) "session/new" (Just (object ["cwd" .= ("/" :: String)])))
          @?= object
            [ "jsonrpc" .= ("2.0" :: String)
            , "id" .= (1 :: Int)
            , "method" .= ("session/new" :: String)
            , "params" .= object ["cwd" .= ("/" :: String)]
            ]
    , testCase "a request with no params has no params key" $
        MsgRequest (IdNumber 1) "x" Nothing `encodesWithout` ["params"]
    , testCase "a notification has no id key" $
        toJSON (MsgNotification "session/cancel" (Just (object [])))
          @?= object
            [ "jsonrpc" .= ("2.0" :: String)
            , "method" .= ("session/cancel" :: String)
            , "params" .= object []
            ]
    , testCase "a result" $
        toJSON (MsgResponse (IdText "a") (Right (Number 5)))
          @?= object ["jsonrpc" .= ("2.0" :: String), "id" .= ("a" :: String), "result" .= (5 :: Int)]
    , testCase "an error" $
        toJSON (MsgResponse IdNull (Left (rpcError ParseError "bad json")))
          @?= object
            [ "jsonrpc" .= ("2.0" :: String)
            , "id" .= Null
            , "error" .= object ["code" .= (-32700 :: Int), "message" .= ("bad json" :: String)]
            ]
    , testCase "\"params\": null decodes to Nothing" $
        decode "{\"jsonrpc\":\"2.0\",\"method\":\"m\",\"params\":null}"
          @?= Right (MsgNotification "m" Nothing)
    , -- The next two are traps: the decoder must look at which keys are
      -- /present/, not at their values.
      testCase "\"result\": null is a result, not a missing key" $
        decode "{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":null}"
          @?= Right (MsgResponse (IdNumber 1) (Right Null))
    , testCase "\"id\": null with a method is a request, not a notification" $
        decode "{\"jsonrpc\":\"2.0\",\"id\":null,\"method\":\"m\"}"
          @?= Right (MsgRequest IdNull "m" Nothing)
    , testCase "no jsonrpc key is rejected" $
        assertBool "decoded" (isLeft (decode "{\"id\":1,\"method\":\"m\"}"))
    , testCase "jsonrpc 1.0 is rejected" $
        assertBool "decoded" (isLeft (decode "{\"jsonrpc\":\"1.0\",\"id\":1,\"method\":\"m\"}"))
    , testCase "a response with neither result nor error is rejected" $
        assertBool "decoded" (isLeft (decode "{\"jsonrpc\":\"2.0\",\"id\":1}"))
    , testProperty "round trip" $ \m ->
        Aeson.fromJSON (toJSON m) === Aeson.Success (m :: Message)
    ]
  where
    decode = decodeMessage

------------------------------------------------------------------------------

framingTests :: TestTree
framingTests =
  testGroup
    "framing"
    [ testProperty "one line, ended by exactly one newline" $ \m ->
        let bytes = encodeMessage m
         in counterexample (BL8.unpack bytes) $
              BL8.count '\n' bytes === 1 .&&. BL.takeEnd 1 bytes === "\n"
    , testCase "a newline inside a string is escaped" $ do
        let bytes = encodeMessage (MsgNotification "m" (Just (String "two\nlines")))
        BL8.count '\n' bytes @?= 1
    , testProperty "decodeMessage reads what encodeMessage writes" $ \m ->
        decodeMessage (stripEnd (encodeMessage m)) === Right m
    , testProperty "a trailing \\n or \\r\\n is tolerated" $ \m ->
        let line = BL.toStrict (encodeMessage m)
         in decodeMessage line === Right m
              .&&. decodeMessage (BS.init line <> "\r\n") === Right m
    , testCase "not JSON is Left" $
        assertBool "decoded" (isLeft (decodeMessage "not json"))
    ]
  where
    stripEnd = BS8.dropWhileEnd (== '\n') . BL.toStrict

------------------------------------------------------------------------------
-- Generators

isError :: Aeson.Result a -> Bool
isError = \case
  Aeson.Error _ -> True
  Aeson.Success _ -> False

genText :: Gen T.Text
genText = T.pack <$> arbitrary

-- | Small JSON values. Enough to exercise the message layer, which does not
-- look inside params or results.
genValue :: Gen Value
genValue =
  oneof
    [ pure Null
    , Bool <$> arbitrary
    , Number . fromIntegral <$> arbitrary @Int
    , String <$> genText
    , pure (object [])
    , (\t -> object ["text" .= t]) <$> genText
    , Aeson.toJSON <$> (arbitrary :: Gen [Int])
    ]

instance Arbitrary RequestId where
  arbitrary = oneof [IdNumber <$> arbitrary, IdText <$> genText, pure IdNull]

instance Arbitrary ErrorCode where
  -- Only codes that errorCodeFromInt gives back unchanged.
  arbitrary = errorCodeFromInt <$> oneof [arbitrary, elements [-32700, -32601, -32800, -32002]]

instance Arbitrary RpcError where
  arbitrary = RpcError <$> arbitrary <*> genText <*> oneof [pure Nothing, Just <$> genValue]

instance Arbitrary Message where
  arbitrary =
    oneof
      [ MsgRequest <$> arbitrary <*> genText <*> genParams
      , MsgNotification <$> genText <*> genParams
      , MsgResponse <$> arbitrary <*> oneof [Left <$> arbitrary, Right <$> genValue]
      ]
    where
      -- Not Just Null: that encodes as "params": null, which decodes to
      -- Nothing, by design.
      genParams = oneof [pure Nothing, Just <$> (genValue `suchThatNot` (== Null))]
      suchThatNot g p = g >>= \v -> if p v then pure (object []) else pure v
