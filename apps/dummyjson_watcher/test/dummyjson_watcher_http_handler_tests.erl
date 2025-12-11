-module(dummyjson_watcher_http_handler_tests).

-include_lib("eunit/include/eunit.hrl").

all_tests_test_() ->
    {inorder, [
        {"Парсинг query string", parse_query_string_test_()},
        {"Конвертация дат в секунды", parse_date_test_()},
        {"Микросекунды → секунды", microseconds_to_gregorian_seconds_test_()},
        {"Фильтрация продуктов", filter_products_test_()},
        {"Форматирование JSON ответа", format_response_test_()}
    ]}.

parse_query_string_test_() ->
    [
        ?_assertEqual([], dummyjson_watcher_http_handler:parse_query_string(<<>>)),
        ?_assertEqual(
            [{<<"id">>, <<"123">>}],
            dummyjson_watcher_http_handler:parse_query_string(<<"id=123">>)
        ),
        ?_assertEqual(
            [{<<"id">>, <<"123">>}, {<<"start_date">>, <<"2024-01-01">>}],
            dummyjson_watcher_http_handler:parse_query_string(<<"id=123&start_date=2024-01-01">>)
        ),
        ?_assertEqual(
            [{<<"key">>, <<>>}],
            dummyjson_watcher_http_handler:parse_query_string(<<"key=">>)
        ),
        ?_assertEqual(
            [{<<"key">>, <<>>}],
            dummyjson_watcher_http_handler:parse_query_string(<<"key">>)
        )
    ].

parse_date_test_() ->
    [
        ?_assertEqual(undefined, dummyjson_watcher_http_handler:parse_date(undefined)),
        ?_assertEqual(63872582400, dummyjson_watcher_http_handler:parse_date(<<"2024-01-15">>)),
        ?_assertEqual(63902995200, dummyjson_watcher_http_handler:parse_date(<<"2025-01-01">>)),
        ?_assertEqual(63932716800, dummyjson_watcher_http_handler:parse_date(<<"2025-12-11">>)),
        ?_assertEqual(undefined, dummyjson_watcher_http_handler:parse_date(<<"invalid">>)),
        ?_assertEqual(undefined, dummyjson_watcher_http_handler:parse_date(<<"2024-13-45">>))
    ].

microseconds_to_gregorian_seconds_test_() ->
    [
        ?_assertEqual(
            62167219200, dummyjson_watcher_http_handler:microseconds_to_gregorian_seconds(0)
        ),
        ?_assertEqual(
            62167219200 + 86400,
            dummyjson_watcher_http_handler:microseconds_to_gregorian_seconds(86400000000)
        ),
        ?_assertEqual(
            62167219200 + 3600,
            dummyjson_watcher_http_handler:microseconds_to_gregorian_seconds(3600000000)
        )
    ].

filter_products_test_() ->
    TestProducts = [
        {1765463147821868, [{<<"ID">>, 1}, {<<"price">>, 100}]},
        {1765463147821869, [{<<"ID">>, 2}, {<<"price">>, 200}]},
        {1765463147821870, [{<<"ID">>, 3}, {<<"price">>, 300}]}
    ],

    BaseGregorian = 62167219200 + 1765463147,

    [
        ?_assertEqual(
            TestProducts,
            dummyjson_watcher_http_handler:filter_products(
                TestProducts, undefined, undefined, undefined
            )
        ),
        ?_assertEqual(
            [{1765463147821868, [{<<"ID">>, 1}, {<<"price">>, 100}]}],
            dummyjson_watcher_http_handler:filter_products(TestProducts, 1, undefined, undefined)
        ),
        ?_assertEqual(
            [],
            dummyjson_watcher_http_handler:filter_products(
                TestProducts, undefined, 63934358400, undefined
            )
        ),
        ?_assertEqual(
            TestProducts,
            dummyjson_watcher_http_handler:filter_products(
                TestProducts, undefined, BaseGregorian - 1, undefined
            )
        )
    ].

format_response_test_() ->
    TestMap = #{
        <<"2025-12-11T15:32:48.017744Z">> => [
            #{<<"id">> => 2, <<"price">> => 200},
            #{<<"id">> => 1, <<"price">> => 100}
        ],
        <<"2025-12-11T15:32:47.017744Z">> => [
            #{<<"id">> => 3, <<"price">> => 300}
        ]
    },
    [
        ?_assertMatch(
            #{
                <<"2025-12-11T15:32:48.017744Z">> := [#{<<"id">> := 1}, #{<<"id">> := 2}],
                <<"2025-12-11T15:32:47.017744Z">> := [#{<<"id">> := 3}]
            },
            jsone:decode(dummyjson_watcher_http_handler:format_response(TestMap), [
                {object_format, map}
            ])
        )
    ].
