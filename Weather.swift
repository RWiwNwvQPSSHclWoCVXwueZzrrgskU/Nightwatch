// Nightwatch: a small weather window.
// Shows the Bureau of Meteorology satellite viewer (or any page you add) with reports for Perth, Melbourne and the
// Gold Coast underneath. Build it with build_weather.sh, which sits next to this file.

import SwiftUI
import AppKit
import WebKit
import Charts

@main
struct NightwatchApp: App {
    @NSApplicationDelegateAdaptor(NightwatchDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup("Nightwatch") {
            WeatherView()
        }
        .defaultSize(width: 1100, height: 880)
    }
}

/// Adds a button to the menu bar (top right of the screen) that shows and hides the weather window.
/// Left-click toggles the window. Right-click gives a small menu with Quit.
final class NightwatchDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private weak var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "cloud.sun", accessibilityDescription: "Nightwatch")
            button.toolTip = "Show or hide Nightwatch"
            button.target = self
            button.action = #selector(clicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
        // Remember the main window as soon as it exists, so closing it hides it instead of destroying it.
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeMainNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, self.window == nil, let w = note.object as? NSWindow, w.styleMask.contains(.titled) else { return }
            self.window = w
            w.delegate = self
        }
    }

    private var mainWindow: NSWindow? {
        window ?? NSApp.windows.first { $0.styleMask.contains(.titled) && !($0 is NSPanel) }
    }

    @objc private func clicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle: "Show or hide Nightwatch", action: #selector(toggle), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "Quit Nightwatch", action: #selector(quit), keyEquivalent: "").target = self
            statusItem?.menu = menu
            statusItem?.button?.performClick(nil)
            statusItem?.menu = nil
        } else {
            toggle()
        }
    }

    @objc private func toggle() {
        guard let w = mainWindow else { return }
        if w.isVisible && NSApp.isActive && !w.isMiniaturized {
            w.orderOut(nil)
        } else {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    // The red close button hides the window, so the menu bar button can bring it back.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // Clicking the app in the Dock brings the window back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { toggle() }
        return true
    }
}

/// A weather page that can be opened in the window, such as the Bureau of Meteorology satellite viewer.
struct WeatherSource: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var address: String
}

/// Shows a web page with no stored data: no cookies or history are kept, and nothing is loaded until Load is pressed.
struct WeatherWebView: NSViewRepresentable {
    let url: URL
    let token: Int
    let onProblem: (String?) -> Void
    var onStatus: (String) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(onProblem: onProblem, onStatus: onStatus) }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        let view = WKWebView(frame: .zero, configuration: config)
        // Some sites send nothing to a browser that does not call itself Safari.
        view.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        context.coordinator.lastURL = url
        context.coordinator.lastToken = token
        view.load(URLRequest(url: url))
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.onProblem = onProblem
        context.coordinator.onStatus = onStatus
        if context.coordinator.lastURL != url || context.coordinator.lastToken != token {
            context.coordinator.lastURL = url
            context.coordinator.lastToken = token
            view.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var onProblem: (String?) -> Void
        var onStatus: (String) -> Void
        var lastURL: URL?
        var lastToken = 0

        init(onProblem: @escaping (String?) -> Void, onStatus: @escaping (String) -> Void) {
            self.onProblem = onProblem
            self.onStatus = onStatus
        }

        // Pages that open a "new window" are shown in the same view instead of doing nothing.
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url { webView.load(URLRequest(url: url)) }
            return nil
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            onStatus("Loading " + (webView.url?.absoluteString ?? "") + "…")
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            // Links that lead to a different website open in the normal browser instead of inside the window.
            if navigationAction.navigationType == .linkActivated,
               let target = navigationAction.request.url, let current = webView.url,
               let a = target.host?.split(separator: ".").suffix(3).joined(separator: "."),
               let b = current.host?.split(separator: ".").suffix(3).joined(separator: "."),
               a != b {
                NSWorkspace.shared.open(target)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            onProblem(nil)
            onStatus("Page loaded: " + (webView.title.flatMap { $0.isEmpty ? nil : $0 } ?? webView.url?.absoluteString ?? ""))
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            onProblem(error.localizedDescription)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            onProblem(error.localizedDescription)
        }
    }
}

/// A town or city whose weather is shown. There are always three of them, and each can be changed.
struct Place: Codable, Equatable, Sendable, Identifiable {
    var name: String
    var region: String = ""
    var lat: Double
    var lon: Double

    var key: String { "\(name)|\(lat)|\(lon)" }
    var id: String { key }

    static let defaults: [Place] = [
        Place(name: "Perth", region: "Western Australia", lat: -31.9505, lon: 115.8605),
        Place(name: "Melbourne", region: "Victoria", lat: -37.8136, lon: 144.9631),
        Place(name: "Gold Coast", region: "Queensland", lat: -28.0167, lon: 153.4000)
    ]

    static func load() -> [Place] {
        if let data = UserDefaults.standard.data(forKey: "skywatchPlaces"),
           let list = try? JSONDecoder().decode([Place].self, from: data), list.count == 3 { return list }
        return defaults
    }

    static func save(_ places: [Place]) {
        if let data = try? JSONEncoder().encode(places) { UserDefaults.standard.set(data, forKey: "skywatchPlaces") }
    }

