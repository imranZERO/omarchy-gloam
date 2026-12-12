# Gloam

A night light for [Omarchy](https://omarchy.org) that follows the sun gently. Gloam warms the screen through hyprsunset on a schedule you can tune. It never goes warmer than the limit you set, and it fades over up to three hours instead of snapping.

![Gloam's panel](preview.webp)

- **Limits.** Night and day bounds for color temperature and gamma (software brightness), each set with one two-handle slider. Gamma is for screens that are still too bright at their lowest backlight.
- **Sun times.** Taken from your location by default, or set your own sunrise and sunset.
- **One fade length** (30m–3h) for both ends: the evening fade starts at sunset and the morning fade ends at sunrise. Fades run on a smooth curve in mired space, so neither end jumps.
- **Evening starts.** Shift the evening fade up to two hours either side of sunset.
- **Manual mode** with a temperature slider and presets, **pause** for an hour or until sunrise, and a **power switch** that leaves your settings alone.
- A 24-hour timeline in the panel shows the whole schedule.

## Install

```bash
omarchy plugin add https://github.com/imranZERO/omarchy-gloam --enable
omarchy plugin disable omarchy.nightlight
```

The second line turns off Omarchy's built-in night light service. Gloam takes over its role, including `omarchy toggle nightlight` and the night light item in the Omarchy menu, and the two shouldn't both drive hyprsunset.

If `~/.config/hypr/hyprsunset.conf` has active `profile { ... }` blocks, comment them out. Stock Omarchy sets the screen back to neutral at 07:00, which cuts a late morning fade short.

Update with `omarchy plugin update imranzero.gloam`.

### Requirements

Gloam needs hyprsunset, gdbus and curl. All three ship with Omarchy.

## Remove

```bash
omarchy plugin remove imranzero.gloam
omarchy plugin enable omarchy.nightlight
hyprctl hyprsunset identity && hyprctl hyprsunset gamma 100
rm -f ~/.local/state/omarchy/settings/imranzero-gloam.json
```

These commands, in order:

1. Unload Gloam and delete its folder.
2. Turn Omarchy's built-in night light back on.
3. Clear the tint and gamma Gloam left on the screen. hyprsunset keeps its last values after Gloam is gone.
4. Delete Gloam's settings. Skip this step to keep them for a reinstall.

If you commented out profiles in `hyprsunset.conf`, restore them as well.

## Use

Left-click the bar icon to open the panel, and right-click it to switch Gloam on or off.

| Key | Action |
| --- | --- |
| `j` / `k` | Move between rows |
| `h` / `l` | Nudge a slider or pick an option |
| `Enter` | Select (on a range slider, switch handles) |
| `o` | Power on/off |
| `a` / `m` | Switch between Auto and Manual |
| `p` | Pause for 1 hour |
| `s` | Pause until sunrise |

`omarchy toggle nightlight`, and the Omarchy menu entry that runs it, flips Gloam's power switch. In daytime, when the screen is already neutral, Gloam stays on.

## Location and network

With **Location** sun times, Gloam follows Omarchy's weather settings (`~/.local/state/omarchy/settings/weather.json`).

- A pinned place with coordinates needs no network request. For a place name alone, Gloam sends the name to [Open-Meteo](https://open-meteo.com/en/docs/geocoding-api) and saves the coordinates.
- When the file is missing, Gloam asks [Omarchy](https://geo.omarchy.org/) for an approximate location based on your public IP address. It checks at startup and hourly, keeps the last known coordinates while offline, and retries after five minutes if the lookup fails.

Choose **Custom** sun times to skip both lookups.

Settings are saved in `~/.local/state/omarchy/settings/imranzero-gloam.json`.

## Command line

The service answers on the `nightlight` IPC target. The panel answers on `imranzero.gloam` (`open`, `close`, `toggle`).

```bash
omarchy-shell nightlight status
omarchy-shell nightlight power               # on/off
omarchy-shell nightlight setMode auto        # or manual
omarchy-shell nightlight setNightTemperature 4500
omarchy-shell nightlight setDayTemperature 6500
omarchy-shell nightlight setNightGamma 60
omarchy-shell nightlight setGamma 100
omarchy-shell nightlight setFade 120         # minutes
omarchy-shell nightlight setEveningOffset -60
omarchy-shell nightlight setSunrise 6:30     # switches to custom times
omarchy-shell nightlight setSunset "6:45 pm"
omarchy-shell nightlight sunFromLocation     # back to your location's times
omarchy-shell nightlight pause 3600          # seconds, "sunrise" or "clear"
omarchy-shell nightlight setTemperature 4200 # manual mode
omarchy-shell imranzero.gloam toggle         # open or close the panel
```

## Translations

Gloam's strings are in `i18n/en.json`. To add a language, copy that file to `i18n/<code>.json` (Omarchy's language codes, such as `da` or `pt-BR`) and translate the values. Any string missing from a translation falls back to English.

## License

MIT
