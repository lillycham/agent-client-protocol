module TypesTests (typesTests) where

import ACP.Types
import Data.Aeson (Value (..), eitherDecode, object, toJSON, (.=))
import Data.Aeson qualified as Aeson
import Fixtures
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit (testCase, (@?=))
import Test.Tasty.QuickCheck (Arbitrary (..), arbitraryBoundedEnum, testProperty, (===))

typesTests :: TestTree
typesTests =
  testGroup
    "ACP.Types"
    [ initializeTests
    , sessionTests
    , promptTests
    , updateTests
    , permissionTests
    , fsTests
    , enumTests
    ]

sess :: SessionId
sess = SessionId "sess_abc123"

------------------------------------------------------------------------------

initializeTests :: TestTree
initializeTests =
  testGroup
    "initialize"
    [ testCase "request" $
        "initialize-request.json"
          `decodesTo` InitializeRequest
            { protocolVersion = ProtocolVersion 1
            , clientCapabilities =
                ClientCapabilities
                  { fs = FileSystemCapabilities {readTextFile = True, writeTextFile = False}
                  , terminal = False
                  }
            , clientInfo =
                Just Implementation {name = "example-client", title = Just "Example Client", version = "0.1.0"}
            }
    , testCase "a request with only the version gets the default capabilities" $
        "initialize-request-minimal.json"
          `decodesTo` InitializeRequest
            { protocolVersion = ProtocolVersion 1
            , clientCapabilities = noClientCapabilities
            , clientInfo = Nothing
            }
    , testCase "response" $
        "initialize-response.json"
          `decodesTo` InitializeResponse
            { protocolVersion = ProtocolVersion 1
            , agentCapabilities =
                AgentCapabilities
                  { loadSession = True
                  , promptCapabilities = PromptCapabilities {image = True, audio = False, embeddedContext = True}
                  , mcpCapabilities = McpCapabilities {http = True, sse = False}
                  }
            , authMethods = []
            , agentInfo = Just Implementation {name = "example-agent", title = Nothing, version = "2.0.0"}
            }
    , testCase "no clientInfo key when it is Nothing" $
        InitializeRequest (ProtocolVersion 1) noClientCapabilities Nothing
          `encodesWithout` ["clientInfo"]
    , testCase "the protocol version is a bare number" $
        toJSON (ProtocolVersion 1) @?= Number 1
    ]

noClientCapabilities :: ClientCapabilities
noClientCapabilities =
  ClientCapabilities
    { fs = FileSystemCapabilities {readTextFile = False, writeTextFile = False}
    , terminal = False
    }

------------------------------------------------------------------------------

sessionTests :: TestTree
sessionTests =
  testGroup
    "session/new"
    [ testCase "request: a stdio server has no type key, http has one, sse is kept as unknown" $ do
        Right (Object sseObject) <- pure (eitherDecode sseJson)
        "new-session-request.json"
          `decodesTo` NewSessionRequest
            { cwd = "/home/me/project"
            , mcpServers =
                [ McpStdio
                    McpServerStdio
                      { name = "files"
                      , command = "/usr/local/bin/mcp-files"
                      , args = ["--stdio"]
                      , env = [EnvVariable {name = "LOG_LEVEL", value = "debug"}]
                      }
                , McpHttp
                    McpServerHttp
                      { name = "search"
                      , url = "https://example.com/mcp"
                      , headers = [HttpHeader {name = "Authorization", value = "Bearer xyz"}]
                      }
                , UnknownMcpServer "sse" (Object sseObject)
                ]
            }
    , testCase "a stdio server encodes without a type key" $
        McpStdio (McpServerStdio "x" "/bin/x" [] []) `encodesWithout` ["type"]
    , testCase "response" $
        "new-session-response.json" `decodesTo` NewSessionResponse {sessionId = sess}
    ]
  where
    sseJson = "{\"type\":\"sse\",\"name\":\"old\",\"url\":\"https://example.com/sse\",\"headers\":[]}"

------------------------------------------------------------------------------

