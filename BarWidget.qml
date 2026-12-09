import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "imranzero.gloam"

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property var svc: bar && bar.shell ? bar.shell.serviceFor("imranzero.gloam") : null
  readonly property var panel: panelLoader.item

  // The bar drives the panel through these.
  readonly property bool opened: panel ? panel.opened === true : false
  readonly property bool popoutSwitchClosing: panel ? panel.popoutSwitchClosing === true : false
  function open() { if (panel) panel.open() }
  function close() { if (panel) panel.close() }
  function closeForPopoutSwitch() { if (panel) panel.closeForPopoutSwitch() }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Loader {
    id: panelLoader
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      item.bar = Qt.binding(function() { return root.bar })
      item.anchorItem = button
      item.hostWidget = root
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // Drawn here rather than through iconComponent, which scales every icon
    // to the bar's 12 px glyph size; the mark's thin details need a bit more.
    hasVisualContent: true

    GloamIcon {
      anchors.centerIn: parent
      size: Style.bar.iconSize + 2
      color: button.foreground
      scale: button.pressScale
    }
    dimmed: !(root.svc && root.svc.enabled)
    tooltipText: root.opened ? "" : root.svc
      ? root.svc.displayTemperature + "K · " + root.svc.statusText
      : strings.t("tooltip.fallback")

    onPressed: function(b) {
      if (b === Qt.RightButton) { if (root.svc) root.svc.toggle() }
      else if (root.panel) root.panel.toggle()
    }
  }
}
