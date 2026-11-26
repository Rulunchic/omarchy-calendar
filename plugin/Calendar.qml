import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Google Calendar pill for the Omarchy bar.
//
//   now        "Слова английский… → 15:00 · Разобраться… 15:00"
//   no events  "свободно"
//
// The cache at ~/.cache/omarchy-calendar/events.json is written by the
// `omarchy-calendar-sync` helper (systemd user timer, every 2 minutes). The
// widget only reads that file, so a shell restart or a second monitor never
// fires duplicate API calls; when the cache looks stale the widget runs a
// refresh itself.
//
//   left click    refresh now
//   middle click  toggle the "next event" half
//   right click   open Google Calendar in the browser
//
// Three things learned the hard way; do not undo them:
//   1. This file must NOT be named BarWidget.qml — a same-directory QML type
//      shades the imported qs.Ui BarWidget and the plugin fails to load with
//      "BarWidget is instantiated recursively".
//   2. Never declare a `data` property here: `Item.data` is the default
//      property, so redeclaring it silently keeps every child (Text,
//      MouseArea, Timer) out of the item's scene tree and the widget then
//      occupies bar space while painting nothing.
//   3. qs.Ui's WidgetButton paints nothing inside a third-party widget (the
//      host injects a PluginBarApi facade instead of the real Bar), so the
//      pill is a plain Text + MouseArea.
BarWidget {
  id: root
  moduleName: "bobol.calendar"

  // ---- settings (inline on the widget's bar entry, hot-reloaded)
  readonly property bool showNext: setting("showNext", true) !== false
  readonly property int maxTitle: Number(setting("maxTitle", 18))
  readonly property string icon: setting("icon", "󰃭")
  readonly property int staleMinutes: Number(setting("staleMinutes", 20))
  readonly property int maxWidth: Number(setting("maxWidth", 420))

  readonly property color fg: {
    var value = bar && bar.barForeground !== undefined ? bar.barForeground : null
    if (value === null || value.a === undefined || value.a < 0.05) return Color.foreground
    return value
  }
  readonly property string fontFamily: bar && bar.fontFamily ? bar.fontFamily : Style.font.family
  readonly property int fontSize: Style.font.body

  // ---- state
  property var cache: null
  property var entries: []
  // `int` in QML is 32-bit and Date.now() overflows it, so the epoch stays a
  // double — otherwise every comparison silently lands in 1970.
  property double nowMs: Date.now()
  property bool showNextHalf: true
  property double lastRefreshAttempt: 0

  readonly property double generatedMs: cache ? Number(cache.generatedMs || 0) : 0
  readonly property bool stale: cache !== null
    && (generatedMs <= 0 || (nowMs - generatedMs) > staleMinutes * 60000)
  readonly property string fetchError: cache && cache.ok === false
    ? String(cache.error || "ошибка синхронизации") : ""
  readonly property bool authRequired: fetchError.indexOf("Google OAuth: invalid_grant") !== -1
  readonly property bool nextVisible: root.showNextHalf && root.showNext
  readonly property string cachePath: (Quickshell.env("HOME") || "") + "/.cache/omarchy-calendar/events.json"

  // ------------------------------------------------------------------ data

  function load(raw) {
    if (!raw || String(raw).trim() === "") {
      root.cache = null
      root.entries = []
      return
    }
    try {
      var parsed = JSON.parse(String(raw))
      if (parsed && typeof parsed === "object") {
        root.cache = parsed
        root.entries = Array.isArray(parsed.events) ? parsed.events : []
      }
    } catch (e) {
      console.warn("bobol.calendar: cache parse failed:", e)
    }
  }

  function hhmm(ms) {
    return Qt.formatDateTime(new Date(Number(ms)), "HH:mm")
  }

  function truncate(text, limit) {
    var value = String(text || "")
    var cap = Number(limit) || 0
    if (cap <= 0 || value.length <= cap) return value
    return value.substring(0, Math.max(1, cap - 1)) + "…"
  }

  // Timed events drive "what am I doing now"; an all-day event is the fallback
  // so a day-marker entry still shows up instead of nothing.
  function currentEvent() {
    for (var i = 0; i < entries.length; i++) {
      var e = entries[i]
      if (e.allDay === true) continue
      if (Number(e.startMs) <= nowMs && nowMs < Number(e.endMs)) return e
    }
    return null
  }

  function currentAllDay() {
    for (var i = 0; i < entries.length; i++) {
      var e = entries[i]
      if (e.allDay !== true) continue
      if (Number(e.startMs) <= nowMs && nowMs < Number(e.endMs)) return e
    }
    return null
  }

  function nextEvent() {
    for (var i = 0; i < entries.length; i++) {
      if (Number(entries[i].startMs) > nowMs) return entries[i]
    }
    return null
  }

  function laterEvents(limit) {
    var out = []
    for (var i = 0; i < entries.length && out.length < limit; i++) {
      if (Number(entries[i].startMs) > nowMs) out.push(entries[i])
    }
    return out
  }

  readonly property var current: currentEvent()
  readonly property var allDayNow: currentAllDay()
  readonly property var upcoming: nextEvent()

  // ----------------------------------------------------------------- label

  readonly property string barText: {
    if (cache === null) return icon + " —"
    if (authRequired) return icon + " ⚠ Войти в Google"
    if (fetchError !== "") return icon + " ⚠"
    var parts = []
    var cur = current
    if (cur !== null) parts.push(truncate(cur.summary, maxTitle) + " → " + hhmm(cur.endMs))
    else if (allDayNow !== null) parts.push(truncate(allDayNow.summary, maxTitle) + " · весь день")
    var nxt = upcoming
    if (nextVisible && nxt !== null) {
      parts.push((parts.length > 0 ? "· " : "") + truncate(nxt.summary, maxTitle) + " " + hhmm(nxt.startMs))
    }
    if (parts.length === 0) parts.push("свободно")
    return (stale ? icon + " ⚠ " : icon + "  ") + parts.join(" ")
  }

  readonly property string tooltipText: {
    if (cache === null) return "Календарь: данных ещё нет — клик, чтобы обновить"
    var lines = []
    var cur = current
    if (cur !== null) lines.push("Сейчас: " + cur.summary + "  " + hhmm(cur.startMs) + "–" + hhmm(cur.endMs))
    else if (allDayNow !== null) lines.push("Сегодня: " + allDayNow.summary + "  (весь день)")
    else lines.push("Сейчас: свободно")

    var rest = laterEvents(4)
    for (var i = 0; i < rest.length; i++) {
      var e = rest[i]
      var when = e.allDay === true ? "весь день" : hhmm(e.startMs) + "–" + hhmm(e.endMs)
      lines.push((i === 0 ? "Дальше: " : "        ") + e.summary + "  " + when)
    }
    if (rest.length === 0) lines.push("Дальше: пусто")

    var updated = generatedMs > 0 ? Qt.formatDateTime(new Date(generatedMs), "dd.MM HH:mm") : "никогда"
    lines.push("Обновлено: " + updated + (stale ? "  (устарело)" : ""))
    if (authRequired) lines.push("Доступ к Google Calendar истёк. Нажмите, чтобы войти снова.")
    else if (fetchError !== "") lines.push("Ошибка: " + fetchError)
    return lines.join("\n")
  }

  // ---------------------------------------------------------------- actions

  function syncNow(force) {
    if (syncProc.running) return
    var now = Date.now()
    if (!force && now - lastRefreshAttempt < 60000) return
    lastRefreshAttempt = now
    syncProc.running = true
  }

  function openCalendar() {
    if (root.bar) root.bar.run("xdg-open 'https://calendar.google.com/calendar/u/0/r/day'")
  }

  // ---------------------------------------------------------------- popup

  // Shape contract the bar needs to treat this widget as a panel host: it
  // compares `slot.activeItem` against the popout coordinator and looks up
  // switchPanelFrom the same way.
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function toggle() {
    if (!panelLoader.item) return
    if (root.opened) root.close()
    else root.open()
  }

  readonly property bool popoutSwitchClosing: panelLoader.item
    ? panelLoader.item.popoutSwitchClosing === true : false

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = root
    if ("hostWidget" in target) target.hostWidget = root
  }

  function prevWeek() { if (panelLoader.item) panelLoader.item.prevWeek() }
  function nextWeek() { if (panelLoader.item) panelLoader.item.nextWeek() }
  function goToday() { if (panelLoader.item) panelLoader.item.goToday() }

  readonly property int sidePadding: Math.round(Style.spaceReal(8.75))
  readonly property int labelWidth: Math.min(label.implicitWidth, root.maxWidth)

  // The bar only shows a tooltip when the target reports hover this way
  // (Bar.showTooltip gates on target.tooltipHovered) — WidgetButton does it
  // internally, a plain MouseArea has to publish it.
  readonly property bool tooltipHovered: visible && pointer.containsMouse

  implicitWidth: root.vertical ? root.barSize : labelWidth + root.sidePadding * 2
  implicitHeight: root.barSize

  Text {
    id: label
    visible: !root.vertical
    anchors.centerIn: parent
    width: Math.min(implicitWidth, root.maxWidth)
    text: root.barText
    elide: Text.ElideRight
    color: root.fg
    font.family: root.fontFamily
    font.pixelSize: root.fontSize
    renderType: Text.NativeRendering
  }

  MouseArea {
    id: pointer
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    onEntered: if (root.bar) root.bar.showTooltip(root, root.tooltipText)
    onExited: if (root.bar) root.bar.hideTooltip(root)

    onClicked: function(mouse) {
      if (root.bar) root.bar.hideTooltip(root)
      if (mouse.button === Qt.MiddleButton) root.showNextHalf = !root.showNextHalf
      else if (mouse.button === Qt.RightButton) root.openCalendar()
      else if (root.authRequired) authProc.running = true
      else root.toggle()
    }
  }

  // The week popup lives in its own file and is driven through this loader, the
  // same shape the first-party clock and weather widgets use.
  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("WeekPanel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  onBarChanged: root.injectPanel()
  onSettingsChanged: root.injectPanel()

  // Re-evaluate "now" often enough that the pill flips to the next event right
  // at the boundary, without burning a timer per second.
  Timer {
    interval: 15000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      root.nowMs = Date.now()
      if (root.stale) root.syncNow(false)
    }
  }

  FileView {
    id: cacheFile
    path: root.cachePath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    // textChanged, not fileChanged: watchChanges re-reads in the background and
    // publishes the new content through textChanged/loaded. Reading text() in
    // fileChanged hands back the old content, which left the pill frozen on
    // whatever the cache held at shell start.
    onLoaded: root.load(text())
    onTextChanged: root.load(text())
    onFileChanged: reload()
  }

  Process {
    id: authProc
    command: ["omarchy-calendar-auth"]
    onExited: function(exitCode) { if (exitCode === 0) root.syncNow(true) }
  }

  Process {
    id: syncProc
    command: ["omarchy-calendar-sync"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: cacheFile.reload()
    }
    onExited: cacheFile.reload()
  }

  IpcHandler {
    target: "bobol.calendar"

    function refresh(): void { root.syncNow(true) }
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function prevWeek(): void { root.prevWeek() }
    function nextWeek(): void { root.nextWeek() }
    function today(): void { root.goToday() }

    function status(): string {
      var geometry = panelLoader.item ? panelLoader.item.cardGeometry : null
      return "stale=" + root.stale + " events=" + root.entries.length
        + " open=" + root.opened + " hover=" + root.tooltipHovered
        + " card=" + (geometry ? geometry.x + "," + geometry.y + " " + geometry.width + "x" + geometry.height : "-")
        + " text=\"" + root.barText + "\""
    }
  }

  Component.onCompleted: {
    cacheFile.reload()
    root.syncNow(false)
  }
}
