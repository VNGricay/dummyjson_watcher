%%%-------------------------------------------------------------------
%% @doc dummyjson_watcher public API
%% @end
%%%-------------------------------------------------------------------

-module(dummyjson_watcher_app).

-behaviour(application).

-export([start/2, stop/1]).

start(_StartType, _StartArgs) ->
    dummyjson_watcher_sup:start_link().

stop(_State) ->
    ok.

%% internal functions
