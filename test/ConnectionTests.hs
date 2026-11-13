{-# LANGUAGE RankNTypes #-}

module ConnectionTests (connectionTests) where

import ACP.Connection
import ACP.JsonRpc
import ACP.Method
import ACP.Types
import Control.Concurrent.Async (concurrently, wait, withAsync)
import Control.Concurrent.MVar (newEmptyMVar, putMVar, readMVar)
import Control.Concurrent.STM
  ( atomically
  , newEmptyTMVarIO
  , newTQueueIO
  , putTMVar
  , readTQueue
  , takeTMVar
  , unGetTQueue
  , writeTQueue
  )
import Control.Exception (ErrorCall (..), throwIO)
import Data.Aeson (Value (..), object, toJSON, (.=))
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BS8
import Data.ByteString.Lazy qualified as BL
import Data.Either (isLeft)
import Data.Text (Text)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (assertBool, assertFailure, testCase, (@?=))

connectionTests :: TestTree
connectionTests =
  testGroup
    "ACP.Connection"
    [ testGroup "two connections" pairTests
    , testGroup "raw lines" rawTests
    ]

------------------------------------------------------------------------------
-- In-memory transports

-- | One direction: write lines in, read them out. After 'close', every read
-- gives 'Nothing'.
data Pipe = Pipe
  { write :: BL.ByteString -> IO ()
  , read :: IO (Maybe BS.ByteString)
  , close :: IO ()
  }

newPipe :: IO Pipe
newPipe = do
  q <- newTQueueIO
  pure
    Pipe
      { write = \l -> atomically (writeTQueue q (Just (stripNewline (BL.toStrict l))))
      , read = atomically $ do
          x <- readTQueue q
          case x of
            Nothing -> unGetTQueue q Nothing
            Just _ -> pure ()
          pure x
      , close = atomically (writeTQueue q Nothing)
      }
  where
    -- sendLine gets the line with its newline; recvLine gives it without.
    stripNewline = BS8.dropWhileEnd (== '\n')

-- | Two transports joined back to back.
transportPair :: IO (Transport, Transport)
transportPair = do
  aToB <- newPipe
  bToA <- newPipe
  pure
    ( Transport {sendLine = aToB.write, recvLine = bToA.read}
    , Transport {sendLine = bToA.write, recvLine = aToB.read}
    )

-- | A transport for a connection, and the far end of it as raw messages,
-- for tests that must see or forge the wire.
data Raw = Raw
  { sendRaw :: BS.ByteString -> IO ()
  , send :: Message -> IO ()
  , recv :: IO Message
  , closeRaw :: IO ()
  }

rawPair :: IO (Transport, Raw)
rawPair = do
  toConn <- newPipe
  fromConn <- newPipe
  let raw =
        Raw
          { sendRaw = toConn.write . BL.fromStrict
          , send = toConn.write . encodeMessage
          , recv =
              fromConn.read >>= \case
                Nothing -> assertFailure "the connection closed"
                Just l -> either (assertFailure . ("bad line: " <>)) pure (decodeMessage l)
          , closeRaw = toConn.close
          }
  pure (Transport {sendLine = fromConn.write, recvLine = toConn.read}, raw)

------------------------------------------------------------------------------
-- Handlers

agentHandlers :: (forall req res. Method 'Agent req res -> req -> IO (Either RpcError res)) -> Handlers 'Agent
agentHandlers f = Handlers {onRequest = f, onNotification = \_ _ -> pure ()}

clientHandlers :: (forall req res. Method 'Client req res -> req -> IO (Either RpcError res)) -> Handlers 'Client
clientHandlers f = Handlers {onRequest = f, onNotification = \_ _ -> pure ()}

-- | Handlers that know no method at all.
noAgent :: Handlers 'Agent
noAgent = agentHandlers (\m _ -> pure (Left (methodNotFound m)))

noClient :: Handlers 'Client
noClient = clientHandlers (\m _ -> pure (Left (methodNotFound m)))

-- | A client and an agent, connected.
withPair
  :: Handlers 'Client
  -> Handlers 'Agent
  -> (Connection 'Agent -> Connection 'Client -> IO a)
  -> IO a
withPair ch ah k = do
  (ct, at) <- transportPair
  withConnection at ah $ \toClient ->
    withConnection ct ch $ \toAgent ->
      k toAgent toClient

sess :: SessionId
sess = SessionId "s1"

initReq :: InitializeRequest
initReq =
  InitializeRequest
    { protocolVersion = ProtocolVersion 1
    , clientCapabilities = ClientCapabilities (FileSystemCapabilities False False) False
    , clientInfo = Nothing
    }

initResp :: InitializeResponse
initResp =
  InitializeResponse
    { protocolVersion = ProtocolVersion 1
    , agentCapabilities = AgentCapabilities False (PromptCapabilities False False False) (McpCapabilities False False)
    , authMethods = []
    , agentInfo = Nothing
    }

errCode :: Either RpcError a -> Maybe ErrorCode
errCode = either (Just . (.code)) (const Nothing)

------------------------------------------------------------------------------

pairTests :: [TestTree]
pairTests =
  [ testCase "a request gets its response" $ do
      let ah = agentHandlers $ \case
            Initialize -> \_ -> pure (Right initResp)
            m -> \_ -> pure (Left (methodNotFound m))
      r <- withPair noClient ah $ \agent _ -> request agent Initialize initReq
      r @?= Right initResp
  , testCase "an error from the handler reaches the caller" $ do
      r <- withPair noClient noAgent $ \agent _ -> request agent NewSession (NewSessionRequest "/" [])
      errCode r @?= Just MethodNotFound
  , testCase "a handler that throws gives InternalError" $ do
      let ah = agentHandlers $ \_ _ -> throwIO (ErrorCall "boom")
      r <- withPair noClient ah $ \agent _ -> request agent NewSession (NewSessionRequest "/" [])
      errCode r @?= Just InternalError
  , testCase "a notification reaches its handler" $ do
      got <- newEmptyTMVarIO
      let ah =
            Handlers
              { onRequest = \m _ -> pure (Left (methodNotFound m))
              , onNotification = \case
                  Cancel -> \c -> atomically (putTMVar got c)
              }
      r <- withPair noClient ah $ \agent _ -> do
        notify agent Cancel (CancelNotification sess)
        atomically (takeTMVar got)
      r @?= CancelNotification sess
  , testCase "the agent asks permission in the middle of a prompt turn" $ do
      -- The test that the reader thread never waits for a handler. The
      -- agent's Prompt handler sends a request back to the client and waits
      -- for it, while the client still waits for the Prompt response. If
      -- either reader thread blocks on a handler, this deadlocks and times
      -- out.
      --
      -- The handler needs the agent's own connection, which exists only
      -- once withConnection runs; an MVar ties the knot.
      toClientVar <- newEmptyMVar
      let ah = agentHandlers $ \case
            Prompt -> \req -> do
              toClient <- readMVar toClientVar
              answer <- request toClient RequestPermission (permissionFor req.sessionId)
              pure $ case answer of
                Right (RequestPermissionResponse (OutcomeSelected (PermissionOptionId "allow"))) -> Right (PromptResponse EndTurn)
                Right _ -> Right (PromptResponse Refusal)
                Left e -> Left e
            m -> \_ -> pure (Left (methodNotFound m))
          ch = clientHandlers $ \case
            RequestPermission -> \_ -> pure (Right (RequestPermissionResponse (OutcomeSelected (PermissionOptionId "allow"))))
            m -> \_ -> pure (Left (methodNotFound m))
      r <- withPair ch ah $ \agent toClient -> do
        putMVar toClientVar toClient
        request agent Prompt (PromptRequest sess [TextBlock (TextContent "hi")])
      r @?= Right (PromptResponse EndTurn)
  , testCase "two requests in flight each get their own response" $ do
      -- The first handler waits until the second request has been answered,
      -- so the responses come back in the opposite order.
      gate <- newEmptyMVar
      let ah = agentHandlers $ \case
            Initialize -> \_ -> readMVar gate >> pure (Right initResp)
            NewSession -> \_ -> pure (Right (NewSessionResponse sess))
            m -> \_ -> pure (Left (methodNotFound m))
      (r1, r2) <- withPair noClient ah $ \agent _ ->
        concurrently
          (request agent Initialize initReq)
          (request agent NewSession (NewSessionRequest "/" []) <* putMVar gate ())
      r1 @?= Right initResp
      r2 @?= Right (NewSessionResponse sess)
  ]

permissionFor :: SessionId -> RequestPermissionRequest
permissionFor s =
  RequestPermissionRequest
    { sessionId = s
    , toolCall =
        ToolCallUpdate
          { toolCallId = ToolCallId "c1"
          , title = Just "Write a file"
          , kind = Just KindEdit
          , status = Nothing
          , content = Nothing
          , locations = Nothing
          , rawInput = Nothing
          , rawOutput = Nothing
          }
    , options = [PermissionOption (PermissionOptionId "allow") "Allow" AllowOnce]
    }

------------------------------------------------------------------------------

rawTests :: [TestTree]
rawTests =
  [ testCase "a request goes out as JSON-RPC, and its response comes back" $ do
      (t, raw) <- rawPair
      r <- withConnection t noClient $ \agent ->
        farEndAnswers agent raw $ \(method, params) -> do
          method @?= "initialize"
          params @?= Just (toJSON initReq)
          pure [Right (toJSON initResp)]
      r @?= Right initResp
  , testCase "a response for an id that nobody waits for is dropped" $ do
      (t, raw) <- rawPair
      r <- withConnection t noClient $ \agent ->
        farEndAnswers agent raw $ \_ ->
          pure [Left (IdNumber 999999, Null), Right (toJSON initResp)]
      r @?= Right initResp
  , testCase "end of input fails the requests that still wait" $ do
      (t, raw) <- rawPair
      r <- withConnection t noClient $ \agent ->
        farEndAnswers agent raw $ \_ -> raw.closeRaw >> pure []
      assertBool "the request did not fail" (isLeft r)
  , testCase "an unknown method gets MethodNotFound" $ do
      r <- answerTo noAgent (MsgRequest (IdNumber 7) "session/frobnicate" (Just (object [])))
      idOf r @?= Just (IdNumber 7)
      codeOf r @?= Just MethodNotFound
  , testCase "a method of the other side gets MethodNotFound" $ do
      r <- answerTo noAgent (MsgRequest (IdNumber 8) "fs/read_text_file" (Just (object [])))
      codeOf r @?= Just MethodNotFound
  , testCase "bad params get InvalidParams" $ do
      r <- answerTo noAgent (MsgRequest (IdText "x") "session/new" (Just (object ["cwd" .= (3 :: Int)])))
      idOf r @?= Just (IdText "x")
      codeOf r @?= Just InvalidParams
  , testCase "a line that is not JSON-RPC gets ParseError with a null id" $ do
      (t, raw) <- rawPair
      r <- withConnection t noAgent $ \_ -> do
        raw.sendRaw "this is not json"
        raw.recv
      idOf r @?= Just IdNull
      codeOf r @?= Just ParseError
  , testCase "an unknown notification is dropped, and the connection goes on" $ do
      (t, raw) <- rawPair
      r <- withConnection t noAgent $ \_ -> do
        raw.send (MsgNotification "session/frobnicated" (Just (object [])))
        raw.send (MsgRequest (IdNumber 1) "session/new" (Just (toJSON (NewSessionRequest "/" []))))
        raw.recv
      -- The first thing back answers the request, not the notification.
      idOf r @?= Just (IdNumber 1)
  ]
  where
    -- Send one request from the far end, and read the one answer.
    answerTo h msg = do
      (t, raw) <- rawPair
      withConnection t h $ \_ -> raw.send msg >> raw.recv

    codeOf = \case
      MsgResponse _ (Left e) -> Just e.code
      _ -> Nothing
    idOf = \case
      MsgResponse i _ -> Just i
      _ -> Nothing

-- | Send an Initialize request in the background. The far end reads it and
-- gives its method and params to the script. The script returns the
-- responses to send: 'Right' answers the request (with its own id), 'Left'
-- sends a result under some other id. Then wait for the result.
farEndAnswers
  :: Connection 'Agent
  -> Raw
  -> ((Text, Maybe Value) -> IO [Either (RequestId, Value) Value])
  -> IO (Either RpcError InitializeResponse)
farEndAnswers agent raw script =
  withAsync (request agent Initialize initReq) $ \pendingRequest -> do
    raw.recv >>= \case
      MsgRequest i method params -> do
        replies <- script (method, params)
        mapM_ (raw.send . reply i) replies
      other -> assertFailure ("expected a request, got " <> show other)
    wait pendingRequest
  where
    reply i = \case
      Right v -> MsgResponse i (Right v)
      Left (other, v) -> MsgResponse other (Right v)
