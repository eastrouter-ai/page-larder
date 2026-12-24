port module Channel exposing (Event, events, push)

{-| Talks to the server. `Main` listens to `events` and hands them to `Page`.

Names that start with "connection:" are taken: the events "connection:joined" and "connection:lost", and the field
"connection:sent" of every answer. Don't use the prefix for events and fields of your own.

-}

import Json.Encode exposing (Value)


type alias Event =
    { name : String, payload : Value }


port toServer : Event -> Cmd msg


port fromServer : (Event -> msg) -> Sub msg


{-| Sends an event to `AppWeb.PageChannel`. The answer is the event "<name>:ok", or "<name>:error" with a `message`.
Both have a field "connection:sent" with the payload that was pushed, so the page knows what the answer is about.
-}
push : String -> Value -> Cmd msg
push name payload =
    toServer { name = name, payload = payload }


events : (Event -> msg) -> Sub msg
events =
    fromServer