promptTests :: TestTree
promptTests =
  testGroup
    "session/prompt"
    [ testCase "request: text, a resource link, and an image kept as unknown" $
        "prompt-request.json"
          `decodesTo` PromptRequest
            { sessionId = sess
            , prompt =
                [ TextBlock (TextContent "Can you look at this file?")
                , ResourceLinkBlock
                    ResourceLink
                      { uri = "file:///home/me/project/Main.hs"
                      , name = "Main.hs"
                      , title = Nothing
                      , description = Nothing
                      , mimeType = Just "text/x-haskell"
                      , size = Nothing
                      }
                , UnknownBlock
                    "image"
                    (object ["type" .= ("image" :: String), "mimeType" .= ("image/png" :: String), "data" .= ("iVBORw0KGgo=" :: String)])
                ]
            }
    , testCase "response" $
        "prompt-response.json" `decodesTo` PromptResponse EndTurn
    , testCase "a text block is {type, text}" $
        toJSON (TextBlock (TextContent "hi")) @?= object ["type" .= ("text" :: String), "text" .= ("hi" :: String)]
    , testCase "an unknown block encodes as the object it came from" $ do
        let o = object ["type" .= ("audio" :: String), "data" .= ("AAAA" :: String)]
        toJSON (UnknownBlock "audio" o) @?= o
    ]

------------------------------------------------------------------------------

updateTests :: TestTree
updateTests =
  testGroup
    "session/update"
    [ testCase "agent_message_chunk" $
        "update-agent-message-chunk.json"
          `decodesTo` SessionNotification sess (AgentMessageChunk (ContentChunk (TextBlock (TextContent "Let me read it.")) Nothing))
    , testCase "tool_call" $
        "update-tool-call.json"
          `decodesTo` SessionNotification
            sess
            ( ToolCallStarted
                ToolCall
                  { toolCallId = ToolCallId "call_001"
                  , title = "Reading Main.hs"
                  , kind = KindRead
                  , status = ToolPending
                  , content = []
                  , locations = [ToolCallLocation {path = "/home/me/project/Main.hs", line = Just 1}]
                  , rawInput = Just (object ["path" .= ("/home/me/project/Main.hs" :: String)])
                  , rawOutput = Nothing
                  }
            )
    , testCase "tool_call with only the required keys gets the defaults" $
        "update-tool-call-minimal.json"
          `decodesTo` SessionNotification
            sess
            ( ToolCallStarted
                ToolCall
                  { toolCallId = ToolCallId "call_002"
                  , title = "Thinking"
                  , kind = KindOther
                  , status = ToolPending
                  , content = []
                  , locations = []
                  , rawInput = Nothing
                  , rawOutput = Nothing
                  }
            )
    , testCase "tool_call_update with all three kinds of content" $
        "update-tool-call-update.json"
          `decodesTo` SessionNotification
            sess
            ( ToolCallUpdated
                ToolCallUpdate
                  { toolCallId = ToolCallId "call_001"
                  , title = Nothing
                  , kind = Nothing
                  , status = Just ToolCompleted
                  , content =
                      Just
                        [ ToolContent (TextBlock (TextContent "module Main where"))
                        , ToolDiff Diff {path = "/home/me/project/Main.hs", oldText = Just "main = pure ()", newText = "main = putStrLn \"hi\""}
                        , ToolTerminal (TerminalId "term_1")
                        ]
                  , locations = Nothing
                  , rawInput = Nothing
                  , rawOutput = Nothing
                  }
            )
    , testCase "a tool_call_update leaves out the keys that do not change" $
        emptyUpdate (ToolCallId "x")
          `encodesWithout` ["title", "kind", "status", "content", "locations", "rawInput", "rawOutput"]
    , testCase "plan" $
        "update-plan.json"
          `decodesTo` SessionNotification
            sess
            ( PlanUpdated
                ( Plan
                    [ PlanEntry {content = "Read Main.hs", priority = High, status = PlanCompleted}
                    , PlanEntry {content = "Fix the bug", priority = Medium, status = PlanInProgress}
                    , PlanEntry {content = "Run the tests", priority = Low, status = PlanPending}
                    ]
                )
            )
    , testCase "an update of an unknown kind is kept, not rejected" $
        "update-unknown.json"
          `decodesTo` SessionNotification
            sess
            ( UnknownUpdate
                "usage_update"
                (object ["sessionUpdate" .= ("usage_update" :: String), "used" .= (1200 :: Int), "size" .= (200000 :: Int)])
            )
    , testCase "an update is flat: the tag sits beside the payload's keys" $
        toJSON (AgentMessageChunk (ContentChunk (TextBlock (TextContent "hi")) Nothing))
          @?= object
            [ "sessionUpdate" .= ("agent_message_chunk" :: String)
            , "content" .= object ["type" .= ("text" :: String), "text" .= ("hi" :: String)]
            ]
    ]

