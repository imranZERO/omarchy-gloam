// Night-light math shared by the service and panel.
//
// The schedule moves between two bounds the user picks: the coolest
// temperature (held through the day) and the warmest (held through the night),
// so it never goes warmer than the user allows. One fade length is used for
// both ends: the evening fade starts at sunset (plus an optional offset) and the
// morning fade ends at sunrise.
// Fades interpolate in mireds with a smoothstep curve, which spreads the change
// evenly to the eye instead of piling it up at the warm end.

var IDENTITY_TEMPERATURE = 6000
var MIN_TEMPERATURE = 1000
var MAX_TEMPERATURE = 6500
var DEFAULT_DAY_TEMPERATURE = 6500
var DEFAULT_NIGHT_TEMPERATURE = 4500
var TOGGLE_NIGHT_TEMPERATURE = 4500

var MIN_FADE_MINUTES = 5
var MAX_FADE_MINUTES = 360
var MAX_OFFSET_MINUTES = 240
var DEFAULT_FADE_MINUTES = 60
var DEFAULT_EVENING_OFFSET = 0
// Custom sunrise / sunset (minutes of the day), used instead of the location.
var DEFAULT_CUSTOM_SUNRISE = 360
var DEFAULT_CUSTOM_SUNSET = 1080
var MIN_DAY_MINUTES = 60

// Gamma (software brightness) via hyprsunset, in percent. Floored so the
// screen can't be dimmed to black by accident.
var MIN_GAMMA = 20
var MAX_GAMMA = 100
var DEFAULT_GAMMA = 100
var DEFAULT_NIGHT_GAMMA = 100
var DEFAULT_MANUAL_GAMMA = 100

// Labels come from i18n: preset.<value>, fade.<value>, offset.<value>.
var PRESETS = [
  { value: "day", temperature: 6500 },
  { value: "evening", temperature: 5000 },
  { value: "night", temperature: 4200 },
  { value: "late", temperature: 3400 }
]

var FADE_OPTIONS = ["30", "60", "120", "180"]
var EVENING_OFFSET_OPTIONS = ["-120", "-60", "0", "60", "120"]

function isNightlight(temperature) {
  return temperature !== null && temperature !== undefined && temperature < IDENTITY_TEMPERATURE
}

function clampInt(value, lo, hi, fallback) {
  var n = Number(value)
  if (value === null || value === undefined || value === "" || !isFinite(n)) return fallback
  return Math.max(lo, Math.min(hi, Math.round(n)))
}

function clampTemperature(value, fallback) {
  return clampInt(value, MIN_TEMPERATURE, MAX_TEMPERATURE, fallback)
}

function clampGamma(value, fallback) {
  return clampInt(value, MIN_GAMMA, MAX_GAMMA, fallback)
}

function clampFade(value, fallback) {
  return clampInt(value, MIN_FADE_MINUTES, MAX_FADE_MINUTES, fallback)
}

function clampOffset(value, fallback) {
  return clampInt(value, -MAX_OFFSET_MINUTES, MAX_OFFSET_MINUTES, fallback)
}

function clampDayMinute(value, fallback) {
  return clampInt(value, 0, 1439, fallback)
}

// Custom sun times with sunrise kept at least MIN_DAY_MINUTES before sunset.
function normalizeSun(sunrise, sunset) {
  var rise = clampDayMinute(sunrise, DEFAULT_CUSTOM_SUNRISE)
  var set = clampDayMinute(sunset, DEFAULT_CUSTOM_SUNSET)
  if (set - rise < MIN_DAY_MINUTES) {
    set = Math.min(1439, rise + MIN_DAY_MINUTES)
    rise = set - MIN_DAY_MINUTES
  }
  return { sunrise: rise, sunset: set }
}

// "6:30", "18:05", "6:30 PM" or plain minutes -> minutes of the day, or null.
function parseClock(text) {
  var s = String(text === null || text === undefined ? "" : text).trim().toLowerCase()
  if (/^\d+$/.test(s)) return clampDayMinute(Number(s), null)
  var m = s.match(/^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/)
  if (!m) return null
  var h = Number(m[1]), min = Number(m[2] || 0)
  if (m[3]) {
    if (h < 1 || h > 12) return null
    h = h % 12 + (m[3] === "pm" ? 12 : 0)
  }
  if (h > 23 || min > 59) return null
  return h * 60 + min
}

// The sun times the schedule uses: custom ones if set, else from the location.
function resolveSunTimes(opts, date) {
  if (opts.customSun) return normalizeSun(opts.customSunrise, opts.customSunset)
  return sunTimes(opts.latitude, opts.longitude, date)
}

