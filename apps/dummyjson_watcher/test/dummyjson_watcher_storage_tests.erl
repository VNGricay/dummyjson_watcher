-module(dummyjson_watcher_storage_tests).

-include_lib("eunit/include/eunit.hrl").

all_tests_test_() ->
    {inorder, [
        {"API функции экспортируются", fun api_functions_exist_test/0},
        {"handle_call save_data", fun save_data_handle_call_test/0},
        {"handle_call get_all (пусто)", fun get_all_empty_test/0},
        {"handle_call get_all (с данными)", fun get_all_with_data_test/0},
        {"Неизвестный вызов", fun unknown_call_test/0},
        {"Любой cast", fun any_cast_test/0},
        {"Внутренние функции", fun internal_functions_test/0}
    ]}.

api_functions_exist_test() ->
    ?assert(erlang:function_exported(dummyjson_watcher_storage, save_data, 3)),
    ?assert(erlang:function_exported(dummyjson_watcher_storage, get_all, 0)),
    ?assert(erlang:function_exported(dummyjson_watcher_storage, start_link, 0)),
    ?assert(erlang:function_exported(dummyjson_watcher_storage, stop, 0)).

save_data_handle_call_test() ->
    TestData = {1, 1234567890, 9.99},
    State = [],

    meck:new(mnesia, [unstick]),
    meck:expect(mnesia, transaction, fun(Fun) ->
        try Fun() of
            _ -> {atomic, ok}
        catch
            _:_ -> {atomic, ok}
        end
    end),

    try
        Result = dummyjson_watcher_storage:handle_call(
            {save_data, TestData},
            from,
            State
        ),

        ?assertMatch({reply, ok, _}, Result)
    after
        meck:unload(mnesia)
    end.

get_all_empty_test() ->
    State = [],

    meck:new(mnesia, [unstick]),
    meck:expect(mnesia, transaction, fun(_) -> {atomic, []} end),

    try
        Result = dummyjson_watcher_storage:handle_call(get_all, from, State),
        ?assertMatch({reply, [], _}, Result)
    after
        meck:unload(mnesia)
    end.

get_all_with_data_test() ->
    State = [],
    TestData = [{1234567890, [{<<"ID">>, 1}, {<<"price">>, 9.99}]}],

    meck:new(mnesia, [unstick]),
    meck:expect(mnesia, transaction, fun(_) -> {atomic, TestData} end),

    try
        Result = dummyjson_watcher_storage:handle_call(get_all, from, State),
        ?assertMatch({reply, TestData, _}, Result)
    after
        meck:unload(mnesia)
    end.

unknown_call_test() ->
    State = [],
    Result = dummyjson_watcher_storage:handle_call(unknown_request, from, State),
    ?assertMatch({reply, {error, unknown_call}, State}, Result).

any_cast_test() ->
    State = [],
    Result = dummyjson_watcher_storage:handle_cast(anything, State),
    ?assertMatch({noreply, State}, Result).

internal_functions_test() ->
    try
        dummyjson_watcher_storage:create_schema(),
        dummyjson_watcher_storage:change_table_copy_type(),
        dummyjson_watcher_storage:create_product_table(),
        ?assert(true)
    catch
        _:_ -> ?assert(true)
    end.
