import QtQuick
import Quickshell.Hyprland

// Спокойный вид модулей бара HEX (профиль с look.variant "minimal" в hex.json темы): значок вместо подписи, без черт и
// подложек, один шрифт. Данные, клики, подсказки и панели — у HxModule (m), здесь только рисунок:
//   windows — номера столов, под текущим скользит черта акцентом; title, media — текст; остальные — значок, число только у
//   батареи и у громкости (при наведении и пару секунд после изменения). Цветом выделяется лишь то, что требует внимания.
Item {
  id: calm
  required property Item m
  required property var pal
  readonly property string kind: m.kind
  readonly property bool hovered: m.tooltipHovered
  readonly property string face: ["JetBrainsMono Nerd Font", pal.font].find(f => Qt.fontFamilies().indexOf(f) !== -1) || "monospace"
  readonly property int size: 13

  implicitHeight: m.across
  implicitWidth: kind === "windows" ? row.width + 12 : body.implicitWidth + 16

  // ── столы ──
  Item {
    id: row
    visible: calm.kind === "windows"
    x: 6
    readonly property int step: 24
    readonly property var list: calm.kind !== "windows" ? [] : Hyprland.workspaces.values.filter(w => w.id > 0).sort((a, b) => a.id - b.id)
    readonly property int at: list.findIndex(w => w.id === calm.m.focusedWs)
    width: list.length * step; height: calm.m.across
    Repeater {
      model: row.list
      delegate: Item {
        id: cell
        required property var modelData
        required property int index
        readonly property bool lit: index === row.at
        readonly property bool busy: !!modelData.toplevels && modelData.toplevels.values.length > 0
        x: index * row.step; width: row.step; height: row.height
        Text {
          anchors.centerIn: parent
          text: cell.modelData.id
          color: cell.modelData.urgent ? calm.pal.alert : cell.lit ? calm.pal.bright : cellHov.hovered || cell.busy ? calm.pal.mix(calm.pal.dim, calm.pal.fg, cellHov.hovered ? 1 : 0.35) : calm.pal.dim
          font.family: calm.face; font.pixelSize: calm.size; font.weight: cell.lit ? Font.DemiBold : Font.Normal
          Behavior on color { ColorAnimation { duration: 160 } }
        }
        HoverHandler { id: cellHov; cursorShape: Qt.PointingHandCursor }
        function triggerPress(button) { calm.m.goWorkspace(cell.modelData.id) }
        property BarClick click: BarClick { bar: calm.m.bar; target: cell }
      }
    }
    Rectangle {
      visible: row.at >= 0
      x: Math.max(0, row.at) * row.step + (row.step - width) / 2
      y: Math.round(row.height / 2) + 10
      width: 12; height: 2; radius: 1
      color: calm.pal.accent
      Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    }
  }

  // ── остальные ──
  readonly property real charge: m.hasBattery ? m.battery.percentage : 1
  readonly property real vol: m.audio ? m.audio.volume : 0
  property bool volFresh: false
  onVolChanged: if (kind === "vol" && settled) { volFresh = true; fade.restart() }
  property bool settled: false
  Timer { interval: 1500; running: calm.kind === "vol"; onTriggered: calm.settled = true }
  Timer { id: fade; interval: 1600; onTriggered: calm.volFresh = false }

  readonly property string glyph: {
    switch (kind) {
      case "session": return "󰋙"
      case "media": return "󰝚"
      case "net": return m.dev === "" ? "󰤭" : m.dev.indexOf("e") === 0 ? "󰈀" : "󰤨"
      case "vpn": return m.vpn.active ? "󰦝" : "󰦞"
      case "vol": return !m.audio || m.audio.muted ? "󰝟" : vol < 0.34 ? "󰕿" : vol < 0.67 ? "󰖀" : "󰕾"
      case "battery": return m.charging ? "󰂄" : charge > 0.95 ? "󰁹" : ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂"][Math.max(0, Math.min(8, Math.floor(charge * 10) - 1))]
      case "tray": return "󰇙"
      case "msg": return m.dnd ? "󰂛" : "󰂚"
    }
    return ""
  }
  readonly property string label: kind === "title" ? m.titleLine : kind === "media" ? m.song
    : kind === "battery" ? Math.round(charge * 100) + "" : kind === "vol" && (volFresh || hovered) ? Math.round(vol * 100) + ""
    : kind === "clock" ? Qt.formatTime(m.now, "HH:mm") : kind === "stats" ? Math.round(m.cpu * 100) + "%" : kind === "ip" ? m.ip || "offline" : ""
  readonly property bool trouble: (kind === "net" && m.dev === "") || (kind === "vpn" && !m.vpn.active)
    || (kind === "battery" && m.hasBattery && !m.charging && charge < 0.15)
  readonly property bool wordy: kind === "title" || kind === "media"

  Row {
    id: body
    visible: calm.kind !== "windows"
    x: 8
    height: calm.m.across
    spacing: 7
    Text {
      visible: text !== ""
      anchors.verticalCenter: parent.verticalCenter
      text: calm.glyph
      font.family: calm.face; font.pixelSize: calm.kind === "session" ? 17 : 15
      color: calm.trouble ? calm.pal.alert : calm.kind === "session" ? (calm.hovered ? calm.pal.bright : calm.pal.accent)
        : calm.hovered || calm.m.popOpen ? calm.pal.bright : calm.pal.mix(calm.pal.dim, calm.pal.fg, 0.35)
      Behavior on color { ColorAnimation { duration: 160 } }
    }
    HxDecode {
      visible: calm.wordy && calm.label !== ""
      pal: calm.pal
      key: calm.kind === "title" && calm.m.win ? calm.m.win.address : ""
      height: parent.height
      width: Math.min(implicitWidth, calm.kind === "media" ? 220 : 420)
      elide: Text.ElideRight
      value: calm.wordy ? calm.label : ""
      font.family: calm.face; font.pixelSize: calm.size
      color: calm.hovered ? calm.pal.fg : calm.pal.dim
    }
    Text {
      visible: !calm.wordy && text !== ""
      anchors.verticalCenter: parent.verticalCenter
      text: calm.label
      font.family: calm.face; font.pixelSize: calm.size; font.weight: calm.kind === "clock" ? Font.DemiBold : Font.Normal
      color: calm.trouble ? calm.pal.alert : calm.kind === "clock" || calm.hovered ? calm.pal.bright : calm.pal.mix(calm.pal.dim, calm.pal.fg, 0.35)
    }
  }
}
