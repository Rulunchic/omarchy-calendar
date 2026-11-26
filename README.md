# omarchy-calendar

`bobol.calendar` — виджет Google Calendar для бара Omarchy: текущее событие и следующее в пилюле, окно с недельной сеткой по клику. Данные берутся из локального кэша, который обновляет `omarchy-calendar-sync` через systemd-таймеры.

Подробное описание, настройки и диагностика: [plugin/README.md](plugin/README.md).

## Установка

```bash
git clone https://github.com/Rulunchic/omarchy-calendar.git
cd omarchy-calendar
./install.sh
```

Скрипт ставит сборщик кэша, systemd-таймеры и сам плагин, включает таймеры и регистрирует плагин в Omarchy.

## Google OAuth

Плагин читает OAuth-данные уже подключённого Google Calendar MCP:
`~/.config/gcal/credentials.json` и `~/.config/google-calendar-mcp/tokens.json`.
Если виджет показывает «⚠ Войти в Google», выполни:

```bash
omarchy-calendar-auth
```

Свои токены и кэш событий хранятся локально и в репозиторий не входят.
