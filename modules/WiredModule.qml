import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import qs.Commons as Commons

// Модули бара Wired (по мотивам erdajt/hyprdots — его waybar; лицензии у него нет, код свой) — kamradsmeshnyavy.bar.
// Бар — base на 82 % поверх ASCII-полосы (её рисует kamradsmeshnyavy.background), моноширинный CaskaydiaCove,
// цвета — роли палитры из темы (wired.json: rose — акцент, foam / pine / iris / gold / love — показатели).
// settings.kind:
//   arch        — значок Arch в rose; клик — лаунчер, правый — меню выключения;
//   workspaces  — номера столов: пустые muted, занятые subtle, текущий text жирным с чертой rose снизу;
//   clock       — «16:08  Mon 7 Dec»; наведение — календарь месяца, колесо листает месяцы, средняя — к сегодня;
//   switches    — focus (без уведомлений) и keep on (без блокировки по простою): gold, когда включены;
//   vpn         — v2rayN и Tailscale (omarchy-wired-vpn): город выхода (foam) или «exposed» (love); клик — tailscale up/down;
//   stats       — громкость iris, сеть foam, cpu pine, память rose, температура gold; наведение выдвигает подробности.
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property int across: bar && bar.barSize ? bar.barSize : 32
  readonly property string kind: String(settings && settings.kind || "clock")
  readonly property string font: "CaskaydiaCove Nerd Font"

  // ── роли палитры: из темы Wired, иначе — из цветов текущей темы ──
  property var roles: ({})
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme/wired.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: { try { root.roles = JSON.parse(text()).roles || {} } catch (e) { root.roles = {} } }
    onLoadFailed: root.roles = {}
  }
  function role(name) {
    if (roles[name]) return roles[name]
    var C = Commons.Color
    var fb = { base: C.background, text: C.foreground, subtle: C.foreground, muted: C.foreground,
               rose: C.accent, love: C.accent, foam: C.accent, pine: C.accent, iris: C.accent, gold: C.accent,
               overlay: C.background, surface: C.background, highlight_med: C.foreground }
    return fb[name] || C.foreground
  }
  function dim(c, a) { var q = Qt.color(c); return Qt.rgba(q.r, q.g, q.b, a) }

  implicitHeight: across
  implicitWidth: kind === "arch" ? 40
    : kind === "workspaces" ? wsRow.implicitWidth + 8
    : kind === "clock" ? clockRow.implicitWidth + 24
    : kind === "switches" ? swRow.implicitWidth + 16
    : kind === "vpn" ? vpnRow.implicitWidth + 20
    : statsRow.implicitWidth + 12

  function run(a) { Quickshell.execDetached(a) }
  // Hyprland на Lua: dispatch через eval (keyword/dispatch workspace здесь не работают)
  function goWorkspace(id) { run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({workspace = " + Number(id) + "}))"]) }
  // сам модуль ловит клик только у значка, часов и vpn; у столов, переключателей и показателей — свои цели
  readonly property bool pressable: kind === "arch" || kind === "clock" || kind === "vpn"
  function sh(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }

  // ── arch ──
  Text {
    visible: root.kind === "arch"
    anchors.centerIn: parent
    anchors.horizontalCenterOffset: 2
    text: String.fromCodePoint(0xf303)
    color: root.role("rose")
    font.family: root.font; font.pixelSize: 18
  }

  // ── workspaces ──
  Row {
    id: wsRow
    visible: root.kind === "workspaces"
    anchors.verticalCenter: parent.verticalCenter
    x: 4
    Repeater {
      model: root.kind === "workspaces"
        ? Hyprland.workspaces.values.filter(function(w) { return w.id > 0 }).sort(function(a, b) { return a.id - b.id })
        : []
      delegate: Item {
        id: wsItem
        required property var modelData
        function triggerPress(b) { root.goWorkspace(modelData.id) }
        property BarClick click: BarClick { bar: root.bar; target: wsItem }
        readonly property bool active: Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === modelData.id
        readonly property bool busy: (modelData.toplevels?.values?.length ?? 0) > 0
        width: wsText.implicitWidth + 16
        height: root.across
        Rectangle {
          anchors.fill: parent
          color: wsHover.hovered ? root.role("surface") : "transparent"
          Behavior on color { ColorAnimation { duration: 200 } }
        }
        Text {
          id: wsText
          anchors.centerIn: parent
          text: String(modelData.id)
          color: active || wsHover.hovered ? root.role("text") : busy ? root.role("subtle") : root.role("muted")
          font.family: root.font; font.pixelSize: 14; font.weight: active ? Font.Bold : Font.Medium
          Behavior on color { ColorAnimation { duration: 200 } }
        }
        Rectangle {
          anchors.bottom: parent.bottom
          anchors.horizontalCenter: parent.horizontalCenter
          height: 2
          width: active ? parent.width : 0
          color: root.role("rose")
          Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        }
        HoverHandler { id: wsHover; cursorShape: Qt.PointingHandCursor }
      }
    }
  }

  // ── clock ──
  property date now: new Date()
  property int monthShift: 0
  Timer { interval: 1000; repeat: true; running: root.kind === "clock"; triggeredOnStart: true; onTriggered: root.now = new Date() }
  Row {
    id: clockRow
    visible: root.kind === "clock"
    anchors.centerIn: parent
    spacing: 10
    Text {
      text: Qt.formatTime(root.now, "HH:mm")
      color: root.role("text")
      font.family: root.font; font.pixelSize: 14; font.weight: Font.Bold
    }
    Text {
      text: Qt.formatDate(root.now, "ddd d MMM")
      color: root.role("subtle")
      font.family: root.font; font.pixelSize: 14
    }
  }
  function calendar() {
    var d = new Date(now.getFullYear(), now.getMonth() + monthShift, 1)
    var head = Qt.formatDate(d, "MMMM yyyy")
    var lines = [" ".repeat(Math.max(0, Math.floor((20 - head.length) / 2))) + head, "Mo Tu We Th Fr Sa Su"]
    var first = (d.getDay() + 6) % 7
    var days = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate()
    var row = "   ".repeat(first)
    var today = monthShift === 0 ? now.getDate() : -1
    for (var i = 1; i <= days; i++) {
      row += (i < 10 ? " " : "") + i + ((first + i) % 7 === 0 ? "" : " ")
      if ((first + i) % 7 === 0) { lines.push(row.replace(/\s+$/, "")); row = "" }
    }
    if (row.trim()) lines.push(row.replace(/\s+$/, ""))
    if (today > 0) lines.push("", "today  " + Qt.formatDate(now, "dddd d"))
    return block(lines.join("\n"))
  }
  // подсказка центрирует строки — добиваем пробелами до одной ширины, иначе столбцы разъезжаются
  function block(s) {
    var l = s.split("\n"), w = Math.max.apply(null, l.map(function(x) { return x.length }))
    return l.map(function(x) { return x.padEnd(w, "\u00a0") }).join("\n")
  }
  WheelHandler {
    enabled: root.kind === "clock"
    onWheel: function(e) {
      root.monthShift += e.angleDelta.y > 0 ? -1 : 1
      if (root.bar) root.bar.showTooltip(root, root.calendar())
    }
  }

  // ── switches: focus (DND), keep on (без блокировки) ──
  property bool focusOn: false
  property bool keepOn: false
  Process {
    id: swProbe
    // focus — DND уведомлений; keep on — флаг Omarchy ~/.local/state/omarchy/indicators/stay-awake (omarchy-toggle-idle)
    command: ["sh", "-c", "omarchy-shell notifications dndState 2>/dev/null | tr -d '\\n'; echo; [ -f \"$HOME/.local/state/omarchy/indicators/stay-awake\" ] && echo keep || echo idle"]
    stdout: StdioCollector {
      onStreamFinished: {
        var l = text.split("\n")
        root.focusOn = /true|on|1/.test(l[0] || "")
        root.keepOn = (l[1] || "").trim() === "keep"
      }
    }
  }
  Timer { interval: 30000; repeat: true; running: root.kind === "switches"; triggeredOnStart: true; onTriggered: if (!swProbe.running) swProbe.running = true }
  Timer { id: swAgain; interval: 700; onTriggered: if (!swProbe.running) swProbe.running = true }
  component Switch: Item {
    id: sw
    property string icon
    property string label
    property bool on
    signal toggled()
    function triggerPress(b) { sw.toggled(); swAgain.restart() }
    property BarClick click: BarClick { bar: root.bar; target: sw }
    width: swRowIn.implicitWidth + 16
    height: root.across
    Row {
      id: swRowIn
      anchors.centerIn: parent
      spacing: 6
      Text { text: sw.icon; color: sw.on ? root.role("gold") : root.role("muted"); font.family: root.font; font.pixelSize: 14 }
      Text { text: sw.label; color: sw.on ? root.role("gold") : root.role("muted"); font.family: root.font; font.pixelSize: 14 }
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
  }
  Row {
    id: swRow
    visible: root.kind === "switches"
    anchors.centerIn: parent
    Switch {
      icon: String.fromCodePoint(root.focusOn ? 0xf009b : 0xf009a)
      label: root.focusOn ? "focus" : ""
      on: root.focusOn
      onToggled: root.run(["omarchy-shell", "notifications", "toggleDnd"])
    }
    Switch {
      icon: String.fromCodePoint(root.keepOn ? 0xf0599 : 0xf0594)
      label: root.keepOn ? "awake" : ""
      on: root.keepOn
      onToggled: root.run(["omarchy-toggle-idle", "toggle"])
    }
  }

  // ── vpn: v2rayN (sing-box / xray) и Tailscale — omarchy-wired-vpn (dotfiles/scripts/bin) ──
  property string vpnState: "off"   // off | exposed | connected
  property string vpnCity: ""
  property var vpn: ({})
  Process {
    id: vpnProbe
    command: ["sh", "-c", "command -v omarchy-wired-vpn >/dev/null && omarchy-wired-vpn"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var v = JSON.parse(text)
          root.vpn = v
          var anyUp = (v.v2rayn && v.v2rayn.up) || (v.tailscale && v.tailscale.up)
          root.vpnState = v.active ? "connected" : anyUp ? "exposed" : "off"
          root.vpnCity = v.active ? (v.place || v.country || v.label || v.active) : ""
        } catch (e) { root.vpnState = "off"; root.vpnCity = "" }
      }
    }
  }
  Timer { interval: 15000; repeat: true; running: root.kind === "vpn"; triggeredOnStart: true; onTriggered: if (!vpnProbe.running) vpnProbe.running = true }
  Timer { id: vpnAgain; interval: 2500; onTriggered: if (!vpnProbe.running) vpnProbe.running = true }
  function vpnTip() {
    var v = vpn || {}, l = []
    var r = v.v2rayn || {}, t = v.tailscale || {}
    if (r.present) l.push("v2rayN     " + (r.up ? "up · " + (r.name || "") : "down"))
    if (t.present) l.push("tailscale  " + (!t.up ? "down" : t.exit ? "exit · " + (t.city || t.name) : "up, no exit node"))
    l.push("", "click: tailscale up / down")
    return l.join("\n")
  }
  Row {
    id: vpnRow
    visible: root.kind === "vpn"
    anchors.centerIn: parent
    spacing: 6
    readonly property color c: root.vpnState === "connected" ? root.role("foam") : root.vpnState === "exposed" ? root.role("love") : root.role("muted")
    Text { text: String.fromCodePoint(root.vpnState === "connected" ? 0xf0483 : 0xf099c); color: vpnRow.c; font.family: root.font; font.pixelSize: 14 }
    Text {
      text: root.vpnState === "connected" ? root.vpnCity.toLowerCase() : root.vpnState === "exposed" ? "exposed" : "off"
      color: vpnRow.c; font.family: root.font; font.pixelSize: 14
    }
  }

  // ── stats ──
  PwObjectTracker { objects: root.kind === "stats" && Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : [] }
  readonly property var sinkAudio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
  property real cpu: 0
  property real ram: 0
  property real swapUsed: 0
  property real temp: 0
  property real netDown: 0
  property real netUp: 0
  property string netIf: ""
  property var prev: null
  property var prevNet: null
  property string tempPath: ""
  FileView {
    id: statFile; path: "/proc/stat"; printErrors: false; blockLoading: true
    onLoaded: {
      var f = text().split("\n", 1)[0].trim().split(/\s+/)
      var total = 0
      for (var i = 1; i <= 8 && i < f.length; i++) total += Number(f[i])
      var idle = Number(f[4]) + Number(f[5])
      if (root.prev && total > root.prev.total) root.cpu = Math.max(0, Math.min(1, 1 - (idle - root.prev.idle) / (total - root.prev.total)))
      root.prev = { total: total, idle: idle }
    }
  }
  FileView {
    id: memFile; path: "/proc/meminfo"; printErrors: false; blockLoading: true
    onLoaded: {
      var t = text(), g = function(k) { var m = new RegExp(k + ":\\s+(\\d+)").exec(t); return m ? Number(m[1]) : 0 }
      if (g("MemTotal") > 0) root.ram = 1 - g("MemAvailable") / g("MemTotal")
      root.swapUsed = (g("SwapTotal") - g("SwapFree")) * 1024
    }
  }
  FileView {
    id: netFile; path: "/proc/net/dev"; printErrors: false; blockLoading: true
    onLoaded: {
      var best = null, now = Date.now()
      text().split("\n").slice(2).forEach(function(l) {
        var m = l.trim().split(/[:\s]+/)
        if (m.length > 9 && m[0] !== "lo" && !/^(tailscale|docker|veth|br-|virbr|tun|tap|wg|singbox|sing-box|utun|zt)/.test(m[0]) && !/_tun$/.test(m[0])) {
          var rx = Number(m[1]), tx = Number(m[9])
          if (!best || rx + tx > best.rx + best.tx) best = { name: m[0], rx: rx, tx: tx }
        }
      })
      if (!best) return
      if (root.prevNet && root.prevNet.name === best.name && now > root.prevNet.t) {
        var dt = (now - root.prevNet.t) / 1000
        root.netDown = Math.max(0, (best.rx - root.prevNet.rx) / dt)
        root.netUp = Math.max(0, (best.tx - root.prevNet.tx) / dt)
      }
      root.netIf = best.name
      root.prevNet = { name: best.name, rx: best.rx, tx: best.tx, t: now }
    }
  }
  FileView {
    id: tempFile; path: root.tempPath; printErrors: false; blockLoading: true
    onLoaded: root.temp = Number(text().trim()) / 1000
  }
  Process {
    id: tempFind
    // датчик CPU: x86_pkg_temp (Intel), Tctl / k10temp (AMD), иначе первая зона
    command: ["sh", "-c", "for z in /sys/class/thermal/thermal_zone*; do [ \"$(cat $z/type 2>/dev/null)\" = x86_pkg_temp ] && { echo $z/temp; exit; }; done; for h in /sys/class/hwmon/hwmon*; do case \"$(cat $h/name)\" in k10temp|coretemp|zenpower) echo $h/temp1_input; exit;; esac; done; echo /sys/class/thermal/thermal_zone0/temp"]
    stdout: StdioCollector { onStreamFinished: root.tempPath = text.trim() }
  }
  Timer {
    interval: 2000; repeat: true; running: root.kind === "stats"; triggeredOnStart: true
    onTriggered: {
      statFile.reload(); memFile.reload(); netFile.reload()
      if (root.tempPath) tempFile.reload(); else if (!tempFind.running) tempFind.running = true
    }
  }
  function human(b) {
    return b >= 1048576 ? (b / 1048576).toFixed(1) + "M" : b >= 1024 ? Math.round(b / 1024) + "K" : Math.round(b) + "B"
  }
  function gib(b) { return (b / 1073741824).toFixed(1) + "G" }

  // показатель: значок + число; наведение выдвигает подробность справа
  component Stat: Item {
    id: st
    property string icon
    property string value
    property string more
    property color tint
    signal clicked(int button)
    signal scrolled(int dy)
    function triggerPress(b) { st.clicked(b) }
    property BarClick click: BarClick { bar: root.bar; target: st }
    width: stRow.width + 20
    height: root.across
    clip: true
    Row {
      id: stRow
      anchors.verticalCenter: parent.verticalCenter
      x: 10
      spacing: 6
      Text { text: st.icon; color: st.tint; font.family: root.font; font.pixelSize: 14 }
      Text { text: st.value; color: st.tint; font.family: root.font; font.pixelSize: 14 }
      Item {
        width: stHover.hovered && st.more ? moreText.implicitWidth : 0
        height: moreText.implicitHeight
        clip: true
        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Text { id: moreText; text: st.more; color: root.role("subtle"); font.family: root.font; font.pixelSize: 13 }
      }
    }
    HoverHandler { id: stHover; cursorShape: Qt.PointingHandCursor }
    WheelHandler { onWheel: function(e) { st.scrolled(e.angleDelta.y) } }
  }
  Row {
    id: statsRow
    visible: root.kind === "stats"
    anchors.centerIn: parent
    Stat {
      readonly property real vol: root.sinkAudio ? root.sinkAudio.volume : 0
      readonly property bool muted: root.sinkAudio ? root.sinkAudio.muted : false
      icon: String.fromCodePoint(muted ? 0xf075f : vol > 0.66 ? 0xf057e : vol > 0.33 ? 0xf0580 : 0xf057f)
      value: muted ? "mute" : String(Math.round(vol * 100))
      tint: muted ? root.role("muted") : root.role("iris")
      more: Pipewire.defaultAudioSink ? (Pipewire.defaultAudioSink.description || "").slice(0, 28) : ""
      onClicked: function(b) {
        if (b === Qt.RightButton && root.sinkAudio) root.sinkAudio.muted = !root.sinkAudio.muted
        else root.run(["omarchy-shell", "widgets", "openSettingsSection", "audio"])
      }
      onScrolled: function(dy) { if (root.sinkAudio) root.sinkAudio.volume = Math.max(0, Math.min(1.5, root.sinkAudio.volume + (dy > 0 ? 0.05 : -0.05))) }
    }
    Stat {
      icon: String.fromCodePoint(root.netIf.startsWith("w") ? 0xf05a9 : 0xf0200)
      value: ""
      tint: root.netIf ? root.role("foam") : root.role("love")
      more: root.netIf + "  ↓" + root.human(root.netDown) + " ↑" + root.human(root.netUp)
      onClicked: function(b) { root.run(["omarchy-shell", "widgets", "openSettingsSection", "wifi"]) }
    }
    Stat {
      icon: String.fromCodePoint(0xf4bc)
      value: Math.round(root.cpu * 100) + "%"
      tint: root.role("pine")
      more: ""
      onClicked: function(b) { root.run(["omarchy-launch-or-focus-tui", "btop"]) }
    }
    Stat {
      icon: String.fromCodePoint(0xf035b)
      value: Math.round(root.ram * 100) + "%"
      tint: root.role("rose")
      more: "swap " + root.gib(root.swapUsed)
      onClicked: function(b) { root.run(["omarchy-launch-or-focus-tui", "btop"]) }
    }
    Stat {
      icon: String.fromCodePoint(0xf2c9)
      value: Math.round(root.temp) + "°"
      tint: root.temp >= 85 ? root.role("love") : root.role("gold")
      more: ""
      onClicked: function(b) { root.run(["omarchy-launch-or-focus-tui", "btop"]) }
    }
  }

  // ── всплывающая подсказка (часы — календарь, vpn — подробно) ──
  // бар держит подсказку, пока у её цели tooltipHovered
  readonly property bool tooltipHovered: hov.hovered
  HoverHandler {
    id: hov
    enabled: root.kind === "clock" || root.kind === "vpn"
  }
  onTooltipHoveredChanged: {
    if (!bar) return
    if (!tooltipHovered) { monthShift = 0; bar.hideTooltip(root); return }
    bar.showTooltip(root, kind === "clock" ? calendar() : vpnTip())
  }

  function triggerPress(button) {
    if (kind === "arch") run(button === Qt.RightButton ? ["omarchy-shell", "widgets", "togglePower"] : ["omarchy-menu", "toggle", "apps"])
    else if (kind === "clock") {
      if (button === Qt.MiddleButton) { monthShift = 0; if (bar) bar.showTooltip(root, calendar()) }
      else run(["omarchy-shell", "widgets", "toggleDashboard"])
    }
    else if (kind === "vpn") {
      run(["omarchy-wired-vpn", "tailscale"])
      vpnAgain.restart()
    }
  }
  property BarClick click: BarClick { bar: root.bar; target: root }
}