function smoothstep(t) {
  t = Math.max(0, Math.min(1, t))
  return t * t * (3 - 2 * t)
}

// Interpolate between two Kelvin values in mired space.
function mixKelvin(fromK, toK, t) {
  t = Math.max(0, Math.min(1, t))
  var a = 1e6 / fromK
  var b = 1e6 / toK
  return Math.round(1e6 / (a + (b - a) * t))
}

function minutesOfDay(date) {
  if (!date) date = new Date()
  return date.getHours() * 60 + date.getMinutes() + date.getSeconds() / 60
}

function wrapMinutes(mins) {
  var n = Math.round(Number(mins) || 0)
  return ((n % 1440) + 1440) % 1440
}

// "6:30 PM": for the CLI, which stays English. The UI formats with the locale.
function formatMinutes(mins) {
  mins = wrapMinutes(mins)
  var h = Math.floor(mins / 60)
  var m = mins % 60
  var suffix = h < 12 ? "AM" : "PM"
  var h12 = h % 12
  if (h12 === 0) h12 = 12
  return h12 + ":" + (m < 10 ? "0" : "") + m + " " + suffix
}

// The i18n key naming how warm a temperature looks.
function warmthKey(temperature) {
  var t = Number(temperature)
  if (!isFinite(t)) return "warmth.unknown"
  if (t >= 6000) return "warmth.day"
  if (t >= 4500) return "warmth.neutral"
  if (t >= 3700) return "warmth.evening"
  if (t >= 3000) return "warmth.night"
  if (t >= 2300) return "warmth.tungsten"
  if (t >= 1600) return "warmth.candle"
  return "warmth.ember"
}

function presetForTemperature(temperature) {
  var t = clampTemperature(temperature, NaN)
  if (!isFinite(t)) return ""
  for (var i = 0; i < PRESETS.length; i++) {
    if (PRESETS[i].temperature === t) return PRESETS[i].value
  }
  return ""
}

function defaultState() {
  return {
    active: true,
    mode: "auto",
    manualTemperature: TOGGLE_NIGHT_TEMPERATURE,
    dayTemperature: DEFAULT_DAY_TEMPERATURE,
    nightTemperature: DEFAULT_NIGHT_TEMPERATURE,
    fadeMinutes: DEFAULT_FADE_MINUTES,
    eveningOffset: DEFAULT_EVENING_OFFSET,
    customSun: false,
    customSunrise: DEFAULT_CUSTOM_SUNRISE,
    customSunset: DEFAULT_CUSTOM_SUNSET,
    gamma: DEFAULT_GAMMA,
    nightGamma: DEFAULT_NIGHT_GAMMA,
    manualGamma: DEFAULT_MANUAL_GAMMA,
    pauseUntil: null,
    latitude: null,
    longitude: null,
    locationName: ""
  }
}

function parseFiniteNumber(value) {
  if (value === null || value === undefined || value === "") return null
  var n = Number(value)
  return isFinite(n) ? n : null
}

// Keeps the warmest bound at or below the coolest one.
function normalizeBounds(state) {
  if (state.nightTemperature > state.dayTemperature) state.nightTemperature = state.dayTemperature
  if (state.nightGamma > state.gamma) state.nightGamma = state.gamma
  return state
}

function parseState(raw) {
  var state = defaultState()
  if (!raw) return state
  var parsed
  try {
    parsed = JSON.parse(String(raw))
  } catch (error) {
    return state
  }
  if (!parsed || typeof parsed !== "object") return state

  if (parsed.active === false) state.active = false
  if (parsed.mode === "manual" || parsed.mode === "auto") state.mode = parsed.mode
  state.manualTemperature = clampTemperature(parsed.manualTemperature, state.manualTemperature)
  state.dayTemperature = clampTemperature(parsed.dayTemperature, state.dayTemperature)
  state.nightTemperature = clampTemperature(parsed.nightTemperature, state.nightTemperature)

  // Older files had separate evening / morning fades; the evening one wins.
  state.fadeMinutes = clampFade(parsed.fadeMinutes, clampFade(parsed.eveningMinutes, state.fadeMinutes))
  state.eveningOffset = clampOffset(parsed.eveningOffset, state.eveningOffset)
  state.customSun = parsed.customSun === true
  var sun = normalizeSun(parsed.customSunrise, parsed.customSunset)
  state.customSunrise = sun.sunrise
  state.customSunset = sun.sunset
  state.gamma = clampGamma(parsed.gamma, state.gamma)
  // Older files stored night dimming as a percentage off the day gamma.
  var dim = Number(parsed.nightDim)
  var migrated = isFinite(dim) && dim > 0 ? Math.round(state.gamma * (1 - dim / 100)) : state.gamma
  state.nightGamma = clampGamma(parsed.nightGamma, clampGamma(migrated, state.gamma))
  // Older files shared `gamma` between manual mode and the day limit.
  state.manualGamma = clampGamma(parsed.manualGamma, state.gamma)

  var pause = parseFiniteNumber(parsed.pauseUntil)
  state.pauseUntil = pause !== null && pause > 0 ? Math.round(pause) : null
  state.latitude = parseFiniteNumber(parsed.latitude)
  state.longitude = parseFiniteNumber(parsed.longitude)
  if (typeof parsed.locationName === "string") state.locationName = parsed.locationName.slice(0, 120)
  return normalizeBounds(state)
}

