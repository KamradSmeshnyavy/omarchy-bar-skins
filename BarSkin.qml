import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "dotmatrix" as DotMatrix

// Внешний вид бара из ~/.config/omarchy/bar-skin.json. Файл пишет Customizer
// (customizer.sh bar-skins / bar-tweaks); FileView следит за ним, поэтому скин
// применяется на лету, без `omarchy restart shell`. Нет файла — стоковый вид.
//
// Цвет в скине — роль или "#rrggbb":
//   bar          стоковый цвет бара из shell.toml [bar]
//   background foreground accent muted urgent   роли Commons.Color
//   любой ключ colors.toml текущей темы (red, cyan, lighter_background, …)
// Роли перекрашиваются вместе с темой.
QtObject {
  id: root

  property bool vertical: false
  property string position: "top"

  readonly property string home: Quickshell.env("HOME")
  readonly property string path: home + "/.config/omarchy/bar-skin.json"

  readonly property var defaults: ({
    shape: "full",          // full floating pill islands notches notch underline hug frame
    height: 0,              // 0 = Style.bar.size*
    gap: 0,                 // отступ от края экрана (floating/pill/islands/notch)
    margin: 0,              // отступ слева/справа
    width: 1.0,             // доля ширины экрана (pill/notch/floating)
    radius: 0,
    frameWidth: 8,          // frame: толщина рамки по остальным краям экрана
    padding: -1,            // отступ модулей от краёв подложки; -1 = сток
    islandGap: 0,           // islands: доп. отступ острова вокруг секции
    background: "bar",
    backgroundAlpha: -1,    // -1 = альфа из shell.toml [bar]
    gradient: "",           // второй цвет горизонтального градиента
    gradientAlpha: -1,      // альфа второго цвета; -1 = как у фона
    gradientVertical: false, // градиент сверху вниз (Space: фон 0.72 → 0.42)
    candy: false,
    glassTint: -1,          // стеклянная рамка (vitreus): сколько цвета фона в стекле, −1 — как в glass.json (Cyber — 0.86)
    hairline: "",           // волосяная линия по внутренней кромке рамки (роль или #hex; Cyber — accent)
    hud: false,             // HUD-скобки на внутренних углах рамки со свечением (Cyber у Vitreus)           // «конфетный пластик» UwU у Vitreus: пастельный градиент через весь экран (розовый → сиреневый → голубой)
    brackets: 0,            // islands: уголки-скобки на углах острова, px (Space — 7); 0 = нет
    bracketAlpha: 0.9,      // альфа уголков (цвет — border)
    border: "accent",
    borderWidth: 0,
    borderAlpha: 1.0,
    text: "bar",
    active: "bar",
    shadow: false,
    glow: false,            // свечение цветом рамки вместо тени
    autoHide: false,        // прятать за край, показывать по наведению
    moduleStyle: "plain",   // plain pills hover — подложка у каждого модуля
    riceModules: true,      // чужие модули (стоковые, плагины, общие свои) надевают облик райса — RiceLook.qml, RiceDress.qml
    moduleBackground: "foreground",
    moduleAlpha: 0.08,
    spacing: 0,             // зазор между модулями
    // compact: бар сжимается, когда на workspace одно окно / полноэкранное / всегда.
    compact: "off",         // off single fullscreen always
    compactHeight: 22,      // 0 = высота не меняется
    compactModules: "essentials", // all essentials center minimal — что остаётся видно
    compactShape: "full",   // same full floating pill notch underline hug
    compactAlpha: -1,       // альфа фона в compact; -1 = как обычно
    compactReserve: "keep", // keep — место под баром прежнее (окна не дёргаются); shrink — ужимается
    compactExpandOnHover: true,
    font: "",
    texture: "",            // PNG-тайл поверх подложки (~ раскрывается); на тёмном фоне — <имя>-dark.png
    textureAlpha: 0.9,
    hardShadow: 0,          // жёсткая тень без размытия: сдвиг в px (брутализм), цвет — border
    bevel: false,           // ретро-кант: светлый сверху-слева, тёмный снизу-справа
    liquid: false,          // жидкое стекло: блик вдоль бара, двойной светлый ободок, подсветка акцентом
    vitreus: false,         // настоящее стекло Vitreus (LiquidGlass: преломление обоев); рамка — одним куском с полосой,
                            // вырезы вливаются в край экрана вогнутыми изгибами
    frameEmptyOnly: false,  // frame: рамка (верх и бока) видна только на пустом столе, место под неё не держится (surface)
    tabs: false             // frame: язычки посередине верхней и нижней кромок (наведение — вырастает; лаунчер / Prefs)
  })

  property var raw: ({})
  property var palette: ({})

  function value(key) {
    var v = raw[key]
    return v === undefined || v === null ? defaults[key] : v
  }
  function num(key) {
    var n = Number(value(key))
    return isFinite(n) ? n : Number(defaults[key])
  }

  readonly property string requestedShape: String(value("shape"))
  // Вертикальный бар умеет только полосу, floating и рамку.
  function normalizeShape(s) {
    s = String(s)
    if (["full", "floating", "pill", "islands", "notches", "notch", "underline", "hug", "frame"].indexOf(s) === -1) s = "full"
    if (vertical && s === "hug") s = "full"
    if (vertical && s !== "full" && s !== "frame") s = "floating"
    return s
  }
  readonly property string shape: normalizeShape(requestedShape)

  // Геометрия для произвольной формы: compact может подменить форму у одного окна.
  function gapFor(s) { return s === "full" || s === "underline" || s === "notch" || s === "notches" || s === "hug" || s === "frame" ? 0 : Math.max(0, Math.round(num("gap"))) }
  function marginFor(s) { return s === "full" || s === "underline" || s === "hug" || s === "frame" ? 0 : Math.max(0, Math.round(num("margin"))) }
  function widthFor(s) { return s === "pill" || s === "notch" || s === "floating" ? Math.max(0.2, Math.min(1, num("width"))) : 1 }
  function hugRadiusFor(s) { return s === "hug" ? Math.max(8, Math.round(num("radius"))) : 0 }

  readonly property bool detached: shape === "floating" || shape === "pill" || shape === "islands" || shape === "notches"
  // islands и notches — без общей подложки, у каждой секции свой остров (notches — свисает с края экрана).
  function islandShape(s) { return s === "islands" || s === "notches" }
  readonly property int gap: gapFor(shape)
  readonly property int margin: marginFor(shape)
  readonly property real widthFraction: widthFor(shape)
  readonly property int height: Math.max(0, Math.round(num("height")))
  readonly property int padding: Math.round(num("padding"))
  readonly property int islandGap: Math.max(0, Math.round(num("islandGap")))
  readonly property int borderWidth: Math.max(0, Math.round(num("borderWidth")))
  readonly property bool shadow: value("shadow") === true && shadeMode === "style"
  readonly property bool glow: value("glow") === true
  readonly property bool autoHide: value("autoHide") === true
  readonly property string moduleStyle: ["pills", "hover"].indexOf(String(value("moduleStyle"))) !== -1 ? String(value("moduleStyle")) : "plain"
  readonly property int spacing: Math.max(0, Math.round(num("spacing")))

  // empty — на пустом столе (вместе с compactModules "taskbar" бар становится доком, модуль Taskbar).
  readonly property string compactMode: ["single", "fullscreen", "always", "empty"].indexOf(String(value("compact"))) !== -1 ? String(value("compact")) : "off"
  readonly property int compactHeight: Math.max(0, Math.round(num("compactHeight")))
  readonly property string compactModules: ["all", "essentials", "center", "minimal", "taskbar", "surface"].indexOf(String(value("compactModules"))) !== -1 ? String(value("compactModules")) : "essentials"
  readonly property string compactShape: String(value("compactShape")) === "same" ? "same" : normalizeShape(value("compactShape"))
  readonly property real compactAlpha: num("compactAlpha")
  readonly property bool compactShrink: String(value("compactReserve")) === "shrink"
  readonly property bool compactExpandOnHover: value("compactExpandOnHover") !== false

  // Виджеты, которые compact «essentials» оставляет.
  readonly property var compactEssentials: ["kamradsmeshnyavy.menu", "omarchy.menu", "omarchy.workspaces", "omarchy.clock",
    "omarchy.network", "omarchy.audio", "omarchy.power", "omarchy.battery"]
  function compactHides(name, region) {
    if (compactModules === "all") return false
    if (compactModules === "center") return region !== "center"
    if (compactModules === "minimal") return name !== "omarchy.workspaces" && name !== "omarchy.clock"
    if (compactModules === "taskbar") return name !== "taskbar"
    // surface: в режиме дока — сам док и батарея
    if (compactModules === "surface") return ["surf-dock", "surf-battery"].indexOf(name) === -1
    return compactEssentials.indexOf(name) === -1
  }
  // hug: вогнутые углы под баром, радиус из radius (минимум 8, иначе их не видно).
  readonly property int hugRadius: hugRadiusFor(shape)
  // frame: рамка по краям экрана (ScreenBorder.qml), внутренние углы скруглены radius (минимум 8).
  readonly property bool framed: shape === "frame"
  readonly property int frameWidth: Math.max(1, Math.round(num("frameWidth")))
  readonly property int frameRadius: Math.max(8, Math.round(num("radius")))
  readonly property bool frameEmptyOnly: value("frameEmptyOnly") === true
  // font — семейство или список через запятую: берётся первое установленное (ни одного — первое из списка)
  readonly property string font: {
    var l = String(value("font") || "").split(",").map(function(f) { return f.trim() })
    if (l.length < 2) return l[0]
    var have = Qt.fontFamilies()
    return l.find(function(f) { return have.indexOf(f) !== -1 }) || l[0]
  }
  readonly property string texture: String(value("texture") || "").replace(/^~\//, home + "/")
  readonly property real textureAlpha: Math.max(0, Math.min(1, num("textureAlpha")))
  // Общая тень панелей (Customizer → Виджеты → Тени, ~/.config/omarchy/panel-shadow.json) сильнее скина:
  // hard — жёсткая тень своим смещением и цветом, off — без тени (и без мягкой), style — как в скине.
  property var shade: ({})
  readonly property string shadeMode: ["hard", "off"].indexOf(String(shade.panelShadow)) !== -1 ? String(shade.panelShadow) : "style"
  readonly property int hardShadow: shadeMode === "hard" ? Math.max(1, Math.min(24, Math.round(Number(shade.panelShadowOffset) || 6)))
    : shadeMode === "off" ? 0 : Math.max(0, Math.round(num("hardShadow")))
  readonly property color hardShadowColor: shadeMode === "hard" && shade.panelShadowColor ? resolve(shade.panelShadowColor, borderColor) : borderColor
  readonly property bool bevel: value("bevel") === true
  readonly property bool liquid: value("liquid") === true
  readonly property bool vitreus: value("vitreus") === true
  // bareCenter: под центральной секцией острова нет — модуль рисует себя сам (Bruteon: его «динамический остров»)
  readonly property bool bareCenter: value("bareCenter") === true

  function radiusFor(h, s) {
    if (s === undefined) s = shape
    if (s === "pill") return h / 2
    if (s === "hug" || s === "full" || s === "frame") return 0
    return Math.max(0, Math.min(num("radius"), h / 2))
  }

  function resolve(spec, fallback) {
    var s = String(spec === undefined || spec === null ? "" : spec).trim()
    if (s === "" || s === "bar") return fallback
    if (s.charAt(0) === "#") return Qt.color(s)
    if (s === "background") return Commons.Color.background
    if (s === "foreground") return Commons.Color.foreground
    if (s === "accent") return Commons.Color.accent
    if (s === "muted") return Commons.Color.muted
    if (s === "urgent") return Commons.Color.urgent
    // dotmatrix.bg / dotmatrix.fg / dotmatrix.line / dotmatrix.signal … — dotmatrix/Palette.qml (тема или монохром).
    if (s.indexOf("dotmatrix.") === 0 && DotMatrix.Palette[s.slice("dotmatrix.".length)] !== undefined) return DotMatrix.Palette[s.slice("dotmatrix.".length)]
    if (palette[s]) return Qt.color(palette[s])
    return fallback
  }

  function withAlpha(c, a) {
    return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, a)))
  }

  readonly property color textColor: resolve(value("text"), Commons.Color.bar.text)
  readonly property bool hasCustomText: String(value("text") || "bar") !== "bar"
  readonly property color activeColor: resolve(value("active"), Commons.Color.bar.active)
  readonly property color backgroundColor: {
    var c = resolve(value("background"), Commons.Color.bar.background)
    var a = num("backgroundAlpha")
    return a < 0 ? c : withAlpha(c, a)
  }
  readonly property bool hasGradient: String(value("gradient") || "") !== ""
  readonly property color gradientColor: {
    var c = resolve(value("gradient"), backgroundColor)
    var a = num("gradientAlpha")
    return withAlpha(c, a < 0 ? backgroundColor.a : a)
  }
  readonly property bool gradientVertical: value("gradientVertical") === true
  readonly property bool candy: value("candy") === true
  readonly property real glassTint: num("glassTint")
  readonly property bool hasHairline: String(value("hairline") || "") !== ""
  readonly property color hairlineColor: resolve(value("hairline"), Commons.Color.accent)
  readonly property bool hud: value("hud") === true
  // стопы его градиента (pages/bar_glass.plm: #ffb3dc, #cfc4ff 38 %, #aab4ff 68 %, #ffd0ea)
  readonly property var candyStops: [[0, "#ffb3dc"], [0.38, "#cfc4ff"], [0.68, "#aab4ff"], [1, "#ffd0ea"]]
  readonly property int brackets: Math.max(0, Math.round(num("brackets")))
  readonly property color bracketColor: withAlpha(resolve(value("border"), Commons.Color.accent), num("bracketAlpha"))
  readonly property color borderColor: withAlpha(resolve(value("border"), Commons.Color.accent), num("borderAlpha"))
  readonly property color moduleColor: withAlpha(resolve(value("moduleBackground"), Commons.Color.foreground), num("moduleAlpha"))

  function parseSkin(text) {
    try {
      var parsed = JSON.parse(String(text || "{}"))
      raw = parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : {}
    } catch (e) {
      console.warn("bar-skin.json: " + e)
    }
  }

  function parsePalette(text) {
    var out = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^\s*([A-Za-z0-9_]+)\s*=\s*["'](#[0-9A-Fa-f]{6})["']/)
      if (m) out[m[1]] = m[2]
    }
    // Скин bruteon у темы не Bruteon (нет ключей bruteon_*): те же роли, что у его Theme.qml в режиме exact
    // (omarchy-themes/themed/bruteon.json.tpl) — остров цветом фона темы, текст — её текстом, контур и жёсткая тень —
    // почти чёрная обводка, как у него (тёмная тема: самый тёмный фон темы к чёрному), у светлой темы — цвет текста.
    if (!out.bruteon_base && out.background) {
      var light = /^\s*mode\s*=\s*["']light["']/m.test(String(text || ""))
      var deep = out.darker_background || out.dark_background || out.background
      var edge = light ? (out.foreground || "#161110") : Qt.darker(deep, 1.8).toString()
      out.bruteon_base = out.background
      out.bruteon_panel = out.background
      out.bruteon_container = out.dark_background || out.background
      out.bruteon_ink = out.foreground || "#e0e0e0"
      out.bruteon_line = edge
      out.bruteon_shadow = edge
    }
    palette = out
  }

  property FileView skinFile: FileView {
    path: root.path
    watchChanges: true
    printErrors: false
    onLoaded: root.parseSkin(text())
    onLoadFailed: root.raw = {}
    // text() в сигнале изменения ещё старый — перечитываем через reload().
    onFileChanged: reload()
  }

  property FileView shadeFile: FileView {
    path: root.home + "/.config/omarchy/panel-shadow.json"
    watchChanges: true
    printErrors: false
    onLoaded: { try { root.shade = JSON.parse(text() || "{}") || {} } catch (e) { root.shade = {} } }
    onLoadFailed: root.shade = {}
    onFileChanged: reload()
  }
  property FileView paletteFile: FileView {
    id: paletteFile
    path: root.home + "/.local/state/omarchy/current/theme/colors.toml"
    watchChanges: true
    printErrors: false
    onLoaded: root.parsePalette(text())
    onFileChanged: reload()
  }

  // Смена темы приходит в Color по IPC раньше, чем перезаписанный colors.toml
  // успевает дёрнуть watch, — перечитываем палитру и по этому сигналу.
  property Connections themeWatch: Connections {
    target: Commons.Color
    function onBackgroundChanged() { paletteFile.reload() }
    function onAccentChanged() { paletteFile.reload() }
  }
}
