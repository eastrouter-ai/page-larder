module RecordsTest exposing (suite)

import Expect
import Records
import Test exposing (Test, test)


suite : Test
suite =
    test "put replaces a record in its place, and adds a new one at the end" <|
        \_ ->
            Expect.all
                [ Records.put { id = 1, name = "c" } >> Expect.equal [ { id = 1, name = "c" }, { id = 2, name = "b" } ]
                , Records.put { id = 3, name = "c" } >> List.map .id >> Expect.equal [ 1, 2, 3 ]
                , Records.drop 1 >> List.map .id >> Expect.equal [ 2 ]
                ]
                [ { id = 1, name = "a" }, { id = 2, name = "b" } ]
