module Ui exposing (..)

{-| Small parts that several screens have.
-}

import Html exposing (Attribute, Html, a, button, i, mark, p, span, strong, text)
import Data exposing (Saved)
import Html.Attributes as Attr exposing (attribute, class, href, type_)
import Html.Events exposing (onClick, preventDefaultOn)
import Json.Decode as Decode
import State exposing (Msg(..))


{-| A link that the program follows itself. With Ctrl, Cmd or Shift the browser does, as with any link.
-}
link : String -> Msg -> List (Attribute Msg) -> List (Html Msg) -> Html Msg
link url msg attributes =
    a (href url :: onFollow msg :: attributes)


onFollow : Msg -> Attribute Msg
onFollow msg =
    preventDefaultOn "click"
        (Decode.map3 (\a b c -> a || b || c)
            (flag "ctrlKey")
            (flag "metaKey")
            (flag "shiftKey")
            |> Decode.andThen
                (\held ->
                    if held then
                        Decode.fail "for the browser"

                    else
                        Decode.succeed ( msg, True )
                )
        )


flag : String -> Decode.Decoder Bool
flag name =
    Decode.oneOf [ Decode.field name Decode.bool, Decode.succeed False ]


press : String -> Msg -> List (Attribute Msg) -> List (Html Msg) -> Html Msg
press classes msg attributes =
    button (type_ "button" :: class classes :: onClick msg :: attributes)


bool : Bool -> String
bool value =
    if value then
        "true"

    else
        "false"


when : Bool -> Html msg -> Html msg
when shown html =
    if shown then
        html

    else
        text ""


{-| The blue caret: here.
-}
caret : Html msg
caret =
    i [ class "caret", attribute "aria-hidden" "true" ] []


{-| The words of a text, each on its own, so that they can travel.
-}
words : String -> List (Html msg)
words sentence =
    String.words (String.trim sentence)
        |> List.map (\word -> span [ class "w" ] [ text word ])
        |> List.intersperse (text " ")


{-| The first sentence of a message says what happened, the rest is the way on.
-}
said : String -> List (Html msg)
said message =
    case String.indexes ". " message of
        first :: _ ->
            [ strong [] [ text (String.left (first + 1) message) ], text (String.dropLeft (first + 1) message) ]

        [] ->
            [ strong [] [ text message ] ]


{-| Why something was refused, below what it is about. An empty text shows nothing.
-}
refused : String -> String -> Html msg
refused id message =
    when (message /= "")
        (p [ class "refused", Attr.id ("refused-" ++ id), attribute "role" "alert" ] (said message))


invalid : String -> String -> List (Attribute msg)
invalid id message =
    if message == "" then
        []

    else
        [ attribute "aria-invalid" "true", attribute "aria-describedby" ("refused-" ++ id) ]


{-| The account bar is made by the server, because it has a form with a token. app.js puts a copy here.
-}
account : String -> Html msg
account place =
    Html.node "larder-account" [ class ("account " ++ place) ] []


nameOfApp : Html msg
nameOfApp =
    span [ class "nb" ] [ text "page-larder" ]


longTitle : String -> Attribute msg
longTitle title =
    Attr.classList [ ( "is-long", String.length title > 90 ) ]


marked : String -> Html msg
marked words_ =
    mark [ class "found" ] [ text words_ ]


{-| The name of the site, which leads to the saved original.
-}
siteLink : Saved -> Html msg
siteLink saved =
    if saved.url == "" then
        span [] [ text "Pasted text" ]

    else
        a
            [ href saved.url
            , Attr.target "_blank"
            , Attr.rel "noopener noreferrer"
            , attribute "aria-label" (saved.site ++ ", the original")
            ]
            [ text saved.site ]
