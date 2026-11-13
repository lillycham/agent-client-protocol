{-# LANGUAGE RankNTypes #-}

-- | The methods of ACP, as GADTs indexed by the side that /answers/ them
-- and by their parameter and result types.
--
-- This is what makes the connection typed: you cannot send a request to the
-- wrong side, and the result type follows from the method.
--
-- > request agentConn Prompt req   -- :: IO (Either RpcError PromptResponse)
-- > request agentConn ReadTextFile r -- type error: the agent does not answer fs/*
module ACP.Method
  ( -- * Sides
    Side (..)
  , Peer

    -- * Requests
  , Method (..)
  , methodName
  , withMethodJSON
  , SomeMethod (..)

    -- * Notifications
  , Notification (..)
  , notificationName
  , withNotificationJSON
  , SomeNotification (..)

    -- * Lookup by name
  , KnownSide (..)
  , parseMethod
  , parseNotification
  )
where

import ACP.Types
import Data.Aeson (FromJSON, ToJSON)
import Data.Kind (Type)
import Data.Text (Text)

-- | The two ends of a connection.
data Side = Client | Agent
  deriving (Eq, Show)

-- | The other end.
type family Peer (s :: Side) :: Side where
  Peer 'Client = 'Agent
  Peer 'Agent = 'Client

-- | A request that the side @to@ answers, with parameters @req@ and result
-- @res@.
--
-- Only the stable methods of the core slice are here so far. Add the rest
-- one at a time (see TODO.md); each new constructor makes GHC point at every
-- function below that must learn about it.
data Method (to :: Side) (req :: Type) (res :: Type) where
  -- Answered by the agent.
  Initialize :: Method 'Agent InitializeRequest InitializeResponse
  NewSession :: Method 'Agent NewSessionRequest NewSessionResponse
  Prompt :: Method 'Agent PromptRequest PromptResponse
  -- Answered by the client.
  RequestPermission :: Method 'Client RequestPermissionRequest RequestPermissionResponse
  ReadTextFile :: Method 'Client ReadTextFileRequest ReadTextFileResponse
  WriteTextFile :: Method 'Client WriteTextFileRequest WriteTextFileResponse

-- | A notification that the side @to@ receives, with parameters @p@.
data Notification (to :: Side) (p :: Type) where
  Cancel :: Notification 'Agent CancelNotification
  Update :: Notification 'Client SessionNotification

-- | The method name on the wire, for example @"session/prompt"@.
-- The names are in @schema/v1/meta.json@; a test checks them.
methodName :: Method to req res -> Text
methodName = undefined

-- | The notification name on the wire, for example @"session/update"@.
notificationName :: Notification to p -> Text
notificationName = undefined

-- | Bring the JSON instances of a method's types into scope.
--
-- A pattern match on the constructor tells GHC what @req@ and @res@ are, and
-- then it can find the instances. So this is one case for each constructor,
-- and each case is the same expression. (It looks silly. It is the standard
-- trick: the instances are found per constructor, and the continuation is
-- polymorphic in which one.)
withMethodJSON
  :: Method to req res
  -> ((FromJSON req, ToJSON req, FromJSON res, ToJSON res) => r)
  -> r
withMethodJSON _ _ = undefined

-- | The same, for notifications.
withNotificationJSON
  :: Notification to p
  -> ((FromJSON p, ToJSON p) => r)
  -> r
withNotificationJSON _ _ = undefined

-- | A method with its types hidden, as you get from a name read off the wire.
data SomeMethod (to :: Side) where
  SomeMethod :: Method to req res -> SomeMethod to

data SomeNotification (to :: Side) where
  SomeNotification :: Notification to p -> SomeNotification to

-- | The methods and notifications that one side answers.
class KnownSide (s :: Side) where
  methods :: [SomeMethod s]
  notifications :: [SomeNotification s]

instance KnownSide 'Agent where
  methods = undefined
  notifications = undefined

instance KnownSide 'Client where
  methods = undefined
  notifications = undefined

-- | Find a method by its wire name.
--
-- > parseMethod @'Agent "session/prompt"  -- Just (SomeMethod Prompt)
-- > parseMethod @'Client "session/prompt" -- Nothing: wrong side
parseMethod :: forall s. KnownSide s => Text -> Maybe (SomeMethod s)
parseMethod = undefined

parseNotification :: forall s. KnownSide s => Text -> Maybe (SomeNotification s)
parseNotification = undefined
