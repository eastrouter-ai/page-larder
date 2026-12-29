module PlaceTest exposing (suite)

import Expect
import Place exposing (Place)
import Reader
import Test exposing (Test, describe, test)


{-| 40 paragraphs of one sentence, 100 letters each.
-}
long : Reader.Text
long =
    Reader.text
        (List.repeat 40 { kind = "p", spans = [ { text = String.repeat 99 "a" ++ ".", href = "" } ] })


{-| At the top of the text, seen at time 0.
-}
start : Place
start =
    Place.reset { at = 0, end = False, y = 0, h = 800, time = 1 } (Place.open 0 False)


scroll : Int -> Float -> Float -> Place -> Place
scroll at y time place =
    Tuple.first (Place.scrolled long { at = at, end = False, y = y, h = 800, time = time } place)


suite : Test
suite =
    describe "Where the reader is"
        [ test "reading on moves the place" <|
            \_ -> start |> scroll 5 500 20000 |> .here |> Expect.equal 5
        , test "jumping far ahead is looking around: the place stays" <|
            \_ ->
                start
                    |> scroll 30 5000 2000
                    |> Expect.all [ .here >> Expect.equal 0, .away >> Expect.equal True ]
        , test "going far back keeps the place" <|
            \_ ->
                start
                    |> scroll 5 500 20000
                    |> Place.rested long
                    |> scroll 0 0 21000
                    |> .here
                    |> Expect.equal 5
        , test "who skipped ahead and reads on there gets the new place" <|
            \_ ->
                List.foldl (\n -> scroll (20 + n) (5000 + toFloat n * 100) (2000 + toFloat n * 5000))
                    start
                    (List.range 0 16)
                    |> .here
                    |> Expect.greaterThan 20
        , test "the end does not count before there was time to read up to it" <|
            \_ ->
                Place.scrolled long { at = 39, end = True, y = 100, h = 800, time = 500 } start
                    |> Expect.all
                        [ Tuple.first >> .here >> Expect.equal 0
                        , Tuple.second >> Expect.notEqual Nothing
                        ]
        , test "the end counts after that time" <|
            \_ ->
                Place.scrolled long { at = 39, end = True, y = 100, h = 800, time = 90000 } start
                    |> Tuple.first
                    |> .here
                    |> Expect.equal 40
        , test "read on goes from what is in front, also before anything was scrolled" <|
            \_ ->
                Place.open 40 True
                    |> Place.reset { at = 0, end = False, y = 0, h = 800, time = 1 }
                    |> .at
                    |> Expect.equal 0
        , test "a look after a jump moves what is in front, not the place" <|
            \_ ->
                Place.look long { at = 7, end = False, y = 700, h = 800, time = 9000 } start
                    |> Expect.all [ .here >> Expect.equal 0, .at >> Expect.equal 7 ]
        , test "a page that was read to the end stays so" <|
            \_ -> Place.open 40 True |> scroll 3 100 5000 |> .here |> Expect.equal 40
        ]
