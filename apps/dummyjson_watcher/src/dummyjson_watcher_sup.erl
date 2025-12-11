%%%-------------------------------------------------------------------
%% @doc dummyjson_watcher top level supervisor.
%% @end
%%%-------------------------------------------------------------------

-module(dummyjson_watcher_sup).

-behaviour(supervisor).

-export([start_link/0]).

-export([init/1]).

-define(SERVER, ?MODULE).

-define(GETTER, #{
    id => dummyjson_watcher_getter,
    start => {dummyjson_watcher_getter, start_link, []},
    type => worker
}).

-define(STORAGE, #{
    id => dummyjson_watcher_storage,
    start => {dummyjson_watcher_storage, start_link, []},
    type => worker
}).

-define(HTTP_SERVER, #{
    id => dummyjson_watcher_cowboy,
    start => {dummyjson_watcher_cowboy, start_link, []},
    type => worker
}).

start_link() ->
    supervisor:start_link({local, ?SERVER}, ?MODULE, []).

init([]) ->
    SupFlags = #{strategy => one_for_one,
                 intensity => 1,
                 period => 5},
    ChildSpecs = [?STORAGE, ?GETTER, ?HTTP_SERVER],
    {ok, {SupFlags, ChildSpecs}}.

%% internal functions