function serializeState(state) {
  var s = state || defaultState()
  return JSON.stringify({
    active: s.active !== false,
    mode: s.mode === "manual" ? "manual" : "auto",
    manualTemperature: clampTemperature(s.manualTemperature, TOGGLE_NIGHT_TEMPERATURE),
    dayTemperature: clampTemperature(s.dayTemperature, DEFAULT_DAY_TEMPERATURE),
    nightTemperature: clampTemperature(s.nightTemperature, DEFAULT_NIGHT_TEMPERATURE),
    fadeMinutes: clampFade(s.fadeMinutes, DEFAULT_FADE_MINUTES),
    eveningOffset: clampOffset(s.eveningOffset, DEFAULT_EVENING_OFFSET),
    customSun: s.customSun === true,
    customSunrise: clampDayMinute(s.customSunrise, DEFAULT_CUSTOM_SUNRISE),
    customSunset: clampDayMinute(s.customSunset, DEFAULT_CUSTOM_SUNSET),
    gamma: clampGamma(s.gamma, DEFAULT_GAMMA),
    nightGamma: clampGamma(s.nightGamma, DEFAULT_NIGHT_GAMMA),
    manualGamma: clampGamma(s.manualGamma, DEFAULT_MANUAL_GAMMA),
    pauseUntil: parseFiniteNumber(s.pauseUntil),
    latitude: parseFiniteNumber(s.latitude),
    longitude: parseFiniteNumber(s.longitude),
    locationName: typeof s.locationName === "string" ? s.locationName : ""
  }, null, 2) + "\n"
}

function parseWeatherLocation(raw) {
  if (!raw) return { name: "", latitude: null, longitude: null }
  try {
    var parsed = JSON.parse(String(raw))
    return {
      name: typeof parsed.name === "string" ? parsed.name.slice(0, 120) : "",
      latitude: parseFiniteNumber(parsed.latitude),
      longitude: parseFiniteNumber(parsed.longitude)
    }
  } catch (error) {
    return { name: "", latitude: null, longitude: null }
  }
}

function parseGeocode(raw) {
  try {
    var parsed = JSON.parse(String(raw))
    var results = parsed && parsed.results
    if (!results || !results.length) return null
    var first = results[0]
    var lat = parseFiniteNumber(first.latitude)
    var lon = parseFiniteNumber(first.longitude)
    if (lat === null || lon === null || Math.abs(lat) > 90 || Math.abs(lon) > 180) return null
    var parts = []
    if (first.name) parts.push(String(first.name).slice(0, 60))
    if (first.admin1) parts.push(String(first.admin1).slice(0, 60))
    return { latitude: lat, longitude: lon, locationName: parts.join(", ") }
  } catch (error) {
    return null
  }
}

function hasCoordinates(lat, lon) {
  return parseFiniteNumber(lat) !== null && parseFiniteNumber(lon) !== null
}

