-module(dummyjson_watcher_http_handler).

-behaviour(cowboy_handler).

-include_lib("kernel/include/logger.hrl").

-export([
    init/2
]).

%%%===================================================================
%%% Cowboy handler
%%%===================================================================

init(Req0, State) ->
    Method = cowboy_req:method(Req0),
    Path = cowboy_req:path(Req0),
    handle_request(Method, Path, Req0, State).

handle_request(<<"GET">>, <<"/assembled-products">>, Req0, State) ->
    try
        ?LOG_INFO("Receive GET assembled-products request"),

        QsString = cowboy_req:qs(Req0),
        ?LOG_INFO("Raw query string: ~p", [QsString]),

        QsList = parse_query_string(QsString),
        ?LOG_INFO("Parsed query params: ~p", [QsList]),

        IdParam = proplists:get_value(<<"id">>, QsList, undefined),
        StartParam = proplists:get_value(<<"start_date">>, QsList, undefined),
        EndParam = proplists:get_value(<<"end_date">>, QsList, undefined),
        ?LOG_INFO("Filter in request:~n id = ~p~n start_date = ~p~n end_date = ~p", [
            IdParam, StartParam, EndParam
        ]),

        IdFilter =
            case IdParam of
                undefined ->
                    undefined;
                IdStr ->
                    try
                        binary_to_integer(IdStr)
                    catch
                        _:_ -> undefined
                    end
            end,
        StartMs =
            case StartParam of
                undefined -> undefined;
                StartStr -> parse_date(StartStr)
            end,
        EndMs =
            case EndParam of
                undefined -> undefined;
                EndStr -> parse_date(EndStr)
            end,

        ?LOG_INFO("IdFilter:~n id = ~p~n StartMs = ~p~n EndMs = ~p", [
            IdFilter, StartMs, EndMs
        ]),
        case dummyjson_watcher_storage:get_all() of
            {error, Reason} ->
                ErrorJson = jsone:encode(#{
                    <<"error">> => list_to_binary(io_lib:format("~p", [Reason]))
                }),
                Req = cowboy_req:reply(
                    500,
                    #{<<"content-type">> => <<"application/json">>},
                    ErrorJson,
                    Req0
                ),
                {ok, Req, State};
            Products when is_list(Products) ->
                FilteredProducts = filter_products(Products, IdFilter, StartMs, EndMs),
                Grouped = group_by_timestamp(FilteredProducts),
                ResponseJson = format_response(Grouped),

                Req = cowboy_req:reply(
                    200,
                    #{<<"content-type">> => <<"application/json">>},
                    ResponseJson,
                    Req0
                ),
                {ok, Req, State}
        end
    catch
        T:R:_Stack ->
            ErrorJson_ = jsone:encode(#{
                <<"error">> => <<"Internal server error">>,
                <<"type">> => list_to_binary(io_lib:format("~p", [T])),
                <<"reason">> => list_to_binary(io_lib:format("~p", [R]))
            }),
            Req_ = cowboy_req:reply(
                500,
                #{<<"content-type">> => <<"application/json">>},
                ErrorJson_,
                Req0
            ),
            {ok, Req_, State}
    end;
handle_request(<<"POST">>, <<"/set-time">>, Req0, State) ->
    try
        ?LOG_INFO("Receive POST set-time request"),
        {ok, Body, Req1} = cowboy_req:read_body(Req0),
        case Body of
            <<>> ->
                Response = jsone:encode(#{
                    <<"error">> => <<"Empty request body">>,
                    <<"usage">> => <<"Send JSON with {\\\"interval\\\": 5000}">>
                }),
                Req = cowboy_req:reply(
                    400,
                    #{<<"content-type">> => <<"application/json">>},
                    Response,
                    Req1
                ),
                {ok, Req, State};
            _ ->
                Json = jsone:decode(Body, [{object_format, map}]),
                case maps:get(<<"interval">>, Json, undefined) of
                    undefined ->
                        Response = jsone:encode(#{
                            <<"error">> => <<"Missing 'interval' field">>
                        }),
                        Req = cowboy_req:reply(
                            400,
                            #{<<"content-type">> => <<"application/json">>},
                            Response,
                            Req1
                        ),
                        {ok, Req, State};
                    Interval when not is_integer(Interval) ->
                        Response = jsone:encode(#{
                            <<"error">> => <<"Interval must be an integer">>
                        }),
                        Req = cowboy_req:reply(
                            400,
                            #{<<"content-type">> => <<"application/json">>},
                            Response,
                            Req1
                        ),
                        {ok, Req, State};
                    Interval ->
                        process_interval_change(Interval, Req1, State)
                end
        end
    catch
        T:R:_Stack ->
            ErrorJson_ = jsone:encode(#{
                <<"error">> => <<"Internal server error">>,
                <<"type">> => list_to_binary(io_lib:format("~p", [T])),
                <<"reason">> => list_to_binary(io_lib:format("~p", [R]))
            }),
            Req_ = cowboy_req:reply(
                500,
                #{<<"content-type">> => <<"application/json">>},
                ErrorJson_,
                Req0
            ),
            {ok, Req_, State}
    end;
