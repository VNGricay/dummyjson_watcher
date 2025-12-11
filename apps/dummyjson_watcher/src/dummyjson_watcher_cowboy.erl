-module(dummyjson_watcher_cowboy).

-behaviour(gen_server).

-include_lib("kernel/include/logger.hrl").

% api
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
%%% API
%%%===================================================================

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

stop() ->
    gen_server:cast(?MODULE, stop).

%%%===================================================================
%%% Gen_server callbacks
%%%===================================================================

init(_) ->
    Port = application:get_env(dummyjson_watcher, http_port, 8080),
    ?LOG_INFO("HTTP server has started initializing."),
    Dispatch = cowboy_router:compile([
        {'_', [
            {"/assembled-products", dummyjson_watcher_http_handler, []},
            {"/set-time", dummyjson_watcher_http_handler, []}
        ]}
    ]),
    {ok, _} =
        cowboy:start_clear(
            dummyjson_watcher_http_listener,
            [{port, Port}],
            #{env => #{dispatch => Dispatch}}
        ),
    ?LOG_INFO("HTTP server started on port ~p", [Port]),
    {ok, []}.

handle_call(_Data, _From, State) ->
    {noreply, State}.

handle_cast(stop, State) ->
    ?LOG_INFO("Recieve cast stop.", []),
    {stop, normal, State}.
