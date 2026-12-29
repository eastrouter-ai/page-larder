module Place exposing (Place, Reading, line, look, open, readOn, reset, restAfter, rested, scrolled)

{-| Where the reader is. Only reading moves the place: going on from where one last rested. Who goes further at once, or
far back, is looking around: the place stays, and the page says so. All numbers of the rule are here.
-}

import Reader exposing (Text)


{-| Forward by less than this many windows, and back by less than this much of one, is reading.
-}
forwardLimit : Float
forwardLimit =
    1.5


backLimit : Float
backLimit =
    0.6


{-| The place is the last sentence that begins above the line this far down the window. A place closer to it than this
is still in sight. reading.js gets it from the page.
-}
line : Float
line =
    0.33


{-| Milliseconds without scrolling after which one has rested.
-}
restAfter : Float
restAfter =
    600


{-| Letters a second: the end counts only if there was time to read up to it, four times as fast as people read.
-}
fastest : Float
fastest =
    90


{-| Who skipped ahead and reads on there gets the new place after this many letters, read this fast at most.
-}
enough : Int
enough =
    1200


usual : Float
usual =
    45


{-| What the window shows: the last sentence that begins above the line, whether the end of the text is in it, how far it
is scrolled, its height and the time in milliseconds.
-}
type alias Reading =
    { at : Int, end : Bool, y : Float, h : Float, time : Float }


type alias Place =
    { here : Int
    , at : Int
    , restY : Float
    , farY : Float
    , since : Float
    , away : Bool
    , forward : Bool
    , done : Bool
    , moved : Bool
    , last : Reading
    , skip : Maybe { at : Int, time : Float, y : Float }
    }


{-| `here` is the place in sentences; past the last one is the end. `done` is a page that was read to the end.
-}
open : Int -> Bool -> Place
open here done =
    Place here here 0 0 0 done False done False (Reading here False 0 0 0) Nothing


{-| The window shows the place, or another screen size changed where everything is. Nothing was read by that.
-}
reset : Reading -> Place -> Place
reset reading place =
    { place
        | at = reading.at
        , restY = reading.y
        , farY = reading.y
        , last = reading
        , since =
            if place.since == 0 then
                reading.time

            else
                place.since
    }


{-| A scroll after a jump: the reader's own place stays, only what is in front changes.
-}
look : Text -> Reading -> Place -> Place
look text reading place =
    { place
        | at =
            if reading.end then
                count text

            else
                reading.at
        , last = reading
        , moved = True
    }


{-| The place after a scroll, and in how many milliseconds to look again when the end came too early to count.
-}
scrolled : Text -> Reading -> Place -> ( Place, Maybe Float )
scrolled text reading old =
    let
        at =
            if reading.end then
                count text

            else
                reading.at

        place =
            { old | at = at, last = reading, moved = True }

        inSight =
            abs (reading.y - place.farY) < line * reading.h

        wait =
            if at == count text && place.here < count text then
                toFloat (text.length - letters place.here text) / fastest * 1000 - (reading.time - place.since)

            else
                0

        early =
            wait > 0

        seen =
            if early && inSight then
                place.here

            else
                at

        looking =
            if place.away then
                not (inSight || seen == place.here || (seen > place.here) /= place.forward)

            else
                seen
                    /= place.here
                    && (early
                            || (if seen > place.here then
                                    reading.y - place.restY > forwardLimit * reading.h

                                else
                                    place.farY - reading.y > backLimit * reading.h
                               )
                       )
    in
    if place.done then
        ( place, Nothing )

    else if looking then
        ( skipped text
            { place
                | away = True
                , forward =
                    if place.away then
                        place.forward

                    else
                        seen > place.here
            }
        , Nothing
        )

    else
        ( { place | here = seen, away = False, skip = Nothing }
        , if early && inSight then
            Just (wait + 50)

          else
            Nothing
        )


{-| Nothing was scrolled for a moment.
-}
rested : Text -> Place -> Place
rested text place =
    if place.done then
        place

    else if place.away then
        skipped text place

    else if place.last.y > place.farY then
        { place | restY = place.last.y, farY = place.last.y, since = place.last.time }

    else
        { place | restY = place.last.y }


{-| Who skipped ahead and has read a good while there is at home there.
-}
skipped : Text -> Place -> Place
skipped text place =
    let
        now =
            place.last

        fresh =
            { place | skip = Just { at = place.at, time = now.time, y = now.y } }
    in
    if not place.forward then
        place

    else
        case place.skip of
            Just from ->
                let
                    read =
                        letters place.at text - letters from.at text
                in
                if place.at < from.at || abs (now.y - from.y) > forwardLimit * now.h then
                    fresh

                else if read > enough && (now.time - from.time) / 1000 >= toFloat read / usual then
                    { place | here = place.at, away = False, skip = Nothing, restY = now.y, farY = now.y, since = now.time }

                else
                    { place | skip = Just { from | y = now.y } }

            Nothing ->
                fresh


{-| "Read on from here": the sentence in front of the reader is the place.
-}
readOn : Int -> Place -> Place
readOn sentence place =
    { place
        | here = sentence
        , at = sentence
        , away = False
        , done = False
        , skip = Nothing
        , restY = place.last.y
        , farY = place.last.y
        , since = place.last.time
    }


count : Text -> Int
count =
    Reader.size


letters : Int -> Text -> Int
letters index text =
    Reader.item index text |> Maybe.map .at |> Maybe.withDefault text.length
