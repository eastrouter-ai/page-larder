module NumbersTest exposing (suite)

import Expect
import Numbers
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Numbers"
        [ test "count puts commas between the thousands, also in numbers of more than 32 bits" <|
            \_ ->
                List.map Numbers.count [ 0, 999, 1000, 1234567, 3000000000000, 9007199254740991, -999, -1000 ]
                    |> Expect.equal [ "0", "999", "1,000", "1,234,567", "3,000,000,000,000", "9,007,199,254,740,991", "-999", "-1,000" ]
        , test "fixed has as many decimals as asked for" <|
            \_ ->
                [ Numbers.fixed 2 3.14159, Numbers.fixed 1 2, Numbers.fixed 0 1234.5, Numbers.fixed 2 0.005, Numbers.fixed 2 -0.05, Numbers.fixed 1 -0.01, Numbers.fixed 2 5000000000.5 ]
                    |> Expect.equal [ "3.14", "2.0", "1,235", "0.01", "-0.05", "0.0", "5,000,000,000.50" ]
        , test "a number that is none does not break the page" <|
            \_ ->
                [ Numbers.fixed 1 (0 / 0), Numbers.fixed 1 (1 / 0) ] |> Expect.equal [ "–", "–" ]
        ]
