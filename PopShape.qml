import QtQuick
import QtQuick.Shapes
import qs.Commons as Commons
import "PopShape.js" as Geo
import "modules" as Mods

// Рисунок окна, растущего из бара (PopLook.st — вид, PopShape.js — контур). host — прямоугольник, из которого растёт
// окно (нулевой ширины — окно само по себе), card — карточка, в одних координатах; edge — сторона бара.
// part: all — всё; card — без стыка (окно меню не шире карточки); neck — только стык и контур (мост поверх меню).
Item {
  id: ps

  required property var look          // PopLook
  property string edge: "top"
  property rect host: Qt.rect(0, 0, 0, 0)
  property real hostRadius: 0
  property rect card: Qt.rect(0, 0, 0, 0)
  property string part: "all"
  property string title: ""
  property string key: ""             // id модуля — цвет плитки-шапки Bruteon
  readonly property var st: look.st
  readonly property bool tied: host.width > 0 && edge !== ""
  readonly property string e: edge === "" ? "top" : edge
  readonly property var g: Geo.build(e, tied && !st.tape ? host : null, hostRadius, card, st)
  readonly property bool side: e === "left" || e === "right"
  readonly property bool smooth: st.kind === "soft"
  readonly property int rt: smooth ? Shape.CurveRenderer : Shape.GeometryRenderer

  // жёсткая тень
  Shape {
    visible: ps.st.shadow !== null && ps.part !== "card"
    x: ps.st.shadow ? ps.st.shadow.d : 0; y: x
    preferredRendererType: ps.rt
    // вместе с заходом в остров и толщиной контура — иначе у стыка в тени щербинка
    ShapePath { strokeWidth: ps.st.bw > 0 ? ps.st.bw : -1; strokeColor: fillColor; fillColor: ps.st.shadow ? ps.st.shadow.color : "transparent"; PathSvg { path: ps.part === "neck" ? "" : ps.g.fill + (ps.tied ? " " + ps.g.patch : "") } }
  }
  // внешний тёмный контур (Quest)
  Shape {
    visible: ps.st.ink !== null && ps.part !== "card"
    preferredRendererType: ps.rt
    ShapePath { strokeWidth: ps.st.bw + 2; strokeColor: ps.st.ink || "transparent"; fillColor: "transparent"; joinStyle: ShapePath.MiterJoin; PathSvg { path: ps.g.line } }
  }
  Shape {
    preferredRendererType: ps.rt
    ShapePath {
      strokeWidth: -1
      fillColor: ps.st.fill
      fillGradient: ps.st.fill2 && ps.part !== "neck" ? grad : null
      PathSvg { path: ps.part === "neck" ? ps.g.neck : ps.g.fill }
    }
    ShapePath { strokeWidth: -1; fillColor: ps.st.head && !ps.st.head.inset ? ps.st.head.bg : ps.st.fill; PathSvg { path: ps.part === "card" || !ps.tied ? "" : ps.g.patch } }
  }
  LinearGradient {
    id: grad
    x1: ps.e === "left" ? ps.card.x : ps.e === "right" ? ps.card.x + ps.card.width : 0; x2: ps.e === "left" ? ps.card.x + ps.card.width : ps.e === "right" ? ps.card.x : 0
    y1: ps.e === "top" ? ps.card.y : ps.e === "bottom" ? ps.card.y + ps.card.height : 0; y2: ps.e === "top" ? ps.card.y + ps.card.height : ps.e === "bottom" ? ps.card.y : 0
    GradientStop { position: 0; color: ps.st.fill }
    GradientStop { position: 1; color: ps.st.fill2 || ps.st.fill }
  }

  // ── украшения на самой карточке ──
  Item {
    visible: ps.part !== "neck"
    x: ps.card.x; y: ps.card.y; width: ps.card.width; height: ps.card.height
    clip: !ps.st.tape && !ps.st.ticks && !ps.st.tag

    // полоса заголовка: у бара сверху — под ним, у нижнего — над ним; up — всегда сверху, как у окна
    Rectangle {
      id: head
      readonly property var h: ps.st.head
      readonly property real inset: h && h.inset ? h.inset : 0
      visible: !!h && !h.tile
      x: inset; width: parent.width - 2 * inset
      height: h ? h.h : 0
      y: ps.e === "bottom" && !(h && h.up) ? parent.height - height - inset : inset
      color: h && h.bg ? h.bg : "transparent"
      antialiasing: false
      Text {
        x: 10; anchors.verticalCenter: parent.verticalCenter
        text: ps.title.toUpperCase()
        color: head.h ? head.h.fg : "transparent"
        font.family: head.h && head.h.font ? head.h.font : Commons.Style.font.family
        font.pixelSize: head.h ? head.h.size : 10
      }
    }
    Mods.BruteTile {
      visible: !!ps.st.head && ps.st.head.tile === true
      x: head.inset; y: head.y
      width: parent.width - 2 * head.inset - 3; height: head.height - 2
      fill: ps.look.pastel(ps.key)
      ink: ps.look.fg
      Text {
        anchors.verticalCenter: parent.verticalCenter
        x: 10 - parent.x
        text: ps.title
        color: head.h ? head.h.fg : "transparent"
        font.family: Commons.Style.font.family; font.pixelSize: 12; font.bold: true
      }
    }
    // внутренняя рамка (Quest)
    Rectangle {
      visible: !!ps.st.frame2
      anchors.fill: parent; anchors.margins: ps.st.bw + 3
      color: "transparent"; border.width: 1; border.color: ps.st.frame2 || "transparent"
      antialiasing: false
    }
    // фаска Win98
    Item {
      visible: ps.st.bevel
      anchors.fill: parent; anchors.margins: ps.st.bw
      Rectangle { width: 1; height: parent.height; color: ps.look.mix(ps.st.fill, "#ffffff", 0.7) }
      Rectangle { x: parent.width - 1; width: 1; height: parent.height; color: ps.look.mix(ps.st.fill, "#000000", 0.3) }
      Rectangle { y: ps.e === "bottom" ? 0 : parent.height - 1; width: parent.width; height: 1; color: ps.look.mix(ps.st.fill, ps.e === "bottom" ? "#ffffff" : "#000000", ps.e === "bottom" ? 0.7 : 0.3) }
    }
    // черта акцентом по дальней кромке (Space)
    Rectangle {
      visible: ps.st.under
      x: ps.e === "right" ? 0 : ps.e === "left" ? parent.width - 2 : 0
      y: ps.e === "top" ? parent.height - 2 : 0
      width: ps.side ? 2 : parent.width; height: ps.side ? parent.height : 2
      color: ps.look.accent
    }
  }

  // контур
  Shape {
    visible: ps.st.bw > 0 && ps.part !== "card"
    preferredRendererType: ps.rt
    ShapePath {
      strokeWidth: ps.st.dots ? 2 : ps.st.bw > 0 ? ps.st.bw : -1
      strokeColor: ps.st.line
      fillColor: "transparent"
      joinStyle: ShapePath.MiterJoin
      strokeStyle: ps.st.dots ? ShapePath.DashLine : ShapePath.SolidLine
      dashPattern: [0.01, 2.2]
      capStyle: ps.st.dots ? ShapePath.RoundCap : ShapePath.FlatCap
      PathSvg { path: ps.g.line }
    }
  }

  // подпись, врезанная в дальнюю кромку: [звук]; у меню — нет: его кромка делится между двумя окнами, буквы рвутся
  Rectangle {
    visible: ps.st.tag && ps.title !== "" && ps.part === "all"
    x: ps.card.x + 14
    y: (ps.e === "bottom" ? ps.card.y : ps.card.y + ps.card.height) - height / 2
    width: tagText.implicitWidth + 8; height: 14
    color: ps.st.fill
    Text { id: tagText; anchors.centerIn: parent; text: "[" + ps.title.toLowerCase() + "]"; color: ps.look.accent; font.family: ps.look.skin.font || Commons.Style.font.family; font.pixelSize: 12 }
  }
  // засечки на дальних углах (Unit-3)
  Repeater {
    model: ps.st.ticks && ps.part !== "card" ? 2 : 0
    Item {
      required property int index
      x: ps.e === "right" ? ps.card.x : ps.e === "left" ? ps.card.x + ps.card.width : index ? ps.card.x + ps.card.width : ps.card.x
      y: ps.e === "bottom" ? ps.card.y : ps.e === "top" ? ps.card.y + ps.card.height : index ? ps.card.y + ps.card.height : ps.card.y
      Rectangle { x: -5; y: -0.5; width: 10; height: 1; color: ps.look.fg }
      Rectangle { x: -0.5; y: -5; width: 1; height: 10; color: ps.look.fg }
    }
  }
  // скотч: держит записку за край полки (Cozy Room)
  Rectangle {
    visible: ps.st.tape && ps.edge !== "" && ps.part !== "card"
    readonly property real cx: ps.e === "left" ? ps.card.x : ps.e === "right" ? ps.card.x + ps.card.width : ps.card.x + ps.card.width / 2
    readonly property real cy: ps.e === "top" ? ps.card.y : ps.e === "bottom" ? ps.card.y + ps.card.height : ps.card.y + ps.card.height / 2
    width: 74; height: 18
    x: cx - width / 2; y: cy - height / 2
    rotation: (ps.side ? 90 : 0) - 2
    color: Qt.rgba(ps.look.room.lamp.r, ps.look.room.lamp.g, ps.look.room.lamp.b, 0.72)
    antialiasing: true
  }
}
