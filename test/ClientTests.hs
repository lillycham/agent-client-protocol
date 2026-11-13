module ClientTests (clientTests) where

import ACP.Client
import ACP.Connection (Handlers (..))
import ACP.JsonRpc
import ACP.Method
import ACP.Types
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))

clientTests :: TestTree
clientTests =
  testGroup
    "ACP.Client"
    [ testCase "the default handlers offer no capabilities" $
        clientCapabilitiesFor defaultClientHandlers
          @?= ClientCapabilities (FileSystemCapabilities False False) False
    , testCase "a read handler advertises readTextFile, and only that" $
        clientCapabilitiesFor withRead
          @?= ClientCapabilities (FileSystemCapabilities True False) False
    , testCase "initializeRequestFor uses the current version and the handlers' capabilities" $
        initializeRequestFor withRead
          @?= InitializeRequest
            { protocolVersion = currentProtocolVersion
            , clientCapabilities = clientCapabilitiesFor withRead
            , clientInfo = Nothing
            }
    , testCase "the default permission answer is cancelled" $ do
        r <- answer defaultClientHandlers RequestPermission permissionReq
        r @?= Right (RequestPermissionResponse OutcomeCancelled)
    , testCase "an fs method with no handler gets MethodNotFound" $ do
        r <- answer defaultClientHandlers ReadTextFile readReq
        fmap (.code) (either Just (const Nothing) r) @?= Just MethodNotFound
    , testCase "an fs method with a handler gets its answer" $ do
        r <- answer withRead ReadTextFile readReq
        r @?= Right (ReadTextFileResponse "contents")
    ]
  where
    withRead = defaultClientHandlers {onReadTextFile = Just (\_ -> pure (Right (ReadTextFileResponse "contents")))}

sess :: SessionId
sess = SessionId "s1"

readReq :: ReadTextFileRequest
readReq = ReadTextFileRequest {sessionId = sess, path = "/a.hs", line = Nothing, limit = Nothing}

permissionReq :: RequestPermissionRequest
permissionReq =
  RequestPermissionRequest
    { sessionId = sess
    , toolCall =
        ToolCallUpdate
          { toolCallId = ToolCallId "c1"
          , title = Nothing
          , kind = Nothing
          , status = Nothing
          , content = Nothing
          , locations = Nothing
          , rawInput = Nothing
          , rawOutput = Nothing
          }
    , options = []
    }

-- | Run the request handler that 'toHandlers' builds.
--
-- A rank-2 field cannot be read with record dot syntax (HasField has no
-- polymorphic fields), so match on the constructor instead.
answer :: ClientHandlers -> Method 'Client req res -> req -> IO (Either RpcError res)
answer h m r = case toHandlers h of
  Handlers {onRequest = f} -> f m r
