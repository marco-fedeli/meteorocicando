# MeteoRocicando

🇮🇹 [Leggi in italiano](README.md)

A small weather app for the **macOS menu bar**, written in SwiftUI in a single file.
Click the icon: a panel shows forecasts, radar and a historical comparison, and closes by itself after 10 seconds (unless you interact with it).

<p align="center"><img src="docs/screenshot-en.png" alt="MeteoRocicando" width="380"></p>

<p align="center"><img src="docs/simple-en.png" alt="Simple view" width="380"></p>

Built for Busto Arsizio (Italy), but you can add any other city from the menu. The interface is available in **English and Italian**: it starts in your system language and you can switch it with a right-click on the icon → Language.

## What it does

- **Full or simple view:** a button at the top switches from the full panel to one with current conditions, rain and 5 days (%, mm, frost, low and high).
- **Menu bar:** icon and current temperature. Cyan below freezing, orange from 30°; an orange symbol when needed: a bolt for a thunderstorm, a snowflake for ice risk.
- **Now:** conditions, feels-like temperature with a comfort label, wind with direction and gusts, humidity, UV, air quality (EAQI, PM2.5), sunrise and sunset with a countdown, the next change in the weather.
- **Tomorrow morning:** from 2 pm one line sums up 7–9 am the next day (temperature, fog, rain, ice).
- **Warnings at a glance:** amber icons for fog, red for thunderstorms and freezing rain.
- **Rain, pollen, yesterday:** one line says when it rains in the next 24 hours and how much (e.g. "Rain from 19 to 23 · 4.8 mm"); next to the temperature you see how it compares with yesterday at the same hour; when pollen is moderate or higher, a line shows the most present types (Europe only, from Open-Meteo data; the thresholds are approximate).
- **10-day forecast:** rain, wind with direction, humidity, frost (low ≤ 0°) and ice risk (ground ≤ 0.5° with high humidity or rain), min–max bar, trend arrows, Italian public holidays in blue. The *Columns* button swaps wind, humidity and temperature for gusts, cloud cover and sunshine hours. Click a day for a 6-hour breakdown in the same columns, plus the week number.
- **Three tabs:** *Next hours* (24/48/72 hours, temperature plus a second chart of your choice: rain % or mm, wind, gusts, humidity, clouds; hover to read values; *+ Compare* adds a second chart), *Rain radar* (rain over the last 2 hours, zoom from ~600 to ~80 km) and *History* (the forecast against the same day in the previous 5 years).
- **Multiple cities:** *Manage cities…* opens a window with search (showing province and country), your list and a trash button.
- **Evening notification:** after 7 pm, once a day, if tomorrow brings morning fog or ice, frost, heavy rain, strong wind, a thunderstorm or a big temperature swing.
- **Offline:** without a network it shows the last saved data.
- **Units:** metric (°C, km/h, mm, km) or imperial (°F, mph, inches, miles). It starts from your Mac's region and you can switch it with a right-click on the icon → Units.
- **Launch at login:** right-click → "Launch at login".

## Download the app

1. Download `MeteoRocicando.zip` from the [latest release](https://github.com/marco-fedeli/meteorocicando/releases/latest), unzip it and move the app to **Applications**.
2. macOS blocks it on first launch because it is not signed with an Apple certificate. Go to **System Settings → Privacy & Security** and click **Open Anyway** (on macOS 13 and 14, right-click the app → Open is enough).

It runs on Apple Silicon and Intel Macs. The icon appears in the menu bar, not in the Dock.

## Requirements

- macOS 13 or later
- Command Line Tools (`xcode-select --install`). Xcode is not needed.

## Build

```bash
git clone <this repository>
cd meteorocicando
./build.sh
```

This creates `MeteoRocicando.app`. To use launch at login, copy it to `/Applications` (macOS may refuse to register it from other folders).
The app is only ad-hoc signed: if you download a prebuilt copy you will have to allow it in System Settings → Privacy & Security.

## Command-line options (for testing)

```bash
MeteoRocicando.app/Contents/MacOS/MeteoRocicando --open --radar --zoom=7 --hours=48
```

`--open` opens the panel by itself, `--radar` and `--compare` start on the Rain radar or History tab, `--zoom=N` (4–9) and `--hours=N` (24, 48, 72) set the zoom and the time range.

## Data sources

- **[Open-Meteo](https://open-meteo.com/)**: forecasts, air quality, history and geocoding. Free for non-commercial use, data under CC BY 4.0.
- **[RainViewer](https://www.rainviewer.com/)**: rain radar tiles.
- **Esri** (World Dark Gray Base and Reference): radar background map. © Esri, HERE, Garmin, OpenStreetMap contributors. Check Esri's terms of use before redistributing the app or using it commercially.

Network requests contain the coordinates of the selected city (and its name, for search). Nothing else is sent.

## License

[MIT](LICENSE)
