import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons as Commons

// Модули бара Mono (по мотивам agridyne/dotfiles-dt — KDE Plasma; у него нет лицензии и кода, всё своё) —
// kamradsmeshnyavy.bar. Каждый модуль — свой остров (MonoIsland): тёмная плитка со стальными полосами сверху и снизу,
// между группами — светлые вставки, середина бара — длинная светлая заливка. settings.kind:
//   spark   — график загрузки CPU тонкими белыми столбиками (его System Monitor «Line/Bar chart»), клик — btop;
//   ring    — кольцо-датчик, settings.metric: cpu | ram | disk | net (в центре «2%» / «1 MiB»), клик — btop;
//   sep     — светлая вставка-разделитель;
//   fill    — длинная светлая заливка ("flex": true): у него пустая, здесь в ней столы тёмными метками (клик — стол,
//             колесо — соседний) и заголовок окна посередине; settings.workspaces: false — пустая, как у него;
//   icon    — значок settings.glyph, клик — settings.command (по умолчанию — меню Omarchy);
//   night   — луна: ночник (omarchy-toggle-nightlight), включённый — белый;
//   cat     — кот CatWalk: спит клубком с «z z», когда CPU < 15 %, идёт при средней загрузке, бежит при высокой;
//   clock   — часы в две строки «11:27 PM / 2026.05.17» (settings.h24: true — 24 часа), клик — дашборд;
//   station — ползунки (KDE control station): клик — Super+M, правый — меню выключения.
// settings.look: dark (по умолчанию) | light | glass — вид острова (MonoIsland).
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property int across: bar && bar.barSize ? bar.barSize : 36
  readonly property string kind: String(settings && settings.kind || "clock")
  readonly property string metric: String(settings && settings.metric || "cpu")
  readonly property string look: String(settings && settings.look || (kind === "sep" || kind === "fill" ? "light" : "dark"))
  readonly property color bg: Commons.Color.background
  readonly property color ink: look === "light" ? "#1e1e20" : "#f4f4f5"
  readonly property string font: "JetBrainsMono Nerd Font"
  readonly property bool tooltipHovered: hov.hovered

  readonly property real tileH: across - 8
  implicitHeight: across
  implicitWidth: kind === "sep" ? 10
    : kind === "spark" ? 64
    : kind === "ring" ? tileH + 10
    : kind === "fill" ? Number(settings && settings.width || 900)
    : kind === "cat" ? 52
    : kind === "clock" ? clockCol.implicitWidth + 22
    : tileH + 14

  function run(a) { Quickshell.execDetached(a) }

  MonoIsland {
    id: island
    anchors.fill: parent
    look: root.look
    base: root.bg
    hovered: hov.hovered && root.kind !== "fill" && root.kind !== "sep"
  }
  HoverHandler { id: hov; cursorShape: root.kind === "sep" ? Qt.ArrowCursor : Qt.PointingHandCursor }
  onTooltipHoveredChanged: {
    if (!bar || ["ring", "spark", "cat"].indexOf(kind) === -1) return
    if (tooltipHovered) bar.showTooltip(root, tip())
    else bar.hideTooltip(root)
  }
  function tip() {
    if (kind === "ring" && metric === "net") return "NET ↓ " + human(netDown) + "/s  ↑ " + human(netUp) + "/s"
    if (kind === "ring") return metric.toUpperCase() + " " + Math.round(value() * 100) + "%"
    return "CPU " + Math.round(cpu * 100) + "%"
  }

  // ── данные: CPU (+ история), RAM, диск, сеть — одним процессом раз в 2 с, только то, что нужно модулю ──
  property real cpu: 0
  property var cpuHist: []
  property real ram: 0
  property real disk: 0
  property real netDown: 0
  property real netUp: 0
  property var prev: null
  property var prevNet: null
  readonly property bool wantsData: kind === "spark" || kind === "ring" || kind === "cat"
  Process {
    id: probe
    command: ["bash", "-c",
      "read -r _ u n s i w q sq st _ < /proc/stat; echo cpu $((u+n+s+i+w+q+sq+st)) $((i+w));" +
      "awk '/^MemTotal|^MemAvailable/{printf \"%s \", $2} END{print \"\"}' /proc/meminfo | sed 's/^/mem /';" +
      "df -P / | awk 'NR==2{print \"disk\", $3, $2}';" +
      "awk -F'[: ]+' 'NR>2 && $2!=\"lo\"{r+=$3; t+=$11} END{print \"net\", r, t}' /proc/net/dev"]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.split("\n"), now = Date.now()
        for (var i = 0; i < lines.length; i++) {
          var f = lines[i].trim().split(/\s+/)
          if (f[0] === "cpu") {
            var total = Number(f[1]), idle = Number(f[2])
            if (root.prev && total > root.prev.total)
              root.cpu = Math.max(0, Math.min(1, 1 - (idle - root.prev.idle) / (total - root.prev.total)))
            root.prev = { total: total, idle: idle }
            var h = root.cpuHist.concat([root.cpu])
            root.cpuHist = h.length > 24 ? h.slice(h.length - 24) : h
          } else if (f[0] === "mem" && Number(f[1]) > 0) {
            root.ram = 1 - Number(f[2]) / Number(f[1])
          } else if (f[0] === "disk" && Number(f[2]) > 0) {
            root.disk = Number(f[1]) / Number(f[2])
          } else if (f[0] === "net") {
            var rx = Number(f[1]), tx = Number(f[2])
            if (root.prevNet && now > root.prevNet.t) {
              var dt = (now - root.prevNet.t) / 1000
              root.netDown = Math.max(0, (rx - root.prevNet.rx) / dt)
              root.netUp = Math.max(0, (tx - root.prevNet.tx) / dt)
            }
            root.prevNet = { rx: rx, tx: tx, t: now }
          }
        }
        if (root.tooltipHovered && root.bar) root.bar.showTooltip(root, root.tip())
        spark.requestPaint()
        ring.requestPaint()
      }
    }
  }
  Timer { interval: 2000; repeat: true; running: root.wantsData; triggeredOnStart: true; onTriggered: if (!probe.running) probe.running = true }

  function value() {
    return metric === "ram" ? ram : metric === "disk" ? disk
      : metric === "net" ? Math.min(1, (netDown + netUp) / (12 * 1048576)) : cpu
  }
  function human(b) {
    return b >= 1048576 ? (b / 1048576).toFixed(b >= 10485760 ? 0 : 1) + " MiB"
      : b >= 1024 ? Math.round(b / 1024) + " KiB" : Math.round(b) + " B"
  }

  // ── spark: столбики истории CPU ──
  Canvas {
    id: spark
    visible: root.kind === "spark"
    x: 6; y: island.innerY + 3
    width: parent.width - 12; height: island.innerH - 6
    onPaint: {
      var c = getContext("2d")
      c.reset()
      if (!visible) return
      c.fillStyle = root.ink
      var n = 24, w = width / n
      for (var i = 0; i < root.cpuHist.length; i++) {
        var v = Math.max(0.04, root.cpuHist[i]), hh = Math.round(v * height)
        c.fillRect(Math.round((n - root.cpuHist.length + i) * w), height - hh, Math.max(1, Math.round(w * 0.45)), hh)
      }
      c.fillRect(0, height - 1, width, 1)
    }
  }

  // ── ring: тёмный круг, дорожка и белая дуга от низа по часовой, значение в центре ──
  Canvas {
    id: ring
    visible: root.kind === "ring"
    anchors.centerIn: parent
    width: island.innerH - 2; height: width
    onPaint: {
      var c = getContext("2d")
      c.reset()
      if (!visible) return
      var r = width / 2, lw = Math.max(2, Math.round(width * 0.11))
      c.fillStyle = Qt.darker(root.bg, 2.2)
      c.beginPath(); c.arc(r, r, r, 0, 2 * Math.PI); c.fill()
      c.lineWidth = lw
      c.strokeStyle = Qt.lighter(root.bg, 1.5)
      c.beginPath(); c.arc(r, r, r - lw, 0, 2 * Math.PI); c.stroke()
      var v = Math.max(0.03, root.value())
      c.strokeStyle = "#ffffff"
      c.lineCap = "round"
      c.beginPath(); c.arc(r, r, r - lw, Math.PI / 2, Math.PI / 2 + v * 2 * Math.PI); c.stroke()
    }
  }
  Text {
    visible: root.kind === "ring"
    anchors.centerIn: parent
    text: root.metric === "net" ? root.human(root.netDown + root.netUp).replace(" ", " ") : Math.round(root.value() * 100) + "%"
    color: root.ink
    font.family: root.font; font.pixelSize: root.metric === "net" ? 7 : 9
  }

  // ── fill: метки столов и заголовок окна на светлой заливке ──
  readonly property bool showWs: kind === "fill" && settings.workspaces !== false
  Row {
    id: wsRow
    visible: root.showWs
    x: 10; y: island.innerY; height: island.innerH
    spacing: 5
    Repeater {
      model: root.showWs ? Hyprland.workspaces.values.filter(function(w) { return w.id > 0 }).sort(function(a, b) { return a.id - b.id }) : []
      Item {
        id: ws
        required property var modelData
        readonly property bool current: !!Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === modelData.id
        width: current ? 26 : 10; height: wsRow.height
        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        Rectangle {
          anchors.centerIn: parent
          width: parent.width; height: ws.current ? 10 : 8; radius: 1
          color: ws.current ? "#1e1e20" : wsHov.hovered ? "#58585a" : "#7c7c7e"
        }
        HoverHandler { id: wsHov; cursorShape: Qt.PointingHandCursor }
        function triggerPress(button) { root.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + ws.modelData.id + "' }))"]) }
        property BarClick click: BarClick { bar: root.bar; target: ws }
      }
    }
  }
  WheelHandler {
    enabled: root.showWs
    onWheel: function(e) { root.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + (e.angleDelta.y > 0 ? "e-1" : "e+1") + "' }))"]) }
  }
  Text {
    visible: root.showWs && width > 40
    x: Math.max(wsRow.x + wsRow.width + 16, (parent.width - width) / 2)
    width: Math.min(implicitWidth, parent.width - wsRow.width - 40)
    anchors.verticalCenter: parent.verticalCenter
    elide: Text.ElideRight
    text: Hyprland.activeToplevel ? String(Hyprland.activeToplevel.title || "") : ""
    color: "#2a2a2c"
    font.family: root.font; font.pixelSize: 11
  }

  // ── значки: icon / night / station ──
  property bool nightOn: false
  Process {
    id: nightProbe
    command: ["sh", "-c", "pgrep -x hyprsunset >/dev/null && echo on || echo off"]
    stdout: StdioCollector { onStreamFinished: root.nightOn = text.trim() === "on" }
  }
  Timer { interval: 5000; repeat: true; running: root.kind === "night"; triggeredOnStart: true; onTriggered: if (!nightProbe.running) nightProbe.running = true }
  Text {
    visible: ["icon", "night", "station"].indexOf(root.kind) !== -1
    anchors.centerIn: parent
    text: root.kind === "night" ? String.fromCodePoint(0xf0594) : root.kind === "station" ? String.fromCodePoint(0xf1de) : String(root.settings.glyph || String.fromCodePoint(0xf08c7))
    color: root.kind === "night" && !root.nightOn ? Qt.rgba(1, 1, 1, 0.55) : root.ink
    font.family: root.font; font.pixelSize: 17
  }

  // ── кот CatWalk: свои пиксельные кадры (сон, шаг, бег) ──
  readonly property var catSleep: [
    "             z  ",
    "  #   #    z    ",
    "  #####         ",
    " ## # ######    ",
    " ############## ",
    "  ############ #",
    "   ########### #",
    "     ######### #"]
  readonly property var catRun: [
    ["            #   ", "#          ###  ", " #   ########   ", "  ###########   ", "  ##########    ", "  ## #   # ##   ", " #   #   #   #  ", "                "],
    ["           #    ", " #        ###   ", "  # #########   ", "  ###########   ", "  ##########    ", "   # ## ## #    ", "   #  # #  #    ", "                "],
    ["            #   ", "  #        ###  ", "   #########    ", "  ###########   ", "  ##########    ", "   ## # # ##    ", "    ##   ##     ", "                "],
    ["           #    ", " #        ###   ", "  # #########   ", "  ###########   ", "  ##########    ", "  # ##   ## #   ", " #    # #    #  ", "                "]]
  property int catFrame: 0
  property int zTick: 0
  readonly property bool catAsleep: cpu < 0.15
  Timer {
    // сон — «z» мигают раз в секунду; шаг — 220 мс; бег — до 60 мс
    interval: root.catAsleep ? 1000 : Math.round(260 - 200 * Math.min(1, root.cpu))
    repeat: true
    running: root.kind === "cat" && root.visible
    onTriggered: { root.catFrame = (root.catFrame + 1) % 4; root.zTick++; cat.requestPaint() }
  }
  Canvas {
    id: cat
    visible: root.kind === "cat"
    anchors.centerIn: parent
    width: 16 * 2; height: 8 * 2
    onPaint: {
      var c = getContext("2d")
      c.reset()
      if (!visible) return
      var rows = root.catAsleep ? root.catSleep : root.catRun[root.catFrame]
      c.fillStyle = root.ink
      for (var y = 0; y < rows.length; y++)
        for (var x = 0; x < rows[y].length; x++) {
          var ch = rows[y].charAt(x)
          if (ch === "#" || (ch === "z" && (root.zTick + y) % 2 === 0)) c.fillRect(x * 2, y * 2, 2, 2)
        }
    }
  }
  onCatAsleepChanged: cat.requestPaint()

  // ── часы в две строки ──
  property date now: new Date()
  Timer { interval: 1000; repeat: true; running: root.kind === "clock"; triggeredOnStart: true; onTriggered: root.now = new Date() }
  Column {
    id: clockCol
    visible: root.kind === "clock"
    anchors.centerIn: parent
    spacing: -2
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.settings.h24 === true ? Qt.formatTime(root.now, "HH:mm") : Qt.formatTime(root.now, "hh:mm AP")
      color: root.ink; font.family: root.font; font.pixelSize: 12
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: Qt.formatDate(root.now, "yyyy.MM.dd")
      color: root.ink; font.family: root.font; font.pixelSize: 9
    }
  }

  function triggerPress(button) {
    var right = button === Qt.RightButton
    if (kind === "spark" || kind === "ring" || kind === "cat") run(["omarchy-launch-or-focus-tui", "btop"])
    else if (kind === "night") { run(["omarchy-toggle-nightlight"]); nightTimer.restart() }
    else if (kind === "clock") run(["omarchy-shell", "widgets", "toggleDashboard"])
    else if (kind === "station") run(["omarchy-shell", "widgets", right ? "togglePower" : "toggleSettings"])
    else if (kind === "icon") {
      var cmd = settings && settings.command
      run(cmd ? ["sh", "-c", String(cmd)] : ["omarchy-menu"])
    }
  }
  Timer { id: nightTimer; interval: 600; onTriggered: if (!nightProbe.running) nightProbe.running = true }
  property BarClick click: BarClick { bar: root.bar; target: root.kind === "sep" || root.kind === "fill" ? null : root }
}
