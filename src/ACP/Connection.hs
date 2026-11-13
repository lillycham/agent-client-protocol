{-# LANGUAGE RankNTypes #-}

-- | A JSON-RPC connection to the other side, typed by "ACP.Method".
--
-- Both sides use the same machinery. A client holds a @Connection 'Agent@
-- (it sends to the agent) and answers with @Handlers 'Client@; an agent is
-- the mirror image.
--
-- The one hard part: requests go both ways at once. While the client waits
-- for the response to @session/prompt@, the agent sends it
-- @session/request_permission@ and waits for /that/ answer. So:
--
-- * one thread reads the transport all the time, and never waits for a
--   handler;
-- * each incoming request runs its handler in its own thread;
-- * an outgoing request parks on a 'TMVar' in the pending table until the
--   reader thread fills it.
--
-- If the reader waits for anything else, the prompt turn deadlocks. The
-- connection tests have a case for exactly this.
module ACP.Connection
  ( -- * Transports
    Transport (..)
  , handleTransport

    -- * Handlers
  , Handlers (..)
  , methodNotFound

    -- * Connections
  , Connection
  , withConnection
  , request
  , notify
  )
where

import ACP.JsonRpc
import ACP.Method
import Control.Concurrent.STM (TMVar, TVar)
import Data.Aeson (Value)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BL
import Data.Int (Int64)
import Data.Map.Strict (Map)
import System.IO (Handle)

-- | Something that moves lines. One line is one message, without its
-- newline on receive.
data Transport = Transport
  { sendLine :: BL.ByteString -> IO ()
  -- ^ Must be safe to call from many threads at once (take a lock).
  , recvLine :: IO (Maybe BS.ByteString)
  -- ^ 'Nothing' at end of input.
  }

-- | A transport over a pair of handles: read from the first, write to the
-- second. For an agent subprocess, that is its stdout and its stdin.
--
-- Set both handles to binary mode, and flush after every line.
handleTransport :: Handle -> Handle -> IO Transport
handleTransport = undefined

-- | How this side answers the other.
--
-- Note the rank-2 fields: one handler covers every method of side @self@,
-- and the 'Method' GADT tells it which types it got. A handler that does not
-- know a method should answer 'methodNotFound'.
data Handlers (self :: Side) = Handlers
  { onRequest :: forall req res. Method self req res -> req -> IO (Either RpcError res)
  , onNotification :: forall p. Notification self p -> p -> IO ()
  }

-- | The error for a method that this side does not handle.
methodNotFound :: Method self req res -> RpcError
methodNotFound = undefined

-- | An open connection to the side @peer@.
data Connection (peer :: Side) = Connection
  { transport :: Transport
  , nextId :: TVar Int64
  -- ^ The id of the next outgoing request.
  , pending :: TVar (Map RequestId (TMVar (Either RpcError Value)))
  -- ^ Outgoing requests that wait for a response.
  }

-- | Open a connection over a transport, run the action, and close.
--
-- While the action runs, a reader thread reads every line and:
--
-- * a response: fills the 'TMVar' of its id in the pending table (and
--   drops a response for an id that is not there);
-- * a request: finds the method ('parseMethod'), decodes the params
--   ('withMethodJSON'), runs 'onRequest' in a new thread, and sends the
--   result or the error. An unknown method gets 'MethodNotFound'; bad params
--   get 'InvalidParams'; a handler that throws gets 'InternalError';
-- * a notification: the same, with no answer; an unknown one is dropped;
-- * a line that is not JSON-RPC: answer 'ParseError' with 'IdNull'.
--
-- At end of input, or when the action returns, every pending request gets an
-- error, and the reader thread stops. (Look at 'Control.Concurrent.Async.withAsync'.)
withConnection
  :: (KnownSide self, Peer self ~ peer)
  => Transport
  -> Handlers self
  -> (Connection peer -> IO a)
  -> IO a
withConnection = undefined

-- | Send a request to the other side and wait for its response.
request :: Connection peer -> Method peer req res -> req -> IO (Either RpcError res)
request = undefined

-- | Send a notification to the other side. It has no answer.
notify :: Connection peer -> Notification peer p -> p -> IO ()
notify = undefined
