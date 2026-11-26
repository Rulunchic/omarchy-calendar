import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
// Week popup for the calendar pill: seven day columns, an hour axis, all-day
// chips on top, event blocks coloured like Google Calendar, and a "now" line.
// Opened by clicking the pill in the bar.
//
// The events come from the host bar widget's cache reader
// (hostWidget.entries), so the popup adds no I/O of its own: whatever
// `omarchy-calendar-sync` last wrote is what is drawn. The cache covers a day
// back to seven days ahead, so stepping the week further than that shows an
// empty grid rather than an error.
//
// Keyboard: Esc closes, ←/→ step a week, `r` refreshes, `t` jumps to today.
Panel {
  id: root
  moduleName: "bobol.calendar"
  // The bar widget owns the IPC target for this plugin; registering a second
  // handler here would only produce a "handler not used" warning.
  ipcTarget: ""
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  // ---------------------------------------------------------------- data

  readonly property var entries: hostWidget ? hostWidget.entries : []
  property double nowMs: Date.now()
  property int weekOffset: 0

  readonly property color fg: bar ? bar.foreground : Color.foreground
  readonly property color accent: Color.accent
  readonly property color urgent: Color.urgent
  readonly property color card: Color.popups.background
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // -------------------------------------------------------------- metrics

  readonly property int axisWidth: Style.space(54)
  readonly property int columnWidth: Style.space(124)
  readonly property int dayHeaderHeight: Style.space(48)
  readonly property int allDayRowHeight: Style.space(20)
  readonly property int hourHeight: Style.space(34)
  readonly property int toolbarHeight: Style.space(30)
  readonly property int blockGap: Style.space(3)
  readonly property int gridWidth: axisWidth + columnWidth * 7

  readonly property var weekdayShort: ["ВС", "ПН", "ВТ", "СР", "ЧТ", "ПТ", "СБ"]
  readonly property var monthNames: ["января", "февраля", "марта", "апреля", "мая", "июня",
    "июля", "августа", "сентября", "октября", "ноября", "декабря"]

  function startOfDay(ms) {
    var d = new Date(ms)
    d.setHours(0, 0, 0, 0)
    return d.getTime()
  }

  readonly property double todayStart: startOfDay(nowMs)

  // Novosibirsk has no DST, so whole days in milliseconds are exact here.
  readonly property double weekStart: {
    var first = Number(setting("weekStartDay", 0)) || 0
    var weekday = new Date(todayStart).getDay()
    var shift = (weekday - first + 7) % 7
    return todayStart - shift * 86400000 + weekOffset * 7 * 86400000
  }

  // Group events into overlapping clusters so only genuinely overlapping
  // events share column lanes, while isolated events keep the full column width.
  function layOut(list) {
    if (!list || list.length === 0) return []
    var i = 0
    while (i < list.length) {
      var cluster = [list[i]]
      var clusterEnd = list[i].endMs
      var j = i + 1
      while (j < list.length && list[j].startMs < clusterEnd) {
        cluster.push(list[j])
        if (list[j].endMs > clusterEnd) clusterEnd = list[j].endMs
        j++
      }
      var laneEnds = []
      for (var c = 0; c < cluster.length; c++) {
        var item = cluster[c]
        var lane = -1
        for (var l = 0; l < laneEnds.length; l++) {
          if (laneEnds[l] <= item.startMs) { lane = l; break }
        }
        if (lane === -1) { laneEnds.push(0); lane = laneEnds.length - 1 }
        laneEnds[lane] = item.endMs
        item.lane = lane
      }
      var lanes = Math.max(1, laneEnds.length)
      for (var c = 0; c < cluster.length; c++) {
        cluster[c].laneCount = lanes
      }
      i = j
    }
    return list
  }

  readonly property int startHour: Math.max(0, Math.min(23, Number(setting("startHour", 7))))
  readonly property int endHour: Math.max(startHour + 1, Math.min(24, Number(setting("endHour", 24))))

  // Always show 7:00 to 24:00 by default (customizable via startHour / endHour settings)
  readonly property var hours: ({
    first: root.startHour,
    last: root.endHour,
    count: Math.max(1, root.endHour - root.startHour)
  })

  readonly property var days: {
    var out = []
    var list = entries || []
    var minMin = root.hours.first * 60
    var maxMin = root.hours.last * 60
    for (var i = 0; i < 7; i++) {
      var dayStart = weekStart + i * 86400000
      var dayEnd = dayStart + 86400000
      var allDay = []
      var timed = []
      for (var j = 0; j < list.length; j++) {
        var e = list[j]
        var from = Number(e.startMs)
        var to = Number(e.endMs)
        if (!(from < dayEnd && to > dayStart)) continue
        if (e.allDay === true) {
          allDay.push(e)
        } else {
          var clampedStart = Math.max(from, dayStart)
          var clampedEnd = Math.min(to, dayEnd)
          var fromMin = (clampedStart - dayStart) / 60000
          var toMin = (clampedEnd - dayStart) / 60000
          if (toMin > minMin && fromMin < maxMin) {
            timed.push({
              item: e,
              startMs: clampedStart,
              endMs: clampedEnd,
              fromMin: Math.max(fromMin, minMin),
              toMin: Math.min(toMin, maxMin)
            })
          }
        }
      }
      timed.sort(function(a, b) { return a.startMs - b.startMs || a.endMs - b.endMs })
      out.push({
        startMs: dayStart,
        date: new Date(dayStart),
        isToday: dayStart === todayStart,
        allDay: allDay,
        timed: layOut(timed)
      })
    }
    return out
  }

  readonly property int todayColumnIndex: {
    for (var i = 0; i < days.length; i++) if (days[i].isToday) return i
    return -1
  }

  readonly property int allDayRows: {
    var rows = 0
    for (var i = 0; i < days.length; i++) rows = Math.max(rows, days[i].allDay.length)
    return Math.min(rows, 3)
  }

  readonly property int allDayHeight: allDayRows > 0 ? allDayRows * allDayRowHeight + Style.space(4) : 0
  readonly property int gridHeight: hours.count * hourHeight
  readonly property int boardHeight: dayHeaderHeight + allDayHeight + gridHeight
  readonly property real nowMinutes: (nowMs - todayStart) / 60000

  readonly property bool weekHasEvents: {
    for (var i = 0; i < days.length; i++) {
      if (days[i].allDay.length > 0 || days[i].timed.length > 0) return true
    }
    return false
  }

  // The cache only spans a day back to seven days ahead, so a week outside it
  // draws an empty grid; say so instead of looking broken.
  readonly property string cacheWindowLabel: {
    if (!entries || entries.length === 0) return ""
    var first = Number(entries[0].startMs)
    var last = Number(entries[entries.length - 1].endMs)
    for (var i = 0; i < entries.length; i++) {
      first = Math.min(first, Number(entries[i].startMs))
      last = Math.max(last, Number(entries[i].endMs))
    }
    return Qt.formatDateTime(new Date(first), "dd.MM")
      + " – " + Qt.formatDateTime(new Date(last), "dd.MM")
  }

  // ------------------------------------------------------------- colouring

  // Google's own event palette (colorId 1-11); no colorId means the calendar's
  // default, which for this account is the familiar blue.
  readonly property var eventPalette: ({
    "1": "#7986cb", "2": "#33b679", "3": "#8e24aa", "4": "#e67c73",
    "5": "#f6bf26", "6": "#f4511e", "7": "#039be5", "8": "#616161",
    "9": "#3f51b5", "10": "#0b8043", "11": "#d50000"
  })

  function eventColor(event) {
    if (!event) return "#4a72b8"
    var key = String(event.colorId || "")
    var found = eventPalette[key]
    return found ? found : "#4a72b8"
  }

  function eventFill(event) {
    // "Free" events read as translucent the way Google draws them.
    return Util.alpha(eventColor(event), event && event.free === true ? 0.45 : 0.9)
  }

  // Dark text on light swatches (banana yellow, sage), light text otherwise.
  function eventTextColor(event) {
    var hex = eventColor(event).replace("#", "")
    var r = parseInt(hex.substring(0, 2), 16)
    var g = parseInt(hex.substring(2, 4), 16)
    var b = parseInt(hex.substring(4, 6), 16)
    var luma = (0.299 * r + 0.587 * g + 0.114 * b) / 255
    return luma > 0.62 ? "#101315" : "#ffffff"
  }

  // -------------------------------------------------------------- captions

  readonly property string weekTitle: {
    var from = new Date(weekStart)
    var to = new Date(weekStart + 6 * 86400000)
    var fromLabel = from.getDate() + " " + monthNames[from.getMonth()]
    var toLabel = to.getDate() + " " + monthNames[to.getMonth()]
    var tail = to.getFullYear() === from.getFullYear() ? toLabel : toLabel + " " + to.getFullYear()
    return fromLabel + " — " + tail
  }

  readonly property string tzLabel: {
    var offset = -new Date(nowMs).getTimezoneOffset()
    var sign = offset < 0 ? "-" : "+"
    var abs = Math.abs(offset)
    return "GMT" + sign + (abs / 60 < 10 ? "0" : "") + Math.floor(abs / 60)
      + ":" + (abs % 60 < 10 ? "0" : "") + (abs % 60)
  }

  readonly property string updatedLabel: {
    var ms = hostWidget ? Number(hostWidget.generatedMs || 0) : 0
    return ms > 0 ? "обновлено " + Qt.formatDateTime(new Date(ms), "dd.MM HH:mm") : "нет данных"
  }

  function hourLabel(hour) {
    if (hour === 24) return "00:00"
    return (hour < 10 ? "0" : "") + hour + ":00"
  }

  function blockTime(item) {
    var start = new Date(item.startMs)
    var end = new Date(item.endMs)
    return Qt.formatDateTime(start, "HH:mm") + " – " + Qt.formatDateTime(end, "HH:mm")
  }

  // --------------------------------------------------------------- actions

  function refresh() {
    root.nowMs = Date.now()
    if (hostWidget && typeof hostWidget.syncNow === "function") hostWidget.syncNow(true)
  }

  function shiftWeek(delta) {
    root.weekOffset += delta
    root.nowMs = Date.now()
  }

  function prevWeek() { shiftWeek(-1) }
  function nextWeek() { shiftWeek(1) }
  function goToday() { root.weekOffset = 0; root.nowMs = Date.now() }

  function openEvent(event) {
    var link = event && event.htmlLink ? String(event.htmlLink) : ""
    if (!link || !root.bar) return
    root.bar.run("xdg-open " + Util.shellQuote(link))
  }

  // Screen rectangle of the card, for debugging from the shell
  // (`omarchy-shell bobol.calendar status`).
  readonly property var cardGeometry: ({
    x: Math.round(panel.cardOrigin.x),
    y: Math.round(panel.cardOrigin.y),
    width: Math.round(panel.contentWidth),
    height: Math.round(panel.contentHeight)
  })

  function openCalendar() {
    if (root.bar) root.bar.run("xdg-open 'https://calendar.google.com/calendar/u/0/r/week'")
  }

  function open() {
    root.nowMs = Date.now()
    root.controller.show()
  }

  function close() {
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  // Keep "now" honest while the popup sits open.
  Timer {
    interval: 30000
    running: root.opened
    repeat: true
    onTriggered: root.nowMs = Date.now()
  }

  // ------------------------------------------------------------- structure

  component FlatButton: Item {
    id: flatButton

    property string label: ""
    property bool strong: false
    signal clicked()

    implicitWidth: Math.max(Style.space(26), flatLabel.implicitWidth + Style.space(14))
    implicitHeight: Style.space(24)


    Text {
      id: flatLabel
      anchors.centerIn: parent
      text: flatButton.label
      color: flatButton.strong ? root.accent : root.fg
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    MouseArea {
      id: flatMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: flatButton.clicked()
    }
  }

  KeyboardPanel {
    id: panel

    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: true
    focusTarget: keyCatcher
    readonly property real horizontalContentInset: panel.padding * 2
      + (Border && panel.borderSpec ? Border.left(panel.borderSpec) + Border.right(panel.borderSpec) : Style.space(4))
    contentWidth: panel.fittedContentWidth(root.gridWidth + horizontalContentInset)
    contentHeight: panel.fittedContentHeight(root.toolbarHeight + root.boardHeight + Style.space(12))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent

      onCloseRequested: root.close()
      onMoveRequested: function(dx, dy) { if (dx !== 0) root.shiftWeek(dx) }
      onTextKey: function(t) {
        if (t === "r") root.refresh()
        else if (t === "t") root.weekOffset = 0
      }

      Column {
        anchors.fill: parent
        spacing: Style.space(6)

        // ---- toolbar
        Item {
          width: parent.width
          height: root.toolbarHeight

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.sm

            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: root.weekTitle
              color: root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: root.updatedLabel
              color: Util.alpha(root.fg, 0.5)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.spacing.xs

            FlatButton { label: "‹"; onClicked: root.shiftWeek(-1) }
            FlatButton { label: "›"; onClicked: root.shiftWeek(1) }
            FlatButton {
              visible: root.weekOffset !== 0
              label: "сегодня"
              strong: true
              onClicked: root.weekOffset = 0
            }
            FlatButton { label: "обновить"; onClicked: root.refresh() }
            FlatButton { label: "открыть календарь"; onClicked: root.openCalendar() }
          }
        }

        // ---- board
        Item {
          id: board
          width: root.gridWidth
          height: root.boardHeight

          // today's column tint
          Rectangle {
            visible: root.todayColumnIndex >= 0
            x: root.axisWidth + root.todayColumnIndex * root.columnWidth
            y: root.dayHeaderHeight + root.allDayHeight
            width: root.columnWidth
            height: root.gridHeight
            color: Util.alpha(root.accent, 0.05)
          }

          // day headers
          Repeater {
            model: root.days

            delegate: Item {
              required property var modelData
              required property int index

              x: root.axisWidth + index * root.columnWidth
              width: root.columnWidth
              height: root.dayHeaderHeight

              Text {
                id: dayName
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Style.space(2)
                text: root.weekdayShort[modelData.date.getDay()]
                color: modelData.isToday ? root.accent : Util.alpha(root.fg, 0.55)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Rectangle {
                id: dayBadge
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: dayName.bottom
                anchors.topMargin: Style.space(2)
                width: Style.space(26)
                height: width
                radius: width / 2
                color: modelData.isToday ? root.accent : "transparent"
                border.width: 0

                Text {
                  anchors.centerIn: parent
                  text: modelData.date.getDate()
                  color: modelData.isToday ? root.card : root.fg
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                }
              }
            }
          }

          // all-day chips
          Repeater {
            model: root.allDayRows > 0 ? root.days : []

            delegate: Item {
              required property var modelData
              required property int index

              x: root.axisWidth + index * root.columnWidth
              y: root.dayHeaderHeight
              width: root.columnWidth
              height: root.allDayHeight

              Repeater {
                model: modelData.allDay.slice(0, root.allDayRows)

                delegate: Rectangle {
                  required property var modelData
                  required property int index

                  x: root.blockGap
                  y: index * root.allDayRowHeight
                  width: root.columnWidth - root.blockGap * 2
                  height: root.allDayRowHeight - Style.space(2)
                  radius: Style.space(4)
                  color: root.eventFill(modelData)

                  Text {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(5)
                    anchors.rightMargin: Style.space(5)
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: modelData.summary
                    color: root.eventTextColor(modelData)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openEvent(modelData)
                  }
                }
              }
            }
          }

          // hour grid
          Repeater {
            model: root.hours.count + 1

            delegate: Item {
              required property int index

              x: 0
              y: root.dayHeaderHeight + root.allDayHeight + index * root.hourHeight
              width: root.gridWidth
              height: 1

              Rectangle {
                anchors.fill: parent
                visible: index > 0
                color: Util.alpha(root.fg, 0.10)
              }

              Text {
                x: 0
                width: root.axisWidth - Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: Text.AlignRight
                text: root.hourLabel(root.hours.first + index)
                color: Util.alpha(root.fg, 0.5)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          // column separators
          Repeater {
            model: 8

            delegate: Rectangle {
              required property int index

              x: index === 7 ? root.gridWidth - 1 : root.axisWidth + index * root.columnWidth
              y: root.dayHeaderHeight + root.allDayHeight
              width: 1
              height: root.gridHeight
              color: Util.alpha(root.fg, 0.07)
            }
          }

          // timed events
          Repeater {
            model: root.days

            delegate: Item {
              required property var modelData
              required property int index

              x: root.axisWidth + index * root.columnWidth
              y: root.dayHeaderHeight + root.allDayHeight
              width: root.columnWidth
              height: root.gridHeight
              clip: true

              Repeater {
                model: modelData.timed

                delegate: Rectangle {
                  required property var modelData

                  readonly property real laneWidth: parent.width / modelData.laneCount
                  readonly property real availableHeight: Math.max(0, (root.hours.last - modelData.fromMin / 60) * root.hourHeight - Style.space(2))
                  readonly property real blockHeight: Math.min(
                    availableHeight,
                    Math.max(
                      Style.space(15),
                      (modelData.toMin - modelData.fromMin) / 60 * root.hourHeight - Style.space(2)))

                  x: modelData.lane * laneWidth + root.blockGap
                  y: (modelData.fromMin / 60 - root.hours.first) * root.hourHeight + 1
                  width: laneWidth - root.blockGap * 2
                  height: blockHeight
                  radius: Style.space(5)
                  color: root.eventFill(modelData.item)

                  Column {
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(5)
                    anchors.rightMargin: Style.space(5)
                    anchors.topMargin: Style.space(2)
                    spacing: 0

                    Text {
                      width: parent.width
                      text: modelData.item.summary
                      color: root.eventTextColor(modelData.item)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.bold: true
                      elide: Text.ElideRight
                      maximumLineCount: 1
                    }

                    Text {
                      width: parent.width
                      visible: parent.parent.blockHeight > Style.space(28)
                      text: root.blockTime(modelData)
                      color: Util.alpha(root.eventTextColor(modelData.item), 0.8)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                      maximumLineCount: 1
                    }
                  }

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openEvent(modelData.item)
                  }
                }
              }
            }
          }

          // now line
          Item {
            visible: root.todayColumnIndex >= 0
              && root.nowMinutes >= root.hours.first * 60
              && root.nowMinutes <= root.hours.last * 60
            x: root.axisWidth
            y: root.dayHeaderHeight + root.allDayHeight
              + (root.nowMinutes / 60 - root.hours.first) * root.hourHeight
            width: root.columnWidth * 7
            height: 1

            Rectangle {
              anchors.fill: parent
              color: root.urgent
            }

            Rectangle {
              width: Style.space(8)
              height: width
              radius: width / 2
              anchors.verticalCenter: parent.verticalCenter
              anchors.right: parent.left
              anchors.rightMargin: -width / 2
              color: root.urgent
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              anchors.right: parent.left
              anchors.rightMargin: Style.space(10)
              text: Qt.formatDateTime(new Date(root.nowMs), "HH:mm")
              color: root.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }

          // empty-state note
          Text {
            anchors.centerIn: parent
            visible: !root.weekHasEvents
            text: root.entries.length === 0
              ? "нет данных — нажми «обновить»"
              : "в этой неделе пусто · кэш " + root.cacheWindowLabel
            color: Util.alpha(root.fg, 0.5)
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }
        }
      }
    }
  }
}
