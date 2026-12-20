import QtQuick
import qs.Commons
import qs.Ui
import qs.Commons as Commons
import "NightlightModel.js" as NightlightModel

Panel {
  id: root
  moduleName: "imranzero.gloam"
  ipcTarget: "imranzero.gloam"

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property var svc: bar && bar.shell ? bar.shell.serviceFor("imranzero.gloam") : null

  // ── Service state ────────────────────────────────────────────────
  readonly property bool isOn: svc ? svc.active : true
  readonly property bool isAuto: svc ? svc.mode === "auto" : true
  readonly property bool paused: svc ? svc.paused : false
  readonly property int currentTemp: svc ? svc.displayTemperature : NightlightModel.DEFAULT_DAY_TEMPERATURE
  readonly property string warmthLabel: svc ? svc.warmthLabel : ""
  readonly property string statusLine: svc ? svc.statusText : ""
  readonly property int warmestTemp: svc ? svc.nightTemperature : NightlightModel.DEFAULT_NIGHT_TEMPERATURE
  readonly property int coolestTemp: svc ? svc.dayTemperature : NightlightModel.DEFAULT_DAY_TEMPERATURE
  readonly property int gammaValue: svc ? svc.gamma : NightlightModel.DEFAULT_GAMMA
  readonly property int appliedGamma: svc ? svc.appliedGamma : -1
  readonly property int nightGammaValue: svc ? svc.nightGamma : NightlightModel.DEFAULT_NIGHT_GAMMA
  readonly property int manualGammaValue: svc ? svc.manualGamma : NightlightModel.DEFAULT_MANUAL_GAMMA

  readonly property var modeOptions: [
    { value: "auto", label: strings.t("mode.auto") },
    { value: "manual", label: strings.t("mode.manual") }
  ]
  // Sections whose two handles are picked with Enter / hover.
  readonly property var handleSections: ["range", "gammaRange", "sun"]
  readonly property int sunriseValue: svc && svc.sunriseMinutes !== null ? Math.round(svc.sunriseMinutes) : NightlightModel.DEFAULT_CUSTOM_SUNRISE
  readonly property int sunsetValue: svc && svc.sunsetMinutes !== null ? Math.round(svc.sunsetMinutes) : NightlightModel.DEFAULT_CUSTOM_SUNSET
  readonly property bool customSun: svc ? svc.customSun : false
  readonly property var sunSourceOptions: [
    { value: "location", label: strings.t("sun.location") },
    { value: "custom", label: strings.t("sun.custom") }
  ]

  function clock(mins) { return svc ? svc.clockText(mins, true) : "" }

  // Translated button rows for the model's option values.
  function labelled(values, prefix) {
    return values.map(function(v) { return { value: v, label: strings.t(prefix + v) } })
  }

  function setSunSource(v) {
    if (!svc) return
    if (v === "custom") svc.useCustomSun()
    else svc.useLocationSun()
  }

  readonly property color fg: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dimFg: Qt.darker(fg, 1.4)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // ── Keyboard cursor ──────────────────────────────────────────────
  property string focusSection: "power"
  property int selectedIndex: -1
  property bool cursorActive: false

  readonly property var visibleSections: !isOn ? ["power"]
    : isAuto ? ["power", "mode", "range", "gammaRange", "sunSource"]
        .concat(customSun ? ["sun", "fade"] : ["fade", "eveningStart"], ["pause"])
    : ["power", "mode", "slider", "presets", "gamma"]

  onVisibleSectionsChanged: if (visibleSections.indexOf(focusSection) < 0) {
    focusSection = "power"
    selectedIndex = -1
  }

  function cursorOn(section, index) {
    cursorActive = true
    focusSection = section
    selectedIndex = index === undefined ? -1 : index
  }

  function has(section) { return cursorActive && focusSection === section }

  function open() {
    root.controller.show()
    Qt.callLater(function() {
      if (root.opened) setCenterHoverRevealSuppressed(true)
    })
  }

  function close() {
    root.controller.hide()
    setCenterHoverRevealSuppressed(false)
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function setCenterHoverRevealSuppressed(value) {
    if (root.bar && typeof root.bar.setCenterHoverRevealSuppressed === "function")
      root.bar.setCenterHoverRevealSuppressed(value)
  }

  onOpenedChanged: if (!opened) {
    cursorActive = false
    setCenterHoverRevealSuppressed(false)
  }

  // Every Choices row registers here by section, so the keyboard reads its
  // options, current value and action from the row itself.
  property var choiceRows: ({})

  function sectionCount(section) {
    if (handleSections.indexOf(section) >= 0) return 2
    if (section === "pause") return paused ? 1 : 2
    var row = choiceRows[section]
    return row ? row.options.length : 0
  }

  // Arriving on a row puts the cursor on its current choice.
  function firstIndex(section) {
    var row = choiceRows[section]
    if (row) {
      for (var i = 0; i < row.options.length; i++)
        if (String(row.options[i].value) === String(row.value)) return i
    }
    return sectionCount(section) > 0 ? 0 : -1
  }

  function moveCursor(dx, dy) {
    if (dy !== 0) {
      var i = visibleSections.indexOf(focusSection)
      var next = Math.max(0, Math.min(visibleSections.length - 1, (i < 0 ? 0 : i + dy)))
      focusSection = visibleSections[next]
      selectedIndex = firstIndex(focusSection)
      return
    }
    if (dx === 0 || !svc) return
    switch (focusSection) {
    case "slider": svc.setManualTemperature(currentTemp + dx * 100); return
    case "gamma": svc.setManualGamma(manualGammaValue + dx * 5); return
    case "gammaRange":
      if (selectedIndex === 1) svc.setGammaRange(nightGammaValue, gammaValue + dx * 5)
      else svc.setGammaRange(Math.min(nightGammaValue + dx * 5, gammaValue), gammaValue)
      return
    case "sun":
      if (selectedIndex === 1) svc.setSunTimes(sunriseValue, sunsetValue + dx * 15)
      else svc.setSunTimes(Math.min(sunriseValue + dx * 15, sunsetValue - NightlightModel.MIN_DAY_MINUTES), sunsetValue)
      return
    case "range":
      if (selectedIndex === 1) svc.setRange(warmestTemp, coolestTemp + dx * 100)
      else svc.setRange(Math.min(warmestTemp + dx * 100, coolestTemp), coolestTemp)
      return
    case "power": return
    }
    var max = sectionCount(focusSection) - 1
    if (max >= 0) selectedIndex = Math.max(0, Math.min(max, selectedIndex + dx))
  }

  function activateCursor() {
    if (!svc) return
    var row = choiceRows[focusSection]
    if (row) {
      var opt = row.options[selectedIndex]
      if (opt) row.picked(String(opt.value))
      return
    }
    switch (focusSection) {
    case "power": togglePower(); return
    case "range":
    case "sun":
    case "gammaRange": selectedIndex = selectedIndex === 1 ? 0 : 1; return
    case "pause":
      if (paused) svc.pauseFor(0)
      else if (selectedIndex === 0) svc.pauseFor(3600)
      else svc.pauseUntilSunrise()
      return
    }
  }

  function togglePower() { if (svc) svc.setActive(!isOn) }
  function toggleMode() { if (svc) svc.setMode(isAuto ? "manual" : "auto") }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        root.moveCursor(dx, dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        var k = t.toLowerCase()
        if (k === "o") root.togglePower()
        else if (!root.isOn || !root.svc) return
        else if (k === "a" || k === "m") root.toggleMode()
        else if (k === "p" && root.isAuto) root.svc.pauseFor(3600)
        else if (k === "s" && root.isAuto) root.svc.pauseUntilSunrise()
      }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(16)

        // ── Header: what the screen is doing now, plus the master switch ──
        PanelHero {
          width: parent.width
          title: root.isOn ? root.warmthLabel : strings.t("power.title")
          meta: root.statusLine
          foreground: root.fg
          fontFamily: root.fontFamily
          iconOpacity: root.isOn ? 1 : 0.5
          iconComponent: Component {
            GloamIcon { size: Style.font.display; color: root.fg }
          }
          trailingControl: Component {
            ToggleSwitch {
              checked: root.isOn
              foreground: root.fg
              hasCursor: root.has("power")
              onHovered: function(on) { if (on) root.cursorOn("power") }
              onToggled: root.togglePower()
            }
          }
        }

        Column {
          id: body
          width: parent.width
          spacing: Style.space(18)
          enabled: root.isOn
          opacity: root.isOn ? 1 : 0.4

          Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

          // ── Now: what the screen is at (plain text) and the mode switch ──
          Item {
            width: parent.width
            height: modeChoices.implicitHeight

            Row {
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(14)

              Readout {
                Rectangle {
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(12)
                  height: width
                  radius: width / 2
                  readonly property var rgb: NightlightModel.kelvinToRgb(root.currentTemp)
                  color: Qt.rgba(rgb.r, rgb.g, rgb.b, 1)
                  border.width: 1
                  border.color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.35)
                }
                ReadoutText { text: root.currentTemp + "K" }
              }

              Readout {
                ReadoutText { text: "󰃟"; color: root.dimFg; font.bold: false }
                ReadoutText { text: (root.appliedGamma >= 0 ? root.appliedGamma : root.isAuto ? root.gammaValue : root.manualGammaValue) + "%" }
              }
            }

            Choices {
              id: modeChoices
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              width: implicitWidth
              section: "mode"
              options: root.modeOptions
              value: root.isAuto ? "auto" : "manual"
              onPicked: function(v) { if (root.svc) root.svc.setMode(v) }
            }
          }

          Timeline { width: parent.width }

          // ── Auto: night and day limits ──
          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.isAuto

            AxisHeader { text: strings.t("limits.header") }

            Field {
              section: "range"
              boxed: true
              label: strings.t("stat.color")
              sub: strings.t("schedule.rangeValue").arg(rangeSlider.liveLow).arg(rangeSlider.liveHigh)

              RangeSlider {
                id: rangeSlider
                bar: root.bar
                width: parent.width
                minimum: 2500
                maximum: NightlightModel.MAX_TEMPERATURE
                step: 100
                low: root.warmestTemp
                high: root.coolestTemp
                activeHandle: root.has("range") ? root.selectedIndex : -1
                onHandleHovered: function(h) { root.cursorOn("range", h) }
                onReleased: function(lo, hi) { if (root.svc) root.svc.setRange(lo, hi) }
              }
            }

            Field {
              section: "gammaRange"
              boxed: true
              label: strings.t("gamma")
              sub: strings.t("gamma.rangeValue").arg(gammaSlider.liveLow).arg(gammaSlider.liveHigh)

              RangeSlider {
                id: gammaSlider
                bar: root.bar
                width: parent.width
                minimum: NightlightModel.MIN_GAMMA
                maximum: NightlightModel.MAX_GAMMA
                step: 5
                low: root.nightGammaValue
                high: root.gammaValue
                activeHandle: root.has("gammaRange") ? root.selectedIndex : -1
                onHandleHovered: function(h) { root.cursorOn("gammaRange", h) }
                onReleased: function(lo, hi) { if (root.svc) root.svc.setGammaRange(lo, hi) }
              }
            }
          }

          // ── Auto: when it happens ──
          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.isAuto

            PanelSectionHeader {
              text: strings.t("schedule.header")
              foreground: root.fg
              fontFamily: root.fontFamily
            }

            Field {
              section: "sunSource"
              label: strings.t("sun.source")
              sub: root.customSun ? "" : strings.t("sun.value")
                .arg(root.clock(root.sunriseValue))
                .arg(root.clock(root.sunsetValue))

              Choices {
                section: "sunSource"
                options: root.sunSourceOptions
                value: root.customSun ? "custom" : "location"
                onPicked: function(v) { root.setSunSource(v) }
              }
            }

            Field {
              visible: root.customSun
              section: "sun"
              boxed: true
              label: strings.t("sun.label")
              sub: strings.t("sun.value")
                .arg(root.clock(sunSlider.liveLow))
                .arg(root.clock(sunSlider.liveHigh))

              RangeSlider {
                id: sunSlider
                bar: root.bar
                width: parent.width
                minimum: 0
                maximum: 1439
                step: 15
                low: root.sunriseValue
                high: root.sunsetValue
                activeHandle: root.has("sun") ? root.selectedIndex : -1
                onHandleHovered: function(h) { root.cursorOn("sun", h) }
                onReleased: function(lo, hi) { if (root.svc) root.svc.setSunTimes(lo, hi) }
              }
            }

            Field {
              section: "fade"
              label: strings.t("fades.length")

              Choices {
                section: "fade"
                options: root.labelled(NightlightModel.FADE_OPTIONS, "fade.")
                value: root.svc ? String(root.svc.fadeMinutes) : ""
                onPicked: function(v) { if (root.svc) root.svc.setFade(Number(v)) }
              }
            }

            Field {
              visible: !root.customSun
              section: "eveningStart"
              label: strings.t("fades.eveningStart")

              Choices {
                section: "eveningStart"
                options: root.labelled(NightlightModel.EVENING_OFFSET_OPTIONS, "offset.")
                value: root.svc ? String(root.svc.eveningOffset) : "0"
                onPicked: function(v) { if (root.svc) root.svc.setEveningOffset(Number(v)) }
              }
            }
          }

          // ── Manual: one color, one gamma ──
          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: !root.isAuto

            PanelSectionHeader {
              text: strings.t("manual.header")
              foreground: root.fg
              fontFamily: root.fontFamily
            }

            Field {
              section: "slider"
              boxed: true
              label: strings.t("stat.color")
              sub: root.currentTemp + "K"

              PanelSlider {
                bar: root.bar
                width: parent.width
                minimum: NightlightModel.MIN_TEMPERATURE
                maximum: NightlightModel.MAX_TEMPERATURE
                step: 50
                integer: true
                value: root.currentTemp
                onMoved: function(v) { if (root.svc) root.svc.setManualTemperature(v) }
              }
            }

            Field {
              section: "presets"
              label: ""

              Choices {
                section: "presets"
                options: root.labelled(NightlightModel.PRESETS.map(function(p) { return p.value }), "preset.")
                value: NightlightModel.presetForTemperature(root.currentTemp)
                onPicked: function(v) { if (root.svc) root.svc.applyPreset(v) }
              }
            }

            Field {
              section: "gamma"
              boxed: true
              label: strings.t("gamma")
              sub: root.manualGammaValue + "%"

              PanelSlider {
                bar: root.bar
                width: parent.width
                minimum: NightlightModel.MIN_GAMMA
                maximum: NightlightModel.MAX_GAMMA
                step: 5
                integer: true
                value: root.manualGammaValue
                onMoved: function(v) { if (root.svc) root.svc.setManualGamma(v) }
              }
            }
          }

          // ── Pause ──
          Row {
            width: parent.width
            spacing: Style.space(8)
            visible: root.isAuto

            Button {
              width: root.paused ? parent.width : (parent.width - parent.spacing) / 2
              text: root.paused ? strings.t("pause.resume") : strings.t("pause.hour")
              bordered: true
              hasCursor: root.has("pause") && root.selectedIndex === 0
              foreground: root.fg
              fontFamily: root.fontFamily
              onHovered: function(on) { if (on) root.cursorOn("pause", 0) }
              onClicked: if (root.svc) root.svc.pauseFor(root.paused ? 0 : 3600)
            }

            Button {
              visible: !root.paused
              width: (parent.width - parent.spacing) / 2
              text: strings.t("pause.sunrise")
              bordered: true
              hasCursor: root.has("pause") && root.selectedIndex === 1
              foreground: root.fg
              fontFamily: root.fontFamily
              onHovered: function(on) { if (on) root.cursorOn("pause", 1) }
              onClicked: if (root.svc) root.svc.pauseUntilSunrise()
            }
          }
        }
      }
    }
  }

  // ── Building blocks ────────────────────────────────────────────────

  // Width of the label column; every control starts at the same x.
  readonly property real labelColumn: 0.28

  component PlainLabel: Text {
    textFormat: Text.PlainText
    color: root.dimFg
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    elide: Text.ElideRight
  }

  component Readout: Row { spacing: Style.space(6) }

  component ReadoutText: Text {
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    textFormat: Text.PlainText
    color: root.fg
    font.family: root.fontFamily
    font.pixelSize: Style.font.body
    font.bold: true
  }

  // Section header with "Night" and "Day" over the two ends of the sliders.
  component AxisHeader: Item {
    id: axis
    property string text: ""
    width: parent ? parent.width : 0
    height: axisTitle.implicitHeight

    PanelSectionHeader {
      id: axisTitle
      text: axis.text
      foreground: root.fg
      fontFamily: root.fontFamily
    }

    Item {
      anchors.left: parent.left
      anchors.leftMargin: parent.width * root.labelColumn + Style.space(6)
      anchors.right: parent.right
      anchors.rightMargin: Style.space(6)
      anchors.bottom: parent.bottom
      height: nightCap.implicitHeight

      PlainLabel { id: nightCap; anchors.left: parent.left; text: "󰖔 " + strings.t("axis.night") }
      PlainLabel { anchors.right: parent.right; text: strings.t("axis.day") + " 󰖨" }
    }
  }

  // A row of the grid: label (and a dim value under it) on the left, the
  // control on the right. boxed draws the keyboard cursor around a slider.
  component Field: Item {
    id: field
    property string section: ""
    property string label: ""
    property string sub: ""
    property bool boxed: false
    default property alias control: holder.data

    width: parent ? parent.width : 0
    height: Math.max(labels.implicitHeight, box.height)

    Column {
      id: labels
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width * root.labelColumn - Style.space(8)
      spacing: Style.space(1)

      PlainLabel {
        visible: field.label !== ""
        width: parent.width
        text: field.label
        color: root.fg
      }
      PlainLabel {
        visible: field.sub !== ""
        width: parent.width
        text: field.sub
      }
    }

    CursorSurface {
      id: box
      anchors.left: parent.left
      anchors.leftMargin: parent.width * root.labelColumn
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      height: holder.childrenRect.height + (field.boxed ? Style.spacing.controlGap : 0)
      hasCursor: field.boxed && root.has(field.section)
      foreground: root.fg
      outline: true

      Item {
        id: holder
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: field.boxed ? Style.space(6) : 0
        anchors.rightMargin: field.boxed ? Style.space(6) : 0
        height: childrenRect.height
      }

      HoverHandler {
        enabled: field.boxed
        onHoveredChanged: if (hovered && root.handleSections.indexOf(field.section) < 0) root.cursorOn(field.section)
      }
    }
  }

  // Compact button group bound to a keyboard section.
  component Choices: ButtonGroup {
    id: choices
    property string section: ""
    signal picked(string v)
    // Sized to its buttons and pinned to the right edge of the row.
    width: implicitWidth
    anchors.right: parent ? parent.right : undefined
    foreground: root.fg
    fontFamily: root.fontFamily
    fontSize: Style.font.caption
    focusable: false
    cursorIndex: root.has(section) ? Math.max(0, root.selectedIndex) : -1
    onHovered: function(index, on) { if (on) root.cursorOn(choices.section, index) }
    onChanged: function(v) { choices.picked(v) }
    Component.onCompleted: if (section) root.choiceRows[section] = choices
  }

  // 24 hours of the schedule as a color band: hue is the temperature, shade
  // is the brightness. Marks sunrise, sunset and now.
  component Timeline: Column {
    id: tl
    spacing: Style.space(4)

    readonly property var sunrise: root.svc ? root.svc.sunriseMinutes : null
    readonly property var sunset: root.svc ? root.svc.sunsetMinutes : null
    readonly property real now: root.svc ? root.svc.nowMinutes : 0
    // Reading the settings through persistableState() makes this rebind on any change.
    readonly property string paintKey: root.svc
      ? JSON.stringify(root.svc.persistableState()) + tl.sunrise + "," + tl.sunset : ""
    onPaintKeyChanged: band.requestPaint()

    function xFor(minute) { return band.width * (minute / 1440) }

    Item {
      width: parent.width
      height: Style.space(36)

      Canvas {
        id: band
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onPaint: {
          var ctx = getContext("2d")
          ctx.reset()
          if (!root.svc || width <= 0) return
          var opts = root.svc.scheduleOpts()
          var r = Math.min(height / 2, Style.space(8))
          ctx.beginPath()
          ctx.moveTo(r, 0)
          ctx.arcTo(width, 0, width, height, r)
          ctx.arcTo(width, height, 0, height, r)
          ctx.arcTo(0, height, 0, 0, r)
          ctx.arcTo(0, 0, width, 0, r)
          ctx.closePath()
          ctx.save()
          ctx.clip()
          var stepPx = 2
          for (var x = 0; x < width; x += stepPx) {
            var s = NightlightModel.sampleAt(opts, (x / width) * 1440)
            var c = NightlightModel.kelvinToRgb(s.temperature)
            // Shade only by the night dimming, relative to the base brightness.
            var g = opts.mode === "manual" ? 1 : Math.max(0.35, s.gamma / Math.max(1, opts.gamma))
            ctx.fillStyle = Qt.rgba(c.r * g, c.g * g, c.b * g, 1)
            ctx.fillRect(x, 0, stepPx + 1, height)
          }
          ctx.restore()
          ctx.lineWidth = 1
          ctx.strokeStyle = Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.25)
          ctx.stroke()
        }
      }

      Repeater {
        model: [tl.sunrise, tl.sunset]
        Rectangle {
          required property var modelData
          visible: modelData !== null && modelData !== undefined
          x: tl.xFor(Number(modelData)) - width / 2
          y: parent.height - height
          width: 1
          height: parent.height * 0.35
          color: Qt.rgba(0, 0, 0, 0.35)
        }
      }

      Rectangle {
        id: nowMark
        x: Math.round(tl.xFor(tl.now) - width / 2)
        y: -Style.space(3)
        width: Style.space(3)
        height: parent.height + Style.space(6)
        radius: width / 2
        color: root.fg
        border.width: 1
        border.color: root.bar ? root.bar.background : Commons.Color.background
      }
    }

    Item {
      width: parent.width
      height: Style.space(14)

      Repeater {
        model: [0, 360, 720, 1080, 1440]
        PlainLabel {
          required property var modelData
          required property int index
          x: index === 0 ? 0 : index === 4 ? parent.width - width : tl.xFor(modelData) - width / 2
          text: root.clock(modelData % 1440).replace(/[:.]00/, "")
        }
      }
    }
  }
}