    /// Looks a place up by name with Open-Meteo's free place search.
    static func search(_ text: String) async throws -> [Place] {
        var parts = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        parts.queryItems = [
            URLQueryItem(name: "name", value: text),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = parts.url else { throw URLError(.badURL) }
        let (data, _) = try await URLSession(configuration: .ephemeral).data(from: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { r in
            guard let name = r["name"] as? String,
                  let lat = (r["latitude"] as? NSNumber)?.doubleValue,
                  let lon = (r["longitude"] as? NSNumber)?.doubleValue else { return nil }
            let region = [r["admin1"] as? String, r["country"] as? String].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
            return Place(name: name, region: region, lat: lat, lon: lon)
        }
    }
}

struct PlaceSearchView: View {
    let slotName: String
    let onPick: (Place) -> Void
    let onReset: () -> Void

    @State private var query = ""
    @State private var results: [Place] = []
    @State private var message: String?
    @State private var searching = false

    private func run() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { results = []; message = nil; return }
        searching = true
        defer { searching = false }
        do {
            let found = try await Place.search(text)
            if Task.isCancelled { return }
            results = found
            message = found.isEmpty ? "No places found." : nil
        } catch {
            if Task.isCancelled { return }
            results = []
            message = "The search needs an internet connection."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Change \(slotName)").font(.headline)
            TextField("Search for a town or city", text: $query).textFieldStyle(.roundedBorder)
            if searching { ProgressView().controlSize(.small) }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(results) { place in
                        Button { onPick(place) } label: {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(place.name).font(.callout.weight(.medium))
                                if !place.region.isEmpty { Text(place.region).font(.caption).foregroundStyle(.secondary) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4).padding(.horizontal, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(height: results.isEmpty ? 0 : 190)
            Divider()
            Button("Put back Perth, Melbourne and Gold Coast", action: onReset).font(.caption)
        }
        .padding(14)
        .frame(width: 340)
        .task(id: query) {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            await run()
        }
    }
}

/// Today's conditions and the next few days for one city, from the free Open-Meteo service.
struct CityWeather: Identifiable, Sendable {
    struct Day: Sendable, Identifiable {
        let id = UUID()
        let date: Date?
        let code: Int
        let high: Double
        let low: Double
        let rain: Int?
    }
    let id = UUID()
    let name: String
    let temperature: Double
    let feelsLike: Double
    let humidity: Int
    let wind: Double
    let gust: Double
    let code: Int
    let isDay: Bool
    let days: [Day]
    let sunrise: String   // "5:32 am", local to the city
    let sunset: String
    let daylight: String  // "14h 12m"
    let moonrise: String
    let moonset: String
    let night: String        // "Dark, good for stars"
    let nightDetail: String  // "Cloud 20% · moon up 5 of 7 hrs · 63% lit"

    /// Turns "2026-12-15T05:32" into "5:32 am" without any time zone maths (the text is already local to the city).
    static func clock(_ text: String?) -> (text: String, minutes: Int)? {
        guard let text, let t = text.split(separator: "T").last else { return nil }
        let bits = t.split(separator: ":")
        guard bits.count >= 2, let h = Int(bits[0]), let m = Int(bits[1]) else { return nil }
        let h12 = h % 12 == 0 ? 12 : h % 12
        return (String(format: "%d:%02d %@", h12, m, h < 12 ? "am" : "pm"), h * 60 + m)
    }

    private struct Response: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let apparent_temperature: Double
            let relative_humidity_2m: Int
            let weather_code: Int
            let wind_speed_10m: Double
            let wind_gusts_10m: Double
            let is_day: Int
        }
        struct Daily: Decodable {
            let time: [String]
            let weather_code: [Int]
            let temperature_2m_max: [Double]
            let temperature_2m_min: [Double]
            let precipitation_probability_max: [Int?]
            let sunrise: [String]?
            let sunset: [String]?
        }
        struct Hourly: Decodable {
            let time: [String]
            let cloud_cover: [Int?]
        }
        let current: Current
        let daily: Daily
        let hourly: Hourly?
        let utc_offset_seconds: Int?
    }

    static func fetch(name: String, lat: Double, lon: Double) async throws -> CityWeather {
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        parts.queryItems = [
            URLQueryItem(name: "latitude", value: String(lat)),
            URLQueryItem(name: "longitude", value: String(lon)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,wind_gusts_10m,is_day"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset"),
            URLQueryItem(name: "hourly", value: "cloud_cover"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "5")
        ]
        guard let url = parts.url else { throw URLError(.badURL) }
        let session = URLSession(configuration: .ephemeral)
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { throw URLError(.badServerResponse) }
        let r = try JSONDecoder().decode(Response.self, from: data)
        let format = DateFormatter()
        format.dateFormat = "yyyy-MM-dd"
        format.locale = Locale(identifier: "en_US_POSIX")
        var days: [Day] = []
        for i in 0..<min(r.daily.time.count, r.daily.weather_code.count, r.daily.temperature_2m_max.count,
                          r.daily.temperature_2m_min.count, r.daily.precipitation_probability_max.count) {
            days.append(Day(date: format.date(from: r.daily.time[i]), code: r.daily.weather_code[i],
                            high: r.daily.temperature_2m_max[i], low: r.daily.temperature_2m_min[i],
                            rain: r.daily.precipitation_probability_max[i]))
        }
        let rise = clock(r.daily.sunrise?.first), set = clock(r.daily.sunset?.first)
        var daylight = "–"
        if let rise, let set, set.minutes > rise.minutes {
            let d = set.minutes - rise.minutes
            daylight = "\(d / 60)h \(d % 60)m"
        }
        let offset = r.utc_offset_seconds ?? 0
        let moon = MoonCalc.tonight(lat: lat, lon: lon, offset: offset, hourlyTimes: r.hourly?.time ?? [], clouds: r.hourly?.cloud_cover ?? [])
        return CityWeather(name: name, temperature: r.current.temperature_2m, feelsLike: r.current.apparent_temperature,
                           humidity: r.current.relative_humidity_2m, wind: r.current.wind_speed_10m, gust: r.current.wind_gusts_10m,
                           code: r.current.weather_code, isDay: r.current.is_day == 1, days: days,
                           sunrise: rise?.text ?? "–", sunset: set?.text ?? "–", daylight: daylight,
                           moonrise: moon.rise, moonset: moon.set, night: moon.title, nightDetail: moon.detail)
    }

    static func describe(_ code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55, 56, 57: return "Drizzle"
        case 61, 63, 65, 66, 67: return "Rain"
        case 71, 73, 75, 77: return "Snow"
        case 80, 81, 82: return "Showers"
        case 85, 86: return "Snow showers"
        case 95, 96, 99: return "Thunderstorms"
        default: return "Unknown"
        }
    }

    static func symbol(_ code: Int, day: Bool = true) -> String {
        switch code {
        case 0: return day ? "sun.max" : "moon.stars"
        case 1: return day ? "sun.max" : "moon"
        case 2: return day ? "cloud.sun" : "cloud.moon"
        case 3: return "cloud"
        case 45, 48: return "cloud.fog"
        case 51, 53, 55, 56, 57: return "cloud.drizzle"
        case 61, 63, 65, 66, 67: return "cloud.rain"
        case 71, 73, 75, 77, 85, 86: return "snowflake"
        case 80, 81, 82: return "cloud.heavyrain"
        case 95, 96, 99: return "cloud.bolt.rain"
        default: return "questionmark.circle"
        }
    }
}

struct CityWeatherCard: View {
    let weather: CityWeather?
    let name: String
    var onOpen: () -> Void = {}
    var onEdit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(name).font(.headline).lineLimit(1)
                Button { onEdit() } label: { Image(systemName: "pencil").font(.caption) }
                    .buttonStyle(.borderless).help("Change this city")
                Spacer()
                if let w = weather {
                    Image(systemName: CityWeather.symbol(w.code, day: w.isDay)).font(.title3).symbolRenderingMode(.multicolor)
                }
            }
            if let w = weather {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(String(format: "%.0f°", w.temperature)).font(.system(size: 30, weight: .semibold, design: .rounded))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(CityWeather.describe(w.code)).font(.callout)
                        Text(String(format: "Feels like %.0f°", w.feelsLike)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(String(format: "Wind %.0f km/h (gusts %.0f) · Humidity %d%%", w.wind, w.gust, w.humidity))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                Divider()
                HStack(spacing: 4) {
                    ForEach(w.days.prefix(5)) { d in
                        VStack(spacing: 2) {
                            Text(d.date.map { $0.formatted(.dateTime.weekday(.abbreviated)) } ?? "").font(.caption2.weight(.semibold))
                            Image(systemName: CityWeather.symbol(d.code)).symbolRenderingMode(.multicolor).font(.caption)
                            Text(String(format: "%.0f°", d.high)).font(.caption2.monospacedDigit())
                            Text(String(format: "%.0f°", d.low)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                            Text(d.rain.map { "\($0)%" } ?? "–").font(.system(size: 9)).foregroundStyle(.blue)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } else {
                Spacer()
                Text("Press Load to get the report").font(.callout).foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 168, maxHeight: 168, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.10)))
        .contentShape(Rectangle())
        .onTapGesture { if weather != nil { onOpen() } }
        .help(weather == nil ? "" : "Click for the full report on " + name)
    }
}

/// The moon's phase worked out on the Mac from the date, so it needs no internet.
struct MoonPhase {
    static let cycle = 29.530588853
    let age: Double   // days since the last new moon

    init(date: Date = Date()) {
        // A known new moon: 6 January 2000, 18:14 UTC.
        let days = date.timeIntervalSince(Date(timeIntervalSince1970: 947182440)) / 86400
        var a = days.truncatingRemainder(dividingBy: Self.cycle)
        if a < 0 { a += Self.cycle }
        age = a
    }

    var illumination: Int { Int(((1 - cos(2 * Double.pi * age / Self.cycle)) / 2 * 100).rounded()) }

    private var index: Int { Int(((age / Self.cycle) * 8).rounded()) % 8 }

    var name: String {
        ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"][index]
    }

    var symbol: String {
        ["moonphase.new.moon", "moonphase.waxing.crescent", "moonphase.first.quarter", "moonphase.waxing.gibbous",
         "moonphase.full.moon", "moonphase.waning.gibbous", "moonphase.last.quarter", "moonphase.waning.crescent"][index]
    }

    private func days(until target: Double) -> Double {
        var d = target - age
        if d <= 0 { d += Self.cycle }
        return d
    }

    var nextFull: Date { Date().addingTimeInterval(days(until: Self.cycle / 2) * 86400) }
    var nextNew: Date { Date().addingTimeInterval(days(until: Self.cycle) * 86400) }
}

/// Moonrise, moonset and a "how bright will tonight be" rating, worked out on the Mac (no internet needed for the moon itself).
enum MoonCalc {
    private static let rad = Double.pi / 180

    /// The moon's height above the horizon in radians, for a place and moment.
    static func altitude(_ date: Date, lat: Double, lon: Double) -> Double {
        let d = date.timeIntervalSince1970 / 86400 - 0.5 + 2440588 - 2451545
        let L = rad * (218.316 + 13.176396 * d), M = rad * (134.963 + 13.064993 * d), F = rad * (93.272 + 13.229350 * d)
        let l = L + rad * 6.289 * sin(M), b = rad * 5.128 * sin(F)
        let e = rad * 23.4397
        let ra = atan2(sin(l) * cos(e) - tan(b) * sin(e), cos(l))
        let dec = asin(sin(b) * cos(e) + cos(b) * sin(e) * sin(l))
        let H = rad * (280.16 + 360.9856235 * d) - rad * -lon - ra
        let phi = rad * lat
        var h = asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(H))
        let hh = max(h, 0)
        h += 0.0002967 / tan(hh + 0.00312536 / (hh + 0.08901179))
        return h
    }

    /// Hours after `dayStart` when the moon rises and sets (nil if it doesn't that day).
    static func riseSet(dayStart: Date, lat: Double, lon: Double) -> (rise: Double?, set: Double?) {
        let hc = 0.133 * rad
        func alt(_ hours: Double) -> Double { altitude(dayStart.addingTimeInterval(hours * 3600), lat: lat, lon: lon) - hc }
        var h0 = alt(0)
        var rise: Double?, set: Double?
        var i = 1.0
        while i <= 24 {
            let h1 = alt(i), h2 = alt(i + 1)
            let a = (h0 + h2) / 2 - h1, b = (h2 - h0) / 2
            if a != 0 {
                let xe = -b / (2 * a), ye = (a * xe + b) * xe + h1
                let d = b * b - 4 * a * h1
                var roots = 0
                var x1 = 0.0, x2 = 0.0
                if d >= 0 {
                    let dx = d.squareRoot() / (abs(a) * 2)
                    x1 = xe - dx; x2 = xe + dx
                    if abs(x1) <= 1 { roots += 1 }
                    if abs(x2) <= 1 { roots += 1 }
                    if x1 < -1 { x1 = x2 }
                }
                if roots == 1 {
                    if h0 < 0 { rise = i + x1 } else { set = i + x1 }
                } else if roots == 2 {
                    rise = i + (ye < 0 ? x2 : x1)
                    set = i + (ye < 0 ? x1 : x2)
                }
            }
            if rise != nil && set != nil { break }
            h0 = h2
            i += 2
        }
        return (rise, set)
    }

    private static func clockText(_ localSeconds: Double) -> String {
        let secs = localSeconds - (localSeconds / 86400).rounded(.down) * 86400
        let h = Int(secs / 3600), m = Int((secs - Double(h) * 3600) / 60)
        return String(format: "%d:%02d %@", h % 12 == 0 ? 12 : h % 12, m, h < 12 ? "am" : "pm")
    }

    static func tonight(lat: Double, lon: Double, offset: Int, hourlyTimes: [String], clouds: [Int?])
        -> (rise: String, set: String, title: String, detail: String) {
        let off = Double(offset)
        let nowLocal = Date().timeIntervalSince1970 + off          // the city's clock, counted as if it were UTC
        let day0 = (nowLocal / 86400).rounded(.down) * 86400        // midnight in the city
        let dayStart = Date(timeIntervalSince1970: day0 - off)

        let rs = riseSet(dayStart: dayStart, lat: lat, lon: lon)
        let rise = rs.rise.map { clockText(day0 + $0 * 3600) } ?? "–"
        let set = rs.set.map { clockText(day0 + $0 * 3600) } ?? "–"

        // "Tonight" is 9 pm to 4 am; after midnight it is the night already under way.
        let hourNow = (nowLocal - day0) / 3600
        let start = hourNow < 5 ? (nowLocal / 3600).rounded(.down) * 3600 : day0 + 21 * 3600
        let end = (hourNow < 5 ? day0 : day0 + 86400) + 4 * 3600
        var up = 0, total = 0
        var t = start
        while t <= end {
            total += 1
            if altitude(Date(timeIntervalSince1970: t - off), lat: lat, lon: lon) > 0 { up += 1 }
            t += 3600
        }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = TimeZone(secondsFromGMT: 0)
        parser.dateFormat = "yyyy-MM-dd'T'HH:mm"
        var cloudSum = 0.0, cloudCount = 0.0
        for (i, text) in hourlyTimes.enumerated() where i < clouds.count {
            guard let c = clouds[i], let d = parser.date(from: text) else { continue }
            let sec = d.timeIntervalSince1970
            if sec >= start && sec <= end { cloudSum += Double(c); cloudCount += 1 }
        }
        guard total > 0, cloudCount > 0 else { return (rise, set, "–", "") }
        let cloud = cloudSum / cloudCount
        let lit = MoonPhase(date: Date(timeIntervalSince1970: (start + end) / 2 - off)).illumination
        let upFraction = Double(up) / Double(total)
        let effective = Double(lit) / 100 * upFraction * (1 - 0.9 * cloud / 100)
        let title: String
        if effective < 0.1 { title = cloud < 30 ? "Dark, good for stars" : "Dark and cloudy" }
        else if effective < 0.3 { title = "Dim moonlight" }
        else if effective < 0.6 { title = "Moonlit night" }
        else { title = "Bright night" }
        let detail = String(format: "Cloud %.0f%% · moon up %d of %d hrs · %d%% lit", cloud, up, total, lit)
        return (rise, set, title, detail)
    }
}

/// A narrow panel down the right of the page showing sunrise and sunset for the three cities.
struct SunPanel: View {
    let places: [Place]
    let reports: [String: CityWeather]

