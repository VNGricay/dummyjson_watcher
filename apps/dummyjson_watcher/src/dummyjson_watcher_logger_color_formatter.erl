
-module(dummyjson_watcher_logger_color_formatter).

-export([
    config_check/1,
    format/2
]).

-define(SGR(X), "\e[" X "m").

-define(ERROR, ?SGR("1;37;41")).
-define(WARNING, ?SGR("1;33")).
-define(NOTICE, ?SGR("1;36")).
-define(INFO, ?SGR("1;32")).
-define(DEBUG, ?SGR("2;35")).

-define(RESET, ?SGR("0")).

config_check(Config) ->
    logger_formatter:check_config(update_config(Config, debug)).

format(LogEvent = #{level := Level}, Config) ->
    Config2 = update_config(Config, Level),
    logger_formatter:format(LogEvent, Config2).

update_config(Config = #{template := Template}, Level) ->
    Config#{template => update_template(Template, Level)};
update_config(Config, _Level) ->
    Config.

update_template(Template, Level) ->
    lists:map(
        fun
            (color) ->
                default_colors(Level);
            (reset) ->
                ?RESET;
            (uplevel) ->
                level_to_upper(Level);
            (Item) ->
                Item
        end,
        Template
    ).

default_colors(Level) ->
    case Level of
        debug ->
            ?DEBUG;
        info ->
            ?INFO;
        notice ->
            ?NOTICE;
        warning ->
            ?WARNING;
        error ->
            ?ERROR;
        _ ->
            ?RESET
    end.

level_to_upper(Level) ->
    string:to_upper(atom_to_list(Level)).