handle_request(_, _, Req0, State) ->
    Req1 = cowboy_req:reply(
        404,
        #{<<"content-type">> => <<"text/plain">>},
        <<"Not Found">>,
        Req0
    ),
    {ok, Req1, State}.

%%%===================================================================
%%% Internal functions
%%%===================================================================

%% Парсинг строки запроса
parse_query_string(<<>>) ->
    [];
parse_query_string(Qs) ->
    Parts = binary:split(Qs, <<"&">>, [global]),
    lists:map(
        fun(Part) ->
            case binary:split(Part, <<"=">>) of
                [Key, Value] -> {Key, Value};
                [Key] -> {Key, <<>>}
            end
        end,
        Parts
    ).

%% Парсинг даты YYYY-MM-DD -> микросекунды
parse_date(undefined) ->
    undefined;
parse_date(DateBin) ->
    try
        [Y, M, D] = binary:split(DateBin, <<"-">>, [global]),
        Date = {{binary_to_integer(Y), binary_to_integer(M), binary_to_integer(D) + 1}, {0, 0, 0}},
        ?LOG_INFO("DATE: ~p", [Date]),
        calendar:datetime_to_gregorian_seconds(Date)
    catch
        _:_ -> undefined
    end.

% Группировка по timestamp
group_by_timestamp(Products) ->
    lists:foldl(
        fun({Microsec, ProductData}, Acc) ->
            Id = proplists:get_value(<<"ID">>, ProductData),
            Price = proplists:get_value(<<"price">>, ProductData),
            FormattedTime = format_timestamp_iso(Microsec),

            case maps:get(FormattedTime, Acc, undefined) of
                undefined ->
                    maps:put(
                        FormattedTime,
                        [#{<<"id">> => Id, <<"price">> => Price}],
                        Acc
                    );
                ExistingList ->
                    maps:put(
                        FormattedTime,
                        [#{<<"id">> => Id, <<"price">> => Price} | ExistingList],
                        Acc
                    )
            end
        end,
        #{},
        Products
    ).

%% Фильтрация продуктов
filter_products(Products, Id, StartSec, EndSec) ->
    lists:filter(
        fun({Microsec, ProductData}) ->
            Sec = microseconds_to_gregorian_seconds(Microsec),
            IdMatch =
                case Id of
                    undefined -> true;
                    Id -> Id == proplists:get_value(<<"ID">>, ProductData)
                end,
            StartMatch =
                case StartSec of
                    undefined -> true;
                    _ -> Sec >= StartSec
                end,
            EndMatch =
                case EndSec of
                    undefined -> true;
                    _ -> Sec =< EndSec
                end,

            IdMatch andalso StartMatch andalso EndMatch
        end,
        Products
    ).

% Форматирование timestamp в ISO 8601
format_timestamp_iso(MicroSecs) ->
    DateTime = calendar:system_time_to_universal_time(MicroSecs, microsecond),
    {{Year, Month, Day}, {Hour, Minute, Second}} = DateTime,
    MicroSecsPart = MicroSecs rem 1000000,
    list_to_binary(
        io_lib:format(
            "~4..0B-~2..0B-~2..0BT~2..0B:~2..0B:~2..0B.~6..0BZ",
            [Year, Month, Day, Hour, Minute, Second, MicroSecsPart]
        )
    ).

% Форматирование ответа в JSON
format_response(GroupedMap) ->
    Formatted =
        maps:fold(
            fun(Time, Products, Acc) ->
                SortedProducts =
                    lists:sort(
                        fun(A, B) ->
                            maps:get(<<"id">>, A) =< maps:get(<<"id">>, B)
                        end,
                        Products
                    ),
                [{Time, SortedProducts} | Acc]
            end,
            [],
            GroupedMap
        ),
    Sorted = lists:sort(fun({A, _}, {B, _}) -> A >= B end, Formatted),
    ResultMap = maps:from_list(Sorted),
    jsone:encode(ResultMap).

process_interval_change(Interval, Req, State) when is_integer(Interval) ->
    case dummyjson_watcher_getter:update_interval(Interval) of
        {ok, NewInterval} ->
            Response = jsone:encode(#{
                <<"message">> => <<"Get interval updated successfully">>,
                <<"interval">> => NewInterval,
                <<"method">> => <<"GET">>
            }),
            Req1 = cowboy_req:reply(
                200,
                #{<<"content-type">> => <<"application/json">>},
                Response,
                Req
            ),
            {ok, Req1, State};
        {error, Reason} ->
            Response = jsone:encode(#{
                <<"error">> => <<"Failed to update interval">>,
                <<"reason">> => list_to_binary(io_lib:format("~p", [Reason]))
            }),
            Req1 = cowboy_req:reply(
                500,
                #{<<"content-type">> => <<"application/json">>},
                Response,
                Req
            ),
            {ok, Req1, State}
    end;
process_interval_change(Interval, Req, State) when not is_integer(Interval) ->
    Response = jsone:encode(#{
        <<"error">> => <<"Interval must be an integer">>
    }),
    Req1 = cowboy_req:reply(
        400,
        #{<<"content-type">> => <<"application/json">>},
        Response,
        Req
    ),
    {ok, Req1, State}.

microseconds_to_gregorian_seconds(Microseconds) ->
    Seconds = Microseconds div 1000000,
    Seconds + 62167219200.
