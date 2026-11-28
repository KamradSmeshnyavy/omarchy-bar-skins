import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import qs.Commons as Commons

// Модули бара райса Quest (omarchy-rices/quest, свой) — kamradsmeshnyavy.bar. Каждый модуль — маленькое окно-диалог
// ролевой игры (QuestWin) поверх прозрачной полосы; цвета и спрайты — из quest.json темы (QuestPal).
// settings.kind:
//   workspaces — номера столов, у текущего — рука-курсор ▶ (едет к нему), занятые — светлые, пустые — тусклые;
//                клик — стол, колесо — соседний;
//   title      — «▶ заголовок окна» (до 40 знаков);
//   clock      — «ДЕНЬ 332» мелко и «14:05» крупно (клик — календарь);
//   stats      — HP (батарея; без батареи — питание от сети, полная), MP (память), EXP (аптайм внутри суток),
//                LV — дни аптайма + 1 (клик — дашборд «экран статуса»);
//   gold       — свободное место на / в ГБ, монета (клик — дашборд);
//   media      — «♪ трек — артист» (клик — плеер Super+Alt+M, правый — пауза), без плеера скрыт;
//   status     — сеть, звук, сообщения: «NET ок / VOL 60 / MSG 3»; клик по части — её раздел в Super+M;
//                колесо над VOL — громкость; правый над VOL — без звука, над MSG — не беспокоить;
//   power      — череп / ⏻ (клик — меню выключения).
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property int across: bar && bar.barSize ? bar.barSize : 40
  readonly property string kind: String(settings && settings.kind || "clock")
  QuestPal { id: pal }

  readonly property int winH: Math.max(24, across - 6)
  readonly property bool shown: kind === "media" ? song !== "" : kind === "title" ? title !== "" : true
  implicitWidth: shown ? win.implicitW : 0
  implicitHeight: across
  visible: shown

  function run(a) { Quickshell.execDetached(a) }
  function widgets(fn, arg) { run(arg === undefined ? ["omarchy-shell", "widgets", fn] : ["omarchy-shell", "widgets", fn, arg]) }
  function pad2(n) { return String(Math.round(n)).padStart(2, "0") }

  // ── данные ──
  property real cpu: 0
  property real mem: 0
  property real uptime: 0
  property real goldGb: 0
  property var prev: null
  Process {
    id: probe
    command: ["bash", "-c", "read -r _ u n s i w q sq st _ < /proc/stat; echo cpu $((u+n+s+i+w+q+sq+st)) $((i+w));" +
      "awk '/^MemTotal|^MemAvailable/{printf \"%s \", $2} END{print \"\"}' /proc/meminfo | sed 's/^/mem /';" +
      "echo up $(cut -d' ' -f1 /proc/uptime); echo gold $(df -B1G --output=avail / | tail -1)"]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
          var f = lines[i].trim().split(/\s+/)
          if (f[0] === "cpu") {
            var total = Number(f[1]), idle = Number(f[2])
            if (root.prev && total > root.prev.total)
              root.cpu = Math.max(0, Math.min(1, 1 - (idle - root.prev.idle) / (total - root.prev.total)))
            root.prev = { total: total, idle: idle }
          } else if (f[0] === "mem" && Number(f[1]) > 0) root.mem = 1 - Number(f[2]) / Number(f[1])
          else if (f[0] === "up") root.uptime = Number(f[1]) || 0
          else if (f[0] === "gold") root.goldGb = Number(f[1]) || 0
        }
      }
    }
  }
  Timer {
    interval: 5000; repeat: true; triggeredOnStart: true
    running: root.kind === "stats" || root.kind === "gold"
    onTriggered: if (!probe.running) probe.running = true
  }

  property bool online: true
  Process {
    id: netProbe
    command: ["sh", "-c", "nmcli -t -f STATE general 2>/dev/null"]
    stdout: StdioCollector { onStreamFinished: { var t = text.trim(); root.online = t === "" || t.indexOf("connected") === 0 } }
  }
  property int volume: 0
  property bool muted: false
  Process {
    id: volProbe
    command: ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"]
    stdout: StdioCollector {
      onStreamFinished: {
        var m = text.match(/([\d.]+)/)
        root.volume = m ? Math.round(Number(m[1]) * 100) : 0
        root.muted = text.indexOf("MUTED") !== -1
      }
    }
  }
  property int msgs: 0
  property bool dnd: false
  Process {
    id: msgProbe
    command: ["sh", "-c", "ls ~/.local/state/omarchy/notifications/history 2>/dev/null | wc -l; " +
      "jq -r '.dnd // .doNotDisturb // false' ~/.local/state/omarchy/notifications.json 2>/dev/null || echo false"]
    stdout: StdioCollector {
      onStreamFinished: { var l = text.trim().split("\n"); root.msgs = Number(l[0]) || 0; root.dnd = l[1] === "true" }
    }
  }
  Timer {
    interval: 2000; repeat: true; triggeredOnStart: true; running: root.kind === "status"
    property int n: 0
    onTriggered: {
      if (!volProbe.running) volProbe.running = true
      if (n % 3 === 0 && !msgProbe.running) msgProbe.running = true
      if (n % 5 === 0 && !netProbe.running) netProbe.running = true
      n++
    }
  }

  readonly property var player: {
    var all = Mpris.players.values
    for (var i = 0; i < all.length; i++) if (all[i].isPlaying) return all[i]
    return all.length ? all[0] : null
  }
  readonly property string song: {
    if (kind !== "media" || !player) return ""
    var s = [player.trackTitle, player.trackArtist].filter(function(x) { return !!x }).join(" — ")
    return s.length > 34 ? s.slice(0, 33) + "…" : s
  }
  readonly property string title: {
    if (kind !== "title") return ""
    var w = Hyprland.activeToplevel
    // окно с другого стола (на пустом столе activeToplevel остаётся прежним) — не показываем
    var fw = Hyprland.focusedWorkspace
    if (!w || !fw || !w.workspace || w.workspace.id !== fw.id) return ""
    var s = w.title ? String(w.title) : ""
    return s.length > 40 ? s.slice(0, 39) + "…" : s
  }
  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: !!battery && battery.isLaptopBattery
  readonly property real charge: hasBattery ? battery.percentage : 1
  readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging

  property date now: new Date()
  Timer {
    interval: 1000; repeat: true; running: root.kind === "clock"; triggeredOnStart: true
    onTriggered: { var d = new Date(); if (d.getMinutes() !== root.now.getMinutes() || d.getHours() !== root.now.getHours()) root.now = d }
  }
  readonly property int dayOfYear: {
    var start = new Date(now.getFullYear(), 0, 0)
    return Math.floor((now - start) / 86400000)
  }

  // ── окно ──
  QuestWin {
    id: win
    pal: pal
    pad: 0
    thick: 3
    anchors.verticalCenter: parent.verticalCenter
    width: root.width
    height: root.winH
    lit: hov.hovered && root.kind !== "workspaces"
    readonly property int implicitW: (root.kind === "workspaces" ? wsRow.implicitWidth + 14
      : root.kind === "clock" ? clockCol.implicitWidth
      : root.kind === "stats" ? statsRow.implicitWidth
      : root.kind === "status" ? statusRow.implicitWidth
      : root.kind === "power" ? 22
      : root.kind === "gold" ? goldRow.implicitWidth
      : textRow.implicitWidth) + 20

    // ── столы ──
    Item {
      visible: root.kind === "workspaces"
      anchors.fill: parent
      Row {
        id: wsRow
        x: 22
        anchors.verticalCenter: parent.verticalCenter
        spacing: 30   // в промежутке помещается рука-курсор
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
          id: wsRep
          model: wsRow.ids
          Item {
            id: cell
            required property int modelData
            required property int index
            readonly property bool lit: modelData === wsRow.focused
            readonly property int cnt: wsRow.count(modelData)
            width: wsT.implicitWidth
            height: 20
            Text {
              id: wsT
              anchors.centerIn: parent
              text: String(cell.modelData)
              color: cell.lit ? pal.hi : cell.cnt ? pal.text : pal.alpha(pal.dim, 0.7)
              font.family: pal.font(16); font.pixelSize: pal.size(16)
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            function triggerPress(button) { root.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + cell.modelData + "' }))"]) }
            property BarClick click: BarClick { bar: root.bar; target: cell }
          }
        }
      }
      // рука-курсор едет к текущему столу и чуть покачивается, как в меню игры
      Image {
        id: hand
        source: pal.sprite("hand")
        smooth: false
        width: 16; height: 11
        anchors.verticalCenter: parent.verticalCenter
        readonly property Item target: {
          for (var i = 0; i < wsRep.count; i++) { var it = wsRep.itemAt(i); if (it && it.lit) return it }
          return null
        }
        x: target ? wsRow.x + target.x - width - 7 + bob : 2
        property real bob: 0
        Behavior on x { enabled: !hand.bobbing; NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        property bool bobbing: false
        SequentialAnimation on bob {
          running: root.kind === "workspaces"
          loops: Animation.Infinite
          PauseAnimation { duration: 500 }
          NumberAnimation { to: -2; duration: 1 }
          PauseAnimation { duration: 500 }
          NumberAnimation { to: 0; duration: 1 }
        }
      }
      WheelHandler {
        onWheel: function(e) { root.run(["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ workspace = '" + (e.angleDelta.y > 0 ? "e-1" : "e+1") + "' }))"]) }
      }
    }

    // ── часы ──
    Column {
      id: clockCol
      visible: root.kind === "clock"
      anchors.centerIn: parent
      spacing: 2
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: "ДЕНЬ " + root.dayOfYear
        color: pal.dim
        font.family: pal.font(8); font.pixelSize: pal.size(8)
      }
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: Qt.formatTime(root.now, "HH:mm")
        color: pal.text
        font.family: pal.font(8); font.pixelSize: pal.size(8)
      }
    }

    // ── HP / MP / EXP / LV ──
    Row {
      id: statsRow
      visible: root.kind === "stats"
      anchors.centerIn: parent
      spacing: 12
      Repeater {
        model: [
          { k: "HP", v: root.charge, c: root.charge < 0.2 && !root.charging ? pal.red : pal.hp },
          { k: "MP", v: 1 - root.mem, c: pal.mp },
          { k: "EXP", v: (root.uptime % 86400) / 86400, c: pal.hi }
        ]
        Row {
          id: stat
          required property var modelData
          spacing: 5
          anchors.verticalCenter: parent ? parent.verticalCenter : undefined
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: stat.modelData.k
            color: pal.hi
            font.family: pal.font(8); font.pixelSize: pal.size(8)
          }
          // полоска клетками, как в ролевой игре
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 46; height: 8
            color: pal.ink
            border.width: 1; border.color: pal.frame2
            antialiasing: false
            Row {
              x: 2; y: 2
              spacing: 1
              Repeater {
                model: 8
                Rectangle {
                  required property int index
                  width: 4.5; height: 4
                  antialiasing: false
                  color: index < Math.round(stat.modelData.v * 8) ? stat.modelData.c : "transparent"
                }
              }
            }
          }
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: "LV " + (Math.floor(root.uptime / 86400) + 1)
        color: pal.text
        font.family: pal.font(8); font.pixelSize: pal.size(8)
      }
    }

    // ── золото ──
    Row {
      id: goldRow
      visible: root.kind === "gold"
      anchors.centerIn: parent
      spacing: 6
      Rectangle {   // монета
        anchors.verticalCenter: parent.verticalCenter
        width: 10; height: 10; radius: 5
        color: pal.hi
        border.width: 1; border.color: pal.ink
        antialiasing: false
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: Math.round(root.goldGb) + " G"
        color: pal.text
        font.family: pal.font(8); font.pixelSize: pal.size(8)
      }
    }

    // ── заголовок окна / музыка ──
    Row {
      id: textRow
      visible: root.kind === "title" || root.kind === "media"
      anchors.centerIn: parent
      spacing: 6
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: root.kind === "media" ? "♪" : "▶"
        color: pal.hi
        font.family: pal.body; font.pixelSize: 14
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: root.kind === "media" ? root.song : root.title
        color: pal.text
        font.family: pal.body; font.pixelSize: 14
      }
    }

    // ── сеть / звук / сообщения ──
    Row {
      id: statusRow
      visible: root.kind === "status"
      anchors.centerIn: parent
      spacing: 10
      Repeater {
        model: [
          { id: "net", k: "NET", v: root.online ? "ОК" : "—", hot: !root.online },
          { id: "vol", k: root.muted ? "MUTE" : "VOL", v: root.muted ? "" : String(root.volume), hot: false },
          { id: "msg", k: root.dnd ? "DND" : "MSG", v: String(root.msgs), hot: root.msgs > 0 && !root.dnd }
        ]
        Item {
          id: part
          required property var modelData
          width: partRow.implicitWidth
          height: 20
          anchors.verticalCenter: parent ? parent.verticalCenter : undefined
          Row {
            id: partRow
            anchors.centerIn: parent
            spacing: 4
            Text {
              text: part.modelData.k
              color: partHov.hovered ? pal.hi : pal.dim
              font.family: pal.font(8); font.pixelSize: pal.size(8)
            }
            Text {
              text: part.modelData.v
              color: part.modelData.hot ? pal.red : pal.text
              font.family: pal.font(8); font.pixelSize: pal.size(8)
            }
          }
          HoverHandler { id: partHov; cursorShape: Qt.PointingHandCursor }
          WheelHandler {
            enabled: part.modelData.id === "vol"
            onWheel: function(e) { root.run(["wpctl", "set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", e.angleDelta.y > 0 ? "5%+" : "5%-"]); volProbe.running = true }
          }
          function triggerPress(button) {
            var right = button === Qt.RightButton
            if (part.modelData.id === "net") root.widgets("openSettingsSection", "wifi")
            else if (part.modelData.id === "vol") {
              if (right) { root.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]); volProbe.running = true }
              else root.widgets("openSettingsSection", "audio")
            } else root.run(right ? ["omarchy-shell", "notifications", "toggleDnd"] : ["omarchy-shell", "notifications", "showHistory"])
          }
          property BarClick click: BarClick { bar: root.bar; target: part }
        }
      }
    }

    // ── питание ──
    Image {
      visible: root.kind === "power"
      anchors.centerIn: parent
      source: pal.sprite("skull")
      smooth: false
      width: 14; height: 12
    }
  }

  HoverHandler { id: hov; cursorShape: root.kind === "workspaces" || root.kind === "status" ? Qt.ArrowCursor : Qt.PointingHandCursor }
  Item {
    id: hit
    visible: root.kind !== "workspaces" && root.kind !== "status"
    anchors.fill: parent
    function triggerPress(button) {
      var right = button === Qt.RightButton
      if (root.kind === "stats" || root.kind === "gold") root.widgets("toggleDashboard")
      else if (root.kind === "media") { if (right && root.player) root.player.togglePlaying(); else root.widgets("togglePlayer") }
      else if (root.kind === "clock") root.widgets("openSettingsSection", "calendar")
      else if (root.kind === "power") root.widgets("togglePower")
      else if (root.kind === "title") root.widgets("toggleOverview")
    }
    property BarClick click: BarClick { bar: root.bar; target: hit }
  }
}
