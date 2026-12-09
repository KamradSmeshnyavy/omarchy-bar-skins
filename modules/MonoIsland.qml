import QtQuick

// Пилюля бара Mono (по мотивам agridyne/dotfiles-dt — его Panel Colorizer «Widget Islands»): тёмная #1e1e20 почти
// непрозрачная, высота 22 px, скругление 5, без рамки. В ней RiceDress одевает чужие модули на баре райса Mono;
// glass — то же, но прозрачнее (модули на столе).
Item {
  id: isl
  property string look: "dark"
  property color base: "#1e1e20"
  property bool hovered: false
  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    width: parent.width; height: Math.min(22, parent.height - 4); radius: 5
    color: isl.hovered ? Qt.rgba(0.17, 0.17, 0.18, 0.92) : Qt.rgba(0.115, 0.115, 0.122, isl.look === "glass" ? 0.7 : 0.88)
    Behavior on color { ColorAnimation { duration: 120 } }
  }
}
