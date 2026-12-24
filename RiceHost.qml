import QtQuick
import Quickshell

// Райс со своей оболочкой целиком (caelestia: рамка, бар и панели — одно окно на экран, иначе они не сливаются).
// Код — ~/.local/share/omarchy-<райс>/shell/Bar.qml (сабмодуль omarchy-rices). Пока он загружен, наши панели бара
// убраны (Bar.qml: barHidden), а вызовы виджетов от Omarchy (summon / hide / togglePanelAt) идут в него.
// Не загрузился (нет файла, ошибка QML) — ready остаётся false, и рисуется обычный бар.
Item {
  id: host

  property var bar: null            // root из Bar.qml
  property string rice: ""
  readonly property var hosted: ["caelestia"]
  readonly property bool wanted: hosted.indexOf(rice) !== -1
  readonly property bool ready: wanted && loader.status === Loader.Ready && loader.item !== null
  readonly property bool owns: wanted && loader.status !== Loader.Error // бар за райсом, даже пока грузится
  readonly property var item: ready ? loader.item : null

  Loader {
    id: loader
    active: host.wanted
    source: host.wanted ? "file://" + Quickshell.env("HOME") + "/.local/share/omarchy-" + host.rice + "/shell/Bar.qml" : ""
    onStatusChanged: if (status === Loader.Error) console.warn("RiceHost: оболочка райса " + host.rice + " не загрузилась — обычный бар")
    onLoaded: {
      item.barConfig = Qt.binding(function() { return host.bar.barConfig })
      item.barWidgetRegistry = Qt.binding(function() { return host.bar.barWidgetRegistry })
      item.pluginRegistry = Qt.binding(function() { return host.bar.pluginRegistry })
      item.shell = Qt.binding(function() { return host.bar.shell })
      item.barHidden = Qt.binding(function() { return host.bar.barOff })
    }
  }
}
