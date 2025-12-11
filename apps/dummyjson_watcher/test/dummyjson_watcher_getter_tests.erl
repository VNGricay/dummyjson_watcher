-module(dummyjson_watcher_getter_tests).

-include_lib("eunit/include/eunit.hrl").
-include("../include/dummyjson_watcher_getter.hrl").

-define(API_URL, "http://dummyjson.com/products?limit=5").

all_tests_test_() ->
    {inorder, [
        {"Тест инициализации", fun init_test/0},
        {"Тест get сообщения", fun handle_get_info_test/0},
        {"Тест неизвестного вызова", fun unknown_call_test/0},
        {"Тест неизвестного сообщения", fun handle_unknown_info_test/0}
    ]}.

init_test() ->
    OldInterval = application:get_env(dummyjson_watcher, get_interval, undefined),
    OldApiUrl = application:get_env(dummyjson_watcher, api_url, undefined),
    application:set_env(dummyjson_watcher, get_interval, 30000),
    application:set_env(dummyjson_watcher, api_url, ?API_URL),

    try
        meck:new(timer, [unstick]),
        meck:expect(timer, send_interval, fun(30000, get) -> {ok, make_ref()} end),

        {ok, State} = dummyjson_watcher_getter:init([]),

        ?assert(is_record(State, state)),
        ?assertEqual(30000, State#state.interval),
        ?assertEqual(?API_URL, State#state.api_url),
        ?assert(is_reference(State#state.timer_ref)),

        meck:validate(timer)
    after
        meck:unload(timer),
        case OldInterval of
            undefined -> application:unset_env(dummyjson_watcher, get_interval);
            _ -> application:set_env(dummyjson_watcher, get_interval, OldInterval)
        end,
        case OldApiUrl of
            undefined -> application:unset_env(dummyjson_watcher, api_url);
            _ -> application:set_env(dummyjson_watcher, api_url, OldApiUrl)
        end
    end.

handle_get_info_test() ->
    State = #state{api_url = ?API_URL},
    Result = dummyjson_watcher_getter:handle_info(get, State),
    ?assertEqual({noreply, State}, Result).

unknown_call_test() ->
    State = #state{},
    {reply, {error, unknown_call}, SameState} =
        dummyjson_watcher_getter:handle_call(
            unknown_request,
            from,
            State
        ),
    ?assertEqual(State, SameState).

handle_unknown_info_test() ->
    State = #state{},
    {noreply, State} =
        dummyjson_watcher_getter:handle_info(unknown_info, State).
