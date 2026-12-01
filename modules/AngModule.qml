import QtQuick
import Quickshell

// Модули бара райса AngelOS (omarchy-rices/angelos — порт angelOS by MixaDoDs, MIT). Не свои: тонкая обёртка над
// его частями панели (modules/bar/parts в его оболочке), которые лежат в ~/.local/share/omarchy-angelos/shell —
// один путь на все плагины, чтобы его синглтоны (Theme, Niri, Shell, Angel) были общими.
// settings.kind:
//   start      — его «Пуск»: эмблема-сердце с нимбом, «angel» и плашка «OS» (в аду — рога и «hellOS»); клик — его меню
//   workspaces — его сердечки-столы (активный — акцент, занятый — меньше, пустой — контур, срочный мигает)
//   tasks      — его кнопки окон Win98 (иконка, заголовок, ×)
//   lyrics     — его строка песни (lrclib + MPRIS, печатная машинка)
//   tray       — его стрелка трея с сеткой значков
//   clock      — его часы в две строки (клик — календарь)
// Нет его кода (не запускали install.sh в omarchy-rices) — модуль пуст.
Item {
  id: root
  property var bar: null
  property string moduleName: ""
  property var settings: ({})
  readonly property string kind: String(settings && settings.kind || "clock")
  readonly property int across: bar && bar.barSize ? bar.barSize : 40
  readonly property bool vertical: !!(bar && bar.vertical)
  readonly property string base: "file://" + Quickshell.env("HOME") + "/.local/share/omarchy-angelos/shell/modules/bar/parts/"
  readonly property string screenName: {
    var w = root.QsWindow.window
    return w && w.screen ? w.screen.name : ""
  }
  readonly property bool above: !(bar && bar.position === "top")

  readonly property var files: ({
    "start": "StartButton.qml",
    "workspaces": "Workspaces.qml",
    "tasks": "Tasks.qml",
    "lyrics": "BarLyrics.qml",
    "tray": "Tray.qml",
    "clock": "Clock.qml"
  })

  implicitWidth: part.item ? (vertical ? across : part.item.implicitWidth || part.item.width) : 0
  implicitHeight: part.item ? (vertical ? part.item.implicitHeight || part.item.height : across) : across

  function props() {
    var p = {}
    if (kind !== "tray") p.screenName = root.screenName
    if (kind === "start" || kind === "tasks" || kind === "clock" || kind === "tray") p.above = root.above
    if (kind === "workspaces" || kind === "tasks" || kind === "tray") p.vertical = root.vertical
    if (kind === "lyrics") p.fixedWidth = true
    return p
  }

  // settings приходят от бара уже после создания модуля — часть грузится по ключу kind + экран
  readonly property string want: root.screenName !== "" && root.files[root.kind] ? root.kind + "@" + root.screenName : ""
  onWantChanged: reloadTimer.restart()
  Timer { id: reloadTimer; interval: 0; onTriggered: part.reload() }
  Loader {
    id: part
    anchors.centerIn: parent
    property string loaded: ""
    function reload() {
      if (root.want === loaded) return
      loaded = root.want
      if (root.want === "") { source = ""; return }
      setSource(root.base + root.files[root.kind], root.props())
    }
    onStatusChanged: if (status === Loader.Error) console.warn("bar: angelOS " + root.kind + " не загрузился (bash install.sh в omarchy-rices)")
  }
}
