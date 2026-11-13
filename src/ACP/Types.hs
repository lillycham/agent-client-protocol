-- | The protocol types of ACP, schema version 1.
--
-- This is a slice of the schema: the types for one whole prompt turn
-- (initialize, session/new, session/prompt, session/update, session/cancel,
-- session/request_permission, and the fs methods). The rest is in TODO.md.
-- The vendored schema is in @schema/v1/schema.json@.
--
-- Conventions:
--
-- * Field names are the JSON keys, exactly. The module uses
--   @DuplicateRecordFields@ and @NoFieldSelectors@, so many types can have a
--   @sessionId@; read fields with @OverloadedRecordDot@ (@req.sessionId@).
-- * An optional key is a 'Maybe'. 'Nothing' is written as an absent key, not
--   as @null@, and both an absent key and @null@ decode to 'Nothing'.
-- * A key that the schema gives a default (an empty list, @false@, a
--   default enum value) is not a 'Maybe': the parser fills in the default.
-- * Sum types that ACP grows often (content blocks, session updates, tool
--   call content) have an @Unknown...@ constructor that keeps the tag and the
--   whole object. A client must not fail on a new kind of update.
-- * @_meta@ is not modelled yet. Parsers ignore unknown keys.
module ACP.Types
  ( -- * Identifiers
    ProtocolVersion (..)
  , currentProtocolVersion
  , SessionId (..)
  , ToolCallId (..)
  , PermissionOptionId (..)
  , TerminalId (..)

    -- * Initialization
  , Implementation (..)
  , FileSystemCapabilities (..)
  , ClientCapabilities (..)
  , PromptCapabilities (..)
  , McpCapabilities (..)
  , AgentCapabilities (..)
  , InitializeRequest (..)
  , InitializeResponse (..)

    -- * Sessions
  , McpServer (..)
  , McpServerStdio (..)
  , McpServerHttp (..)
  , EnvVariable (..)
  , HttpHeader (..)
  , NewSessionRequest (..)
  , NewSessionResponse (..)

    -- * Content
  , ContentBlock (..)
  , TextContent (..)
  , ResourceLink (..)

    -- * Prompt turns
  , PromptRequest (..)
  , PromptResponse (..)
  , StopReason (..)
  , CancelNotification (..)

    -- * Session updates
  , SessionNotification (..)
  , SessionUpdate (..)
  , ContentChunk (..)
  , ToolCall (..)
  , ToolCallUpdate (..)
  , ToolKind (..)
  , ToolCallStatus (..)
  , ToolCallContent (..)
  , Diff (..)
  , ToolCallLocation (..)
  , Plan (..)
  , PlanEntry (..)
  , PlanEntryPriority (..)
  , PlanEntryStatus (..)

    -- * Permissions
  , RequestPermissionRequest (..)
  , RequestPermissionResponse (..)
  , RequestPermissionOutcome (..)
  , PermissionOption (..)
  , PermissionOptionKind (..)

    -- * File system
  , ReadTextFileRequest (..)
  , ReadTextFileResponse (..)
  , WriteTextFileRequest (..)
  , WriteTextFileResponse (..)
  )
where

import Data.Aeson (FromJSON (..), ToJSON (..), Value)
import Data.Text (Text)
import Data.Word (Word16)
import GHC.Generics (Generic)

------------------------------------------------------------------------------
-- Identifiers

-- | The major protocol version. It changes only on breaking changes.
newtype ProtocolVersion = ProtocolVersion Word16
  deriving (Eq, Ord, Show)

-- | The version that this library speaks.
currentProtocolVersion :: ProtocolVersion
currentProtocolVersion = ProtocolVersion 1

newtype SessionId = SessionId Text
  deriving (Eq, Ord, Show)

newtype ToolCallId = ToolCallId Text
  deriving (Eq, Ord, Show)

newtype PermissionOptionId = PermissionOptionId Text
  deriving (Eq, Ord, Show)

