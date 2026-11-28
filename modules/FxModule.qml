import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower

// Модули бара райса Fantasy (omarchy-rices/fantasy, свой) — kamradsmeshnyavy.bar. Бар — красная строка редактора
// фэнтези-консоли (скин fantasy: фон — акцент темы), модули пишут цветом onAccent палитры; Press Start 2P 8 px.
// settings.kind:
//   workspaces — вкладки редактора «1 2 3 4»: под номером занятого стола — черта своим цветом палитры, текущий — светлая
//                клетка; клик — стол, колесо — соседний;
//   title      — заголовок окна (до 36 знаков; окно с другого стола не показывается);
//   media      — «♪ трек» (клик — плеер, правый — пауза), без плеера скрыт;
//   net        — «NET» и четыре палочки (нет сети — «NET --»; клик — Wi-Fi в Super+M);
//   vol        — «VOL 60» / «MUTE» (колесо — громкость, клик — звук, правый — без звука);
//   battery    — четыре ячейки и проценты, «+» — заряжается (клик — питание); без батареи скрыт;
//   clock      — «14:05» (клик — календарь);
//   power      — «OFF» (клик — меню выключения);
//   palette    — полоска из 16 цветов палитры (клик — панель настроек, свои цвета).
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property int across: bar && bar.barSize ? bar.barSize : 28
  readonly property string kind: String(settings && settings.kind || "clock")
  FxPal { id: pal }
  readonly property color txt: pal.onAccent                 // текст на строке редактора
  readonly property color txtDim: pal.alpha(txt, 0.6)
  readonly property color strip: pal.accent

  readonly property bool shown: kind === "media" ? song !== "" : kind === "battery" ? hasBattery : kind === "title" ? title !== "" : true
  implicitWidth: shown ? (kind === "workspaces" ? ws.implicitWidth + 8 : kind === "palette" ? 16 * 6 + 14 : row.implicitWidth + 14) : 0
  implicitHeight: across
  visible: shown

  function run(a) { Quickshell.execDetached(a) }
  function widgets(fn, arg) { run(arg === undefined ? ["omarchy-shell", "widgets", fn] : ["omarchy-shell", "widgets", fn, arg]) }

  property bool online: true
  Process {
    id: netProbe
    command: ["sh", "-c", "nmcli -t -f STATE general 2>/dev/null"]
    stdout: StdioCollector { onStreamFinished: { var t = text.trim(); root.online = t === "" || t.indexOf("connected") === 0 } }
  }
  Timer { interval: 10000; repeat: true; running: root.kind === "net"; triggeredOnStart: true; onTriggered: if (!netProbe.running) netProbe.running = true }
  property int volume: 0
  property bool muted: false
  Process {
    id: volProbe
    command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
    stdout: StdioCollector { onStreamFinished: { var m = text.match(/([\d.]+)/); root.volume = m ? Math.round(Number(m[1]) * 100) : 0; root.muted = text.indexOf("MUTED") !== -1 } }
  }
  Timer { interval: 1500; repeat: true; running: root.kind === "vol"; triggeredOnStart: true; onTriggered: if (!volProbe.running) volProbe.running = true }

  readonly property var player: {
    var all = Mpris.players.values
    for (var i = 0; i < all.length; i++) if (all[i].isPlaying) return all[i]
    return all.length ? all[0] : null
  }
  readonly property string song: {
    if (kind !== "media" || !player || !player.trackTitle) return ""
    var s = String(player.trackTitle)
    return s.length > 28 ? s.slice(0, 27) + "…" : s
  }
  readonly property string title: {
    if (kind !== "title") return ""
    var w = Hyprland.activeToplevel, fw = Hyprland.focusedWorkspace
    if (!w || !fw || !w.workspace || w.workspace.id !== fw.id) return ""
    var s = w.title ? String(w.title) : ""
    return s.length > 36 ? s.slice(0, 35) + "…" : s
  }
  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: !!battery && battery.isLaptopBattery
  readonly property real charge: hasBattery ? battery.percentage : 1
  readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging
  property date now: new Date()
  Timer {
    interval: 1000; repeat: true; running: root.kind === "clock"; triggeredOnStart: true
    onTriggered: { var d = new Date(); if (d.getMinutes() !== root.now.getMinutes()) root.now = d }
  }

  // ── столы ──
  Row {
    id: ws
    visible: root.kind === "workspaces"
    x: 4; height: parent.height
    spacing: 4
    readonly property int focused: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
    readonly property var ids: {
      if (root.kind !== "workspaces") return []
      var s = {}
      for (var i = 1; i <= 5; i++) s[i] = true
      Hyprland.workspaces.values.forEach(function(w) { if (w.id > 0) s[w.id] = true })
      s[focused] = true
      return Object.keys(s).map(Number).sort(function(a, b) { return a - b })
    }
    function count(id) { var w = Hyprland.workspaces.values.find(function(x) { return x.id === id }); return w && w.toplevels ? w.toplevels.values.length : 0 }
    Repeater {
      model: ws.ids
      Item {
        id: cell
        required property int modelData
        readonly property bool lit: modelData === ws.focused
        width: 22; height: ws.height
        Rectangle { anchors.centerIn: parent; width: 20; height: 18; color: cell.lit ? pal.fg : "transparent"; antialiasing: false }
        Rectangle { visible: !cell.lit && ws.count(cell.modelData) > 0; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height / 2 + 7; width: 14; height: 2; color: pal.col(cell.modelData + 8); antialiasing: false }
        Text {
          anchors.centerIn: parent
          text: String(cell.modelData)
          color: cell.lit ? pal.bg : ws.count(cell.modelData) ? root.txt : root.txtDim
          font.family: pal.title; font.pixelSize: 8
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        function triggerPress(button) { root.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + cell.modelData + "' }))"]) }
        property BarClick click: BarClick { bar: root.bar; target: cell }
      }
    }
    WheelHandler { onWheel: function(e) { root.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + (e.angleDelta.y > 0 ? "e-1" : "e+1") + "' }))"]) } }
  }

  // ── остальное — строкой ──
  Row {
    id: row
    visible: root.kind !== "workspaces" && root.kind !== "palette"
    x: 7; height: parent.height
    spacing: 6
    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: text !== ""
      text: root.kind === "net" ? "NET" : root.kind === "vol" ? (root.muted ? "MUTE" : "VOL") : root.kind === "media" ? "♪" : root.kind === "power" ? "OFF" : root.kind === "battery" ? "BAT" : ""
      color: hov.hovered ? root.txt : root.txtDim
      font.family: pal.title; font.pixelSize: 8
    }
    // палочки сети
    Row {
      visible: root.kind === "net"
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2
      Repeater { model: 4; Rectangle { required property int index; width: 3; height: 4 + index * 3; anchors.bottom: parent.bottom; color: root.online ? root.txt : root.txtDim; antialiasing: false } }
    }
    // ячейки батареи
    Row {
      visible: root.kind === "battery"
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2
      Repeater { model: 4; Rectangle { required property int index; width: 6; height: 10; color: index < Math.ceil(root.charge * 4) ? root.txt : root.txtDim; antialiasing: false } }
    }
    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: text !== ""
      text: root.kind === "vol" ? (root.muted ? "" : String(root.volume)) : root.kind === "battery" ? Math.round(root.charge * 100) + (root.charging ? "+" : "")
        : root.kind === "media" ? root.song : root.kind === "title" ? root.title : root.kind === "clock" ? Qt.formatTime(root.now, "HH:mm") : ""
      color: root.txt
      font.family: root.kind === "title" || root.kind === "media" ? pal.mono : pal.title
      font.pixelSize: root.kind === "title" || root.kind === "media" ? 14 : 8
    }
  }

  // ── полоска палитры ──
  Row {
    visible: root.kind === "palette"
    x: 7; anchors.verticalCenter: parent.verticalCenter
    Repeater { model: 16; Rectangle { required property int index; width: 6; height: 12; color: pal.col(index); antialiasing: false } }
  }

  HoverHandler { id: hov; cursorShape: root.kind === "workspaces" || root.kind === "title" ? Qt.ArrowCursor : Qt.PointingHandCursor }
  Item {
    id: hit
    visible: root.kind !== "workspaces"
    anchors.fill: parent
    WheelHandler {
      enabled: root.kind === "vol"
      onWheel: function(e) { root.run(["wpctl", "set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", e.angleDelta.y > 0 ? "5%+" : "5%-"]); volProbe.running = true }
    }
    function triggerPress(button) {
      var right = button === Qt.RightButton
      if (root.kind === "media") { if (right && root.player) root.player.togglePlaying(); else root.widgets("togglePlayer") }
      else if (root.kind === "net") root.widgets("openSettingsSection", "wifi")
      else if (root.kind === "vol") { if (right) { root.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]); volProbe.running = true } else root.widgets("openSettingsSection", "audio") }
      else if (root.kind === "battery") root.widgets("openSettingsSection", "power")
      else if (root.kind === "clock") root.widgets("openSettingsSection", "calendar")
      else if (root.kind === "power") root.widgets("togglePower")
      else if (root.kind === "palette") root.widgets("openPrefsPage", "colors")
    }
    property BarClick click: BarClick { bar: root.bar; target: hit }
  }
}