// NOAA / USNO sunrise-sunset algorithm. Returns UTC hours, or null when the
// sun does not rise or set (polar day/night).
function utcSunEventHours(lat, lon, date, rising) {
  var D2R = Math.PI / 180
  var R2D = 180 / Math.PI
  var zenith = 90.833
  var day = Math.floor((Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) - Date.UTC(date.getFullYear(), 0, 0)) / 86400000)
  var lngHour = lon / 15
  var t = rising ? day + ((6 - lngHour) / 24) : day + ((18 - lngHour) / 24)
  var M = (0.9856 * t) - 3.289
  var L = M + (1.916 * Math.sin(M * D2R)) + (0.020 * Math.sin(2 * M * D2R)) + 282.634
  L = ((L % 360) + 360) % 360
  var RA = R2D * Math.atan(0.91764 * Math.tan(L * D2R))
  RA = ((RA % 360) + 360) % 360
  var Lquadrant = Math.floor(L / 90) * 90
  var RAquadrant = Math.floor(RA / 90) * 90
  RA = (RA + (Lquadrant - RAquadrant)) / 15
  var sinDec = 0.39782 * Math.sin(L * D2R)
  var cosDec = Math.cos(Math.asin(sinDec))
  var cosH = (Math.cos(zenith * D2R) - (sinDec * Math.sin(lat * D2R))) / (cosDec * Math.cos(lat * D2R))
  if (cosH > 1 || cosH < -1) return null
  var H = rising ? 360 - R2D * Math.acos(cosH) : R2D * Math.acos(cosH)
  H = H / 15
  var T = H + RA - (0.06571 * t) - 6.622
  var UT = T - lngHour
  return ((UT % 24) + 24) % 24
}

function utcHoursToLocalMinutes(utcHours, date) {
  if (utcHours === null || utcHours === undefined) return null
  var noon = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 12, 0, 0)
  var localMin = Math.round(utcHours * 60 - noon.getTimezoneOffset())
  return wrapMinutes(localMin)
}

function sunTimes(lat, lon, date) {
  if (!hasCoordinates(lat, lon)) return { sunrise: null, sunset: null }
  if (!date) date = new Date()
  var rise = utcSunEventHours(lat, lon, date, true)
  var set = utcSunEventHours(lat, lon, date, false)
  return {
    sunrise: utcHoursToLocalMinutes(rise, date),
    sunset: utcHoursToLocalMinutes(set, date)
  }
}

// The two fade windows, in minutes of the day (wrapped).
// Evening fade starts at sunset + eveningOffset (location sun times only;
// custom times set sunset directly); morning fade ends at sunrise.
// Both last fadeMinutes.
function fadeWindows(opts) {
  if (opts.sunriseMinutes === null || opts.sunriseMinutes === undefined ||
      opts.sunsetMinutes === null || opts.sunsetMinutes === undefined)
    return null
  var len = clampFade(opts.fadeMinutes, DEFAULT_FADE_MINUTES)
  var offset = opts.customSun ? 0 : clampOffset(opts.eveningOffset, DEFAULT_EVENING_OFFSET)
  var eStart = wrapMinutes(Number(opts.sunsetMinutes) + offset)
  var mEnd = wrapMinutes(Number(opts.sunriseMinutes))
  return {
    eveningStart: eStart,
    eveningEnd: wrapMinutes(eStart + len),
    eveningLength: len,
    morningStart: wrapMinutes(mEnd - len),
    morningEnd: mEnd,
    morningLength: len
  }
}

function between(now, start, end) {
  if (start === end) return false
  if (start < end) return now >= start && now < end
  return now >= start || now < end
}

function progress(now, start, length) {
  var delta = now - start
  if (delta < 0) delta += 1440
  return length > 0 ? delta / length : 1
}

// "day" | "evening" | "night" | "morning" | null (no sun times yet)
function phase(opts) {
  var w = fadeWindows(opts)
  var now = Number(opts.nowMinutes)
  if (!w || !isFinite(now)) return null
  if (between(now, w.eveningStart, w.eveningEnd)) return "evening"
  if (between(now, w.morningStart, w.morningEnd)) return "morning"
  if (between(now, w.morningEnd, w.eveningStart)) return "day"
  return "night"
}

// How far into "night" the schedule is: 0 through the day, 1 through the
// night, eased in between during the fades.
function nightFactor(opts) {
  var p = phase(opts)
  if (p === null || p === "day") return 0
  if (p === "night") return 1
  var w = fadeWindows(opts)
  var now = Number(opts.nowMinutes)
  if (p === "evening") return smoothstep(progress(now, w.eveningStart, w.eveningLength))
  return 1 - smoothstep(progress(now, w.morningStart, w.morningLength))
}

function scheduledTemperature(opts) {
  var day = clampTemperature(opts.dayTemperature, DEFAULT_DAY_TEMPERATURE)
  var night = Math.min(day, clampTemperature(opts.nightTemperature, DEFAULT_NIGHT_TEMPERATURE))
  return mixKelvin(day, night, nightFactor(opts))
}

