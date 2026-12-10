import QtQuick
import Quickshell

// Модули бара Bruteon. Его части — его код (оболочка Darkkal44/Bruteon, GPL-3.0; адаптер bar/BarPart.qml в
// ~/.local/share/omarchy-bruteon/shell — один путь на все плагины, его синглтоны общие), чтобы бар оставался нашим и
// настраивался в Customizer (состав и порядок модулей, положение, высота, отступы, рамка, тень — скин bruteon).
// settings.kind:
//   power, workspaces, tasks, island, status, clock, bell — его части (BarPart.qml): клавиша питания, его столы,
//      «Tasks», «динамический остров» (раскрывается во всплывающем окне поверх бара), трей / звук / Bluetooth / Wi-Fi
//      (ПКМ по звуку — его микшер), часы (его календарь), колокольчик;
//   apps, media — свои (BruteOwn.qml: закреплённые приложения дока, плитка дашборда с песней) — у него их нет.
// Нет его кода (не запускали install.sh в omarchy-rices) — все виды рисует BruteOwn.qml, как раньше.
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property string kind: String(settings && settings.kind || "power")
  readonly property int across: bar && bar.barSize ? bar.barSize : 44
  readonly property bool above: !(bar && bar.position === "bottom")
  readonly property var his: ["power", "workspaces", "tasks", "island", "status", "clock", "bell"]
  readonly property string part: "file://" + Quickshell.env("HOME") + "/.local/share/omarchy-bruteon/shell/bar/BarPart.qml"

  implicitWidth: body.item ? body.item.implicitWidth : 0
  implicitHeight: across

  // settings приходят от бара уже после создания модуля — часть грузится по kind
  property bool fallback: false
  readonly property string want: (root.his.indexOf(root.kind) !== -1 && !root.fallback ? "his:" : "own:") + root.kind
  onWantChanged: reloadTimer.restart()
  Component.onCompleted: reloadTimer.restart()
  Timer { id: reloadTimer; interval: 0; onTriggered: body.reload() }
  Loader {
    id: body
    anchors.centerIn: parent
    property string loaded: ""
    function reload() {
      if (root.want === loaded) return
      loaded = root.want
      if (root.want.indexOf("his:") === 0)
        setSource(root.part, { kind: root.kind, above: root.above })
      else
        setSource(Qt.resolvedUrl("BruteOwn.qml"), { bar: root.bar, moduleName: root.moduleName, settings: root.settings })
    }
    onStatusChanged: if (status === Loader.Error && root.want.indexOf("his:") === 0) {
      console.warn("bar: Bruteon " + root.kind + " — нет его кода (bash install.sh в omarchy-rices), рисую свой")
      root.fallback = true
    }
  }
  Binding { target: body.item; property: "above"; value: root.above; when: !!body.item && root.want.indexOf("his:") === 0 }
  Binding { target: body.item; property: "settings"; value: root.settings; when: !!body.item && root.want.indexOf("own:") === 0 }
  Binding { target: body.item; property: "bar"; value: root.bar; when: !!body.item && root.want.indexOf("own:") === 0 }
}
