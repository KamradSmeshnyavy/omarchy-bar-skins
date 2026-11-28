import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower

// Модули бара райса Cozy Room (omarchy-rices/room, свой) — kamradsmeshnyavy.bar. Бар — деревянная полка (тайл
// room/shelf.png темы в скине room), модули стоят на ней как вещи. Цвета и спрайты — из room.json темы (RoomPal).
// settings.kind:
//   workspaces — книги на полке: стол — корешок (цвет по номеру), занятый — высокий, пустой — пониже и тусклее,
//                текущий — выдвинут вверх, подписан номером; клик — стол, колесо — соседний;
//   clock      — бумажный ярлычок «14:05 · чт» (клик — календарь);
//   media      — радио и «трек — артист» (клик — плеер Super+Alt+M, правый — пауза), без плеера скрыт;
//   net        — антенна (нет сети — тусклая; клик — Wi-Fi в Super+M);
//   vol        — рог и громкость (колесо — громкость, клик — звук, правый — без звука);
//   battery    — свеча и заряд: горит, пока заряд выше 15 %, гаснет — ниже (клик — питание); без батареи скрыта;
//   power      — дверь (клик — меню выключения).
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property int across: bar && bar.barSize ? bar.barSize : 44
  readonly property string kind: String(settings && settings.kind || "clock")
  RoomPal { id: pal }

  readonly property bool shown: kind === "media" ? song !== "" : kind === "battery" ? hasBattery : true
  implicitWidth: !shown ? 0 : kind === "workspaces" ? books.implicitWidth + 8 : kind === "clock" ? tag.width + 8 : row.implicitWidth + 12
  implicitHeight: across
  visible: shown
  // поверхность полки (низ бара: кромка и бортик ~ 12 px)
  readonly property int shelfY: across - 12

  function run(a) { Quickshell.execDetached(a) }
  function widgets(fn, arg) { run(arg === undefined ? ["omarchy-shell", "widgets", fn] : ["omarchy-shell", "widgets", fn, arg]) }

  // ── данные ──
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
    stdout: StdioCollector {
      onStreamFinished: { var m = text.match(/([\d.]+)/); root.volume = m ? Math.round(Number(m[1]) * 100) : 0; root.muted = text.indexOf("MUTED") !== -1 }
    }
  }
  Timer { interval: 1500; repeat: true; running: root.kind === "vol"; triggeredOnStart: true; onTriggered: if (!volProbe.running) volProbe.running = true }

  readonly property var player: {
    var all = Mpris.players.values
    for (var i = 0; i < all.length; i++) if (all[i].isPlaying) return all[i]
    return all.length ? all[0] : null
  }
  readonly property string song: {
    if (kind !== "media" || !player) return ""
    var s = [player.trackTitle, player.trackArtist].filter(function(x) { return !!x }).join(" — ")
    return s.length > 30 ? s.slice(0, 29) + "…" : s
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

  // ── книги-столы ──
  Row {
    id: books
    visible: root.kind === "workspaces"
    x: 4
    height: parent.height
    spacing: 2
    readonly property int focused: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1
    readonly property var ids: {
      if (root.kind !== "workspaces") return []
      var s = {}
      for (var i = 1; i <= 5; i++) s[i] = true
      Hyprland.workspaces.values.forEach(function(w) { if (w.id > 0) s[w.id] = true })
      s[focused] = true
      return Object.keys(s).map(Number).sort(function(a, b) { return a - b })
    }
    function count(id) {
      var w = Hyprland.workspaces.values.find(function(x) { return x.id === id })
      return w && w.toplevels ? w.toplevels.values.length : 0
    }
    Repeater {
      model: books.ids
      Item {
        id: book
        required property int modelData
        readonly property bool lit: modelData === books.focused
        readonly property int cnt: books.count(modelData)
        readonly property color col: pal.bookColors[(modelData - 1) % pal.bookColors.length]
        width: lit ? 26 : 16
        height: root.across
        Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Rectangle {
          id: spine
          width: parent.width
          height: book.lit ? root.shelfY - 2 : book.cnt ? root.shelfY - 10 : root.shelfY - 16
          y: root.shelfY - height - (book.lit ? 2 : 0)
          color: book.cnt || book.lit ? book.col : pal.mix(book.col, pal.wood, 0.55)
          border.width: 1; border.color: pal.ink
          antialiasing: false
          Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
          Rectangle { x: 1; y: 4; width: parent.width - 2; height: 2; color: pal.alpha("#ffffff", 0.25); antialiasing: false }
          Rectangle { x: 1; y: parent.height - 7; width: parent.width - 2; height: 2; color: pal.alpha(pal.ink, 0.3); antialiasing: false }
          Text {
            visible: book.lit
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            text: String(book.modelData)
            color: pal.ink
            font.family: pal.font; font.pixelSize: 13; font.bold: true
          }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        function triggerPress(button) { root.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + book.modelData + "' }))"]) }
        property BarClick click: BarClick { bar: root.bar; target: book }
      }
    }
    WheelHandler {
      onWheel: function(e) { root.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + (e.angleDelta.y > 0 ? "e-1" : "e+1") + "' }))"]) }
    }
  }

  // ── часы: бумажный ярлычок ──
  RoomNote {
    id: tag
    visible: root.kind === "clock"
    pal: pal
    tape: false
    tilt: -1.5
    pad: 4
    x: 4
    width: tagText.implicitWidth + 20; height: root.shelfY - 8
    y: 3
    Text {
      id: tagText
      anchors.centerIn: parent
      text: Qt.formatTime(root.now, "HH:mm") + " · " + ["вс", "пн", "вт", "ср", "чт", "пт", "сб"][root.now.getDay()]
      color: pal.paperink
      font.family: pal.font; font.pixelSize: 15; font.bold: true
    }
  }

  // ── вещи: спрайт + подпись ──
  Row {
    id: row
    visible: root.kind !== "workspaces" && root.kind !== "clock"
    x: 6
    height: root.shelfY
    spacing: 6
    Image {
      anchors.bottom: parent.bottom
      source: pal.sprite(root.kind === "media" ? "radio" : root.kind === "net" ? "antenna" : root.kind === "vol" ? "horn"
        : root.kind === "battery" ? (root.charge > 0.15 || root.charging ? "candle" : "candle-off") : "door")
      smooth: false
      readonly property int k: root.kind === "media" ? 2 : 3
      width: sourceSize.width * k; height: sourceSize.height * k
      opacity: root.kind === "net" && !root.online || root.kind === "vol" && root.muted ? 0.4 : 1
      // пламя свечи дрожит
      SequentialAnimation on y {
        running: root.kind === "battery" && root.charge > 0.15
        loops: Animation.Infinite
        NumberAnimation { to: -1; duration: 1 }
        PauseAnimation { duration: 400 }
        NumberAnimation { to: 0; duration: 1 }
        PauseAnimation { duration: 600 }
      }
    }
    Text {
      visible: text !== ""
      anchors.bottom: parent.bottom; anchors.bottomMargin: 2
      text: root.kind === "media" ? root.song : root.kind === "vol" ? (root.muted ? "тихо" : root.volume + "%")
        : root.kind === "battery" ? Math.round(root.charge * 100) + "%" : ""
      color: hov.hovered ? pal.lamp : pal.onWood
      font.family: pal.font; font.pixelSize: 15
    }
  }

  HoverHandler { id: hov; cursorShape: root.kind === "workspaces" ? Qt.ArrowCursor : Qt.PointingHandCursor }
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
      else if (root.kind === "clock") root.widgets("openSettingsSection", "calendar")
      else if (root.kind === "net") root.widgets("openSettingsSection", "wifi")
      else if (root.kind === "vol") {
        if (right) { root.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]); volProbe.running = true }
        else root.widgets("openSettingsSection", "audio")
      }
      else if (root.kind === "battery") root.widgets("openSettingsSection", "power")
      else if (root.kind === "power") root.widgets("togglePower")
    }
    property BarClick click: BarClick { bar: root.bar; target: hit }
  }
}