// Gamma (hyprsunset software brightness). Manual mode has its own
// `manualGamma`. In auto, `gamma` is the day value (also held while paused)
// and it moves to `nightGamma` at night on the same curve as the temperature.
function targetGamma(opts) {
  if (opts.active === false) return MAX_GAMMA
  if (opts.mode === "manual") return clampGamma(opts.manualGamma, DEFAULT_MANUAL_GAMMA)
  var day = clampGamma(opts.gamma, DEFAULT_GAMMA)
  if (pauseActive(opts.pauseUntil, opts.nowMs)) return day
  var night = Math.min(day, clampGamma(opts.nightGamma, DEFAULT_NIGHT_GAMMA))
  return Math.round(day + (night - day) * nightFactor(opts))
}

// Approximate sRGB for a blackbody temperature (Tanner Helland's fit), 0..1.
function kelvinToRgb(kelvin) {
  var t = Math.max(1000, Math.min(40000, Number(kelvin) || 6500)) / 100
  var r, g, b
  if (t <= 66) {
    r = 255
    g = 99.4708025861 * Math.log(t) - 161.1195681661
    b = t <= 19 ? 0 : 138.5177312231 * Math.log(t - 10) - 305.0447927307
  } else {
    r = 329.698727446 * Math.pow(t - 60, -0.1332047592)
    g = 288.1221695283 * Math.pow(t - 60, -0.0755148492)
    b = 255
  }
  function c(v) { return Math.max(0, Math.min(255, v)) / 255 }
  return { r: c(r), g: c(g), b: c(b) }
}

// What the schedule would apply at a given minute of the day, ignoring any
// pause. Used to draw the 24-hour timeline.
function sampleAt(opts, minute) {
  var o = {}
  for (var k in opts) o[k] = opts[k]
  o.nowMinutes = minute
  o.pauseUntil = null
  o.nowMs = 0
  return { temperature: targetTemperature(o), gamma: targetGamma(o) }
}

function pauseActive(pauseUntil, nowMs) {
  var pause = parseFiniteNumber(pauseUntil)
  if (pause === null) return false
  return (nowMs !== undefined ? Number(nowMs) : Date.now()) < pause
}

function targetTemperature(opts) {
  if (opts.active === false) return MAX_TEMPERATURE
  var nowMs = opts.nowMs !== undefined ? Number(opts.nowMs) : Date.now()
  if (pauseActive(opts.pauseUntil, nowMs))
    return clampTemperature(opts.dayTemperature, DEFAULT_DAY_TEMPERATURE)
  if (opts.mode === "manual")
    return clampTemperature(opts.manualTemperature, TOGGLE_NIGHT_TEMPERATURE)
  return scheduledTemperature(opts)
}

// What the schedule is doing, as an i18n key and the values for its
// placeholders in order: { kelvin }, { minutes } (of the day) or { key }.
function scheduleStatus(opts) {
  function say(key, args) { return { key: key, args: args || [] } }
  if (opts.active === false) return say("status.off")
  if (pauseActive(opts.pauseUntil, opts.nowMs)) {
    var until = new Date(Number(opts.pauseUntil))
    return say("status.paused", [{ minutes: until.getHours() * 60 + until.getMinutes() }])
  }
  if (opts.mode === "manual") return say("status.manual", [{ key: warmthKey(opts.manualTemperature) }])
  if (!opts.customSun && !hasCoordinates(opts.latitude, opts.longitude)) return say("status.locating")
  var w = fadeWindows(opts)
  if (!w) return say("status.waiting")
  var day = clampTemperature(opts.dayTemperature, DEFAULT_DAY_TEMPERATURE)
  var night = Math.min(day, clampTemperature(opts.nightTemperature, DEFAULT_NIGHT_TEMPERATURE))
  var p = phase(opts)
  if (p === "evening") return say("status.warmingUntil", [{ kelvin: night }, { minutes: w.eveningEnd }])
  if (p === "morning") return say("status.coolingUntil", [{ kelvin: day }, { minutes: w.morningEnd }])
  if (p === "day") return say("status.warmingFrom", [{ minutes: w.eveningStart }, { kelvin: night }])
  return say("status.coolingFrom", [{ minutes: w.morningStart }, { kelvin: day }])
}

// Pause until the morning fade has finished (the screen is at day temp then).
function nextPauseUntilSunrise(opts) {
  var w = fadeWindows(opts)
  if (!w) return null
  var date = opts.date || new Date()
  var now = minutesOfDay(date)
  var target = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 0, 0, 0)
  target.setMinutes(w.morningEnd)
  if (now >= w.morningEnd) target.setDate(target.getDate() + 1)
  return target.getTime()
}