    var body: some View {
        return ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            Label("Sun today", systemImage: "sun.horizon").font(.headline)
            ForEach(places) { place in
                VStack(alignment: .leading, spacing: 4) {
                    Text(place.name).font(.callout.weight(.semibold)).lineLimit(1)
                    if let w = reports[place.key] {
                        Label(w.sunrise, systemImage: "sunrise").font(.callout.monospacedDigit())
                        Label(w.sunset, systemImage: "sunset").font(.callout.monospacedDigit())
                        Text("Daylight " + w.daylight).font(.caption).foregroundStyle(.secondary)
                        Divider()
                        Label("Moonrise " + w.moonrise, systemImage: "moon.stars").font(.caption.monospacedDigit())
                        Label("Moonset " + w.moonset, systemImage: "moon.zzz").font(.caption.monospacedDigit())
                        Text("Tonight: " + w.night).font(.caption.weight(.semibold))
                        if !w.nightDetail.isEmpty { Text(w.nightDetail).font(.caption2).foregroundStyle(.secondary) }
                    } else {
                        Text("–").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.10)))
            }
            Text("Sun and moon times are local to each city. Tonight is 9 pm to 4 am.").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(12)
        }
        .frame(width: 220)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

// MARK: Detailed report for one city

struct HourPoint: Identifiable, Sendable {
    let id: Int
    let label: String      // "5 PM"
    let day: String        // "Tue 15"
    let temp: Double
    let feels: Double
    let rain: Int?
    let code: Int
    let wind: Double
    let uv: Double?
    let isNight: Bool
}

struct DayDetail: Identifiable, Sendable {
    let id: Int
    let label: String      // "Tue 15"
    let code: Int
    let high: Double
    let low: Double
    let rainChance: Int?
    let rainMM: Double
    let windMax: Double
    let gustMax: Double
    let uvMax: Double?
    let sunrise: String
    let sunset: String
}

struct CityDetail: Sendable {
    let name: String
    let temp: Double
    let feels: Double
    let humidity: Int
    let pressure: Double
    let cloud: Int
    let precipitation: Double
    let windSpeed: Double
    let windDirection: Int
    let gust: Double
    let code: Int
    let isDay: Bool
    let hours: [HourPoint]
    let days: [DayDetail]
    let fetched: Date

