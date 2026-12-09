import QtQuick
import QtQuick.Effects

// Gloam's mark (assets/gloam.svg), painted in any color: the SVG is only used
// as an alpha mask, the same way the bar tints symbolic tray icons.
Item {
  id: icon

  property color color: "white"
  property real size: 24

  implicitWidth: size
  implicitHeight: size

  Image {
    id: mask
    anchors.fill: parent
    source: Qt.resolvedUrl("assets/gloam.svg")
    fillMode: Image.PreserveAspectFit
    sourceSize.width: Math.round(Math.min(width, height) * Screen.devicePixelRatio)
    sourceSize.height: Math.round(Math.min(width, height) * Screen.devicePixelRatio)
    smooth: true
    visible: false
    layer.enabled: true
  }

  Rectangle {
    anchors.fill: mask
    color: icon.color
    layer.enabled: true
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: mask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
    }
  }
}
