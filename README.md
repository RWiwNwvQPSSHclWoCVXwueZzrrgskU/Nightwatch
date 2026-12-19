## Nightwatch 1.0

A weather window for the Mac menu bar: a live weather page on top, with reports for three cities
underneath and the sun and moon down the side.

### Features

- A built-in page: **BOM satellite**, **BOM rain radar** or **Windy (Australia)**. It is shown with
  no cookies or history kept.
- **Three city cards** (Perth, Melbourne and the Gold Coast to start). Each shows the temperature,
  feels-like, wind, humidity and a 5-day forecast. Use the pencil to search for any other town.
- Click a card for the **full report**: current conditions, the next 48 hours with temperature and
  rain charts, and the week ahead with UV, wind, rain and sun times.
- **Sun and moon panel**: sunrise, sunset, daylight, moonrise and moonset for each city, plus how
  dark tonight will be (moon phase, moon hours and cloud cover). The moon is worked out on the Mac.

### Menu bar

- **Click** the cloud icon to show or hide the window. The red button hides it too.
- **Right-click** for Show or hide and Quit.

### Data

City reports and place search come from the free [Open-Meteo](https://open-meteo.com) service.
Only the city coordinates are sent. The weather pages belong to the Bureau of Meteorology and Windy;
Nightwatch shows them as a browser would and is not affiliated with either.

## Install

Download `Nightwatch.zip`, unzip, and move `Nightwatch.app` to your Applications folder.
Needs macOS 13 or later.

### Opening it the first time

The app is ad-hoc signed but not notarized by Apple (that needs a paid developer account), so macOS
warns you the first time you open it. Right-click the app and choose **Open**. If macOS still won't
open it, go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

## Building

Requires macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`).

```bash
./build_weather.sh
```

The script builds `Weather.swift` for Apple Silicon and Intel, makes `SkyWatch.app` and signs it
ad-hoc. Put an `AppIcon.png` (square, ideally 1024 × 1024) or `AppIcon.icns` next to it for the
app icon shown in the Dock. Rename it to `Nightwatch.app` if you like.

## Licence

Released under the GNU General Public License v3.0. See [LICENSE](LICENSE). This software comes with
no warranty.