    static func compass(_ degrees: Int) -> String {
        let names = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        return names[Int((Double(degrees) / 22.5).rounded()) % 16]
    }

    static func uvText(_ uv: Double?) -> String {
        guard let uv else { return "–" }
        let band = uv < 3 ? "low" : (uv < 6 ? "moderate" : (uv < 8 ? "high" : (uv < 11 ? "very high" : "extreme")))
        return String(format: "%.0f (%@)", uv, band)
    }

    static func fetch(name: String, lat: Double, lon: Double) async throws -> CityDetail {
        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        parts.queryItems = [
            URLQueryItem(name: "latitude", value: String(lat)),
            URLQueryItem(name: "longitude", value: String(lon)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,is_day,pressure_msl,cloud_cover,precipitation"),
            URLQueryItem(name: "hourly", value: "temperature_2m,apparent_temperature,precipitation_probability,weather_code,wind_speed_10m,uv_index,is_day"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,uv_index_max,precipitation_sum,precipitation_probability_max,wind_speed_10m_max,wind_gusts_10m_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "7")
        ]
        guard let url = parts.url else { throw URLError(.badURL) }
        let (data, response) = try await URLSession(configuration: .ephemeral).data(from: url)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 { throw URLError(.badServerResponse) }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cur = root["current"] as? [String: Any],
              let hourly = root["hourly"] as? [String: Any],
              let daily = root["daily"] as? [String: Any] else { throw URLError(.cannotParseResponse) }

        func number(_ d: [String: Any], _ k: String) -> Double { (d[k] as? NSNumber)?.doubleValue ?? 0 }
        func numbers(_ d: [String: Any], _ k: String) -> [Double?] { (d[k] as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue } }
        func strings(_ d: [String: Any], _ k: String) -> [String] { d[k] as? [String] ?? [] }

        let offset = (root["utc_offset_seconds"] as? NSNumber)?.intValue ?? 0
        let zone = TimeZone(secondsFromGMT: offset) ?? .current
        func formatter(_ pattern: String) -> DateFormatter {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = zone
            f.dateFormat = pattern
            return f
        }
        let parse = formatter("yyyy-MM-dd'T'HH:mm")
        let hourLabel = formatter("h a")
        let dayLabel = formatter("EEE d")
        let clock = formatter("h:mm a")

        // Start at the hour we are in now.
        let times = strings(hourly, "time")
        let nowText = (cur["time"] as? String).map { String($0.prefix(13)) + ":00" } ?? ""
        let start = times.firstIndex { $0 >= nowText } ?? 0
        let temps = numbers(hourly, "temperature_2m"), feels = numbers(hourly, "apparent_temperature")
        let rains = numbers(hourly, "precipitation_probability"), codes = numbers(hourly, "weather_code")
        let winds = numbers(hourly, "wind_speed_10m"), uvs = numbers(hourly, "uv_index"), isDays = numbers(hourly, "is_day")
        var hours: [HourPoint] = []
        let end = min(times.count, start + 48)
        if start < end {
            for i in start..<end {
                guard let date = parse.date(from: times[i]), i < temps.count, let t = temps[i] else { continue }
                hours.append(HourPoint(id: hours.count, label: hourLabel.string(from: date), day: dayLabel.string(from: date),
                                       temp: t, feels: (i < feels.count ? feels[i] : nil) ?? t,
                                       rain: i < rains.count ? rains[i].map { Int($0.rounded()) } : nil,
                                       code: i < codes.count ? Int(codes[i] ?? 0) : 0,
                                       wind: i < winds.count ? (winds[i] ?? 0) : 0,
                                       uv: i < uvs.count ? uvs[i] : nil,
                                       isNight: i < isDays.count ? (isDays[i] ?? 1) < 1 : false))
            }
        }

        let dTimes = strings(daily, "time")
        let dCodes = numbers(daily, "weather_code"), dHigh = numbers(daily, "temperature_2m_max"), dLow = numbers(daily, "temperature_2m_min")
        let dRise = strings(daily, "sunrise"), dSet = strings(daily, "sunset"), dUV = numbers(daily, "uv_index_max")
        let dRainMM = numbers(daily, "precipitation_sum"), dRainP = numbers(daily, "precipitation_probability_max")
        let dWind = numbers(daily, "wind_speed_10m_max"), dGust = numbers(daily, "wind_gusts_10m_max")
        let dayParser = formatter("yyyy-MM-dd")
        var days: [DayDetail] = []
        for i in 0..<dTimes.count {
            guard i < dHigh.count, i < dLow.count, let high = dHigh[i], let low = dLow[i] else { continue }
            let label = dayParser.date(from: dTimes[i]).map { dayLabel.string(from: $0) } ?? dTimes[i]
            func clockText(_ list: [String]) -> String { i < list.count ? (parse.date(from: list[i]).map { clock.string(from: $0).lowercased() } ?? "–") : "–" }
            days.append(DayDetail(id: i, label: label, code: i < dCodes.count ? Int(dCodes[i] ?? 0) : 0, high: high, low: low,
                                  rainChance: i < dRainP.count ? dRainP[i].map { Int($0.rounded()) } : nil,
                                  rainMM: i < dRainMM.count ? (dRainMM[i] ?? 0) : 0,
                                  windMax: i < dWind.count ? (dWind[i] ?? 0) : 0, gustMax: i < dGust.count ? (dGust[i] ?? 0) : 0,
                                  uvMax: i < dUV.count ? dUV[i] : nil, sunrise: clockText(dRise), sunset: clockText(dSet)))
        }

        return CityDetail(name: name, temp: number(cur, "temperature_2m"), feels: number(cur, "apparent_temperature"),
                          humidity: Int(number(cur, "relative_humidity_2m")), pressure: number(cur, "pressure_msl"),
                          cloud: Int(number(cur, "cloud_cover")), precipitation: number(cur, "precipitation"),
                          windSpeed: number(cur, "wind_speed_10m"), windDirection: Int(number(cur, "wind_direction_10m")),
                          gust: number(cur, "wind_gusts_10m"), code: Int(number(cur, "weather_code")),
                          isDay: number(cur, "is_day") >= 1, hours: hours, days: days, fetched: Date())
    }
}

/// A coloured bar showing a day's low and high against the range of the whole week.
struct TemperatureRange: View {
    let low: Double
    let high: Double
    let minimum: Double
    let maximum: Double

