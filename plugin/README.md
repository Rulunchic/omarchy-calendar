# Google Calendar — Omarchy bar widget

Пилюля в баре: что идёт сейчас (и до скольки) плюс что дальше. По клику —
окно с неделей. Данные берутся из локального кэша, который обновляет
`omarchy-calendar-sync` через systemd-таймер; сам виджет в Google не ходит.

```
🗓  Слова английский … → 15:00 · Разобраться с кож… 15:00
```

## Пилюля в баре

| | |
|---|---|
| Показывает | текущее событие (`название → время окончания`) и следующее (`название время начала`) |
| Если сейчас ничего | покажет ближайшее событие |
| Если событие на весь день | `Математика ВПР · весь день` (когда нет идущего по времени события) |
| Подсказка при наведении | сейчас / следующие 4 события / когда обновлялось |
| Данные устарели (>20 мин) | `⚠` перед текстом и попытка обновить самой |
| Ошибка синхронизации | `⚠` вместо текста, подробности — в тултипе |

Клик по пилюле:

* **левый** — открыть/закрыть окно недели (см. ниже)
* **средний** — скрыть/показать вторую половину (следующее событие)
* **правый** — открыть Google Calendar в браузере

## Окно недели

Сетка 7 дней × часы, как в Google Calendar: строка дней с выделенным сегодня,
полоса событий «на весь день», почасовые линии, блоки событий в цветах
календаря и красная линия текущего времени с точкой и подписью на оси.

* клик по блоку — открыть это событие в браузере
* `‹` `›` — соседняя неделя, **сегодня** — вернуться к текущей
* **обновить** — перезапросить Google прямо сейчас
* **открыть календарь** — недельный вид в браузере
* клавиши: `Esc` — закрыть, `←`/`→` — недели, `r` — обновить, `t` — сегодня
* клик мимо окна — закрыть

Ограничения, которые стоит знать:

* окно рисует то, что лежит в кэше: `daysBack` дней назад (по умолчанию 42,
  шесть недель) и `daysAhead` дней вперёд (7). Неделя за пределами показывает
  пустую сетку и подпись «в этой неделе пусто · кэш ДД.ММ – ДД.ММ» — чтобы
  смотреть дальше в прошлое, увеличь `daysBack`;
* задачи из других приложений (Notion/Todoist/Google Tasks) в Google Calendar
  через этот API не приходят, поэтому в сетке их нет — только события
  календаря;
* цвет блока — цвет события в Google (`colorId`), бледные блоки — события,
  помеченные как «свободен».

Начало недели задаётся в настройках виджета (`weekStartDay`: 0 — воскресенье,
1 — понедельник) вместе с `showNext`, `maxTitle`, `maxWidth`, `icon`,
`staleMinutes`.

## Управление из командной строки

```bash
omarchy-shell bobol.calendar status      # состояние, события, геометрия окна
omarchy-shell bobol.calendar open        # открыть окно недели
omarchy-shell bobol.calendar toggle      # открыть/закрыть
omarchy-shell bobol.calendar close
omarchy-shell bobol.calendar nextWeek    # prevWeek | today
omarchy-shell bobol.calendar refresh     # перезапросить Google
```

## Установка

Копии файлов, которые нужны помимо самого виджета, лежат в этой же папке:
`bin/omarchy-calendar-sync`, `config.json`, `systemd/`. Живые версии —
в `~/.local/bin/`, `~/.config/omarchy-calendar/` и `~/.config/systemd/user/`.

```bash
# 1. сборщик данных
install -Dm755 bin/omarchy-calendar-sync ~/.local/bin/omarchy-calendar-sync
install -Dm644 config.json ~/.config/omarchy-calendar/config.json

# 2. таймер (каждые 2 минуты + через 30 с после входа в сессию)
install -Dm644 systemd/omarchy-calendar-sync.service ~/.config/systemd/user/
install -Dm644 systemd/omarchy-calendar-sync.timer   ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now omarchy-calendar-sync.timer

# 3. плагин
mkdir -p ~/.config/omarchy/plugins/bobol.calendar
cp manifest.json Calendar.qml WeekPanel.qml ~/.config/omarchy/plugins/bobol.calendar/
omarchy-shell shell rescanPlugins
omarchy plugin enable bobol.calendar
omarchy bar move bobol.calendar --section center   # или --section left/right
```

