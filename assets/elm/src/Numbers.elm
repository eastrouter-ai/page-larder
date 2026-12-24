module Numbers exposing (count, fixed)

{-| Numbers as people read them. For whole numbers of more than 32 bits: `//` cuts its result to 32 bits, `round` and
`modBy` don't.
-}


{-| "1,234,567"
-}
count : Int -> String
count n =
    if n < 0 then
        "-" ++ grouped (String.fromInt -n)

    else
        grouped (String.fromInt n)


grouped : String -> String
grouped digits =
    if String.length digits <= 3 then
        digits

    else
        grouped (String.dropRight 3 digits) ++ "," ++ String.right 3 digits


{-| With this many decimals: `fixed 2 1234.5` is "1,234.50".
-}
fixed : Int -> Float -> String
fixed decimals number =
    let
        units =
            round (abs number * toFloat (10 ^ decimals))

        digits =
            String.padLeft (decimals + 1) '0' (String.fromInt units)

        sign =
            if number < 0 && units > 0 then
                "-"

            else
                ""
    in
    if isNaN number || isInfinite number then
        "–"

    else if decimals <= 0 then
        sign ++ grouped digits

    else
        sign ++ grouped (String.dropRight decimals digits) ++ "." ++ String.right decimals digits