    var body: some View {
        GeometryReader { geo in
            let span = max(1, maximum - minimum)
            let x0 = geo.size.width * CGFloat((low - minimum) / span)
            let x1 = geo.size.width * CGFloat((high - minimum) / span)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.18))
                Capsule().fill(LinearGradient(colors: [.blue, .orange], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, x1 - x0))
                    .offset(x: x0)
            }
        }
        .frame(height: 6)
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.10)))
    }
}

/// The whole-window report for one city.
struct CityDetailView: View {
    let place: Place
    let onBack: () -> Void

    private var name: String { place.name }

    @State private var detail: CityDetail?
    @State private var problem: String?
    @State private var loading = false

    private func load() async {
        loading = true
        problem = nil
        do {
            detail = try await CityDetail.fetch(name: place.name, lat: place.lat, lon: place.lon)
        } catch {
            problem = "Couldn't get the report. Check your internet connection and press Refresh."
        }
        loading = false
    }

    private func axisLabel(_ hours: [HourPoint], _ value: AxisValue) -> String {
        guard let i = value.as(Int.self), hours.indices.contains(i) else { return "" }
        return hours[i].label.replacingOccurrences(of: " ", with: "").lowercased()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { onBack() } label: { Label("Back", systemImage: "chevron.left") }
                    .keyboardShortcut(.cancelAction)
                Text(name).font(.title2.weight(.semibold))
                if loading { ProgressView().controlSize(.small) }
                Spacer()
                if let d = detail {
                    Text("Updated " + d.fetched.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                }
                Button { Task { await load() } } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                    .keyboardShortcut("r", modifiers: .command)
            }
            .padding(12)
            Divider()
            if let d = detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        now(d)
                        hourly(d)
                        week(d)
                        Text("Data from Open-Meteo. Times are local to \(name).").font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(18)
                }
            } else if let problem {
                Text(problem).foregroundStyle(.red).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView("Getting the report…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task(id: place.key) { await load() }
    }

    private func now(_ d: CityDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 18) {
                Image(systemName: CityWeather.symbol(d.code, day: d.isDay)).font(.system(size: 64)).symbolRenderingMode(.multicolor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.0f°", d.temp)).font(.system(size: 64, weight: .semibold, design: .rounded))
                    Text(CityWeather.describe(d.code) + String(format: " · feels like %.0f°", d.feels)).font(.title3).foregroundStyle(.secondary)
                }
                Spacer()
            }
            let today = d.days.first
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], spacing: 10) {
                StatTile(title: "Wind", value: String(format: "%.0f km/h %@", d.windSpeed, CityDetail.compass(d.windDirection)), symbol: "wind")
                StatTile(title: "Gusts", value: String(format: "%.0f km/h", d.gust), symbol: "gauge.with.dots.needle.67percent")
                StatTile(title: "Humidity", value: "\(d.humidity)%", symbol: "humidity")
                StatTile(title: "Pressure", value: String(format: "%.0f hPa", d.pressure), symbol: "barometer")
                StatTile(title: "Cloud cover", value: "\(d.cloud)%", symbol: "cloud")
                StatTile(title: "Rain now", value: String(format: "%.1f mm", d.precipitation), symbol: "drop")
                StatTile(title: "UV today (max)", value: CityDetail.uvText(today?.uvMax), symbol: "sun.max")
                StatTile(title: "Sunrise", value: today?.sunrise ?? "–", symbol: "sunrise")
                StatTile(title: "Sunset", value: today?.sunset ?? "–", symbol: "sunset")
            }
        }
    }

    private func hourly(_ d: CityDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Next 48 hours").font(.title3.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(alignment: .top, spacing: 6) {
                    ForEach(d.hours) { h in
                        VStack(spacing: 4) {
                            Text(h.label.hasPrefix("12 A") || h.id == 0 ? h.day : " ").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                            Text(h.label).font(.caption2).foregroundStyle(.secondary)
                            Image(systemName: CityWeather.symbol(h.code, day: !h.isNight)).symbolRenderingMode(.multicolor)
                            Text(String(format: "%.0f°", h.temp)).font(.caption.weight(.medium).monospacedDigit())
                            Text(h.rain.map { "\($0)%" } ?? "–").font(.system(size: 10)).foregroundStyle(.blue)
                        }
                        .frame(width: 46)
                    }
                }
                .padding(.vertical, 4)
            }
            Text("Temperature (°C)").font(.caption).foregroundStyle(.secondary)
            Chart(d.hours) { h in
                AreaMark(x: .value("Hour", h.id), y: .value("Temperature", h.temp))
                    .foregroundStyle(Color.orange.opacity(0.18)).interpolationMethod(.catmullRom)
                LineMark(x: .value("Hour", h.id), y: .value("Temperature", h.temp))
                    .foregroundStyle(Color.orange).interpolationMethod(.catmullRom)
                LineMark(x: .value("Hour", h.id), y: .value("Feels like", h.feels))
                    .foregroundStyle(Color.gray.opacity(0.6)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .interpolationMethod(.catmullRom)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                AxisMarks(values: Array(stride(from: 0, to: d.hours.count, by: 6))) { value in
                    AxisGridLine()
                    AxisValueLabel { Text(axisLabel(d.hours, value)) }
                }
            }
            .frame(height: 170)
            Text("Chance of rain (%)").font(.caption).foregroundStyle(.secondary)
            Chart(d.hours) { h in
                BarMark(x: .value("Hour", h.id), y: .value("Chance of rain", h.rain ?? 0))
                    .foregroundStyle(Color.blue.opacity(0.7))
            }
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks(values: Array(stride(from: 0, to: d.hours.count, by: 6))) { value in
                    AxisGridLine()
                    AxisValueLabel { Text(axisLabel(d.hours, value)) }
                }
            }
            .frame(height: 110)
        }
    }

    private func week(_ d: CityDetail) -> some View {
        let lo = d.days.map(\.low).min() ?? 0
        let hi = d.days.map(\.high).max() ?? 30
        return VStack(alignment: .leading, spacing: 8) {
            Text("The week ahead").font(.title3.weight(.semibold))
            ForEach(d.days) { day in
                HStack(spacing: 12) {
                    Text(day.label).font(.callout.weight(.medium)).frame(width: 64, alignment: .leading)
                    Image(systemName: CityWeather.symbol(day.code)).symbolRenderingMode(.multicolor).frame(width: 26)
                    Text(CityWeather.describe(day.code)).font(.callout).frame(width: 110, alignment: .leading).lineLimit(1)
                    Text(String(format: "%.0f°", day.low)).font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
                    TemperatureRange(low: day.low, high: day.high, minimum: lo, maximum: hi).frame(minWidth: 80)
                    Text(String(format: "%.0f°", day.high)).font(.callout.monospacedDigit()).frame(width: 36, alignment: .leading)
                    Text((day.rainChance.map { "\($0)%" } ?? "–") + String(format: " · %.1f mm", day.rainMM))
                        .font(.caption).foregroundStyle(.blue).frame(width: 100, alignment: .leading)
                    Text(String(format: "Wind %.0f (gusts %.0f)", day.windMax, day.gustMax)).font(.caption).foregroundStyle(.secondary).frame(width: 130, alignment: .leading)
                    Text("UV " + CityDetail.uvText(day.uvMax)).font(.caption).foregroundStyle(.secondary).frame(width: 110, alignment: .leading).lineLimit(1)
                    Text("↑ \(day.sunrise)  ↓ \(day.sunset)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
                Divider()
            }
        }
    }
}

struct WeatherView: View {

    private static let builtIn: [WeatherSource] = [
        WeatherSource(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!, name: "BOM satellite", address: "http://satview.bom.gov.au/"),
        WeatherSource(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A2")!, name: "BOM rain radar", address: "http://www.bom.gov.au/australia/radar/"),
        WeatherSource(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A3")!, name: "Windy (Australia)", address: "https://www.windy.com/?-25.0,134.0,4")
    ]

    @AppStorage("weatherSourceID") private var selectedID = "00000000-0000-0000-0000-0000000000A1"
    @State private var loadedURL: URL?
    @State private var token = 0
    @State private var problem: String?
    @State private var reports: [String: CityWeather] = [:]
    @State private var reportProblem: String?
    @State private var reportsUpdated: Date?
    @State private var loadingReports = false
    @State private var pageStatus = ""
    @State private var detailCity: Place?
    @State private var places: [Place] = Place.load()
    @State private var editingSlot: Int?

    private var all: [WeatherSource] { Self.builtIn }
    private var current: WeatherSource? { all.first { $0.id.uuidString == selectedID } ?? all.first }

    private func normalised(_ text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if !t.contains("://") { t = "https://" + t }
        guard let url = URL(string: t), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host != nil else { return nil }
        return url
    }

    private func load() {
        guard let source = current, let url = normalised(source.address) else { problem = "That address isn't valid."; return }
        problem = nil
        if loadedURL == url { token += 1 } else { loadedURL = url }
        Task { await loadReports() }
    }

    @MainActor
    private func loadReports() async {
        guard !loadingReports else { return }
        loadingReports = true
        reportProblem = nil
        var failed: [String] = []
        for city in places {
            do {
                reports[city.key] = try await CityWeather.fetch(name: city.name, lat: city.lat, lon: city.lon)
            } catch {
                failed.append(city.name)
            }
        }
        reportsUpdated = failed.count == places.count ? reportsUpdated : Date()
        if !failed.isEmpty { reportProblem = "Couldn't get the report for " + failed.joined(separator: ", ") + ". Check your internet connection and press Reload." }
        loadingReports = false
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Weather").font(.headline)
                Picker("Source", selection: Binding(get: { current?.id.uuidString ?? "" }, set: { selectedID = $0; loadedURL = nil; problem = nil })) {
                    ForEach(all) { Text($0.name).tag($0.id.uuidString) }
                }
                .labelsHidden().frame(width: 220)
                Button { load() } label: { Label(loadedURL == nil ? "Load" : "Reload", systemImage: loadedURL == nil ? "arrow.down.circle" : "arrow.clockwise") }
                    .keyboardShortcut("r", modifiers: .command)
                Spacer()
                if let url = loadedURL {
                    Button { NSWorkspace.shared.open(url) } label: { Image(systemName: "safari") }
                        .help("Open this page in your browser")
                }
            }
            .padding(12)
            Divider()
            HStack(spacing: 0) {
            ZStack {
                if let url = loadedURL {
                    WeatherWebView(url: url, token: token, onProblem: { problem = $0 }, onStatus: { pageStatus = $0 })
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "cloud.sun.rain").font(.system(size: 42)).foregroundStyle(.secondary)
                        Text("Nothing is loaded yet.").font(.headline)
                        Text("Press Load to open the page and get the three city reports.")
                            .foregroundStyle(.secondary)
                        Button("Load \(current?.name ?? "")") { load() }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            SunPanel(places: places, reports: reports)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !pageStatus.isEmpty && problem == nil {
                Divider()
                Text(pageStatus).font(.caption).foregroundStyle(.secondary).lineLimit(1).padding(.horizontal, 8).padding(.vertical, 4)
            }
            if let problem {
                Divider()
                Text(problem).font(.footnote).foregroundStyle(.red).padding(8)
            }
            Divider()
            VStack(spacing: 6) {
                HStack(spacing: 10) {
                    ForEach(0..<places.count, id: \.self) { i in
                        CityWeatherCard(weather: reports[places[i].key], name: places[i].name,
                                        onOpen: { detailCity = places[i] },
                                        onEdit: { editingSlot = i })
                            .popover(isPresented: Binding(get: { editingSlot == i }, set: { if !$0 { editingSlot = nil } })) {
                                PlaceSearchView(
                                    slotName: places[i].name,
                                    onPick: { place in
                                        places[i] = place
                                        Place.save(places)
                                        editingSlot = nil
                                        Task { await loadReports() }
                                    },
                                    onReset: {
                                        places = Place.defaults
                                        Place.save(places)
                                        editingSlot = nil
                                        Task { await loadReports() }
                                    })
                            }
                    }
                }
                HStack {
                    if loadingReports { ProgressView().controlSize(.small); Text("Getting the reports…").font(.caption).foregroundStyle(.secondary) }
                    else if let reportProblem { Text(reportProblem).font(.caption).foregroundStyle(.red) }
                    else if let reportsUpdated { Text("Reports updated " + reportsUpdated.formatted(date: .omitted, time: .shortened) + " · data from Open-Meteo").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                }
            }
            .padding(10)
            Divider()
            Text("Reports come from Open-Meteo (only the city coordinates are sent). The web page is shown with no cookies or history kept.")
                .font(.footnote).foregroundStyle(.secondary).padding(8)
        }
    }

    var body: some View {
        ZStack {
            // The page stays loaded underneath while a city report is open.
            mainContent
                .opacity(detailCity == nil ? 1 : 0)
                .allowsHitTesting(detailCity == nil)
            if let city = detailCity {
                CityDetailView(place: city, onBack: { detailCity = nil })
            }
        }
        .frame(minWidth: 1030, minHeight: 700)
        .onAppear {
            if loadedURL == nil { load() }
        }
    }
}

