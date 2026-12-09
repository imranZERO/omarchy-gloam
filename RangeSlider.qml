import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// A two-handle slider styled like Omarchy's PanelSlider. The filled stretch
// between the handles is the allowed range; each end can be pulled in.
Item {
  id: root

  property QtObject bar: null
  property real low: 0
  property real high: 1
  property real minimum: 0
  property real maximum: 1
  property real step: 1
  // Which handle keyboard nudges move: 0 = low, 1 = high. -1 = none shown.
  property int activeHandle: -1

  property color trackColor: bar ? Style.selectedFillFor(bar.foreground, Commons.Color.accent) : "#333"
  property color fillColor: bar ? bar.foreground : Commons.Color.foreground
  property color knobColor: bar ? bar.foreground : Commons.Color.foreground
  property real trackHeight: Math.max(4, Math.round(Style.spacing.controlHeight * 0.11))
  property real knobSize: Math.max(14, Math.round(Style.spacing.controlHeight * 0.38))

  property int dragging: -1
  property real liveLow: low
  property real liveHigh: high
  onLowChanged: if (dragging < 0) liveLow = low
  onHighChanged: if (dragging < 0) liveHigh = high

  // Fires on release (and per wheel notch) with the final pair.
  signal released(real low, real high)
  signal handleHovered(int handle)

  implicitWidth: Style.space(200)
  implicitHeight: Math.max(Style.space(22), knobSize + Style.spacing.md)

  readonly property real range: Math.max(0.0001, maximum - minimum)
  readonly property bool mirrored: LayoutMirroring.enabled
  function fraction(v) { return Math.max(0, Math.min(1, (v - minimum) / range)) }
  function trackX(f) { return track.x + track.width * (mirrored ? 1 - f : f) }
  function snap(v) {
    var n = Math.round((v - minimum) / step) * step + minimum
    return Math.max(minimum, Math.min(maximum, n))
  }

  Rectangle {
    id: track
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.knobSize / 2
    anchors.rightMargin: root.knobSize / 2
    height: root.trackHeight
    radius: height / 2
    color: root.trackColor
  }

  Rectangle {
    anchors.verticalCenter: track.verticalCenter
    height: track.height
    radius: track.radius
    color: root.fillColor
    x: Math.min(root.trackX(root.fraction(root.liveLow)), root.trackX(root.fraction(root.liveHigh)))
    width: Math.abs(root.trackX(root.fraction(root.liveHigh)) - root.trackX(root.fraction(root.liveLow)))
  }

  Repeater {
    model: 2
    BorderSurface {
      required property int index
      readonly property real v: index === 0 ? root.liveLow : root.liveHigh
      readonly property bool hot: root.dragging === index || (mouseArea.containsMouse && mouseArea.nearest === index)
      width: root.knobSize
      height: root.knobSize
      radius: root.knobSize / 2
      color: root.knobColor
      borderSpec: Border.flat(root.bar ? root.bar.background : "#101315", Math.max(1, Style.space(2)))
      anchors.verticalCenter: track.verticalCenter
      x: root.trackX(root.fraction(v)) - width / 2
      z: root.dragging === index ? 2 : 1
      scale: hot || root.activeHandle === index ? 1.15 : 1.0

      Behavior on x {
        enabled: root.dragging < 0
        NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
      }
      Behavior on scale {
        NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic }
      }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    property int nearest: 0

    function valueFromX(x) {
      if (track.width <= 0) return root.minimum
      var f = Math.max(0, Math.min(1, (x - track.x) / track.width))
      if (root.mirrored) f = 1 - f
      return root.snap(root.minimum + f * root.range)
    }

    function nearestHandle(x) {
      var v = valueFromX(x)
      var dLow = Math.abs(v - root.liveLow)
      var dHigh = Math.abs(v - root.liveHigh)
      if (dLow === dHigh) return v > root.liveHigh ? 1 : (v < root.liveLow ? 0 : nearest)
      return dLow < dHigh ? 0 : 1
    }

    function dragTo(x) {
      var v = valueFromX(x)
      if (root.dragging === 0) root.liveLow = Math.min(v, root.liveHigh)
      else root.liveHigh = Math.max(v, root.liveLow)
    }

    onPositionChanged: function(mouse) {
      if (root.dragging >= 0) { dragTo(mouse.x); return }
      var n = nearestHandle(mouse.x)
      if (n !== nearest) nearest = n
      root.handleHovered(n)
    }
    onEntered: root.handleHovered(nearest)
    onPressed: function(mouse) {
      root.dragging = nearestHandle(mouse.x)
      nearest = root.dragging
      dragTo(mouse.x)
    }
    onReleased: {
      if (root.dragging < 0) return
      root.dragging = -1
      root.released(root.liveLow, root.liveHigh)
    }
    onCanceled: {
      root.dragging = -1
      root.liveLow = root.low
      root.liveHigh = root.high
    }
    onWheel: function(wheel) {
      if (wheel.angleDelta.y === 0) return
      var d = wheel.angleDelta.y > 0 ? root.step : -root.step
      var lo = root.liveLow, hi = root.liveHigh
      if (nearest === 0) lo = Math.max(root.minimum, Math.min(hi, lo + d))
      else hi = Math.min(root.maximum, Math.max(lo, hi + d))
      root.liveLow = lo
      root.liveHigh = hi
      root.released(lo, hi)
    }
  }
}
