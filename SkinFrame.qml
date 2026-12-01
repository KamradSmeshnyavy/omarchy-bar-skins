import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

// Подложка бара по форме скина. Растянута на всё окно бара; `body` — видимая
// часть, в неё Bar.qml кладёт секции модулей, `hitArea` — маска ввода.
//
//   full       сток: полоса во всю сторону экрана
//   floating   полоса с отступом от краёв, скругление и рамка из скина
//   pill       floating с радиусом в полвысоты
//   islands    без общей подложки — острова рисует SkinIsland под каждой секцией
//   notch      «чёлка» у края: скруглены только углы, обращённые к экрану
//   underline  фон из скина (обычно прозрачный) + линия по внутреннему краю
//   hug        полоса во всю ширину + вогнутые углы под ней (end-4 «Hug»)
//   frame      полоса во всю сторону; рамку по остальным краям рисует ScreenBorder.qml
//
// autoHide: бар уезжает за край, в окне остаётся полоска hitArea в пару
// пикселей; наведение на неё (или открытая панель) выдвигает бар обратно.
//
// compact (решает Bar.qml для своего монитора): своя форма, высота и альфа.
// Виджеты остаются прежнего размера и центрируются в более тонкой подложке.
Item {
  id: frame

  required property var skin
  required property int barSize
  required property string position
  // Стоковый режим transparent (двойной клик по центру бара): фон прячем,
  // рамка и линия остаются.
  property bool transparent: false
  // Bar.qml держит true, пока бар под курсором или открыта его панель.
  property bool engaged: false
  property bool compact: false

  readonly property bool vertical: position === "left" || position === "right"

  // ── Действующие значения (обычные или compact) ────────────────────────
  // frame: compact не меняет толщину — рамка (другое окно) рисуется по полной.
  readonly property string shape: compact && skin.compactShape !== "same" && !skin.framed ? skin.compactShape : skin.shape
  readonly property int thickness: compact && skin.compactHeight > 0 && !skin.framed ? Math.min(skin.compactHeight, barSize) : barSize
  readonly property int gap: skin.gapFor(shape)
  readonly property int margin: skin.marginFor(shape)
  readonly property real widthFraction: skin.widthFor(shape)
  readonly property int hugRadius: skin.hugRadiusFor(shape)
  readonly property color fill: compact && skin.compactAlpha >= 0
    ? skin.withAlpha(skin.backgroundColor, skin.compactAlpha) : skin.backgroundColor
  readonly property color fill2: skin.withAlpha(skin.gradientColor, fill.a)

  // место под тень у отдельных от края форм: мягкая тень / свечение — 10 px, жёсткая — её сдвиг + 2
  readonly property int hardPad: skin.hardShadow > 0 ? skin.hardShadow + 2 : 0
  readonly property int shadowPad: shape !== "full" && shape !== "hug" && shape !== "frame" ? Math.max((skin.shadow || skin.glow) ? 10 : 0, hardPad) : 0
  // Толщина окна: обычная геометрия (чтобы compact не менял размер поверхности),
  // а с compactReserve = shrink — по текущей.
  readonly property int normalExtent: barSize + skin.gap + Math.max(skin.shape !== "full" && skin.shape !== "hug" && skin.shape !== "frame" ? Math.max((skin.shadow || skin.glow) ? 10 : 0, hardPad) : 0, skin.hugRadius)
  readonly property int currentExtent: thickness + gap + Math.max(shadowPad, hugRadius)
  readonly property int extent: compact && skin.compactShrink ? currentExtent : Math.max(normalExtent, currentExtent)
  // Сколько места бар резервирует у Hyprland: без тени и углов; авто-скрытие — ничего.
  readonly property int reserved: skin.autoHide && !skin.framed ? 0
    : (compact && skin.compactShrink ? thickness + gap : barSize + skin.gap)

  readonly property alias body: bodyItem
  readonly property alias hitArea: hitItem
  readonly property real radius: skin.radiusFor(thickness, shape)

  // Задержка перед уездом, чтобы бар не дёргался на краю.
  property bool revealed: true
  onEngagedChanged: if (engaged) { hideTimer.stop(); revealed = true } else hideTimer.restart()
  Connections {
    target: frame.skin
    function onAutoHideChanged() { frame.revealed = !frame.skin.autoHide || frame.engaged }
  }
  Component.onCompleted: revealed = !skin.autoHide || engaged
  Timer {
    id: hideTimer
    interval: 450
    onTriggered: frame.revealed = !frame.skin.autoHide || frame.engaged
  }
  // frame не прячется: рамка вокруг экрана держится за полосу бара.
  readonly property bool hidden: skin.autoHide && !skin.framed && !revealed
  // Насколько бар уехал за край (0 — на месте).
  property real slide: hidden ? thickness + gap + 2 : 0
  Behavior on slide { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

  Item {
    id: bodyItem

    readonly property real span: frame.vertical ? frame.height - 2 * frame.margin : frame.width - 2 * frame.margin
    readonly property real length: Math.round(span * frame.widthFraction)
    // Расстояние от края экрана до подложки.
    readonly property real inset: frame.gap - frame.slide

    x: frame.vertical
      ? (frame.position === "left" ? inset : frame.width - inset - frame.thickness)
      : Math.round((frame.width - length) / 2)
    y: frame.vertical
      ? Math.round((frame.height - length) / 2)
      : (frame.position === "top" ? inset : frame.height - inset - frame.thickness)
    width: frame.vertical ? frame.thickness : length
    height: frame.vertical ? length : frame.thickness

    Behavior on width { enabled: !frame.vertical; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    Behavior on height { enabled: !frame.vertical; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
  }

  // Маска ввода: сам бар, а у спрятанного — полоска у края экрана.
  Item {
    id: hitItem
    readonly property int strip: 3
    x: !frame.hidden ? bodyItem.x : (frame.vertical && frame.position === "right" ? frame.width - strip : 0)
    y: !frame.hidden ? bodyItem.y : (!frame.vertical && frame.position === "bottom" ? frame.height - strip : 0)
    width: !frame.hidden ? bodyItem.width : (frame.vertical ? strip : frame.width)
    height: !frame.hidden ? bodyItem.height : (frame.vertical ? frame.height : strip)
  }

  readonly property bool drawsPlate: shape !== "islands" && shape !== "notches"
  readonly property bool notch: shape === "notch"

  // Чёлка: прямоугольник уходит за край экрана на радиус, окно его обрезает,
  // и скруглёнными остаются только углы со стороны экрана.
  clip: notch || skin.autoHide

  // vitreus: стекло Vitreus под полосой бара (остров, полоса без рамки). У рамки стекло — в ScreenBorder одним куском.
  LiquidGlass {
    visible: frame.skin.vitreus && plate.visible && !frame.transparent && !frame.skin.framed
    active: visible
    x: plate.x
    y: plate.y
    width: plate.width
    height: plate.height
    radius: plate.radius
    layerNamespace: "omarchy-bar"
    belowWindows: true
    tintColor: Qt.rgba(frame.fill.r, frame.fill.g, frame.fill.b, 1)
  }

  // hardShadow: плашка цвета рамки, сдвинутая вниз-вправо, под подложкой (брутализм).
  Rectangle {
    visible: frame.skin.hardShadow > 0 && plate.visible && !frame.transparent
    x: plate.x + frame.skin.hardShadow
    y: plate.y + frame.skin.hardShadow
    width: plate.width
    height: plate.height
    radius: plate.radius
    color: Qt.rgba(frame.skin.hardShadowColor.r, frame.skin.hardShadowColor.g, frame.skin.hardShadowColor.b, 1)
  }

  Rectangle {
    id: plate

    visible: frame.drawsPlate
    x: bodyItem.x
    width: bodyItem.width
    y: frame.notch && frame.position === "top" ? bodyItem.y - frame.radius : bodyItem.y
    height: bodyItem.height + (frame.notch ? frame.radius : 0)
    radius: frame.radius
    // vitreus: подложку рисует стекло — у рамки окно рамки (ScreenBorder), у острова — vitreusPlate ниже
    color: frame.transparent || frame.skin.vitreus || frame.shape === "underline" && frame.fill.a === 0 ? "transparent" : frame.fill
    border.width: frame.shape === "underline" || frame.shape === "hug" || frame.shape === "frame" ? 0 : frame.skin.borderWidth
    border.color: frame.skin.borderColor

    gradient: frame.skin.candy && !frame.transparent ? candyGradient : frame.skin.hasGradient && !frame.transparent ? plateGradient : null

    Gradient {
      id: candyGradient
      orientation: frame.vertical ? Gradient.Vertical : Gradient.Horizontal
      GradientStop { position: 0; color: "#ffb3dc" }
      GradientStop { position: 0.38; color: "#cfc4ff" }
      GradientStop { position: 0.68; color: "#aab4ff" }
      GradientStop { position: 1; color: "#ffd0ea" }
    }

    Gradient {
      id: plateGradient
      orientation: frame.vertical ? Gradient.Vertical : Gradient.Horizontal
      GradientStop { position: 0; color: frame.fill }
      GradientStop { position: 1; color: frame.fill2 }
    }

    layer.enabled: frame.shadowPad > 0 && !frame.transparent && !frame.skin.vitreus
    layer.effect: MultiEffect {
      shadowEnabled: true
      // glow: мягкий ореол цвета рамки вокруг всей подложки, без сдвига.
      shadowColor: frame.skin.glow ? frame.skin.borderColor : "#000000"
      shadowOpacity: frame.skin.glow ? 0.9 : 0.45
      shadowBlur: frame.skin.glow ? 1.0 : 0.6
      shadowVerticalOffset: frame.skin.glow ? 0 : (frame.position === "bottom" ? -2 : 2)
    }

    Behavior on color { ColorAnimation { duration: 280; easing.type: Easing.InOutCubic } }
  }

  // bevel: ретро-кант по 2 px — светлый сверху и слева, тёмный снизу и справа.
  Item {
    visible: frame.skin.bevel && plate.visible && !frame.transparent
    x: plate.x
    y: plate.y
    width: plate.width
    height: plate.height
    readonly property color hi: Qt.lighter(frame.fill, 1.9)
    readonly property color lo: Qt.darker(frame.fill, 2.2)
    Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 2; color: parent.hi }
    Rectangle { anchors { left: parent.left; top: parent.top; bottom: parent.bottom } width: 2; color: parent.hi }
    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 2; color: parent.lo }
    Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 2; color: parent.lo }
  }

  // liquid: жидкое стекло (по мотивам Vitreus) поверх прозрачной подложки под блюром Hyprland —
  // свет падает сверху-слева: мягкий блик на «верхней» половине (у вертикального бара — левой),
  // яркая кромка с той же стороны, второй, внутренний ободок и слабая подсветка акцентом с другой стороны.
  Item {
    id: liquidLayer
    visible: frame.skin.liquid && !frame.skin.vitreus && plate.visible && !frame.transparent
    x: plate.x
    y: plate.y
    width: plate.width
    height: plate.height
    readonly property real r: plate.radius
    readonly property color accent: Commons.Color.accent

    Rectangle {   // блик: градиент от освещённой стороны
      anchors.fill: parent
      radius: liquidLayer.r
      gradient: Gradient {
        orientation: frame.vertical ? Gradient.Horizontal : Gradient.Vertical
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.22) }
        GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.05) }
        GradientStop { position: 0.55; color: Qt.rgba(1, 1, 1, 0.0) }
        GradientStop { position: 1.0; color: Qt.rgba(liquidLayer.accent.r, liquidLayer.accent.g, liquidLayer.accent.b, 0.16) }
      }
    }
    Rectangle {   // внешний ободок
      anchors.fill: parent
      radius: liquidLayer.r
      color: "transparent"
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.22)
    }
    Rectangle {   // внутренний ободок — даёт стеклу толщину
      anchors { fill: parent; margins: 2 }
      radius: Math.max(0, liquidLayer.r - 2)
      color: "transparent"
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, 0.07)
    }
    Rectangle {   // яркая кромка с освещённой стороны, гаснет к дальнему концу
      x: frame.vertical ? 0.5 : liquidLayer.r * 0.7
      y: frame.vertical ? liquidLayer.r * 0.7 : 0.5
      width: frame.vertical ? 1.5 : parent.width - liquidLayer.r * 1.4
      height: frame.vertical ? parent.height - liquidLayer.r * 1.4 : 1.5
      gradient: Gradient {
        orientation: frame.vertical ? Gradient.Vertical : Gradient.Horizontal
        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.0) }
        GradientStop { position: 0.12; color: Qt.rgba(1, 1, 1, 0.85) }
        GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.30) }
        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.05) }
      }
    }
  }

  // texture: тайл бумаги / ткани поверх подложки, обрезанный по её скруглению.
  // Светлая подложка — сам файл, тёмная — <имя>-dark.png рядом (тёмные / светлые чернила).
  FileView {
    id: themeGen
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.generation"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }
  Item {
    id: textureLayer
    visible: frame.skin.texture !== "" && plate.visible && !frame.transparent && grainImage.status === Image.Ready
    x: plate.x
    y: plate.y
    width: plate.width
    height: plate.height
    readonly property bool dark: 0.299 * frame.fill.r + 0.587 * frame.fill.g + 0.114 * frame.fill.b < 0.45

    Image {
      id: grainImage
      anchors.fill: parent
      visible: false
      // ?g=<поколение темы>: тайл из текущей темы (…/current/theme/…) лежит по одному пути — без этого QML
      // показал бы прежний из кэша после смены темы (райс AngelOS: свой камень у каждого круга Ада)
      source: frame.skin.texture === "" ? ""
        : "file://" + (textureLayer.dark ? frame.skin.texture.replace(/\.png$/, "-dark.png") : frame.skin.texture)
          + (frame.skin.texture.indexOf("/current/theme/") !== -1 ? "?g=" + String(themeGen.text()).trim() : "")
      fillMode: Image.Tile
      horizontalAlignment: Image.AlignLeft
      verticalAlignment: Image.AlignTop
      smooth: false
      asynchronous: true
    }
    Rectangle {
      id: grainMask
      anchors.fill: parent
      radius: plate.radius
      visible: false
      layer.enabled: true
    }
    MultiEffect {
      anchors.fill: parent
      source: grainImage
      opacity: frame.skin.textureAlpha
      maskEnabled: true
      maskSource: grainMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }
  }

  // hug: вогнутые углы под полосой у левого и правого края экрана.
  Repeater {
    model: frame.shape === "hug" && !frame.vertical && !frame.transparent ? 2 : 0
    delegate: Shape {
      id: corner
      required property int index
      readonly property int r: frame.hugRadius
      width: r
      height: r
      x: index === 0 ? bodyItem.x : bodyItem.x + bodyItem.width - r
      y: frame.position === "top" ? bodyItem.y + bodyItem.height : bodyItem.y - r
      preferredRendererType: Shape.CurveRenderer
      // Левый верхний угол; остальные — отражения.
      transform: Scale {
        origin.x: corner.r / 2
        origin.y: corner.r / 2
        xScale: corner.index === 0 ? 1 : -1
        yScale: frame.position === "top" ? 1 : -1
      }
      ShapePath {
        fillColor: corner.index === 0 || !frame.skin.hasGradient ? frame.fill : frame.fill2
        strokeWidth: -1
        startX: 0
        startY: 0
        PathLine { x: corner.r; y: 0 }
        PathArc { x: 0; y: corner.r; radiusX: corner.r; radiusY: corner.r; direction: PathArc.Counterclockwise }
        PathLine { x: 0; y: 0 }
      }
    }
  }

  // underline: линия по краю бара, обращённому к рабочему столу.
  Rectangle {
    visible: frame.shape === "underline"
    readonly property int thickness: Math.max(2, frame.skin.borderWidth)
    x: bodyItem.x
    width: bodyItem.width
    height: thickness
    y: frame.position === "bottom" ? bodyItem.y : bodyItem.y + bodyItem.height - thickness
    color: frame.skin.borderColor
  }
}
