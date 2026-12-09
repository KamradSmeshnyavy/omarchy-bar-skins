import QtQuick

// Остров бара Mono (по мотивам agridyne/dotfiles-dt — его Panel Colorizer, «Widget Islands»): плитка со скруглением
// 4 и стальные синие полосы 3 px сверху и снизу во всю её ширину, с зазором 1 px. Виды:
//   dark  — тёмная плитка фона темы с кромкой на 6 % светлее (верхний бар, пресет Main Setup);
//   light — светло-серая вставка-разделитель / длинная заливка (#bbbbbc);
//   glass — серая полупрозрачная плитка (нижняя панель, пресет Main Blur).
// Полосы — его цвет #1f4163; edge задаёт свой (или "transparent" — без полос).
Item {
  id: isl
  property string look: "dark"
  property color base: "#1e1e20"
  property color edge: "#1f4163"
  property bool hovered: false
  property real lineW: 3
  readonly property real inset: lineW + 1
  // область под содержимое — между полосами
  readonly property real innerY: inset
  readonly property real innerH: height - 2 * inset

  Rectangle { width: parent.width; height: isl.lineW; color: isl.edge }
  Rectangle { y: parent.height - isl.lineW; width: parent.width; height: isl.lineW; color: isl.edge }
  Rectangle {
    y: isl.inset; width: parent.width; height: isl.innerH
    radius: isl.look === "light" ? 1 : 4
    color: isl.look === "light" ? (isl.hovered ? "#d0d0d1" : "#bbbbbc")
      : isl.look === "glass" ? Qt.rgba(0.42, 0.42, 0.43, isl.hovered ? 0.92 : 0.82)
      : isl.hovered ? Qt.lighter(isl.base, 1.35) : isl.base
    border.width: isl.look === "dark" ? 1 : 0
    border.color: Qt.lighter(isl.base, 1.45)
    Behavior on color { ColorAnimation { duration: 120 } }
  }
}
