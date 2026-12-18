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
Only the city coordinates are sent.

## Building

Requires macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`).

```bash
./build_weather.sh
```

The script builds `Weather.swift` for Apple Silicon and Intel, makes `SkyWatch.app` and signs it
ad-hoc. Rename it to `Nightwatch.app` if you like; on first launch, right-click it and choose **Open**.
