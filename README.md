# Dummyjson Watcher

Приложение реализующее сбор информации о товарах  с сайта [dummyjson.com](https://dummyjson.com) с настраиваемой периодичностью.

## Конфигурация

### Основные параметры (`sys.config`)
```erlang
{dummyjson_watcher, [
    %% Порт HTTP-сервера для API
    {http_port, 8080},

    %% Интервал опроса dummyjson.com (миллисекунды)
    {get_interval, 30000},

    %% URL API для получения товаров
    {api_url, "http://dummyjson.com/products?limit=5"}
]}
```

## Запуск приложения

### Системные требования
> **⚠️ ВНИМАНИЕ:** Нативный запуск требует Erlang/OTP версии 25 или выше.
> Для других версий используйте Docker-контейнер.

### Способ 1: Нативный запуск (OTP 25+)

**Сборка релиза:**
```bash
# Сборка с профилем production
rebar3 as prod release

# Проверка доступности релиза
ls -la _build/prod/rel/dummyjson_watcher/
```

**Запуск в интерактивном режиме (с консолью):**
```bash
./_build/prod/rel/dummyjson_watcher/bin/dummyjson_watcher console
```

**Запуск в фоновом режиме:**
```bash
./_build/prod/rel/dummyjson_watcher/bin/dummyjson_watcher start
```

**Остановка приложения:**
```bash
./_build/prod/rel/dummyjson_watcher/bin/dummyjson_watcher stop
```

### Способ 2: Запуск через Docker

**Сборка образа:**
```bash
docker build -t dummyjson-watcher:latest .
```

**Базовый запуск:**
```bash
docker run -d -p 8080:8080 --name watcher dummyjson-watcher
```

**Просмотр логов:**
```bash
# В реальном времени
docker logs -f watcher

# Последние 50 строк
docker logs --tail 50 watcher
```

**Остановка контейнера:**
```bash
docker stop watcher
docker rm watcher
```

### Проверка работоспособности
```bash
# Проверить доступность API
curl http://localhost:8080/assembled-productsS
```

## HTTP API

### GET `/assembled-products` — Получение продуктов

**Параметры запроса:**
| Параметр | Тип | Обязательный | Описание | Пример |
|----------|-----|--------------|----------|--------|
| `id` | integer | Нет | Фильтр по ID продукта | `1` |
| `start_date` | string | Нет | Начальная дата (включительно) | `2025-01-01` |
| `end_date` | string | Нет | Конечная дата (включительно) | `2025-12-31` |

**Пример запроса:**
```bash
# Без фильтров
curl "http://localhost:8080/assembled-products"

# С фильтрацией
curl "http://localhost:8080/assembled-products?id=1&start_date=2025-01-01&end_date=2025-12-31"
```

**Пример ответа:**
```json
{
  "2025-12-11T14:44:28.108945Z": [
    {
      "id": 1,
      "price": 9.99000000000000021316e+00
    }
  ],
  "2025-12-11T15:03:02.391943Z": [
    {
      "id": 1,
      "price": 9.99000000000000021316e+00
    }
  ]
}
```

**Особенности:**
- Данные группируются по точному времени получения (микросекунды)
- Внутри группы сортируются по ID продукта
- Группы сортируются по времени в обратном порядке (новые — первые)

### POST `/set-time` — Изменение интервала опроса (в секундах)

**Тело запроса (JSON):**
```json
{
  "interval": 5
}
```

**Пример запроса:**
```bash
curl -X POST "http://localhost:8080/set-time" \
  -H "Content-Type: application/json" \
  -d '{"interval": 5}'
```

**Пример ответа:**
```json
{
  "message": "Get interval updated successfully",
  "interval": 5,
  "method": "GET"
}
```

## Тестирование

**Запуск модульных тестов:**
```bash
# Все тесты
rebar3 eunit

# Конкретный модуль
rebar3 eunit --module=dummyjson_watcher_http_handler_tests

# С подробным выводом
rebar3 eunit --verbose
```


## Мониторинг

Приложение логирует ключевые события:

```erlang
2025-12-11 21:23:08.775097+00:00 INFO <0.663.0> [dummyjson_watcher_http_handler:handle_request/4:34]: Receive GET assembled-products request
2025-12-11 21:23:08.775613+00:00 INFO <0.663.0> [dummyjson_watcher_http_handler:handle_request/4:37]: Raw query string: <<"id=1&start_date=2024-01-01&end_date=2024-12-31%22">>
2025-12-11 21:23:08.775745+00:00 INFO <0.663.0> [dummyjson_watcher_http_handler:handle_request/4:40]: Parsed query params: [{<<"id">>,<<"1">>},
                      {<<"start_date">>,<<"2024-01-01">>},
                      {<<"end_date">>,<<"2024-12-31%22">>}]
2025-12-11 21:23:08.775849+00:00 INFO <0.663.0> [dummyjson_watcher_http_handler:handle_request/4:45]: Filter in request:
 id = <<"1">>
 start_date = <<"2024-01-01">>
 end_date = <<"2024-12-31%22">>
```
