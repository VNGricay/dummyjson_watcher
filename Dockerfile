FROM erlang:25

WORKDIR /app

RUN apt-get update && apt-get install -y git build-essential

RUN curl -L -o /usr/local/bin/rebar3 https://github.com/erlang/rebar3/releases/download/3.22.0/rebar3 && \
    chmod +x /usr/local/bin/rebar3 && \
    rebar3 version

COPY rebar.config rebar.lock* ./

RUN rebar3 deps

COPY . .

RUN rebar3 as prod release

EXPOSE 5060

CMD ["_build/prod/rel/dummyjson_watcher/bin/dummyjson_watcher", "foreground"]
