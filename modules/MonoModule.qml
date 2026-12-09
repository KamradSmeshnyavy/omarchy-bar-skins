import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

// Модули бара Mono (по мотивам agridyne/dotfiles-dt — KDE Plasma + Panel Colorizer; облик — с его видео на r/unixporn,
// кода у него нет, всё своё) — kamradsmeshnyavy.bar. Бар прозрачный, модули — тёмные пилюли #1e1e20 высотой 22 px со
// скруглением 5 (его «Widget Islands»), без рамок. settings.kind:
//   spark   — график загрузки CPU тонкими белыми столбиками с чертой снизу (его System Monitor), клик — btop;
//   rings   — четыре кольца в одной пилюле: CPU, RAM, диск — «20%», сеть — «0 B» (байт в секунду); клик — btop;
//   status  — луна (ночник, клик — переключить), спящий кот CatWalk с «z» (бежит, когда CPU нагружен) и часы
//             в две строки «7:08 PM / 2026.05.17» (settings.h24: true — 24 часа; клик по часам — дашборд);
//   station — ползунки KDE control station: клик — его панель (Super+M), правый — меню выключения.
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property int across: bar && bar.barSize ? bar.barSize : 30
  readonly property string kind: String(settings && settings.kind || "status")
  readonly property color ink: "#f2f2f3"
  readonly property string font: "JetBrainsMono Nerd Font"
  readonly property bool tooltipHovered: hov.hovered
  readonly property real pillH: Math.min(22, across - 4)

  implicitHeight: across
  implicitWidth: kind === "spark" ? 38
    : kind === "rings" ? ringRow.implicitWidth + 12
    : kind === "status" ? statusRow.implicitWidth + 20
    : pillH + 8

  function run(a) { Quickshell.execDetached(a) }

  Rectangle {
    id: pill
    anchors.verticalCenter: parent.verticalCenter
    width: parent.width; height: root.pillH; radius: 5
    color: hov.hovered ? Qt.rgba(0.17, 0.17, 0.18, 0.92) : Qt.rgba(0.115, 0.115, 0.122, 0.88)
    Behavior on color { ColorAnimation { duration: 120 } }
  }
  HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
  onTooltipHoveredChanged: {
    if (!bar || kind === "station") return
    if (tooltipHovered) bar.showTooltip(root, tip())
    else bar.hideTooltip(root)
  }
  function tip() {
    if (kind === "rings") return "CPU " + pct(cpu) + "  ·  RAM " + pct(ram) + "  ·  DISK " + pct(disk) + "  ·  NET ↓ " + human(netDown) + "/s ↑ " + human(netUp) + "/s"
    if (kind === "status") return Qt.formatDate(now, "dddd, d MMMM yyyy")
    return "CPU " + pct(cpu)
  }
  function pct(v) { return Math.round(v * 100) + "%" }

  // ── данные: CPU (+ история), RAM, диск, сеть — раз в 2 с ──
  property real cpu: 0
  property var cpuHist: []
  property real ram: 0
  property real disk: 0
  property real netDown: 0
  property real netUp: 0
  property var prev: null
  property var prevNet: null
  readonly property bool wantsData: kind === "spark" || kind === "rings" || kind === "status"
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
            root.cpuHist = h.length > 14 ? h.slice(h.length - 14) : h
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
        root.repaintRings()
      }
    }
  }
  Timer { interval: 2000; repeat: true; running: root.wantsData; triggeredOnStart: true; onTriggered: if (!probe.running) probe.running = true }
  signal repaintRings()

  function human(b) {
    return b >= 1048576 ? (b / 1048576).toFixed(b >= 10485760 ? 0 : 1) + " MiB"
      : b >= 1024 ? Math.round(b / 1024) + " KiB" : Math.round(b) + " B"
  }

  // ── spark ──
  Canvas {
    id: spark
    visible: root.kind === "spark"
    x: 6; y: pill.y + 3
    width: parent.width - 12; height: pill.height - 6
    onPaint: {
      var c = getContext("2d")
      c.reset()
      if (!visible) return
      c.fillStyle = root.ink
      var n = 14, w = width / n
      for (var i = 0; i < root.cpuHist.length; i++) {
        var hh = Math.max(1, Math.round(Math.max(0.03, root.cpuHist[i]) * (height - 1)))
        c.fillRect(Math.round((n - root.cpuHist.length + i) * w), height - 1 - hh, 1, hh)
      }
      c.fillRect(0, height - 1, width, 1)
    }
  }

  // ── rings: тёмный круг, тонкая дорожка, толстая белая дуга от низа, подпись в центре ──
  component Ring: Item {
    id: rg
    property real value: 0
    property string label: ""
    width: root.pillH - 1; height: width
    Canvas {
      id: cv
      anchors.fill: parent
      onPaint: {
        var c = getContext("2d")
        c.reset()
        var r = width / 2, lw = Math.max(2, Math.round(width * 0.14))
        c.fillStyle = "#0e0e0f"
        c.beginPath(); c.arc(r, r, r, 0, 2 * Math.PI); c.fill()
        c.lineWidth = 1
        c.strokeStyle = "#3a3a3c"
        c.beginPath(); c.arc(r, r, r - lw / 2 - 0.5, 0, 2 * Math.PI); c.stroke()
        c.lineWidth = lw
        c.lineCap = "round"
        c.strokeStyle = "#ffffff"
        var v = Math.max(0.02, Math.min(1, rg.value))
        c.beginPath(); c.arc(r, r, r - lw / 2 - 0.5, Math.PI / 2, Math.PI / 2 + v * 2 * Math.PI); c.stroke()
      }
    }
    Connections { target: root; function onRepaintRings() { cv.requestPaint() } }
    Text {
      anchors.centerIn: parent
      text: rg.label
      color: root.ink; font.family: root.font; font.pixelSize: 7
    }
  }
  Row {
    id: ringRow
    visible: root.kind === "rings"
    anchors.centerIn: parent
    spacing: 4
    Ring { value: root.cpu; label: root.pct(root.cpu) }
    Ring { value: root.disk; label: root.pct(root.disk) }
    Ring { value: root.ram; label: root.pct(root.ram) }
    Ring { value: Math.min(1, (root.netDown + root.netUp) / (8 * 1048576)); label: root.human(root.netDown + root.netUp).replace("i", "").replace(" KB", "K").replace(" MB", "M") }
  }

  // ── status: луна · кот · часы ──
  property bool nightOn: false
  Process {
    id: nightProbe
    command: ["sh", "-c", "pgrep -x hyprsunset >/dev/null && echo on || echo off"]
    stdout: StdioCollector { onStreamFinished: root.nightOn = text.trim() === "on" }
  }
  Timer { interval: 5000; repeat: true; running: root.kind === "status"; triggeredOnStart: true; onTriggered: if (!nightProbe.running) nightProbe.running = true }
  property date now: new Date()
  Timer { interval: 1000; repeat: true; running: root.kind === "status"; triggeredOnStart: true; onTriggered: root.now = new Date() }

  // кот CatWalk: спит клубком и пускает «z»; при нагрузке — бежит (те же кадры, что у RunCat)
  readonly property bool catAsleep: cpu < 0.3
  property int catFrame: 0
  property real zPhase: 0
  Timer {
    interval: root.catAsleep ? 250 : Math.round(220 - 160 * Math.min(1, root.cpu))
    repeat: true
    running: root.kind === "status" && root.visible
    onTriggered: { if (root.catAsleep) root.zPhase = (root.zPhase + 0.08) % 1; else root.catFrame = (root.catFrame + 1) % 4; cat.requestPaint() }
  }
  readonly property var catRun: [
    ["            #   ", "#          ###  ", " #   ########   ", "  ###########   ", "  ##########    ", "  ## #   # ##   ", " #   #   #   #  "],
    ["           #    ", " #        ###   ", "  # #########   ", "  ###########   ", "  ##########    ", "   # ## ## #    ", "   #  # #  #    "],
    ["            #   ", "  #        ###  ", "   #########    ", "  ###########   ", "  ##########    ", "   ## # # ##    ", "    ##   ##     "],
    ["           #    ", " #        ###   ", "  # #########   ", "  ###########   ", "  ##########    ", "  # ##   ## #   ", " #    # #    #  "]]
  onCatAsleepChanged: cat.requestPaint()

  Row {
    id: statusRow
    visible: root.kind === "status"
    anchors.centerIn: parent
    spacing: 12
    Text {
      id: moon
      anchors.verticalCenter: parent.verticalCenter
      text: String.fromCodePoint(0xf0f65)
      color: root.nightOn ? root.ink : Qt.rgba(0.95, 0.95, 0.95, 0.85)
      font.family: root.font; font.pixelSize: 14
    }
    Canvas {
      id: cat
      anchors.verticalCenter: parent.verticalCenter
      width: 30; height: 18
      onPaint: {
        var c = getContext("2d")
        c.reset()
        c.fillStyle = "#d8d8da"
        if (root.catAsleep) {
          // клубок: тело, голова с ухом слева, хвост обвивает снизу
          c.beginPath(); c.ellipse(4, 8, 24, 10); c.fill()
          c.beginPath(); c.ellipse(1, 9, 10, 8); c.fill()
          c.beginPath(); c.moveTo(2, 10); c.lineTo(3.5, 5.5); c.lineTo(6, 9); c.closePath(); c.fill()
          c.fillStyle = "#1e1e20"
          c.fillRect(4, 13, 3, 1)
          // «z» поднимаются и тают
          c.font = "bold 6px sans-serif"
          for (var k = 0; k < 2; k++) {
            var t = (root.zPhase + k * 0.5) % 1
            c.fillStyle = Qt.rgba(0.85, 0.85, 0.86, 1 - t)
            c.fillText("z", 14 + k * 5 + t * 3, 7 - t * 6)
          }
        } else {
          var rows = root.catRun[root.catFrame]
          for (var y = 0; y < rows.length; y++)
            for (var x = 0; x < rows[y].length; x++)
              if (rows[y].charAt(x) === "#") c.fillRect(x * 1.8, 3 + y * 1.8, 1.8, 1.8)
        }
      }
      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.run(["omarchy-launch-or-focus-tui", "btop"]) }
    }
    Column {
      id: clockCol
      anchors.verticalCenter: parent.verticalCenter
      spacing: -3
      Text {
        anchors.right: parent.right
        text: root.settings.h24 === true ? Qt.formatTime(root.now, "HH:mm") : Qt.formatTime(root.now, "h:mm AP")
        color: root.ink; font.family: root.font; font.pixelSize: 10
      }
      Text {
        anchors.right: parent.right
        text: Qt.formatDate(root.now, "yyyy.MM.dd")
        color: root.ink; font.family: root.font; font.pixelSize: 8
      }
    }
  }

  Text {
    visible: root.kind === "station"
    anchors.centerIn: parent
    text: String.fromCodePoint(0xf1de)
    color: root.ink
    font.family: root.font; font.pixelSize: 14
  }

  function triggerPress(button) {
    var right = button === Qt.RightButton
    if (kind === "spark" || kind === "rings") run(["omarchy-launch-or-focus-tui", "btop"])
    else if (kind === "station") run(["omarchy-shell", "widgets", right ? "togglePower" : "toggleSettings"])
    else if (kind === "status") {
      if (statusLast.x < moon.mapToItem(root, moon.width + 6, 0).x) { run(["omarchy-toggle-nightlight"]); nightTimer.restart() }
      else run(["omarchy-shell", "widgets", "toggleDashboard"])
    }
  }
  // где нажали внутри status (луна — ночник, остальное — дашборд)
  property point statusLast: Qt.point(0, 0)
  HoverHandler { onPointChanged: root.statusLast = point.position }
  Timer { id: nightTimer; interval: 600; onTriggered: if (!nightProbe.running) nightProbe.running = true }
  property BarClick click: BarClick { bar: root.bar; target: root }
}
