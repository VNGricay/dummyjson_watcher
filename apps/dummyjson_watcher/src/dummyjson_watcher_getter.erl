-module(dummyjson_watcher_getter).

-behaviour(gen_server).

-include_lib("kernel/include/logger.hrl").
-include("../include/dummyjson_watcher_getter.hrl").

% api
-export([
    update_interval/1
]).

% start/stop
-export([
    start_link/0,
    stop/0
]).

% gen_server callbacks
-export([
    init/1,
    handle_call/3,
    handle_cast/2,
    handle_info/2
]).

%%%===================================================================
%%% Types
%%%===================================================================

-define(GET_TIMER, get).

-define(SSL_OPTIONS, [
    {verify, verify_peer},
    {cacerts, public_key:cacerts_get()}
]).

-define(HTTP_OPTIONS, [
    {ssl, ?SSL_OPTIONS},
    {timeout, 10000},
    {connect_timeout, 5000}
]).

%%%===================================================================
%%% API
%%%===================================================================

-spec update_interval(integer()) -> ok.
update_interval(NewInterval) ->
    gen_server:call(?MODULE, {update_interval, NewInterval}).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

stop() ->
    gen_server:stop(?MODULE).

%%%===================================================================
%%% Gen_server callbacks
%%%===================================================================

init([]) ->
    Interval =
        application:get_env(
            dummyjson_watcher,
            get_interval,
            30000
        ),
    ApiUrl =
        application:get_env(
            dummyjson_watcher,
            api_url,
            "http://dummyjson.com/products?limit=5"
        ),

    % Запускаем первый сбор немедленно
    self() ! get,

    % Устанавливаем таймер для периодического сбора
    {ok, TRef} = timer:send_interval(Interval, ?GET_TIMER),

    {ok, #state{
        timer_ref = TRef,
        interval = Interval,
        api_url = ApiUrl
    }}.

handle_call({update_interval, NewInterval}, _From, State = #state{timer_ref = OldRef}) ->
    ?LOG_INFO("Receive new update interval: ~p", [NewInterval]),

    % Отменяем старый таймер
    timer:cancel(OldRef),

    % Создаем новый таймер
    {ok, NewRef} = timer:send_interval(NewInterval * 1000, ?GET_TIMER),

    % Сохраняем новый интервал в конфигурации приложения
    application:set_env(dummyjson_watcher, get_interval, NewInterval),

    {reply, {ok, NewInterval}, State#state{
        timer_ref = NewRef,
        interval = NewInterval
    }};
handle_call(_Request, _From, State) ->
    {reply, {error, unknown_call}, State}.

handle_cast(_Msg, State) ->
    {noreply, State}.

handle_info(get, State = #state{api_url = ApiUrl}) ->
    ?LOG_DEBUG("Receive get request"),
    spawn_link(fun() -> get_and_store(ApiUrl) end),
    {noreply, State};
handle_info(_Info, State) ->
    {noreply, State}.

%%%===================================================================
%%% Internal functions
%%%===================================================================

get_and_store(ApiUrl) ->
    try
        case send_get(ApiUrl) of
            {ok, Data} ->
                Microseconds = erlang:system_time(microsecond),
                #{<<"products">> := Products} = jsone:decode(Data),
                store_products(Products, Microseconds);
            {error, Reason} ->
                ?LOG_WARNING("Failed get request with reason: ~p", [Reason])
        end
    catch
        T:R:S ->
            ?LOG_ERROR(
                "Error get data: ~p ~p~nStack: ~p~n",
                [T, R, S]
            )
    end.

send_get(ApiUrl) ->
    case httpc:request(get, {ApiUrl, []}, ?HTTP_OPTIONS, [{body_format, binary}]) of
        {ok, {{_, 200, _}, _, Body}} ->
            ?LOG_DEBUG("Receive 200 response with body: ~p", [Body]),
            {ok, Body};
        _Response ->
            ?LOG_DEBUG("Unknown response: ~p", [_Response]),
            {error, unknown_response}
    end.

store_products(Products, Microseconds) ->
    lists:foreach(
        fun(Product) ->
            ID = maps:get(<<"id">>, Product),
            Price = maps:get(<<"price">>, Product),
            dummyjson_watcher_storage:save_data(ID, Microseconds, Price)
        end,
        Products
    ).
