-- | JSON-RPC 2.0 messages, and the newline framing that the ACP stdio
-- transport uses.
--
-- This layer does not know about ACP methods. It moves 'Value's. The typed
-- layer is in "ACP.Method" and "ACP.Connection".
--
-- Wire rules (from the ACP transport spec):
--
-- * Every message is one JSON object on one line, ended by @\\n@.
-- * A message must not contain an embedded newline.
-- * Every message carries @"jsonrpc": "2.0"@.
module ACP.JsonRpc
  ( -- * Messages
    Message (..)
  , RequestId (..)

    -- * Errors
  , RpcError (..)
  , ErrorCode (..)
  , errorCodeToInt
  , errorCodeFromInt
  , rpcError

    -- * Framing
  , encodeMessage
  , decodeMessage
  )
where

import Data.Aeson (FromJSON (..), ToJSON (..), Value)
import Data.ByteString qualified as BS
import Data.ByteString.Lazy qualified as BL
import Data.Int (Int64)
import Data.Text (Text)

-- | A JSON-RPC request id.
--
-- The spec allows a number, a string or null. Null is legal but discouraged
-- in requests; a response uses null when the id of the request is unknown
-- (for example, after a parse error).
data RequestId
  = IdNumber Int64
  | IdText Text
  | IdNull
  deriving (Eq, Ord, Show)

-- | One JSON-RPC message.
--
-- How to tell them apart on the wire:
--
-- * @method@ and @id@: a request.
-- * @method@ and no @id@: a notification.
-- * @id@ and one of @result@ or @error@, and no @method@: a response.
--
-- @params@: 'Nothing' is written as an absent key. An absent key and
-- @"params": null@ both decode to 'Nothing'.
data Message
  = MsgRequest RequestId Text (Maybe Value)
  | MsgNotification Text (Maybe Value)
  | MsgResponse RequestId (Either RpcError Value)
  deriving (Eq, Show)

-- | The standard JSON-RPC error codes, the ones ACP adds, and an escape hatch.
data ErrorCode
  = ParseError -- ^ -32700
  | InvalidRequest -- ^ -32600
  | MethodNotFound -- ^ -32601
  | InvalidParams -- ^ -32602
  | InternalError -- ^ -32603
  | RequestCancelled -- ^ -32800 (ACP)
  | AuthRequired -- ^ -32000 (ACP)
  | ResourceNotFound -- ^ -32002 (ACP)
  | OtherError Int -- ^ Any other code.
  deriving (Eq, Show)

-- | The integer on the wire.
errorCodeToInt :: ErrorCode -> Int
errorCodeToInt = undefined

-- | The inverse of 'errorCodeToInt'.
--
-- Law: @errorCodeFromInt . errorCodeToInt = id@, provided that 'OtherError'
-- never holds a code that has a named constructor. (Should @errorCodeFromInt@
-- normalise @OtherError (-32601)@ to 'MethodNotFound'? The tests say yes.)
errorCodeFromInt :: Int -> ErrorCode
errorCodeFromInt = undefined

-- | The @error@ object of a response.
data RpcError = RpcError
  { code :: ErrorCode
  , message :: Text
  , data_ :: Maybe Value
  -- ^ The @data@ key. (@data@ is a keyword, so the field has a trailing
  -- underscore. Mind this if you derive the instance with Generic.)
  }
  deriving (Eq, Show)

-- | An error with no @data@.
rpcError :: ErrorCode -> Text -> RpcError
rpcError = undefined

instance ToJSON RequestId where
  toJSON = undefined

instance FromJSON RequestId where
  parseJSON = undefined

instance ToJSON RpcError where
  toJSON = undefined

instance FromJSON RpcError where
  parseJSON = undefined

instance ToJSON Message where
  toJSON = undefined

instance FromJSON Message where
  parseJSON = undefined

-- | Encode a message as one line, ended by @\\n@.
--
-- Aeson never puts a raw newline inside an encoded value (newlines in
-- strings come out as @\\n@ escapes), so 'Data.Aeson.encode' plus a
-- trailing newline is enough. The tests check this.
encodeMessage :: Message -> BL.ByteString
encodeMessage = undefined

-- | Decode one line, without its trailing newline (a trailing @\\r@ or
-- @\\n@ should be tolerated, though).
decodeMessage :: BS.ByteString -> Either String Message
decodeMessage = undefined
