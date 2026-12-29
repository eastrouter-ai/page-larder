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
                    code =
                        List.head (List.drop here.block whole.blocks) |> Maybe.map .kind |> (==) (Just "code")

                    words =
                        if code then
                            String.trimRight here.words

                        else
                            String.trim here.words

                    longest =
                        700
                in
                if String.length words > longest then
                    { sentence = betweenWords (String.left longest words), cut = True, code = code }

                else
                    { sentence = words, cut = False, code = code }
            )


{-| Without the word that the cut went through.
-}
betweenWords : String -> String
betweenWords words =
    let
        space c =
            c == ' ' || c == '\n' || c == '\t' || c == '\u{000D}'

        fromEnd =
            List.reverse (String.toList words)

        rest =
            dropWhile (not << space) fromEnd |> dropWhile space
    in
    if List.any space fromEnd then
        String.fromList (List.reverse rest)

    else
        words


dropWhile : (a -> Bool) -> List a -> List a
dropWhile right list =
    case list of
        first :: rest ->
            if right first then
                dropWhile right rest

            else
                list

        [] ->
            []