newtype TerminalId = TerminalId Text
  deriving (Eq, Ord, Show)

------------------------------------------------------------------------------
-- Initialization

-- | The name and version of a client or an agent.
data Implementation = Implementation
  { name :: Text
  , title :: Maybe Text
  , version :: Text
  }
  deriving (Eq, Show, Generic)

-- | Defaults: both @false@.
data FileSystemCapabilities = FileSystemCapabilities
  { readTextFile :: Bool
  , writeTextFile :: Bool
  }
  deriving (Eq, Show, Generic)

-- | What the client can do for the agent. A missing key means @false@.
data ClientCapabilities = ClientCapabilities
  { fs :: FileSystemCapabilities
  , terminal :: Bool
  }
  deriving (Eq, Show, Generic)

-- | What the agent accepts in a prompt, beyond text and resource links
-- (which every agent must accept). Defaults: all @false@.
data PromptCapabilities = PromptCapabilities
  { image :: Bool
  , audio :: Bool
  , embeddedContext :: Bool
  }
  deriving (Eq, Show, Generic)

-- | MCP transports that the agent accepts, beyond stdio (which every agent
-- must accept). Defaults: both @false@.
data McpCapabilities = McpCapabilities
  { http :: Bool
  , sse :: Bool
  }
  deriving (Eq, Show, Generic)

-- | What the agent can do. Defaults: all @false@.
data AgentCapabilities = AgentCapabilities
  { loadSession :: Bool
  , promptCapabilities :: PromptCapabilities
  , mcpCapabilities :: McpCapabilities
  }
  deriving (Eq, Show, Generic)

-- | @initialize@, client to agent.
data InitializeRequest = InitializeRequest
  { protocolVersion :: ProtocolVersion
  , clientCapabilities :: ClientCapabilities
  , clientInfo :: Maybe Implementation
  }
  deriving (Eq, Show, Generic)

data InitializeResponse = InitializeResponse
  { protocolVersion :: ProtocolVersion
  , agentCapabilities :: AgentCapabilities
  , authMethods :: [Value]
  -- ^ Opaque for now; typed in a later version.
  , agentInfo :: Maybe Implementation
  }
  deriving (Eq, Show, Generic)

------------------------------------------------------------------------------
-- Sessions

data EnvVariable = EnvVariable
  { name :: Text
  , value :: Text
  }
  deriving (Eq, Show, Generic)

data HttpHeader = HttpHeader
  { name :: Text
  , value :: Text
  }
  deriving (Eq, Show, Generic)

data McpServerStdio = McpServerStdio
  { name :: Text
  , command :: FilePath
  , args :: [Text]
  , env :: [EnvVariable]
  }
  deriving (Eq, Show, Generic)

data McpServerHttp = McpServerHttp
  { name :: Text
  , url :: Text
  , headers :: [HttpHeader]
  }
  deriving (Eq, Show, Generic)

-- | An MCP server for the agent to connect to.
--
-- Careful: on the wire, @http@ and @sse@ servers have a @"type"@ key, but a
-- stdio server has /no/ @"type"@ key at all. So a missing tag means stdio.
data McpServer
  = McpStdio McpServerStdio
  | McpHttp McpServerHttp
  | UnknownMcpServer Text Value
  -- ^ Any other @"type"@ (for example @sse@): the tag and the whole object.
  deriving (Eq, Show, Generic)

-- | @session/new@, client to agent.
data NewSessionRequest = NewSessionRequest
  { cwd :: FilePath
  -- ^ Must be an absolute path.
  , mcpServers :: [McpServer]
  }
  deriving (Eq, Show, Generic)

data NewSessionResponse = NewSessionResponse
  { sessionId :: SessionId
  }
  deriving (Eq, Show, Generic)

------------------------------------------------------------------------------
-- Content

data TextContent = TextContent
  { text :: Text
  }
  deriving (Eq, Show, Generic)

