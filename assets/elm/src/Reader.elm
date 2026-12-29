module Reader exposing (Item, Sentence, Text, around, indexAt, indexOf, item, itemsOf, plain, progressOf, sentences, size, text)

{-| The text of a saved page, divided into sentences so that a place and a passage can be kept and shown again.
`App.Sentences` divides it the same way on the server.
-}

import Array exposing (Array)
import Article exposing (Block)
import Data exposing (Around)


{-| Where a sentence starts and ends in the text of its block.
-}
type alias Sentence =
    { start : Int, end : Int }


{-| One sentence of the whole text. `at` is how many letters are before it.
-}
type alias Item =
    { index : Int, block : Int, number : Int, words : String, at : Int }


type alias Text =
    { blocks : List Block, items : Array Item, length : Int }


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


text : List Block -> Text
text blocks =
    let
        add ( block, content ) done =
            let
                whole =
                    plain content

                one ( number, sentence ) ( items, index, length ) =
                    let
                        words =
                            String.slice sentence.start sentence.end whole
                    in
                    ( Item index block number words length :: items, index + 1, length + String.length words )
            in
            List.foldl one done (List.indexedMap Tuple.pair (sentences content))

        ( all, _, total ) =
            List.foldl add ( [], 0, 0 ) (List.indexedMap Tuple.pair blocks)
    in
    { blocks = blocks, items = Array.fromList (List.reverse all), length = total }


{-| How many sentences there are. It is also the index of the end.
-}
size : Text -> Int
size whole =
    Array.length whole.items


item : Int -> Text -> Maybe Item
item index whole =
    Array.get index whole.items


itemsOf : Int -> Text -> List Item
itemsOf block whole =
    List.filter (\one -> one.block == block) (Array.toList whole.items)


indexOf : Int -> Int -> Text -> Maybe Int
indexOf block number whole =
    Array.toList whole.items
        |> List.filter (\one -> one.block == block && one.number == number)
        |> List.head
        |> Maybe.map .index


{-| How far a sentence is, in thousandths. Past the last one is the end.
-}
progressOf : Int -> Text -> Int
progressOf index whole =
    case item index whole of
        Just one ->
            min 999 (round (1000 * toFloat one.at / toFloat (max 1 whole.length)))

        Nothing ->
            1000


{-| The sentence at so many thousandths, for a place that was kept as a number only.
-}
indexAt : Int -> Text -> Int
indexAt progress whole =
    Array.foldl
        (\one found ->
            if progressOf one.index whole <= progress then
                one.index

            else
                found
        )
        0
        whole.items


{-| What the library shows of a place, as `App.Sentences.around` does it, so that the way back is right at once.
-}
around : Int -> Text -> Maybe Around
around index whole =
    item index whole
        |> Maybe.map
            (\here ->
                let
                    same =
                        itemsOf here.block whole

                    following =
                        List.head (List.drop (here.block + 1) whole.blocks)
                            |> Maybe.andThen
                                (\block ->
                                    if block.kind == "p" then
                                        Just (run (itemsOf (here.block + 1) whole) 0)

                                    else
                                        Nothing
                                )

                    ( words, isCut ) =
                        cut 400 (String.trim here.words)
                in
                { sentence = words
                , cut = isCut
                , before =
                    same
                        |> List.filter (\one -> one.number == here.number - 1)
                        |> List.head
                        |> Maybe.map (\one -> Tuple.first (cut 400 (String.trim one.words)))
                        |> Maybe.withDefault ""
                , after = run (List.filter (\one -> one.number > here.number) same) 0
                , next = Maybe.withDefault [] following
                }
            )


run : List Item -> Int -> List ( Int, Int, String )
run items length =
    case items of
        first :: rest ->
            let
                ( words, _ ) =
                    cut (700 - length) (String.trim first.words)

                now =
                    length + String.length words
            in
            ( first.block, first.number, words )
                :: (if now < 700 then
                        run rest now

                    else
                        []
                   )

        [] ->
            []


cut : Int -> String -> ( String, Bool )
cut longest words =
    if String.length words > longest then
        ( String.left longest words ++ "…", True )

    else
        ( words, False )
