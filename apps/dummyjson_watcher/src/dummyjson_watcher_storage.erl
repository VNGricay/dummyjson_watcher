-module(dummyjson_watcher_storage).

-behaviour(gen_server).

-include_lib("kernel/include/logger.hrl").
-include("../include/dummyjson_watcher_storage.hrl").

% api
-export([
    save_data/3,
    get_all/0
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
    handle_cast/2
]).

%%%===================================================================
%%% Types
%%%===================================================================

-define(PRODUCT_TABLE, product).

-type timestamp() :: {
    non_neg_integer()
}.

%%%===================================================================
%%% API
%%%===================================================================

-spec save_data(
    ID :: integer(),
    Timestamp :: timestamp(),
    Price :: float()
) ->
    ok
    | {error, Reason :: term()}.
save_data(ID, Timestamp, Price) ->
    gen_server:call(?MODULE, {save_data, {ID, Timestamp, Price}}).

-spec get_all() ->
    list()
    | {error, term()}.
get_all() ->
    gen_server:call(?MODULE, get_all).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

stop() ->
    gen_server:stop(?MODULE).

%%%===================================================================
%%% Gen_server callbacks
%%%===================================================================

init(_) ->
    ResultCS = create_schema(),
    ResultCTCT = change_table_copy_type(),
    ?LOG_INFO("Result create schema: ~p~nResult change table copy type ~p", [ResultCS, ResultCTCT]),
    ?LOG_INFO("Trying start mnesia"),
    application:start(mnesia),
    ResultCUT = create_product_table(),
    ?LOG_INFO("Create product table: ~p", [ResultCUT]),
    case ResultCUT of
        ok ->
            {ok, []};
        {aborted, {already_exists, _}} ->
            {ok, []};
        {error, Reason} ->
            {error, Reason}
    end.

handle_call({save_data, {ID, Timestamp, Price}} = Req, _From, S) ->
    ?LOG_DEBUG("Get request save_date: ~p", [Req]),
    Product = #product{
        id = ID,
        timestamp = Timestamp,
        price = Price
    },
    Fun =
        fun() ->
            mnesia:write(Product)
        end,
    {atomic, Res} = mnesia:transaction(Fun),
    {reply, Res, S};
handle_call(get_all, _From, S) ->
    ?LOG_DEBUG("Get request get_all"),
    Fun1 =
        fun(#product{timestamp = Timestamp, id = ID, price = Price}, List) ->
            [
                {Timestamp, [{<<"ID">>, ID}, {<<"price">>, Price}]}
                | List
            ]
        end,
    Fun2 =
        fun() ->
            mnesia:foldl(Fun1, [], ?PRODUCT_TABLE)
        end,
    Res =
        case mnesia:transaction(Fun2) of
            {atomic, []} ->
                % Возвращаем пустой список вместо undefined
                [];
            {atomic, Res_} ->
                Res_;
            {aborted, Reason} ->
                ?LOG_ERROR("Failed to get all products: ~p", [Reason]),
                {error, Reason}
        end,
    {reply, Res, S};
handle_call(_Req, _From, State) ->
    ?LOG_WARNING("Get unknown request: ~p", [_Req]),
    {reply, {error, unknown_call}, State}.

handle_cast(_Req, S) ->
    {noreply, S}.

%%%===================================================================
%%% Internal functions
%%%===================================================================

%% Создание схемы БД
create_schema() ->
    case mnesia:create_schema([node()]) of
        ok ->
            ok;
        {error, {already_exists, _}} ->
            ok;
        {error, Reason} ->
            {error, Reason}
    end.

%% Смена типа схемы на дисковую
change_table_copy_type() ->
    case mnesia:change_table_copy_type(schema, node(), disc_copies) of
        {atomic, ok} ->
            ok;
        {aborted, {already_exists, _}} ->
            ok;
        {aborted, Reason} ->
            {error, Reason}
    end.

%% Создание таблицы с продуктами
create_product_table() ->
    case
        mnesia:create_table(
            ?PRODUCT_TABLE,
            [
                {disc_copies, [node()]},
                {type, bag},
                {attributes, record_info(fields, product)}
            ]
        )
    of
        {atomic, ok} ->
            ok;
        {aborted, {already_exists, _}} ->
            ok;
        {aborted, Reason} ->
            {error, Reason}
    end.