data ResourceLink = ResourceLink
  { uri :: Text
  , name :: Text
  , title :: Maybe Text
  , description :: Maybe Text
  , mimeType :: Maybe Text
  , size :: Maybe Integer
  }
  deriving (Eq, Show, Generic)

-- | A block of content, tagged by @"type"@. The variant's fields sit in the
-- same object as the tag:
--
-- > {"type": "text", "text": "hello"}
data ContentBlock
  = TextBlock TextContent -- ^ @"text"@
  | ResourceLinkBlock ResourceLink -- ^ @"resource_link"@
  | UnknownBlock Text Value
  -- ^ @image@, @audio@, @resource@ and anything newer: the tag and the
  -- whole object.
  deriving (Eq, Show, Generic)

------------------------------------------------------------------------------
-- Prompt turns

-- | @session/prompt@, client to agent.
data PromptRequest = PromptRequest
  { sessionId :: SessionId
  , prompt :: [ContentBlock]
  }
  deriving (Eq, Show, Generic)

data StopReason
  = EndTurn -- ^ @"end_turn"@
  | MaxTokens -- ^ @"max_tokens"@
  | MaxTurnRequests -- ^ @"max_turn_requests"@
  | Refusal -- ^ @"refusal"@
  | StopCancelled -- ^ @"cancelled"@
  deriving (Eq, Show, Enum, Bounded, Generic)

data PromptResponse = PromptResponse
  { stopReason :: StopReason
  }
  deriving (Eq, Show, Generic)

-- | @session/cancel@, a notification from client to agent.
data CancelNotification = CancelNotification
  { sessionId :: SessionId
  }
  deriving (Eq, Show, Generic)

------------------------------------------------------------------------------
-- Session updates

-- | @session/update@, a notification from agent to client.
data SessionNotification = SessionNotification
  { sessionId :: SessionId
  , update :: SessionUpdate
  }
  deriving (Eq, Show, Generic)

-- | One update, tagged by @"sessionUpdate"@. As with 'ContentBlock', the
-- variant's fields sit in the same object as the tag:
--
-- > {"sessionUpdate": "agent_message_chunk", "content": {"type": "text", "text": "hi"}}
data SessionUpdate
  = UserMessageChunk ContentChunk -- ^ @"user_message_chunk"@
  | AgentMessageChunk ContentChunk -- ^ @"agent_message_chunk"@
  | AgentThoughtChunk ContentChunk -- ^ @"agent_thought_chunk"@
  | ToolCallStarted ToolCall -- ^ @"tool_call"@
  | ToolCallUpdated ToolCallUpdate -- ^ @"tool_call_update"@
  | PlanUpdated Plan -- ^ @"plan"@
  | UnknownUpdate Text Value
  -- ^ Anything else (modes, usage, compaction, ...): the tag and the whole
  -- object.
  deriving (Eq, Show, Generic)

data ContentChunk = ContentChunk
  { content :: ContentBlock
  , messageId :: Maybe Text
  }
  deriving (Eq, Show, Generic)

data ToolKind
  = KindRead
  | KindEdit
  | KindDelete
  | KindMove
  | KindSearch
  | KindExecute
  | KindThink
  | KindFetch
  | KindSwitchMode -- ^ @"switch_mode"@
  | KindOther -- ^ @"other"@, the default.
  deriving (Eq, Show, Enum, Bounded, Generic)

data ToolCallStatus
  = ToolPending -- ^ @"pending"@, the default.
  | ToolInProgress -- ^ @"in_progress"@
  | ToolCompleted -- ^ @"completed"@
  | ToolFailed -- ^ @"failed"@
  deriving (Eq, Show, Enum, Bounded, Generic)

data Diff = Diff
  { path :: FilePath
  , oldText :: Maybe Text
  -- ^ 'Nothing' for a new file.
  , newText :: Text
  }
  deriving (Eq, Show, Generic)

