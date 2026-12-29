module Data exposing (..)

{-| What the server sends, and the small sums and words that several screens share.
-}

import Json.Decode as Decode exposing (Decoder)
import Numbers


type alias Saved =
    { id : Int
    , url : String
    , title : String
    , site : String
    , published : String
    , words : Int
    , progress : Int
    , read : Bool
    , favourite : Bool
    , archived : Bool
    , tags : List String
    , savedOn : String
    , placeBlock : Maybe Int
    , placeSentence : Maybe Int
    , around : Maybe Around
    , openedAt : Maybe String
    }


{-| The words of the sentence at a place and around it. A sentence elsewhere is its block, its number there and its
text.
-}
type alias Around =
    { sentence : String
    , cut : Bool
    , before : String
    , after : List ( Int, Int, String )
    , next : List ( Int, Int, String )
    }


type alias Highlight =
    { id : Int, savedId : Int, block : Int, first : Int, last : Int, quote : String, note : String }


type alias Prefs =
    { size : String, width : String }


type alias Part =
    { text : String, found : Bool }


type alias Hit =
    { block : Int, sentence : Int, cut : Bool, parts : List Part }


type alias Result_ =
    { id : Int, title : List Part, sentences : List Hit, more : Int }


type alias Found =
    { query : String, total : Int, results : List Result_ }


counted : Int -> String
counted =
    Numbers.count


{-| Thousandths as they are shown. Only the end is 100%.
-}
percent : Int -> Int
percent progress =
    if progress >= 1000 then
        100

    else
        min 99 ((progress + 5) // 10)


started : Saved -> Bool
started saved =
    saved.progress > 0 && saved.progress < 1000


minutes : Saved -> String
minutes saved =
    String.fromInt (max 1 ((saved.words + 229) // 230)) ++ " min"


siteName : Saved -> String
siteName saved =
    if saved.url == "" then
        "Pasted text"

    else
        saved.site


{-| The date of the article. Where the site gives none, the day it came.
-}
dated : Saved -> String
dated saved =
    if saved.published /= "" then
        day saved.published

    else if saved.url == "" then
        "pasted " ++ day saved.savedOn

    else
        "saved " ++ day saved.savedOn


{-| "2026-03-14" as "14 March 2026".
-}
day : String -> String
day iso =
    case List.map String.toInt (String.split "-" iso) of
        [ Just year, Just month, Just date ] ->
            case List.head (List.drop (month - 1) months) of
                Just name ->
                    String.fromInt date ++ " " ++ name ++ " " ++ String.fromInt year

                Nothing ->
                    iso

        _ ->
            iso


months : List String
months =
    [ "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" ]


savedDecoder : Decoder Saved
savedDecoder =
    Decode.succeed Saved
        |> with "id" Decode.int
        |> with "url" Decode.string
        |> with "title" Decode.string
        |> with "site" Decode.string
        |> with "published" Decode.string
        |> with "words" Decode.int
        |> with "progress" Decode.int
        |> with "read" Decode.bool
        |> with "favourite" Decode.bool
        |> with "archived" Decode.bool
        |> with "tags" (Decode.list Decode.string)
        |> with "saved_on" Decode.string
        |> optional "place_block" Decode.int
        |> optional "place_sentence" Decode.int
        |> optional "around" aroundDecoder
        |> optional "opened_at" Decode.string


aroundDecoder : Decoder Around
aroundDecoder =
    let
        sentences =
            Decode.list
                (Decode.map3 (\a b c -> ( a, b, c ))
                    (Decode.index 0 Decode.int)
                    (Decode.index 1 Decode.int)
                    (Decode.index 2 Decode.string)
                )
    in
    Decode.map5 Around
        (Decode.field "sentence" Decode.string)
        (Decode.field "cut" Decode.bool)
        (Decode.field "before" Decode.string)
        (Decode.field "after" sentences)
        (Decode.field "next" sentences)


highlightDecoder : Decoder Highlight
highlightDecoder =
    Decode.succeed Highlight
        |> with "id" Decode.int
        |> with "saved_id" Decode.int
        |> with "block" Decode.int
        |> with "first" Decode.int
        |> with "last" Decode.int
        |> with "quote" Decode.string
        |> with "note" Decode.string


prefsDecoder : Decoder Prefs
prefsDecoder =
    Decode.map2 Prefs (Decode.field "size" Decode.string) (Decode.field "width" Decode.string)


foundDecoder : String -> Decoder Found
foundDecoder query =
    let
        parts =
            Decode.list (Decode.map2 Part (Decode.field "text" Decode.string) (Decode.field "found" Decode.bool))

        hit =
            Decode.map4 Hit
                (Decode.field "block" Decode.int)
                (Decode.field "sentence" Decode.int)
                (Decode.field "cut" Decode.bool)
                (Decode.field "parts" parts)
    in
    Decode.map2 (Found query)
        (Decode.field "total" Decode.int)
        (Decode.field "results"
            (Decode.list
                (Decode.map4 Result_
                    (Decode.field "id" Decode.int)
                    (Decode.field "title" parts)
                    (Decode.field "sentences" (Decode.list hit))
                    (Decode.field "more" Decode.int)
                )
            )
        )


{-| The next field of a record, in the order of its type.
-}
with : String -> Decoder a -> Decoder (a -> b) -> Decoder b
with name decoder =
    Decode.map2 (|>) (Decode.field name decoder)


optional : String -> Decoder a -> Decoder (Maybe a -> b) -> Decoder b
optional name decoder =
    Decode.map2 (|>) (Decode.maybe (Decode.field name decoder))
