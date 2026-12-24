import QtQuick
import qs.Commons as Commons
import "dotmatrix" as DotMatrix
import "modules" as Mods

// Облик всплывающих окон модулей (звук, сеть, меню трея…) в стиле райса: окно растёт из бара, острова или самого
// модуля одним контуром с ним. Рисует PopShape.qml, надевают PopSkin.qml (KeyboardPanel) и Bar.attachPopupTab (меню).
//   host   — из чего растёт: bar — весь бар (сплошной или парящий), island — остров секции, slot — модуль;
//   thick  — у slot: толщина подложки модуля поперёк бара;
//   kind   — углы: soft — дуга, sq — прямые, px — лесенка;  r, j — скругление окна и стыка;  gap — зазор-шейка;
//   fill, fill2 — заливка (fill2 — градиент от бара в глубь);  line, bw, dots — контур;
//   head   — полоса заголовка у бара { h, bg, fg, font, size, inset — отступ, up — всегда сверху,
  //          tile — плитка Bruteon цветом модуля };  tag — подпись, врезанная в дальнюю кромку;
//   ticks, bevel, tape, under, frame2, shadow — засечки, фаска Win98, скотч, черта акцентом, внутренняя рамка, жёсткая тень;
//   steps  — сколько рывков в анимации (0 — плавно);  paper — содержимое перекрашивается под бумагу (popink.frag).
// Без райса или у простого стиля всё берётся из скина бара. Vitreus и caelestia сливают окна сами.
QtObject {
  id: pl

  required property var bar
  readonly property var skin: bar.skin
  readonly property string rice: bar.riceLook.rice
  readonly property bool on: rice !== "vitreus" && rice !== "caelestia" && !bar.riceLook.liquid && !skin.vitreus && !skin.liquid
    && skin.value("mergePopups") !== false && st.ok

  property Mods.QuestPal quest: Mods.QuestPal {}
  property Mods.RoomPal room: Mods.RoomPal {}
  property Mods.HhPal hh: Mods.HhPal {}
  property Mods.FxPal fx: Mods.FxPal {}
  property Mods.HxPal hx: Mods.HxPal {}
  property Mods.SurfPal surf: Mods.SurfPal {}

  readonly property color bg: Commons.Color.background
  readonly property color fg: Commons.Color.foreground
  readonly property color accent: Commons.Color.accent
  // ручка окна: по бумаге и по пастельной шапке — тёмная; у шапки-плитки — на ней самой, а не на её кромке
  readonly property bool tile: !!st.head && st.head.tile === true
  function grip(k) { return solid(on && st.paper ? room.paperink : on && tile ? st.head.fg : Commons.Color.foreground, k) }
  function solid(c, a) { return Qt.rgba(c.r, c.g, c.b, a === undefined ? 1 : a) }
  function mix(x, y, k) { return Qt.rgba(x.r + (y.r - x.r) * k, x.g + (y.g - x.g) * k, x.b + (y.b - x.b) * k, 1) }

  // из скина бара: чем он нарисован, тем и окно
  readonly property var base: {
    var s = String(skin.shape), isle = s === "islands" || s === "notches", bare = skin.backgroundColor.a < 0.2 || bar.transparent
    var r = Math.min(20, s === "full" || s === "underline" ? Commons.Style.cornerRadius : skin.framed ? Math.min(16, skin.frameRadius) : skin.radiusFor(bar.barSize, s))
    return {
      ok: !bare, host: isle ? "island" : "bar", thick: 0, kind: r > 0 ? "soft" : "sq", r: r, j: r > 0 ? Math.max(8, Math.min(16, r)) : 0,
      gap: isle ? 9 : 0, fill: solid(skin.backgroundColor, Math.max(0.94, skin.backgroundColor.a)), fill2: null,
      line: skin.borderColor, bw: skin.borderWidth, dots: false, head: null, tag: false, ticks: false, bevel: false, tape: false,
      under: false, frame2: null, ink: null, steps: 0, paper: false,
      shadow: skin.hardShadow > 0 ? { d: skin.hardShadow, color: skin.hardShadowColor } : null
    }
  }
  readonly property var own: {
    switch (rice) {
    case "quest": return { ok: true, host: "slot", thick: bar.barSize - 6, kind: "px", r: 9, j: 6, gap: 9, fill: quest.w2, fill2: quest.w1,
      line: quest.frame, bw: 3, frame2: quest.frame2, ink: quest.ink, steps: 6 }
    case "handheld": return { kind: "sq", r: 0, j: 0, fill: hh.bg, line: hh.ink, bw: 3, steps: 5,
      head: { h: 20, bg: skin.backgroundColor, fg: hh.bg, font: hh.title, size: 8 } }
    case "fantasy": return { kind: "sq", r: 0, j: 0, fill: fx.bg, line: fx.accent, bw: 2, steps: 6,
      head: { h: 18, bg: skin.backgroundColor, fg: fx.onAccent, font: fx.title, size: 8 } }
    case "room": return { kind: "sq", r: 0, j: 0, gap: 4, fill: room.paper, line: solid(room.ink, 0.25), bw: 1, tape: true, paper: true, steps: 6,
      shadow: { d: 5, color: solid(room.ink, 0.35) } }
    case "hex": return { kind: "sq", r: 0, j: 0, fill: solid(skin.backgroundColor), line: hx.accent, bw: 1, tag: true, steps: 8 }
    case "crt": return { kind: "sq", r: 0, j: 0, fill: solid(bg), tag: true, steps: 8 }
    case "unit3": return { kind: "sq", r: 0, j: 0, fill: solid(bg, 0.97), ticks: true }
    case "yami": return { kind: "sq", r: 0, j: 0, fill: solid(bg) }
    case "wired": return { kind: "sq", r: 0, j: 0, fill: solid(bg, 0.96), bw: 0 }
    case "angelos": return { kind: "sq", r: 0, j: 0, fill: solid(bg), line: mix(bg, fg, 0.75), bw: 1, bevel: true, steps: 5,
      head: { h: 20, bg: accent, fg: mix(accent, "#ffffff", 0.95), font: skin.font, size: 12, inset: 3, up: true } }
    case "surface": return { ok: true, host: "slot", thick: Math.min(34, bar.barSize - 6), kind: "soft", r: 18, j: 12, gap: 9, fill: solid(surf.card), bw: 0 }
    case "dotmatrix": return { kind: "soft", r: 16, j: 14, fill: DotMatrix.Palette.bg, line: mix(DotMatrix.Palette.bg, DotMatrix.Palette.fg, 0.6), bw: Math.max(1, skin.borderWidth), dots: true }
    case "bruteon": return { r: 10, j: 8, gap: 10,
      head: { h: 26, fg: "#161110", font: Commons.Style.font.family, size: 12, inset: 8, tile: true } }
    case "mono": return { ok: true, host: "slot", thick: 22, kind: "soft", r: 6, j: 6, gap: 8, fill: solid(bg), bw: 0 }
    case "modern": return { ok: true, host: "slot", thick: bar.barSize, kind: "soft", r: 10, j: 8, gap: 8, fill: solid(bg, 0.96), line: solid(fg, 0.14), bw: 1 }
    case "space": return { r: 0, j: 0, kind: "sq", gap: 9, fill: solid(bg, 0.96), under: true, steps: 0 }
    case "glyph": return { r: 20, j: 16, kind: "soft" }
    }
    return {}
  }
  readonly property var st: Object.assign({}, base, own)

  // Bruteon: шапка окна — та же пастельная плитка, что у модуля (цвет по его id, как в RiceDress.brute)
  function pastel(key) {
    var h = 0, s = String(key || ""), p = ["#ffb77a", "#c5e1a5", "#dcc4ec", "#ffcbd5", "#ffb3a1", "#fbf5f1"]
    for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0
    return p[h % p.length]
  }

  // Имя окна для полосы заголовка: по id модуля
  readonly property bool ru: Qt.locale().name.indexOf("ru") === 0
  readonly property var names: ({
    audio: ["Звук", "Sound"], network: ["Сеть", "Network"], bluetooth: ["Bluetooth", "Bluetooth"], power: ["Питание", "Power"],
    battery: ["Батарея", "Battery"], monitor: ["Экран", "Display"], clock: ["Календарь", "Calendar"], weather: ["Погода", "Weather"],
    tray: ["Трей", "Tray"], agents: ["Агенты", "Agents"], tailscale: ["Tailscale", "Tailscale"], microphone: ["Микрофон", "Microphone"]
  })
  function title(key) {
    var k = String(key || "").split(".").pop().toLowerCase()
    for (var w in names) if (k.indexOf(w) !== -1) return names[w][ru ? 0 : 1]
    return k.replace(/[-_]/g, " ")
  }
}
