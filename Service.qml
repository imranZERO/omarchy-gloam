import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "NightlightModel.js" as NightlightModel

Item {
  id: root

  property var shell: null

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy/settings"
  readonly property string statePath: stateDir + "/imranzero-gloam.json"
  readonly property string weatherPath: stateDir + "/weather.json"

  // Every setting that is saved to disk; loading and saving walk this list.
  readonly property var persistedKeys: [
    "active", "mode", "manualTemperature", "dayTemperature", "nightTemperature",
    "fadeMinutes", "eveningOffset", "customSun", "customSunrise", "customSunset",
    "gamma", "nightGamma", "pauseUntil", "latitude", "longitude", "locationName"
  ]

  // Master switch: when false nothing is applied (hyprsunset identity, gamma 100).
  property bool active: true
  property string mode: "auto"
  property int manualTemperature: NightlightModel.TOGGLE_NIGHT_TEMPERATURE
  property int dayTemperature: NightlightModel.DEFAULT_DAY_TEMPERATURE
  property int nightTemperature: NightlightModel.DEFAULT_NIGHT_TEMPERATURE
  property int fadeMinutes: NightlightModel.DEFAULT_FADE_MINUTES
  property int eveningOffset: NightlightModel.DEFAULT_EVENING_OFFSET
  // When true, customSunrise / customSunset replace the location's sun times.
  property bool customSun: false
  property int customSunrise: NightlightModel.DEFAULT_CUSTOM_SUNRISE
  property int customSunset: NightlightModel.DEFAULT_CUSTOM_SUNSET
  property int gamma: NightlightModel.DEFAULT_GAMMA
  property int nightGamma: NightlightModel.DEFAULT_NIGHT_GAMMA
  property var pauseUntil: null
  property var latitude: null
  property var longitude: null
  property string locationName: ""
  property bool autoLocation: false
  property string pinnedName: ""

  property bool settingsLoaded: false
  property var sunriseMinutes: null
  property var sunsetMinutes: null
  property date clockDate: new Date()

  // What hyprsunset was last told. temperature is null until the first apply.
  property var temperature: null
  property int appliedGamma: -1
  property bool appliedActive: true
  property real appliedAt: 0
  property bool applyQueued: false

  // Reassert at least this often, in case hyprsunset was restarted behind our back.
  readonly property int reassertMs: 10 * 60 * 1000

  readonly property bool hasLocation: NightlightModel.hasCoordinates(latitude, longitude)
  readonly property bool paused: NightlightModel.pauseActive(pauseUntil, Date.now())
  readonly property real nowMinutes: NightlightModel.minutesOfDay(clockDate)
  readonly property int desiredTemperature: NightlightModel.targetTemperature(scheduleOpts())
  readonly property int desiredGamma: NightlightModel.targetGamma(scheduleOpts())
  readonly property int displayTemperature: temperature !== null ? temperature : desiredTemperature
  readonly property bool enabled: active && NightlightModel.isNightlight(displayTemperature)
  readonly property string warmthLabel: strings.t(NightlightModel.warmthKey(displayTemperature))
  readonly property string statusText: describe(NightlightModel.scheduleStatus(scheduleOpts()))

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // A minute of the day in the language's time format. compact squeezes
  // "6:30 PM" to "6:30p" for tight spots; 24-hour formats are already short.
  function clockText(mins, compact) {
    var m = NightlightModel.wrapMinutes(mins)
    var text = new Date(2000, 0, 1, Math.floor(m / 60), m % 60)
      .toLocaleTimeString(Qt.locale(I18n.formatLocale), Locale.ShortFormat)
    return compact ? text.replace(/\s*([AaPp])\.?\s*[Mm]\.?$/, function(all, c) { return c.toLowerCase() }) : text
  }

  // Fills a NightlightModel.scheduleStatus() message in the current language.
  function describe(status) {
    var text = strings.t(status.key)
    for (var i = 0; i < status.args.length; i++) {
      var a = status.args[i]
      text = text.arg(a.minutes !== undefined ? clockText(a.minutes, false)
        : a.kelvin !== undefined ? String(a.kelvin) : strings.t(a.key))
    }
    return text
  }

  function persistableState() {
    var s = {}
    for (var i = 0; i < persistedKeys.length; i++) s[persistedKeys[i]] = root[persistedKeys[i]]
    return s
  }

  function scheduleOpts() {
    var o = persistableState()
    o.nowMs = Date.now()
    o.nowMinutes = nowMinutes
    o.sunriseMinutes = sunriseMinutes
    o.sunsetMinutes = sunsetMinutes
    return o
  }

  function recomputeSun() {
    clockDate = new Date()
    var times = NightlightModel.resolveSunTimes(persistableState(), clockDate)
    sunriseMinutes = times.sunrise
    sunsetMinutes = times.sunset
  }

  function loadSettings(raw) {
    var state = NightlightModel.parseState(raw)
    for (var i = 0; i < persistedKeys.length; i++) root[persistedKeys[i]] = state[persistedKeys[i]]
    settingsLoaded = true
    tick(true)
  }

  // Change settings, save them, and bring the screen in line.
  function update(changes) {
    for (var k in changes) root[k] = changes[k]
    if (settingsLoaded) settingsSaveTimer.restart()
    tick(false)
  }

  function setLocation(lat, lon, name) {
    update({ latitude: lat, longitude: lon, locationName: name || locationName })
  }

  function adoptWeatherLocation(raw) {
    autoLocation = false
    detectProc.running = false
    locationRefresh.stop()
    var loc = NightlightModel.parseWeatherLocation(raw)
    var hasPin = NightlightModel.hasCoordinates(loc.latitude, loc.longitude)
    pinnedName = hasPin ? "" : loc.name
    if (hasPin) {
      // weather.json is rewritten on every forecast refresh; save only a real move.
      if (loc.latitude !== latitude || loc.longitude !== longitude || (loc.name && loc.name !== locationName))
        setLocation(loc.latitude, loc.longitude, loc.name)
    }
    else if (loc.name && (!hasLocation || loc.name !== locationName))
      geocode(loc.name)
  }

  // Looks a bare place name up on Open-Meteo. Only with Location sun times:
  // Custom times need no location, so they never send anything.
  function geocode(query) {
    if (customSun || geocodeProc.running || !query) return
    geocodeProc.query = query
    geocodeProc.command = ["curl", "-fsS", "--max-time", "5", "--max-filesize", "65536",
      "https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(query) + "&count=1&language=en&format=json"]
    geocodeProc.running = true
  }

  // ── Actions (panel and IPC) ──────────────────────────────────────

  function setActive(value) { update({ active: !!value }) }

  function setMode(value) {
    var m = value === "manual" ? "manual" : "auto"
    update(m === "auto" ? { mode: m, pauseUntil: null } : { mode: m })
  }

  function setManualTemperature(temp) {
    update({
      mode: "manual",
      pauseUntil: null,
      manualTemperature: NightlightModel.clampTemperature(temp, manualTemperature)
    })
  }

  // Right-click / `omarchy toggle nightlight`: flip the master switch, keeping the mode.
  function toggle() { setActive(!active) }

  function setRange(warmest, coolest) {
    var day = NightlightModel.clampTemperature(coolest, dayTemperature)
    update({
      dayTemperature: day,
      nightTemperature: Math.min(day, NightlightModel.clampTemperature(warmest, nightTemperature))
    })
  }

  function setFade(minutes) {
    update({ fadeMinutes: NightlightModel.clampFade(minutes, fadeMinutes) })
  }

  function setEveningOffset(minutes) {
    update({ eveningOffset: NightlightModel.clampOffset(minutes, eveningOffset) })
  }

  function setSunTimes(sunrise, sunset) {
    var sun = NightlightModel.normalizeSun(sunrise, sunset)
    update({ customSun: true, customSunrise: sun.sunrise, customSunset: sun.sunset })
  }

  // Switch to the saved custom times. The first time, start from the
  // location's times (rounded to 15 min) so nothing jumps.
  function useCustomSun() {
    var untouched = customSunrise === NightlightModel.DEFAULT_CUSTOM_SUNRISE
      && customSunset === NightlightModel.DEFAULT_CUSTOM_SUNSET
    if (untouched && sunriseMinutes !== null && sunsetMinutes !== null)
      setSunTimes(Math.round(sunriseMinutes / 15) * 15, Math.round(sunsetMinutes / 15) * 15)
    else
      update({ customSun: true })
  }

  // Back to the sun times computed from the location.
  function useLocationSun() {
    update({ customSun: false })
    weatherFile.reload() // may need the lookup Custom skipped
  }

  // Switching to Custom drops a lookup already under way.
  onCustomSunChanged: if (customSun) {
    geocodeProc.running = false
    detectProc.running = false
    locationRefresh.stop()
  }

  // Day (and manual) gamma; night gamma is kept at or below it.
  function setGamma(value) {
    var day = NightlightModel.clampGamma(value, gamma)
    update({ gamma: day, nightGamma: Math.min(nightGamma, day) })
  }

  function setGammaRange(night, day) {
    var d = NightlightModel.clampGamma(day, gamma)
    update({ gamma: d, nightGamma: Math.min(d, NightlightModel.clampGamma(night, nightGamma)) })
  }

  function pauseFor(seconds) {
    var secs = Number(seconds)
    if (!isFinite(secs) || secs <= 0) update({ pauseUntil: null })
    else update({ pauseUntil: Date.now() + Math.round(secs) * 1000, mode: "auto" })
  }

  function pauseUntilSunrise() {
    recomputeSun()
    var opts = scheduleOpts()
    opts.date = clockDate
    var until = NightlightModel.nextPauseUntilSunrise(opts)
    if (until !== null) update({ pauseUntil: until, mode: "auto" })
  }

  function applyPreset(name) {
    var presets = NightlightModel.PRESETS
    for (var i = 0; i < presets.length; i++)
      if (presets[i].value === name) setManualTemperature(presets[i].temperature)
  }

  // ── Applying ─────────────────────────────────────────────────────

  // Runs once a minute and after every change. Talks to hyprsunset only when
  // the result differs from what was last applied (or force / reassert is due).
  function tick(force) {
    if (pauseUntil !== null && Date.now() >= pauseUntil) {
      update({ pauseUntil: null })
      return
    }
    recomputeSun()
    if (active && mode === "auto" && !paused && sunriseMinutes === null) return // no sun times yet

    var changed = temperature !== desiredTemperature || appliedGamma !== desiredGamma || appliedActive !== active
    if (!changed && !force && Date.now() - appliedAt < reassertMs) return
    if (applyProcess.running) { applyQueued = true; return }

    temperature = desiredTemperature
    appliedGamma = desiredGamma
    appliedActive = active
    appliedAt = Date.now()
    // Send, then read back until it sticks. A hyprsunset that is still starting
    // applies its own default at the end of its boot, so one we just launched
    // gets the values resent for two seconds (as omarchy-toggle-nightlight does).
    var read = function(what) { return "\"$(hyprctl hyprsunset " + what + " 2>/dev/null | tr -dc 0-9)\"" }
    // Off sends 6500K before identity so hyprsunset reports what we applied.
    var check = "[ " + read("temperature") + " = " + temperature + " ] && [ " + read("gamma") + " = " + appliedGamma + " ]"
    applyProcess.command = ["sh", "-c",
      "s=0; omarchy-runs-hyprsunset || { setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & s=1; }; " +
      "for i in 1 2 3 4 5 6 7 8 9 10; do " +
      "hyprctl hyprsunset temperature " + temperature + " >/dev/null 2>&1; " +
      (active ? "" : "hyprctl hyprsunset identity >/dev/null 2>&1; ") +
      "hyprctl hyprsunset gamma " + appliedGamma + " >/dev/null 2>&1; " +
      "[ $s = 0 ] && " + check + " && break; sleep 0.2; done"]
    applyProcess.running = true
  }

  Process {
    id: applyProcess
    // Whatever asked while this ran gets a full reapply, forced or not.
    onExited: if (root.applyQueued) {
      root.applyQueued = false
      root.tick(true)
    }
  }

  // `omarchy toggle nightlight` (the Omarchy menu, keybindings) sets 4000K or
  // 6500K on hyprsunset itself, then calls refresh. Read a value we didn't
  // apply as that toggle's intent for the power switch, then reassert.
  function refresh() {
    if (!probeProcess.running) probeProcess.running = true
  }

  Process {
    id: probeProcess
    command: ["hyprctl", "hyprsunset", "temperature"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var t = parseInt(text.replace(/\D/g, ""), 10)
        if (isFinite(t) && root.temperature !== null && t !== root.temperature && !applyProcess.running)
          root.update({ active: NightlightModel.isNightlight(t) })
        root.tick(true)
      }
    }
  }

  Timer {
    id: settingsSaveTimer
    interval: 200
    onTriggered: settingsFile.setText(NightlightModel.serializeState(root.persistableState()))
  }

  SystemClock {
    precision: SystemClock.Minutes
    onDateChanged: root.tick(false)
  }

  // ── Wake from sleep ──────────────────────────────────────────────
  // Timers don't count suspended time, and a color applied while the displays
  // are still powering up can be lost. logind announces the wake; reapply right
  // away, then again once the screens are back.
  function reassertSoon() {
    tick(true)
    settleTimer.restart()
  }

  Timer {
    id: settleTimer
    interval: 4000
    onTriggered: root.tick(true)
  }

  Process {
    id: sleepWatch
    running: true
    command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1",
              "--object-path", "/org/freedesktop/login1"]
    stdout: SplitParser {
      onRead: function(line) {
        if (line.indexOf("PrepareForSleep (false") !== -1) root.reassertSoon()
      }
    }
    onExited: sleepWatchRetry.restart()
  }

  Timer {
    id: sleepWatchRetry
    interval: 30000
    onTriggered: sleepWatch.running = true
  }

  // Monitors plugged in or woken get the current color too.
  Connections {
    target: Quickshell
    function onScreensChanged() { settleTimer.restart() }
  }

  FileView {
    id: settingsFile
    path: root.statePath
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: if (!root.settingsLoaded) root.loadSettings(text())
    onLoadFailed: if (!root.settingsLoaded) root.loadSettings("")
  }

  FileView {
    id: weatherFile
    path: root.settingsLoaded ? root.weatherPath : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.adoptWeatherLocation(text())
    // Omarchy keeps IP detection in memory when no place is pinned.
    onLoadFailed: error => {
      root.pinnedName = ""
      root.autoLocation = error === FileViewError.FileNotFound
      if (root.autoLocation && !root.customSun) {
        geocodeProc.running = false
        detectProc.running = true
      }
    }
  }

  Timer {
    id: locationRefresh
    onTriggered: weatherFile.reload()
  }

  Process {
    id: detectProc
    command: ["curl", "-fsS", "--max-time", "4", "--max-filesize", "65536", "https://geo.omarchy.org/"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (!root.autoLocation || root.customSun) return
        var loc = NightlightModel.parseWeatherLocation(text)
        var valid = NightlightModel.hasCoordinates(loc.latitude, loc.longitude)
          && Math.abs(loc.latitude) <= 90 && Math.abs(loc.longitude) <= 180
        if (valid && (loc.latitude !== root.latitude || loc.longitude !== root.longitude || loc.name !== root.locationName))
          root.setLocation(loc.latitude, loc.longitude, loc.name)
        // Keep the last good coordinates while offline.
        locationRefresh.interval = (valid ? 60 : 5) * 60000
        locationRefresh.restart()
      }
    }
  }

  Process {
    id: geocodeProc
    property string query: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var loc = NightlightModel.parseGeocode(text)
        if (root.customSun || root.autoLocation || !root.pinnedName) return
        if (root.pinnedName !== geocodeProc.query) root.geocode(root.pinnedName)
        else if (loc) root.setLocation(loc.latitude, loc.longitude, root.pinnedName)
      }
    }
  }

  ShellIpc {
    target: "nightlight"

    function status(): string {
      return JSON.stringify({
        enabled: root.enabled,
        temperature: root.displayTemperature,
        appliedGamma: root.appliedGamma,
        sunrise: root.sunriseMinutes,
        sunset: root.sunsetMinutes,
        statusText: root.statusText,
        settings: root.persistableState()
      })
    }

    function refresh(): void { root.refresh() }

    function enable(): string { root.setActive(true); return "enabled" }
    function disable(): string { root.setActive(false); return "disabled" }

    function toggle(): string {
      root.toggle()
      return root.active ? "enabled" : "disabled"
    }

    function power(): string { return toggle() === "enabled" ? "on" : "off" }

    function setActive(value: string): string {
      root.setActive(value === "on" || value === "true" || value === "1")
      return root.active ? "on" : "off"
    }

    function setMode(value: string): string { root.setMode(value); return root.mode }
    function setTemperature(temp: string): string { root.setManualTemperature(Number(temp)); return "ok" }
    function preset(name: string): string { root.applyPreset(name); return "ok" }

    function pause(seconds: string): string {
      if (seconds === "sunrise") root.pauseUntilSunrise()
      else if (seconds === "clear") root.pauseFor(0)
      else root.pauseFor(Number(seconds))
      return "ok"
    }

    function setDayTemperature(temp: string): string { root.setRange(root.nightTemperature, Number(temp)); return "ok" }
    function setNightTemperature(temp: string): string { root.setRange(Number(temp), root.dayTemperature); return "ok" }
    function setFade(minutes: string): string { root.setFade(Number(minutes)); return String(root.fadeMinutes) }
    function setEveningOffset(minutes: string): string { root.setEveningOffset(Number(minutes)); return String(root.eveningOffset) }
    function setSunrise(time: string): string {
      var t = NightlightModel.parseClock(time)
      if (t === null) return "invalid time"
      root.setSunTimes(t, root.customSun ? root.customSunset : root.sunsetMinutes)
      return NightlightModel.formatMinutes(root.sunriseMinutes)
    }

    function setSunset(time: string): string {
      var t = NightlightModel.parseClock(time)
      if (t === null) return "invalid time"
      root.setSunTimes(root.customSun ? root.customSunrise : root.sunriseMinutes, t)
      return NightlightModel.formatMinutes(root.sunsetMinutes)
    }

    function sunFromLocation(): string { root.useLocationSun(); return "ok" }

    function setGamma(value: string): string { root.setGamma(Number(value)); return String(root.gamma) }
    function setNightGamma(value: string): string { root.setGammaRange(Number(value), root.gamma); return String(root.nightGamma) }
  }
}
