module Article exposing (Block, Span, decoder, view)

{-| The text of a web page, in the blocks that `App.Readable` makes of it.
-}

import Html exposing (Html, a, blockquote, code, h2, li, ol, p, pre, text, ul)
import Html.Attributes exposing (href, rel, target)
import Json.Decode as Decode exposing (Decoder)


{-| The kinds are `h`, `p`, `li`, `ol` (an item of a numbered list), `quote` and `code`.
-}
type alias Block =
    { kind : String, spans : List Span }


{-| `href` is empty where the text is no link.
-}
type alias Span =
    { text : String, href : String }


decoder : Decoder (List Block)
decoder =
    Decode.list
        (Decode.map2 Block
            (Decode.field "kind" Decode.string)
            (Decode.field "spans" (Decode.list (Decode.map2 Span (Decode.field "text" Decode.string) (Decode.field "href" Decode.string))))
        )


{-| Items that follow each other become one list.
-}
view : List Block -> List (Html msg)
view blocks =
    viewAll blocks []


{-| Collects what is drawn in reverse: a text can have thousands of blocks.
-}
viewAll : List Block -> List (Html msg) -> List (Html msg)
viewAll blocks drawn =
    case blocks of
        [] ->
            List.reverse drawn

        first :: rest ->
            if first.kind == "li" || first.kind == "ol" then
                let
                    ( items, after ) =
                        while first.kind blocks []
                in
                viewAll after (viewList first.kind items :: drawn)

            else
                viewAll rest (viewBlock first :: drawn)


viewList : String -> List Block -> Html msg
viewList kind items =
    (if kind == "ol" then
        ol

     else
        ul
    )
        []
        (List.map (\item -> li [] (List.map viewSpan item.spans)) items)


while : String -> List Block -> List Block -> ( List Block, List Block )
while kind blocks taken =
    case blocks of
        first :: rest ->
            if first.kind == kind then
                while kind rest (first :: taken)

            else
                ( List.reverse taken, blocks )

        [] ->
            ( List.reverse taken, [] )


viewBlock : Block -> Html msg
viewBlock { kind, spans } =
    let
        inside =
            List.map viewSpan spans
    in
    case kind of
        "h" ->
            h2 [] inside

        "quote" ->
            blockquote [] inside

        "code" ->
            pre [] [ code [] inside ]

        _ ->
            p [] inside


viewSpan : Span -> Html msg
viewSpan span =
    if span.href == "" then
        text span.text

    else
        a [ href span.href, target "_blank", rel "noopener noreferrer" ] [ text span.text ]