-- | Content produced by a tool call, tagged by @"type"@.
--
-- > {"type": "content", "content": {"type": "text", "text": "..."}}
-- > {"type": "diff", "path": "/a.hs", "oldText": "x", "newText": "y"}
-- > {"type": "terminal", "terminalId": "t1"}
data ToolCallContent
  = ToolContent ContentBlock
  | ToolDiff Diff
  | ToolTerminal TerminalId
  | UnknownToolContent Text Value
  deriving (Eq, Show, Generic)

data ToolCallLocation = ToolCallLocation
  { path :: FilePath
  , line :: Maybe Int
  }
  deriving (Eq, Show, Generic)

-- | A new tool call. Only @toolCallId@ and @title@ are required on the wire;
-- the other keys have defaults ('KindOther', 'ToolPending', empty lists).
data ToolCall = ToolCall
  { toolCallId :: ToolCallId
  , title :: Text
  , kind :: ToolKind
  , status :: ToolCallStatus
  , content :: [ToolCallContent]
  , locations :: [ToolCallLocation]
  , rawInput :: Maybe Value
  , rawOutput :: Maybe Value
  }
  deriving (Eq, Show, Generic)

-- | A change to a tool call. Every key but @toolCallId@ is optional, and only
-- the keys present change. (So here a 'Nothing' must really be absent on the
-- wire: @"content": null@ is not \"set content to empty\".)
data ToolCallUpdate = ToolCallUpdate
  { toolCallId :: ToolCallId
  , title :: Maybe Text
  , kind :: Maybe ToolKind
  , status :: Maybe ToolCallStatus
  , content :: Maybe [ToolCallContent]
  , locations :: Maybe [ToolCallLocation]
  , rawInput :: Maybe Value
  , rawOutput :: Maybe Value
  }
  deriving (Eq, Show, Generic)

data PlanEntryPriority = High | Medium | Low
  deriving (Eq, Show, Enum, Bounded, Generic)

data PlanEntryStatus
  = PlanPending -- ^ @"pending"@
  | PlanInProgress -- ^ @"in_progress"@
  | PlanCompleted -- ^ @"completed"@
  deriving (Eq, Show, Enum, Bounded, Generic)

data PlanEntry = PlanEntry
  { content :: Text
  , priority :: PlanEntryPriority
  , status :: PlanEntryStatus
  }
  deriving (Eq, Show, Generic)

-- | The agent's whole current plan. Each update replaces the last.
data Plan = Plan
  { entries :: [PlanEntry]
  }
  deriving (Eq, Show, Generic)

------------------------------------------------------------------------------
-- Permissions

data PermissionOptionKind
  = AllowOnce -- ^ @"allow_once"@
  | AllowAlways -- ^ @"allow_always"@
  | RejectOnce -- ^ @"reject_once"@
  | RejectAlways -- ^ @"reject_always"@
  deriving (Eq, Show, Enum, Bounded, Generic)

data PermissionOption = PermissionOption
  { optionId :: PermissionOptionId
  , name :: Text
  , kind :: PermissionOptionKind
  }
  deriving (Eq, Show, Generic)

-- | @session/request_permission@, agent to client.
data RequestPermissionRequest = RequestPermissionRequest
  { sessionId :: SessionId
  , toolCall :: ToolCallUpdate
  , options :: [PermissionOption]
  }
  deriving (Eq, Show, Generic)

-- | Tagged by @"outcome"@:
--
-- > {"outcome": "cancelled"}
-- > {"outcome": "selected", "optionId": "allow"}
data RequestPermissionOutcome
  = OutcomeCancelled
  -- ^ The prompt turn was cancelled. A client must answer every pending
  -- permission request with this after it sends @session/cancel@.
  | OutcomeSelected PermissionOptionId
  deriving (Eq, Show, Generic)

data RequestPermissionResponse = RequestPermissionResponse
  { outcome :: RequestPermissionOutcome
  }
  deriving (Eq, Show, Generic)

------------------------------------------------------------------------------
-- File system

-- | @fs/read_text_file@, agent to client.
data ReadTextFileRequest = ReadTextFileRequest
  { sessionId :: SessionId
  , path :: FilePath
  , line :: Maybe Int
  -- ^ The first line to read, from 1.
  , limit :: Maybe Int
  -- ^ The most lines to read.
  }
  deriving (Eq, Show, Generic)

data ReadTextFileResponse = ReadTextFileResponse
  { content :: Text
  }
  deriving (Eq, Show, Generic)

-- | @fs/write_text_file@, agent to client.
data WriteTextFileRequest = WriteTextFileRequest
  { sessionId :: SessionId
  , path :: FilePath
  , content :: Text
  }
  deriving (Eq, Show, Generic)

-- | Empty. On the wire it is @{}@ (accept @null@ too).
data WriteTextFileResponse = WriteTextFileResponse
  deriving (Eq, Show, Generic)

------------------------------------------------------------------------------
-- JSON instances
--
-- All yours. Some pointers on shape, not solutions:
--
-- * The plain records are where Generic deriving with one shared 'Options'
--   value saves the most typing (look at 'Data.Aeson.omitNothingFields').
--   It does not handle the schema defaults for you, though.
-- * The enums want one table of (constructor, tag) pairs each, and two
--   small functions over it; or 'Data.Aeson.constructorTagModifier'.
-- * The tagged unions ('ContentBlock', 'SessionUpdate', 'ToolCallContent',
--   'McpServer', 'RequestPermissionOutcome') are the interesting ones: read
--   the tag, then parse the /same/ object as the payload type. On encode, add
--   the tag to the payload's object.

instance ToJSON ProtocolVersion where toJSON = undefined
instance FromJSON ProtocolVersion where parseJSON = undefined
instance ToJSON SessionId where toJSON = undefined
instance FromJSON SessionId where parseJSON = undefined
instance ToJSON ToolCallId where toJSON = undefined
instance FromJSON ToolCallId where parseJSON = undefined
instance ToJSON PermissionOptionId where toJSON = undefined
instance FromJSON PermissionOptionId where parseJSON = undefined
instance ToJSON TerminalId where toJSON = undefined
instance FromJSON TerminalId where parseJSON = undefined

instance ToJSON Implementation where toJSON = undefined
instance FromJSON Implementation where parseJSON = undefined
instance ToJSON FileSystemCapabilities where toJSON = undefined
instance FromJSON FileSystemCapabilities where parseJSON = undefined
instance ToJSON ClientCapabilities where toJSON = undefined
instance FromJSON ClientCapabilities where parseJSON = undefined
instance ToJSON PromptCapabilities where toJSON = undefined
instance FromJSON PromptCapabilities where parseJSON = undefined
instance ToJSON McpCapabilities where toJSON = undefined
instance FromJSON McpCapabilities where parseJSON = undefined
instance ToJSON AgentCapabilities where toJSON = undefined
instance FromJSON AgentCapabilities where parseJSON = undefined
instance ToJSON InitializeRequest where toJSON = undefined
instance FromJSON InitializeRequest where parseJSON = undefined
instance ToJSON InitializeResponse where toJSON = undefined
instance FromJSON InitializeResponse where parseJSON = undefined

instance ToJSON EnvVariable where toJSON = undefined
instance FromJSON EnvVariable where parseJSON = undefined
instance ToJSON HttpHeader where toJSON = undefined
instance FromJSON HttpHeader where parseJSON = undefined
instance ToJSON McpServerStdio where toJSON = undefined
instance FromJSON McpServerStdio where parseJSON = undefined
instance ToJSON McpServerHttp where toJSON = undefined
instance FromJSON McpServerHttp where parseJSON = undefined
instance ToJSON McpServer where toJSON = undefined
instance FromJSON McpServer where parseJSON = undefined
instance ToJSON NewSessionRequest where toJSON = undefined
instance FromJSON NewSessionRequest where parseJSON = undefined
instance ToJSON NewSessionResponse where toJSON = undefined
instance FromJSON NewSessionResponse where parseJSON = undefined

instance ToJSON TextContent where toJSON = undefined
instance FromJSON TextContent where parseJSON = undefined
instance ToJSON ResourceLink where toJSON = undefined
instance FromJSON ResourceLink where parseJSON = undefined
instance ToJSON ContentBlock where toJSON = undefined
instance FromJSON ContentBlock where parseJSON = undefined

instance ToJSON PromptRequest where toJSON = undefined
instance FromJSON PromptRequest where parseJSON = undefined
instance ToJSON StopReason where toJSON = undefined
instance FromJSON StopReason where parseJSON = undefined
instance ToJSON PromptResponse where toJSON = undefined
instance FromJSON PromptResponse where parseJSON = undefined
instance ToJSON CancelNotification where toJSON = undefined
instance FromJSON CancelNotification where parseJSON = undefined

instance ToJSON SessionNotification where toJSON = undefined
instance FromJSON SessionNotification where parseJSON = undefined
instance ToJSON SessionUpdate where toJSON = undefined
instance FromJSON SessionUpdate where parseJSON = undefined
instance ToJSON ContentChunk where toJSON = undefined
instance FromJSON ContentChunk where parseJSON = undefined
instance ToJSON ToolKind where toJSON = undefined
instance FromJSON ToolKind where parseJSON = undefined
instance ToJSON ToolCallStatus where toJSON = undefined
instance FromJSON ToolCallStatus where parseJSON = undefined
instance ToJSON Diff where toJSON = undefined
instance FromJSON Diff where parseJSON = undefined
instance ToJSON ToolCallContent where toJSON = undefined
instance FromJSON ToolCallContent where parseJSON = undefined
instance ToJSON ToolCallLocation where toJSON = undefined
instance FromJSON ToolCallLocation where parseJSON = undefined
instance ToJSON ToolCall where toJSON = undefined
instance FromJSON ToolCall where parseJSON = undefined
instance ToJSON ToolCallUpdate where toJSON = undefined
instance FromJSON ToolCallUpdate where parseJSON = undefined
instance ToJSON PlanEntryPriority where toJSON = undefined
instance FromJSON PlanEntryPriority where parseJSON = undefined
instance ToJSON PlanEntryStatus where toJSON = undefined
instance FromJSON PlanEntryStatus where parseJSON = undefined
instance ToJSON PlanEntry where toJSON = undefined
instance FromJSON PlanEntry where parseJSON = undefined
instance ToJSON Plan where toJSON = undefined
instance FromJSON Plan where parseJSON = undefined

instance ToJSON PermissionOptionKind where toJSON = undefined
instance FromJSON PermissionOptionKind where parseJSON = undefined
instance ToJSON PermissionOption where toJSON = undefined
instance FromJSON PermissionOption where parseJSON = undefined
instance ToJSON RequestPermissionRequest where toJSON = undefined
instance FromJSON RequestPermissionRequest where parseJSON = undefined
instance ToJSON RequestPermissionOutcome where toJSON = undefined
instance FromJSON RequestPermissionOutcome where parseJSON = undefined
instance ToJSON RequestPermissionResponse where toJSON = undefined
instance FromJSON RequestPermissionResponse where parseJSON = undefined

instance ToJSON ReadTextFileRequest where toJSON = undefined
instance FromJSON ReadTextFileRequest where parseJSON = undefined
instance ToJSON ReadTextFileResponse where toJSON = undefined
instance FromJSON ReadTextFileResponse where parseJSON = undefined
instance ToJSON WriteTextFileRequest where toJSON = undefined
instance FromJSON WriteTextFileRequest where parseJSON = undefined
instance ToJSON WriteTextFileResponse where toJSON = undefined
instance FromJSON WriteTextFileResponse where parseJSON = undefined