emptyUpdate :: ToolCallId -> ToolCallUpdate
emptyUpdate i =
  ToolCallUpdate
    { toolCallId = i
    , title = Nothing
    , kind = Nothing
    , status = Nothing
    , content = Nothing
    , locations = Nothing
    , rawInput = Nothing
    , rawOutput = Nothing
    }

------------------------------------------------------------------------------

permissionTests :: TestTree
permissionTests =
  testGroup
    "session/request_permission"
    [ testCase "request" $
        "request-permission-request.json"
          `decodesTo` RequestPermissionRequest
            { sessionId = sess
            , toolCall =
                ToolCallUpdate
                  { toolCallId = ToolCallId "call_003"
                  , title = Just "Write Main.hs"
                  , kind = Just KindEdit
                  , status = Nothing
                  , content = Nothing
                  , locations = Nothing
                  , rawInput = Nothing
                  , rawOutput = Nothing
                  }
            , options =
                [ PermissionOption (PermissionOptionId "allow") "Allow once" AllowOnce
                , PermissionOption (PermissionOptionId "always") "Always allow" AllowAlways
                , PermissionOption (PermissionOptionId "reject") "Reject" RejectOnce
                ]
            }
    , testCase "selected" $
        "request-permission-response-selected.json"
          `decodesTo` RequestPermissionResponse (OutcomeSelected (PermissionOptionId "allow"))
    , testCase "cancelled" $
        "request-permission-response-cancelled.json"
          `decodesTo` RequestPermissionResponse OutcomeCancelled
    ]

------------------------------------------------------------------------------

fsTests :: TestTree
fsTests =
  testGroup
    "fs"
    [ testCase "read_text_file" $
        "read-text-file-request.json"
          `decodesTo` ReadTextFileRequest {sessionId = sess, path = "/home/me/project/Main.hs", line = Just 10, limit = Just 50}
    , testCase "write_text_file" $
        "write-text-file-request.json"
          `decodesTo` WriteTextFileRequest {sessionId = sess, path = "/home/me/project/Main.hs", content = "main :: IO ()\nmain = pure ()\n"}
    , testCase "the write response is {}" $
        toJSON WriteTextFileResponse @?= object []
    , testCase "the write response also accepts null" $
        Aeson.fromJSON Null @?= Aeson.Success WriteTextFileResponse
    ]

------------------------------------------------------------------------------
-- Every constructor of every enum survives a round trip. A typo in one tag
-- table shows up here.

instance Arbitrary StopReason where arbitrary = arbitraryBoundedEnum
instance Arbitrary ToolKind where arbitrary = arbitraryBoundedEnum
instance Arbitrary ToolCallStatus where arbitrary = arbitraryBoundedEnum
instance Arbitrary PlanEntryPriority where arbitrary = arbitraryBoundedEnum
instance Arbitrary PlanEntryStatus where arbitrary = arbitraryBoundedEnum
instance Arbitrary PermissionOptionKind where arbitrary = arbitraryBoundedEnum

enumTests :: TestTree
enumTests =
  testGroup
    "enums round-trip"
    [ testProperty "StopReason" (\x -> rt (x :: StopReason))
    , testProperty "ToolKind" (\x -> rt (x :: ToolKind))
    , testProperty "ToolCallStatus" (\x -> rt (x :: ToolCallStatus))
    , testProperty "PlanEntryPriority" (\x -> rt (x :: PlanEntryPriority))
    , testProperty "PlanEntryStatus" (\x -> rt (x :: PlanEntryStatus))
    , testProperty "PermissionOptionKind" (\x -> rt (x :: PermissionOptionKind))
    , testCase "switch_mode and in_progress use snake case" $ do
        toJSON KindSwitchMode @?= String "switch_mode"
        toJSON ToolInProgress @?= String "in_progress"
        toJSON MaxTurnRequests @?= String "max_turn_requests"
    ]
  where
    rt x = Aeson.fromJSON (toJSON x) === Aeson.Success x
