import QtQuick
import qs.Commons
import qs.Commons as Commons
import "PopShape.js" as Geo

// Облик райса на стоковой карточке панели модуля (KeyboardPanel из qs.Ui): карточка становится прозрачной, под ней —
// PopShape, одним контуром с баром / островом / модулем. Окно вырастает из него (steps — рывками, как в пиксельных
// играх), содержимое проявляется, когда форма почти готова. Создаёт Bar.attachPopTab. Vitreus одевает PopDress.qml.
Item {
  id: sk
  objectName: "omarchyPopSkin"

  required property var kp          // KeyboardPanel
  required property var card        // его BorderSurface
  required property var bar         // Bar.qml
  required property var owner
  property string key: ""
  readonly property var look: bar.popLook
  readonly property var st: look.st
  readonly property bool on: look.on

  anchors.fill: parent
  z: -1
  visible: on

  readonly property real sw: kp.screen ? kp.screen.width : width
  readonly property real sh: kp.screen ? kp.screen.height : height
  // утащили за ручку: само по себе или прилипло к другой кромке
  readonly property bool loose: bar.popDetached === owner
  readonly property string edge: loose ? (bar.popCard && bar.popCard.edge ? String(bar.popCard.edge) : "") : bar.position
  readonly property bool side: bar.vertical
  // смена панелей: форма перетекает и от прежнего модуля (kp.morph, как у стоковой карточки)
  property var hostFrom: null
  readonly property bool flowing: hostFrom !== null && kp.morph < 1
  readonly property rect hostNow: {
    var a = hst.rect
    if (edge === "") return Qt.rect(0, 0, 0, 0)
    if (!flowing) return a
    var f = hostFrom.rect, k = kp.morph
    return Qt.rect(f.x + (a.x - f.x) * k, f.y + (a.y - f.y) * k, f.width + (a.width - f.width) * k, f.height + (a.height - f.height) * k)
  }
  onHstChanged: if (kp.open && !loose) bar.popLastHost = hst
  readonly property var hst: { kp.anchorScreenPos; kp.open; return bar.popHostFor(kp.anchorItem, kp.screen, loose ? edge : "") }

  readonly property real motion: bar.riceLook.motion
  property real grow: 0
  readonly property real gq: st.steps > 0 ? Math.round(grow * st.steps) / st.steps : grow
  function run() {
    anim.stop()
    giveWay.stop()
    var to = kp.open ? 1 : 0, flow = kp.open && kp.popoutSwitching && kp.morph < 1
    if (to) { hostFrom = flow ? bar.popLastHost : null; if (!loose) bar.popLastHost = hst }
    if (flow) { grow = 1; return }
    // уступает место соседней панели — исчезает разом, как только та появится на экране
    if (!to && bar.activePopout && bar.activePopout !== owner && bar.popDetached === null && bar.popoutSectionOf(bar.activePopout) === bar.popoutSectionOf(owner)) { giveWay.start(); return }
    if (motion <= 0) { grow = to; return }
    anim.to = to
    anim.duration = (to ? 260 : 150) * motion
    anim.easing.type = st.steps > 0 ? Easing.Linear : to ? Easing.OutCubic : Easing.InCubic
    anim.start()
  }
  Timer { id: giveWay; interval: 50; onTriggered: sk.grow = 0 }
  NumberAnimation { id: anim; target: sk; property: "grow" }
  Connections { target: sk.kp; function onOpenChanged() { sk.run() } }

  // карточка в росте: дальняя кромка едет от бара, у мягких — и ширина от кнопки
  readonly property rect now: {
    var c = Qt.rect(card.x, card.y, card.width, card.height), k = gq
    if (k >= 1 || edge === "") return c
    var e = edge, v = e === "left" || e === "right", w = c.width, h = c.height
    var lenV = Math.max(2 * st.bw + 2, (v ? w : h) * k), a = c.x, b = c.y
    if (v) { w = lenV; if (e === "right") a = c.x + c.width - w } else { h = lenV; if (e === "bottom") b = c.y + c.height - h }
    if (st.kind === "soft" && !loose) {
      var full = v ? c.height : c.width, s0 = Math.min(full, v ? hst.rect.height : hst.rect.width, 140)
      var len = s0 + (full - s0) * Math.min(1, 1.5 * k), p = kp.anchorScreenPos
      var mid = v ? p.y + kp.anchorH / 2 : p.x + kp.anchorW / 2, cm = v ? c.y + c.height / 2 : c.x + c.width / 2
      mid += (cm - mid) * Math.min(1, 1.5 * k)
      if (v) { b = mid - len / 2; h = len } else { a = mid - len / 2; w = len }
    }
    return Qt.rect(a, b, w, h)
  }

  PopShape {
    anchors.fill: parent
    visible: sk.grow > 0.002
    look: sk.look
    edge: sk.edge
    host: sk.hostNow
    hostRadius: sk.hst.radius
    card: sk.now
    key: sk.key
    title: sk.kp.padding > 0 ? sk.look.title(sk.key) : ""
  }

  readonly property var spec: bar.popBorder(edge)
  Component { id: ink; ShaderEffect { fragmentShader: Qt.resolvedUrl("shaders/popink.frag.qsb"); property color ink: sk.look.room.paperink; property color paper: sk.look.room.paper } }

  function holder() {
    for (var i = 0; i < card.children.length; i++) {
      var ch = card.children[i]
      for (var j = 0; ch && j < ch.children.length; j++) if (ch.children[j].sourceComponent !== undefined) return ch
    }
    return null
  }
  // место карточки: вдоль бара — чтобы стык лёг ровно, поперёк — вплотную или с шейкой (gap)
  function along(o, len, size) {
    var h = hst, v = side
    return Geo.place(o, len, v ? h.rect.y : h.rect.x, v ? h.rect.y + h.rect.height : h.rect.x + h.rect.width, h.radius, st, h.over, size)
  }
  function place() {
    var k = kp, s = sk
    card.x = Qt.binding(function() {
      var o = k.cardOrigin.x
      if (s.on && !s.side) o = s.along(k.anchorScreenPos.x + k.anchorW / 2 - k.contentWidth / 2, k.contentWidth, s.sw)
      return k.morphed(k.morphFrom.x, o)
    })
    card.y = Qt.binding(function() {
      var o = k.cardOrigin.y
      if (s.on && s.side) o = s.along(k.anchorScreenPos.y + k.anchorH / 2 - k.drawnHeight / 2, k.drawnHeight, s.sh)
      return k.morphed(k.morphFrom.y, o)
    })
  }
  Component.onDestruction: if (owner && owner.popFused !== undefined) owner.popFused = false
  Component.onCompleted: {
    var k = kp, cd = card, s = sk, h = holder()
    k.gap = Qt.binding(function() { return s.on ? s.hst.inner + s.st.gap - k.barThickness : Style.gapsOut })
    k.borderSpec = Qt.binding(function() { return s.on ? s.spec : Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Math.max(1, Style.space(2))) })
    cd.color = Qt.binding(function() { return s.on ? "transparent" : Commons.Color.popups.background })
    cd.opacity = Qt.binding(function() { return !s.on ? cd.shown : s.grow > 0.002 || k.open ? 1 : 0 })
    if (h) {
      h.opacity = Qt.binding(function() { return Math.min(1, k.morph * 1.6) * (s.on ? Math.max(0, Math.min(1, (s.gq - 0.92) / 0.08)) : 1) })
      h.layer.effect = ink
      h.layer.enabled = Qt.binding(function() { return s.on && s.st.paper })
    }
    if (owner && owner.popFused !== undefined) owner.popFused = Qt.binding(function() { return s.on })
    place()
    run()
  }
}