## Настройки

`~/.config/omarchy-calendar/config.json` — синхронизация и уведомления:

| ключ | по умолчанию | смысл |
|---|---|---|
| `calendarId` | `primary` | какой календарь тянуть |
| `timezone` | `Asia/Novosibirsk` | часовой пояс запроса к API |
| `daysBack` | `42` | на сколько дней назад кэшировать (глубина истории в окне недели) |
| `daysAhead` | `7` | на сколько дней вперёд кэшировать |
| `maxResults` | `2500` | максимум событий в одном запросе к API |
| `notifications.enabled` | `true` | уведомления перед событием |
| `notifications.leadMinutes` | `30` | за сколько минут предупреждать |
| `notifications.skipTitles` | `Завтрак, Обед, Ужин, Душ` | события, о которых не напоминать |
| `notifications.notifyAllDay` | `false` | напоминать ли о событиях «на весь день» |
| `notifications.allDayHour` | `9` | в какой час напоминать про «весь день» |

Настройки самого виджета лежат в его записи в `~/.config/omarchy/shell.json`
и меняются в UI настроек бара; значения по умолчанию — в `manifest.json`.

## Диагностика

```bash
omarchy-calendar-sync --no-notify      # обновить кэш и посмотреть лог
omarchy-calendar-sync --print          # что лежит в кэше
omarchy-shell bobol.calendar status    # состояние виджета и окна
~/.cache/omarchy-calendar/sync.log     # журнал синхронизации
journalctl --user -t omarchy-shell     # ошибки QML оболочки
```

## Файлы

| путь | что |
|---|---|
| `Calendar.qml` | пилюля в баре + хостинг окна |
| `WeekPanel.qml` | окно с недельной сеткой |
| `~/.local/bin/omarchy-calendar-sync` | сборщик кэша + уведомления |
| `~/.config/omarchy-calendar/config.json` | настройки и списки |
| `~/.cache/omarchy-calendar/events.json` | кэш событий (читает виджет) |
| `~/.cache/omarchy-calendar/token.json` | кэш access-токена |
| `~/.local/state/omarchy-calendar/notified.json` | что уже напомнено (защита от дублей) |

OAuth-данные берутся из уже подключённого Google Calendar MCP:
`~/.config/gcal/credentials.json` + `~/.config/google-calendar-mcp/tokens.json`
(только чтение; свой access-токен кэшируется отдельно).

## Напоминания во время события

`omarchy-calendar-reminders.timer` проверяет локальный кэш раз в 30 секунд,
без обращений к Google. Первое уведомление приходит в начале события (при ближайшей проверке таймером),
затем не чаще одного раза в 10 минут, пока событие не закончилось.
Все пропущенные напоминания после сна не воспроизводятся. События на весь
день пропускаются; уведомления перед началом сохраняют прежние настройки.

Настройки в `~/.config/omarchy-calendar/config.json`:

- `notifications.ongoingEnabled`: включить повторения;
- `notifications.ongoingIntervalMinutes`: интервал, по умолчанию 10;
- `notifications.ongoingSkipTitles`: названия событий, которые нужно пропускать.

Состояние доставки хранится на диске; блокировка файла предотвращает
дубли при одновременной синхронизации и проверке таймером.

Календарные баннеры не исчезают до ручного закрытия (`notifications.persistent: true`).
Правая кнопка мыши закрывает баннер; левая открывает событие.
При `persistent: false` время задаётся `notifications.popupSeconds` (до 30 секунд).
`notifications.ongoingAtStart` включает уведомление в начале события.

При истечении доступа виджет показывает «⚠ Войти в Google». Нажмите на него, подтвердите доступ в открывшемся браузере; после входа события обновятся автоматически. Для входа используется `~/.local/bin/omarchy-calendar-auth` и установленный Google Calendar MCP.
