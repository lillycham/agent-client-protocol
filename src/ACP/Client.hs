-- | The client side: start an agent, and drive it.
--
-- > withAgentProcess (proc "some-agent" ["--acp"]) handlers $ \agent -> do
-- >   Right _ <- initialize agent (initializeRequestFor handlers)
-- >   Right s <- newSession agent (NewSessionRequest "/abs/path" [])
-- >   prompt agent (PromptRequest s.sessionId [TextBlock (TextContent "hi")])
module ACP.Client
  ( -- * Handlers
    ClientHandlers (..)
  , defaultClientHandlers
  , clientCapabilitiesFor
  , initializeRequestFor
  , toHandlers

    -- * Connections
  , AgentConnection
  , withAgentProcess

    -- * Requests
  , initialize
  , newSession
  , prompt
  , cancel
  )
where

import ACP.Connection
import ACP.JsonRpc
import ACP.Method
import ACP.Types
import System.Process (CreateProcess)

-- | What a client does when the agent calls it.
--
-- The fs handlers are 'Maybe': 'Nothing' means the client does not offer the
-- capability. 'clientCapabilitiesFor' reads the capabilities off this record,
-- so what you advertise and what you handle cannot drift apart.
data ClientHandlers = ClientHandlers
  { onSessionUpdate :: SessionNotification -> IO ()
  , onRequestPermission :: RequestPermissionRequest -> IO RequestPermissionResponse
  , onReadTextFile :: Maybe (ReadTextFileRequest -> IO (Either RpcError ReadTextFileResponse))
  , onWriteTextFile :: Maybe (WriteTextFileRequest -> IO (Either RpcError WriteTextFileResponse))
  }

-- | Ignore updates, answer every permission request with
-- 'OutcomeCancelled', offer no fs.
defaultClientHandlers :: ClientHandlers
defaultClientHandlers = undefined

-- | The capabilities that these handlers support. (@terminal@ is always
-- 'False' for now.)
clientCapabilitiesFor :: ClientHandlers -> ClientCapabilities
clientCapabilitiesFor = undefined

-- | An @initialize@ request at 'currentProtocolVersion', with the
-- capabilities of these handlers and no client info.
initializeRequestFor :: ClientHandlers -> InitializeRequest
initializeRequestFor = undefined

-- | The generic handlers for a connection. A request for an fs method whose
-- handler is 'Nothing' gets 'methodNotFound'.
toHandlers :: ClientHandlers -> Handlers 'Client
toHandlers = undefined

type AgentConnection = Connection 'Agent

-- | Start an agent as a subprocess, connect to its stdin and stdout, run the
-- action, then close stdin and wait for the agent to exit.
--
-- Leave the agent's stderr alone (inherit it): agents log there.
-- (Look at 'System.Process.withCreateProcess', and set 'System.Process.std_in'
-- and 'System.Process.std_out' to 'System.Process.CreatePipe'.)
withAgentProcess :: CreateProcess -> ClientHandlers -> (AgentConnection -> IO a) -> IO a
withAgentProcess = undefined

initialize :: AgentConnection -> InitializeRequest -> IO (Either RpcError InitializeResponse)
initialize = undefined

newSession :: AgentConnection -> NewSessionRequest -> IO (Either RpcError NewSessionResponse)
newSession = undefined

prompt :: AgentConnection -> PromptRequest -> IO (Either RpcError PromptResponse)
prompt = undefined

-- | Ask the agent to stop the current prompt turn. The pending 'prompt'
-- call then returns with 'StopCancelled'.
cancel :: AgentConnection -> SessionId -> IO ()
cancel = undefined
