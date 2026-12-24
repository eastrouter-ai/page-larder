module Reader exposing (Sentence, plain, sentences, view)

{-| The text of a saved page, split into sentences so that passages can be marked and shown again.
-}

import Article exposing (Block, Span)
import Html exposing (Attribute, Html, a, aside, blockquote, code, div, h2, li, mark, ol, p, pre, span, text, ul)
import Html.Attributes exposing (class, classList, href, id, rel, target)
import Html.Events exposing (preventDefaultOn)
import Json.Decode as Decode


{-| Where a sentence starts and ends in the text of its block.
-}
type alias Sentence =
    { start : Int, end : Int }


plain : Block -> String
plain block =
    String.concat (List.map .text block.spans)


sentences : Block -> List Sentence
sentences block =
    let
        whole =
            plain block
    in
    if block.kind == "code" then
        [ { start = 0, end = String.length whole } ]

    else
        split (String.split " " whole) 0 0 []


split : List String -> Int -> Int -> List Sentence -> List Sentence
split words start at done =
    case words of
        [] ->
            List.reverse done

        word :: rest ->
            let
                end =
                    at + String.length word

                over =
                    List.isEmpty rest || (ends word && startsNew rest)
            in
            if over then
                split rest (end + 1) (end + 1) ({ start = start, end = end } :: done)

            else
                split rest start (end + 1) done


ends : String -> Bool
ends word =
    List.any (\mark_ -> String.endsWith mark_ word) [ ".", "!", "?", "…", ".\"", "!\"", "?\"", ".”", "!”", "?”", ".)" ]


{-| "e.g. this" goes on: a new sentence does not start with a small letter.
-}
startsNew : List String -> Bool
startsNew words =
    case List.head words |> Maybe.andThen String.uncons of
        Just ( first, _ ) ->
            not (Char.isLower first)

        Nothing ->
            True


type alias Options msg =
    { marking : Bool
    , marked : Int -> Int -> Bool
    , chosen : Int -> Int -> Bool
    , pick : Int -> Int -> msg
    , remarks : Int -> List String
    }


{-| Each block has the id "b-<number>". Items that follow each other become one list.
-}
view : Options msg -> List Block -> List (Html msg)
view options blocks =
    group options (List.indexedMap Tuple.pair blocks) []


group : Options msg -> List ( Int, Block ) -> List (Html msg) -> List (Html msg)
group options blocks done =
    case blocks of
        [] ->
            List.reverse done

        ( index, block ) :: rest ->
            if block.kind == "li" || block.kind == "ol" then
                let
                    ( items, after ) =
                        run block.kind blocks []

                    list =
                        if block.kind == "ol" then
                            ol

                        else
                            ul
                in
                group options after (list [] (List.map (viewBlock options) items) :: done)

            else
                group options rest (viewBlock options ( index, block ) :: done)


run : String -> List ( Int, Block ) -> List ( Int, Block ) -> ( List ( Int, Block ), List ( Int, Block ) )
run kind blocks taken =
    case blocks of
        ( index, block ) :: rest ->
            if block.kind == kind then
                run kind rest (( index, block ) :: taken)

            else
                ( List.reverse taken, blocks )

        [] ->
            ( List.reverse taken, [] )


viewBlock : Options msg -> ( Int, Block ) -> Html msg
viewBlock options ( index, block ) =
    let
        inside =
            viewSentences options index block

        remarks =
            List.map (\note -> aside [ class "remark" ] [ text note ]) (options.remarks index)

        at =
            id ("b-" ++ String.fromInt index)
    in
    case block.kind of
        "li" ->
            li [ at ] (inside ++ remarks)

        "ol" ->
            li [ at ] (inside ++ remarks)

        kind ->
            div [ at, class "block" ]
                ((case kind of
                    "h" ->
                        h2 [] inside

                    "quote" ->
                        blockquote [] inside

                    "code" ->
                        pre [] [ code [] inside ]

                    _ ->
                        p [] inside
                 )
                    :: remarks
                )


viewSentences : Options msg -> Int -> Block -> List (Html msg)
viewSentences options index block =
    let
        whole =
            plain block

        all =
            sentences block

        one number sentence =
            let
                content =
                    pieces (not options.marking) sentence 0 block.spans

                marked =
                    options.marked index number

                chosen =
                    options.chosen index number

                shown =
                    if options.marking then
                        a
                            [ href "#"
                            , classList [ ( "sentence", True ), ( "marked", marked ), ( "chosen", chosen ) ]
                            , onPick (options.pick index number)
                            ]
                            content

                    else if marked then
                        mark [] content

                    else
                        span [] content
            in
            [ shown, text (String.slice sentence.end (nextStart number sentence) whole) ]

        nextStart number sentence =
            all |> List.drop (number + 1) |> List.head |> Maybe.map .start |> Maybe.withDefault sentence.end
    in
    List.concat (List.indexedMap one all)


onPick : msg -> Attribute msg
onPick msg =
    preventDefaultOn "click" (Decode.succeed ( msg, True ))


{-| The parts of the spans that lie in a sentence. `at` is where the first of the spans starts.
-}
pieces : Bool -> Sentence -> Int -> List Span -> List (Html msg)
pieces links sentence at spans =
    case spans of
        [] ->
            []

        first :: rest ->
            let
                end =
                    at + String.length first.text

                part =
                    String.slice (max 0 (sentence.start - at)) (max 0 (min end sentence.end - at)) first.text

                after =
                    pieces links sentence end rest
            in
            if part == "" then
                after

            else if first.href == "" || not links then
                text part :: after

            else
                a [ href first.href, target "_blank", rel "noopener noreferrer" ] [ text part ] :: after
