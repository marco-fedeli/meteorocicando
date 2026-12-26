import Combine
import SwiftUI
import AppKit
import Charts
import UserNotifications
import ServiceManagement

// MARK: - Lingua (italiano / inglese)

var appLang: String = UserDefaults.standard.string(forKey: "lang")
    ?? ((Locale.preferredLanguages.first ?? "en").hasPrefix("it") ? "it" : "en")
func L(_ it: String, _ en: String) -> String { appLang == "en" ? en : it }
var appLocale: Locale { Locale(identifier: appLang == "en" ? "en_US" : "it_IT") }

// MARK: - Unità (metriche / anglosassoni). I dati restano in °C, km/h, mm: si converte solo quando si mostra.

var appImperial: Bool = {
    if let u = UserDefaults.standard.string(forKey: "units") { return u == "us" }
    return Locale.current.measurementSystem == .us
}()
func tc(_ c: Double) -> Double { appImperial ? c * 9 / 5 + 32 : c }          // temperatura
func tt(_ c: Double) -> Int { Int(tc(c).rounded()) }
func dtc(_ d: Double) -> Double { appImperial ? d * 9 / 5 : d }              // differenza di temperatura
func spd(_ k: Double) -> Double { appImperial ? k * 0.621371 : k }           // velocità
func spdI(_ k: Double) -> Int { Int(spd(k).rounded()) }
var spdUnit: String { appImperial ? "mph" : "km/h" }
func prc(_ mm: Double) -> Double { appImperial ? mm / 25.4 : mm }            // precipitazioni
var prcUnit: String { appImperial ? "in" : "mm" }
var prcFmt: String { appImperial ? "%.2f" : "%.1f" }
var tempUnit: String { appImperial ? "°F" : "°C" }

// MARK: - Modelli

struct Place: Codable, Equatable {
    var name: String; var lat: Double; var lon: Double
    var area: String? = nil      // provincia o regione, es. "Varese"
    var cc: String? = nil        // codice paese, es. "IT"
    static func == (a: Place, b: Place) -> Bool { a.name == b.name && a.lat == b.lat && a.lon == b.lon }
}
let bustoArsizio = Place(name: "Busto Arsizio", lat: 45.6112, lon: 8.8527, area: "Varese", cc: "IT")
/// "Varese, Italia" / "Varese, Italy" (il paese segue la lingua scelta)
func placeDetail(_ p: Place) -> String? {
    let country = p.cc.flatMap { appLocale.localizedString(forRegionCode: $0) }
    let parts = [p.area, country].compactMap { $0 }.filter { !$0.isEmpty }
    return parts.isEmpty ? nil : parts.joined(separator: ", ")
}
func placeLabel(_ p: Place) -> String { placeDetail(p).map { "\(p.name) — \($0)" } ?? p.name }
/// Le città salvate prima di questa versione non hanno provincia e paese: aggiunge quelli di Busto Arsizio
func enrich(_ p: Place) -> Place { p.area == nil && p.cc == nil && p.name == bustoArsizio.name ? bustoArsizio : p }

struct Slot: Identifiable { let id: String; let label: String; let hours: String; let tmin: Double; let tmax: Double; let code: Int; let rain: Int; let wind: Double; let hum: Int; var gust: Double = 0; var cloud: Int = 0; var sun: Double = 0 }
struct Day: Identifiable {
    let id: String; let wd: String; let dn: String; let code: Int; let tmax: Double; let tmin: Double
    let rain: Int; let wind: Double; let gust: Double; let dir: Double; let sunrise: String; let sunset: String; let hum: Int; let uv: Double; let precip: Double
    let ice: Int   // 0 nessuno, 1 gelo (minima <= 0), 2 rischio ghiaccio
    let slots: [Slot]
    var cloud: Int = 0; var sun: Double = 0   // nuvolosità media % e ore di sole
}
struct Current { let temp: Double; let feels: Double; let code: Int; let wind: Double; let gust: Double; let dir: Double; let hum: Int }
struct HourPoint: Identifiable { let id: Int; let date: Date; let temp: Double; let rain: Int; let code: Int; var mm: Double = 0; var wind: Double = 0; var gust: Double = 0; var hum: Double = 0; var cloud: Double = 0 }
struct PollenItem: Identifiable { let id: String; let name: String; let value: Double }

func symbol(_ c: Int) -> String {
    switch c {
    case 0: return "sun.max.fill"
    case 1, 2: return "cloud.sun.fill"
    case 3: return "cloud.fill"
    case 45, 48: return "cloud.fog.fill"
    case 51...57: return "cloud.drizzle.fill"
    case 61...67, 80...82: return "cloud.rain.fill"
    case 71...77, 85, 86: return "cloud.snow.fill"
    case 95...99: return "cloud.bolt.rain.fill"
    default: return "cloud.fill"
    }
}
func isDanger(_ c: Int) -> Bool { [45, 48, 56, 57, 66, 67, 95, 96, 99].contains(c) }
struct WIcon: View {
    let code: Int
    var body: some View {
        if isDanger(code) { Image(systemName: symbol(code)).symbolRenderingMode(.hierarchical).foregroundStyle(code == 45 || code == 48 ? Color(red: 1, green: 0.70, blue: 0.20) : Color(red: 1, green: 0.30, blue: 0.28)) }   // nebbia ambra, temporale e gelo rossi
        else { Image(systemName: symbol(code)).symbolRenderingMode(.multicolor) }
    }
}
func descr(_ c: Int) -> String {
    switch c {
    case 0: return L("Sereno", "Clear")
    case 1: return L("Prevalentemente sereno", "Mostly clear")
    case 2: return L("Parzialmente nuvoloso", "Partly cloudy")
    case 3: return L("Coperto", "Overcast")
    case 45, 48: return L("Nebbia", "Fog")
    case 51...57: return L("Pioggerella", "Drizzle")
    case 61...67: return L("Pioggia", "Rain")
    case 71...77, 85, 86: return L("Neve", "Snow")
    case 80...82: return L("Rovesci", "Showers")
    case 95...99: return L("Temporale", "Thunderstorm")
    default: return L("Variabile", "Variable")
    }
}
func compass(_ deg: Double) -> String {
    let n = appLang == "en" ? ["N", "NE", "E", "SE", "S", "SW", "W", "NW"] : ["N", "NE", "E", "SE", "S", "SO", "O", "NO"]
    return n[Int(((deg.truncatingRemainder(dividingBy: 360) + 360) + 22.5) / 45) % 8]
}
func comfort(_ t: Double) -> (String, Color) {
    switch t {
    case ..<0: return (L("gelido", "freezing"), .cyan)
    case ..<8: return (L("freddo", "cold"), .blue)
    case ..<15: return (L("fresco", "cool"), .teal)
    case ..<24: return (L("mite", "mild"), .green)
    case ..<30: return (L("caldo", "warm"), .orange)
    default: return (L("molto caldo", "hot"), .red)
    }
}
func uvInfo(_ v: Double) -> String {
    switch v {
    case ..<3: return L("basso", "low")
    case ..<6: return L("moderato", "moderate")
    case ..<8: return L("alto", "high")
    case ..<11: return L("molto alto", "very high")
    default: return L("estremo", "extreme")
    }
}
func aqiInfo(_ v: Int) -> (String, Color) {
    switch v {
    case ..<20: return (L("buona", "good"), .green)
    case ..<40: return (L("discreta", "fair"), .mint)
    case ..<60: return (L("moderata", "moderate"), .yellow)
    case ..<80: return (L("scadente", "poor"), .orange)
    case ..<100: return (L("molto scadente", "very poor"), .red)
    default: return (L("pessima", "extremely poor"), .purple)
    }
}

// MARK: - Festività italiane

func easter(_ y: Int) -> (Int, Int) {      // (mese, giorno), algoritmo di Meeus/Jones/Butcher
    let a = y % 19, b = y / 100, c = y % 100, d = b / 4, e = b % 4, f = (b + 8) / 25, g = (b - f + 1) / 3
    let h = (19 * a + b - d - g + 15) % 30, i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7
    let m = (a + 11 * h + 22 * l) / 451
    return ((h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1)
}
/// Nome della festività italiana per una data "yyyy-MM-dd", oppure nil
func holidayName(_ id: String) -> String? {
    let p = id.split(separator: "-").compactMap { Int($0) }
    guard p.count == 3 else { return nil }
    let (y, mo, d) = (p[0], p[1], p[2])
    let fixed: [String: String] = ["1-1": L("Capodanno", "New Year's Day"), "1-6": L("Epifania", "Epiphany"),
                                   "4-25": L("Festa della Liberazione", "Liberation Day"), "5-1": L("Festa del Lavoro", "Labour Day"),
                                   "6-2": L("Festa della Repubblica", "Republic Day"), "8-15": L("Ferragosto", "Assumption Day (Ferragosto)"),
                                   "11-1": L("Ognissanti", "All Saints' Day"), "12-8": L("Immacolata Concezione", "Immaculate Conception"),
                                   "12-25": L("Natale", "Christmas Day"), "12-26": L("Santo Stefano", "St. Stephen's Day")]
    if let n = fixed["\(mo)-\(d)"] { return n }
    let (em, ed) = easter(y)
    if mo == em && d == ed { return L("Pasqua", "Easter Sunday") }
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    if let e = cal.date(from: DateComponents(year: y, month: em, day: ed)), let pm = cal.date(byAdding: .day, value: 1, to: e) {
        let c = cal.dateComponents([.month, .day], from: pm)
        if c.month == mo && c.day == d { return L("Lunedì dell'Angelo (Pasquetta)", "Easter Monday") }
    }
    return nil
}
/// Numero della settimana ISO per una data "yyyy-MM-dd"
func isoWeek(_ id: String) -> Int? {
    let p = id.split(separator: "-").compactMap { Int($0) }
    guard p.count == 3 else { return nil }
    var cal = Calendar(identifier: .iso8601); cal.timeZone = TimeZone(identifier: "UTC")!
    guard let d = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return nil }
    return cal.component(.weekOfYear, from: d)
}
let holidayBlue = Color(red: 0.35, green: 0.62, blue: 1.0)

// MARK: - Radar

func fetchData(_ u: String) async -> Data? {
    guard let url = URL(string: u) else { return nil }
    var r = URLRequest(url: url); r.timeoutInterval = 15
    guard let (d, resp) = try? await URLSession.shared.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
    return d
}
func fetchTiles(_ list: [(Int, Int, String)]) async -> [String: Data] {
    await withTaskGroup(of: (String, Data?).self) { g in
        for (x, y, u) in list { g.addTask { ("\(x),\(y)", await fetchData(u)) } }
        var out: [String: Data] = [:]
        for await (k, d) in g { if let d { out[k] = d } }
        return out
    }
}
let radarW = 728.0, radarH = 380.0
func makeRadarImage(base: NSImage?, tiles: [String: Data], fraction: CGFloat, ox: Double, oy: Double, ts: Double = 512) -> NSImage {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(radarW), pixelsHigh: Int(radarH), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let full = NSRect(x: 0, y: 0, width: radarW, height: radarH)
    if let base { base.draw(in: full) } else { NSColor(white: 0.12, alpha: 1).setFill(); full.fill() }
    for (k, d) in tiles {
        let p = k.split(separator: ",").compactMap { Double($0) }
        guard p.count == 2, let t = NSImage(data: d) else { continue }
        let r = NSRect(x: p[0] * ts - ox, y: radarH - (p[1] * ts - oy) - ts, width: ts, height: ts)
        t.draw(in: r, from: .zero, operation: .sourceOver, fraction: fraction)
    }
    NSGraphicsContext.restoreGraphicsState()
    let img = NSImage(size: NSSize(width: radarW, height: radarH)); img.addRepresentation(rep)
    return img
}
struct RadarFrame { let time: Date; let image: NSImage }
struct HistDay { let code: Int?; let tmax: Double?; let tmin: Double?; let precip: Double?; let wind: Double? }

// MARK: - Dati

@MainActor final class Model: ObservableObject {
    static let shared = Model()
    @Published var open: String? { didSet { if open != nil { onExpand?() } } }
    var onExpand: (() -> Void)?
    var onPlaceChange: (() -> Void)?
    var onAddCity: (() -> Void)?
    @Published var hours: Int = 24
    @Published var imperial: Bool = appImperial { didSet { appImperial = imperial; ud.set(imperial ? "us" : "metric", forKey: "units") } }
    @Published var contentH: CGFloat = 0
    @Published var hover: Date?          // ora sotto il mouse nei grafici
    @Published var chartMetric: Int = UserDefaults.standard.integer(forKey: "chartmetric") { didSet { ud.set(chartMetric, forKey: "chartmetric") } }
    @Published var chartMetric2: Int = UserDefaults.standard.object(forKey: "chartmetric2") as? Int ?? -1 { didSet { ud.set(chartMetric2, forKey: "chartmetric2") } }   // -1 = nessun secondo grafico
    @Published var simple: Bool = UserDefaults.standard.bool(forKey: "simple") { didSet { ud.set(simple, forKey: "simple") } }
    @Published var altCols: Bool = UserDefaults.standard.bool(forKey: "altcols") { didSet { ud.set(altCols, forKey: "altcols") } }
    @Published var lang: String = appLang { didSet { appLang = lang; ud.set(lang, forKey: "lang") } }
    @Published var mode: Int = 0            // 0 = grafico, 1 = radar, 2 = confronto
    @Published var history: [String: HistDay] = [:]
    @Published var historyLoading = false
    @Published var historyFailed = false
    @Published var cmpIndex = 0
    private var historyPlace: Place?
    private var historyTime: Date?

    // Stesso giorno di N anni fa (yyyy-MM-dd)
    func sameDay(_ id: String, yearsBack n: Int) -> String? {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = cal.timeZone; f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: id), let p = cal.date(byAdding: .year, value: -n, to: d) else { return nil }
        return f.string(from: p)
    }

    func loadHistory() async {
        guard let first = days.first, let last = days.last, !historyLoading else { return }
        if let t = historyTime, historyPlace == place, !history.isEmpty, Date().timeIntervalSince(t) < 6 * 3600 { return }
        guard let start = sameDay(first.id, yearsBack: 5), let end = sameDay(last.id, yearsBack: 1) else { historyFailed = true; return }
        historyLoading = true; historyFailed = false
        defer { historyLoading = false }
        let pl = place
        let ll = String(format: "latitude=%.4f&longitude=%.4f", pl.lat, pl.lon)
        let u = "https://archive-api.open-meteo.com/v1/archive?\(ll)&start_date=\(start)&end_date=\(end)&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,wind_speed_10m_max&timezone=auto"
        guard let d = await fetchData(u), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let dd = j["daily"] as? [String: Any], let t = dd["time"] as? [String] else { historyFailed = true; return }
        func col(_ k: String) -> [Any] { (dd[k] as? [Any]) ?? [] }
        func num(_ a: [Any], _ i: Int) -> Double? { i < a.count ? (a[i] as? NSNumber)?.doubleValue : nil }
        let c = col("weather_code"), mx = col("temperature_2m_max"), mn = col("temperature_2m_min"), pr = col("precipitation_sum"), wd = col("wind_speed_10m_max")
        var out: [String: HistDay] = [:]
        for (i, id) in t.enumerated() {
            out[id] = HistDay(code: num(c, i).map { Int($0) }, tmax: num(mx, i), tmin: num(mn, i), precip: num(pr, i), wind: num(wd, i))
        }
        guard pl == place else { return }
        history = out; historyPlace = pl; historyTime = Date()
    }
    @Published var radarFrames: [RadarFrame] = []
    @Published var radarLoading = false
    @Published var radarFailed = false
    private var radarPlace: Place?
    private var radarTime: Date?

    @Published var radarZoom = 7
    private var radarZoomLoaded = 0

    func loadRadar() async {
        if radarLoading { return }
        radarLoading = true
        defer { radarLoading = false }
        while true {
            let z = radarZoom
            if let t = radarTime, radarPlace == place, radarZoomLoaded == z, !radarFrames.isEmpty, Date().timeIntervalSince(t) < 300 { return }
            radarFailed = false
            await loadRadarOnce(z)
            if radarZoom == z || radarFailed { return }   // se lo zoom è cambiato nel frattempo, ricarica
        }
    }

    private func loadRadarOnce(_ z: Int) async {
        let pl = place
        let world = 512.0 * pow(2.0, Double(z)), latR = pl.lat * .pi / 180
        let px = (pl.lon + 180) / 360 * world
        let py = (1 - log(tan(latR) + 1 / cos(latR)) / .pi) / 2 * world
        let ox = px - radarW / 2, oy = py - radarH / 2
        let xs = Int(floor(ox / 512))...Int(floor((ox + radarW) / 512))
        let ys = Int(floor(oy / 512))...Int(floor((oy + radarH) / 512))
        let coords = xs.flatMap { x in ys.map { y in (x, y) } }
        // il radar esiste fino a zoom 7: oltre si ingrandisce la tessera dello zoom 7
        let zr = min(z, 7), ts = 512.0 * pow(2.0, Double(z - zr))
        let rxs = Int(floor(ox / ts))...Int(floor((ox + radarW) / ts))
        let rys = Int(floor(oy / ts))...Int(floor((oy + radarH) / ts))
        let rcoords = rxs.flatMap { x in rys.map { y in (x, y) } }
        guard let md = await fetchData("https://api.rainviewer.com/public/weather-maps.json"),
              let j = try? JSONSerialization.jsonObject(with: md) as? [String: Any],
              let host = j["host"] as? String, let r = j["radar"] as? [String: Any],
              let past = r["past"] as? [[String: Any]], !past.isEmpty else { radarFailed = true; return }
        let used = Array(past.suffix(12))
        let esri = "https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/"
        let baseTiles = await fetchTiles(coords.map { ($0.0, $0.1, "\(esri)World_Dark_Gray_Base/MapServer/tile/\(z)/\($0.1)/\($0.0)") })
        let labelTiles = await fetchTiles(coords.map { ($0.0, $0.1, "\(esri)World_Dark_Gray_Reference/MapServer/tile/\(z)/\($0.1)/\($0.0)") })
        let baseImg = makeRadarImage(base: makeRadarImage(base: nil, tiles: baseTiles, fraction: 1, ox: ox, oy: oy),
                                     tiles: labelTiles, fraction: 1, ox: ox, oy: oy)
        let results: [(Int, [String: Data])] = await withTaskGroup(of: (Int, [String: Data]).self) { g in
            for (i, f) in used.enumerated() {
                guard let path = f["path"] as? String else { continue }
                g.addTask { (i, await fetchTiles(rcoords.map { ($0.0, $0.1, "\(host)\(path)/512/\(zr)/\($0.0)/\($0.1)/2/1_1.png") })) }
            }
            var out: [(Int, [String: Data])] = []
            for await x in g { out.append(x) }
            return out.sorted { $0.0 < $1.0 }
        }
        guard pl == place else { return }
        var frames: [RadarFrame] = []
        for (i, tiles) in results where !tiles.isEmpty {
            let t = (used[i]["time"] as? NSNumber)?.doubleValue ?? 0
            frames.append(RadarFrame(time: Date(timeIntervalSince1970: t), image: makeRadarImage(base: baseImg, tiles: tiles, fraction: 0.85, ox: ox, oy: oy, ts: ts)))
        }
        if frames.isEmpty { radarFailed = true; return }
        radarFrames = frames; radarPlace = pl; radarTime = Date(); radarZoomLoaded = z
    }
    @Published var current: Current?
    @Published var days: [Day] = []
    @Published var hourly: [HourPoint] = []
    @Published var aqi: Int?
    @Published var pm25: Double?
    @Published var pollen: [PollenItem] = []
    @Published var yTemp: Double?          // temperatura di ieri alla stessa ora
    @Published var updated: Date?
    @Published var error: String?
    @Published var offline = false
    @Published var lastError: String?
    @Published var place: Place = bustoArsizio
    var tz = TimeZone(identifier: "Europe/Rome")!
    private let ud = UserDefaults.standard

    init() {
        if let d = ud.data(forKey: "place"), let p = try? JSONDecoder().decode(Place.self, from: d) { place = enrich(p) }
        _ = loadCache()
    }

    var places: [Place] {
        get { ((ud.data(forKey: "places").flatMap { try? JSONDecoder().decode([Place].self, from: $0) }) ?? [bustoArsizio]).map(enrich) }
        set { ud.set(try? JSONEncoder().encode(newValue), forKey: "places") }
    }

    func setPlace(_ p: Place) {
        place = p
        ud.set(try? JSONEncoder().encode(p), forKey: "place")
        if !places.contains(p) { places = places + [p] }
        current = nil; days = []; hourly = []; aqi = nil; pm25 = nil; pollen = []; yTemp = nil; open = nil; radarFrames = []; radarTime = nil; history = [:]; historyTime = nil; cmpIndex = 0
        _ = loadCache()
    }

    private func fetch(_ u: String) async throws -> Data {
        let (d, r) = try await URLSession.shared.data(from: URL(string: u)!)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return d
    }

    /// Temperatura di ieri alla stessa ora, per il confronto "rispetto a ieri"
    func loadYesterday() async {
        let ll = String(format: "latitude=%.4f&longitude=%.4f", place.lat, place.lon)
        let requested = place
        guard let d = try? await fetch("https://api.open-meteo.com/v1/forecast?\(ll)&hourly=temperature_2m&past_days=1&forecast_days=1&timezone=auto"),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let h = j["hourly"] as? [String: Any], let t = h["temperature_2m"] as? [Any], requested == place else { return }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
        let hour = cal.component(.hour, from: Date())
        if hour < t.count, let v = t[hour] as? NSNumber { yTemp = v.doubleValue }
    }

    func load() async {
        let ll = String(format: "latitude=%.4f&longitude=%.4f", place.lat, place.lon)
        let f = "https://api.open-meteo.com/v1/forecast?\(ll)&current=temperature_2m,apparent_temperature,weather_code,wind_speed_10m,wind_gusts_10m,wind_direction_10m,relative_humidity_2m&hourly=temperature_2m,weather_code,precipitation_probability,precipitation,wind_speed_10m,relative_humidity_2m,soil_temperature_0cm,wind_gusts_10m,cloud_cover,sunshine_duration&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max,wind_gusts_10m_max,wind_direction_10m_dominant,precipitation_sum,sunrise,sunset,uv_index_max,cloud_cover_mean,sunshine_duration&timezone=auto&forecast_days=10"
        let a = "https://air-quality-api.open-meteo.com/v1/air-quality?\(ll)&current=european_aqi,pm2_5,alder_pollen,birch_pollen,grass_pollen,mugwort_pollen,olive_pollen,ragweed_pollen&timezone=auto"
        let requested = place
        var failure: Error?
        for attempt in 0..<2 {
            do {
                let fd = try await fetch(f)
                let ad = try? await fetch(a)
                guard requested == place else { return }   // città cambiata nel frattempo
                try parse(fd, ad)
                ud.set(fd, forKey: "c.f"); ud.set(ad, forKey: "c.a")
                ud.set(Date(), forKey: "c.t"); ud.set(try? JSONEncoder().encode(place), forKey: "c.p")
                updated = Date(); offline = false; error = nil; lastError = nil
                Task { await loadYesterday() }
                return
            } catch {
                failure = error
                if attempt == 0 { try? await Task.sleep(nanoseconds: 3_000_000_000) }   // secondo tentativo
            }
        }
        lastError = (failure as? URLError).map { "\(L("rete", "network")) \($0.code.rawValue)" } ?? L("dati non leggibili", "unreadable data")
        if current != nil || loadCache() { offline = true } else { self.error = L("Dati non disponibili", "Data unavailable") }
    }

    private func loadCache() -> Bool {
        guard let f = ud.data(forKey: "c.f"), let pd = ud.data(forKey: "c.p"),
              let cp = try? JSONDecoder().decode(Place.self, from: pd), cp == place,
              (try? parse(f, ud.data(forKey: "c.a"))) != nil else { return false }
        updated = ud.object(forKey: "c.t") as? Date
        return true
    }

    private func parse(_ fd: Data, _ ad: Data?) throws {
        let bad = URLError(.cannotParseResponse)
        guard let j = try JSONSerialization.jsonObject(with: fd) as? [String: Any],
              let c = j["current"] as? [String: Any], let dd = j["daily"] as? [String: Any],
              let h = j["hourly"] as? [String: Any] else { throw bad }
        let zone = TimeZone(identifier: j["timezone"] as? String ?? "") ?? .current
        func D(_ a: Any?) -> Double { (a as? NSNumber)?.doubleValue ?? 0 }
        func arr(_ d: [String: Any], _ k: String) throws -> [Any] { guard let a = d[k] as? [Any] else { throw bad }; return a }

        let cur = Current(temp: D(c["temperature_2m"]), feels: D(c["apparent_temperature"]), code: Int(D(c["weather_code"])),
                          wind: D(c["wind_speed_10m"]), gust: D(c["wind_gusts_10m"]), dir: D(c["wind_direction_10m"]), hum: Int(D(c["relative_humidity_2m"])))

        let t = try arr(dd, "time").compactMap { $0 as? String }
        let codes = try arr(dd, "weather_code"), mx = try arr(dd, "temperature_2m_max"), mn = try arr(dd, "temperature_2m_min")
        let pr = try arr(dd, "precipitation_probability_max"), wm = try arr(dd, "wind_speed_10m_max")
        let gm = (dd["wind_gusts_10m_max"] as? [Any]) ?? [], wdir = (dd["wind_direction_10m_dominant"] as? [Any]) ?? []
        let ps = (dd["precipitation_sum"] as? [Any]) ?? []
        let sr = try arr(dd, "sunrise"), ss = try arr(dd, "sunset"), uvs = try arr(dd, "uv_index_max")
        let htime = try arr(h, "time").compactMap { $0 as? String }
        let ht = try arr(h, "temperature_2m"), hc = try arr(h, "weather_code"), hp = try arr(h, "precipitation_probability")
        let hw = try arr(h, "wind_speed_10m"), hh = try arr(h, "relative_humidity_2m")
        let hprec = try arr(h, "precipitation"), hsoil = try arr(h, "soil_temperature_0cm")

        let wdF = DateFormatter(); wdF.locale = appLocale; wdF.timeZone = zone; wdF.dateFormat = "EEE"
        let dnF = DateFormatter(); dnF.locale = appLocale; dnF.timeZone = zone; dnF.dateFormat = "d"
        let dF = DateFormatter(); dF.locale = Locale(identifier: "en_US_POSIX"); dF.timeZone = zone; dF.dateFormat = "yyyy-MM-dd"
        let hF = DateFormatter(); hF.locale = Locale(identifier: "en_US_POSIX"); hF.timeZone = zone; hF.dateFormat = "yyyy-MM-dd'T'HH:mm"

        let names = [(L("Notte", "Night"), "0-6"), (L("Mattina", "Morning"), "6-12"), (L("Pomeriggio", "Afternoon"), "12-18"), (L("Sera", "Evening"), "18-24")]
        let nightHours = Array(0..<9) + Array(21..<24)
        var out: [Day] = []
        let hg = (h["wind_gusts_10m"] as? [Any]) ?? [], hcl = (h["cloud_cover"] as? [Any]) ?? [], hsun = (h["sunshine_duration"] as? [Any]) ?? []
        let cc = (dd["cloud_cover_mean"] as? [Any]) ?? [], sd = (dd["sunshine_duration"] as? [Any]) ?? []
        for i in t.indices {
            let date = dF.date(from: t[i]) ?? Date()
            let slots: [Slot] = (0..<4).compactMap { k in
                let a = i * 24 + k * 6, b = a + 6
                guard b <= ht.count else { return nil }
                let temps = (a..<b).map { D(ht[$0]) }
                return Slot(id: names[k].0, label: names[k].0, hours: names[k].1, tmin: temps.min() ?? 0, tmax: temps.max() ?? 0,
                            code: Int(D(hc[a + 3])), rain: Int((a..<b).map { D(hp[$0]) }.max() ?? 0),
                            wind: (a..<b).map { D(hw[$0]) }.max() ?? 0, hum: Int((a..<b).map { D(hh[$0]) }.reduce(0, +) / 6),
                            gust: b <= hg.count ? (a..<b).map { D(hg[$0]) }.max() ?? 0 : 0,
                            cloud: b <= hcl.count ? Int((a..<b).map { D(hcl[$0]) }.reduce(0, +) / 6) : 0,
                            sun: b <= hsun.count ? (a..<b).map { D(hsun[$0]) }.reduce(0, +) / 3600 : 0)
            }
            var high = false
            for k in nightHours {
                let idx = i * 24 + k
                guard idx < hsoil.count, let soil = (hsoil[idx] as? NSNumber)?.doubleValue else { continue }
                let before = (max(0, idx - 6)...idx).map { D(hprec[$0]) }.reduce(0, +)
                if soil <= 0.5 && (D(hh[idx]) >= 85 || before > 0.1) { high = true; break }
            }
            let tmin = D(mn[i])
            let hum = ht.count >= (i + 1) * 24 ? Int((i * 24..<(i + 1) * 24).map { D(hh[$0]) }.reduce(0, +) / 24) : 0
            out.append(Day(id: t[i], wd: wdF.string(from: date).capitalized, dn: dnF.string(from: date), code: Int(D(codes[i])),
                           tmax: D(mx[i]), tmin: tmin, rain: Int(D(pr[i])), wind: D(wm[i]), gust: i < gm.count ? D(gm[i]) : 0, dir: i < wdir.count ? D(wdir[i]) : 0,
                           sunrise: String((sr[i] as? String ?? "").suffix(5)), sunset: String((ss[i] as? String ?? "").suffix(5)),
                           hum: hum, uv: D(uvs[i]), precip: i < ps.count ? D(ps[i]) : 0, ice: high ? 2 : (tmin <= 0 ? 1 : 0), slots: slots,
                           cloud: i < cc.count ? Int(D(cc[i])) : 0, sun: i < sd.count ? D(sd[i]) / 3600 : 0))
        }
        var pts: [HourPoint] = []
        for (n, s) in htime.enumerated() { if let d = hF.date(from: s), n < ht.count { pts.append(HourPoint(id: n, date: d, temp: D(ht[n]), rain: Int(D(hp[n])), code: Int(D(hc[n])), mm: n < hprec.count ? D(hprec[n]) : 0,
            wind: n < hw.count ? D(hw[n]) : 0, gust: n < hg.count ? D(hg[n]) : 0, hum: n < hh.count ? D(hh[n]) : 0, cloud: n < hcl.count ? D(hcl[n]) : 0)) } }

        var aq: Int? = nil, pm: Double? = nil, pl: [PollenItem] = []
        if let ad, let aj = try? JSONSerialization.jsonObject(with: ad) as? [String: Any], let ac = aj["current"] as? [String: Any] {
            if let v = ac["european_aqi"] as? NSNumber { aq = v.intValue }
            if let v = ac["pm2_5"] as? NSNumber { pm = v.doubleValue }
            let names = [("grass_pollen", L("Graminacee", "Grass")), ("birch_pollen", L("Betulla", "Birch")), ("alder_pollen", L("Ontano", "Alder")),
                         ("olive_pollen", L("Olivo", "Olive")), ("mugwort_pollen", L("Artemisia", "Mugwort")), ("ragweed_pollen", L("Ambrosia", "Ragweed"))]
            pl = names.compactMap { (k, n) in (ac[k] as? NSNumber).map { PollenItem(id: k, name: n, value: $0.doubleValue) } }
                .filter { $0.value >= 20 }.sorted { $0.value > $1.value }
        }
        tz = zone; current = cur; days = out; hourly = pts; aqi = aq; pm25 = pm; pollen = pl
    }
}

// MARK: - Vista

struct TempScale: ViewModifier {
    let domain: ClosedRange<Double>?
    @ViewBuilder func body(content: Content) -> some View {
        if let domain { content.chartYScale(domain: domain) } else { content }
    }
}

// Parametri selezionabili per il grafico in basso
var chartNames: [String] { [L("Pioggia %", "Rain %"), "\(L("Pioggia", "Rain")) \(prcUnit)", "\(L("Vento", "Wind")) \(spdUnit)", "\(L("Raffiche", "Gusts")) \(spdUnit)", L("Umidità %", "Humidity %"), L("Nuvole %", "Clouds %")] }

// Domattina tra le 7 e le 9: temperatura minima, nebbia, temporale, pioggia e ghiaccio
@MainActor func tomorrowMorning() -> (text: String, danger: Bool, severe: Bool)? {
    let m = Model.shared
    var cal = Calendar(identifier: .gregorian); cal.timeZone = m.tz
    guard m.days.count > 1, let tom = cal.date(byAdding: .day, value: 1, to: Date()) else { return nil }
    let pts = m.hourly.filter { cal.isDate($0.date, inSameDayAs: tom) && (7...9).contains(cal.component(.hour, from: $0.date)) }
    guard let tmin = pts.map(\.temp).min() else { return nil }
    var parts = ["\(tt(tmin))°"]
    let fog = pts.contains { $0.code == 45 || $0.code == 48 }
    let storm = pts.contains { $0.code >= 95 }
    let ice = m.days[1].ice == 2
    if fog { parts.append(L("nebbia", "fog")) }
    if storm { parts.append(L("temporale", "thunderstorm")) }
    else if pts.contains(where: { $0.mm >= 0.1 && $0.rain >= 30 }) { parts.append(L("pioggia", "rain")) }
    if ice { parts.append(L("possibile ghiaccio", "possible ice")) } else if tmin <= 0 { parts.append(L("gelo", "frost")) }
    return (parts.joined(separator: " · "), fog || storm || ice, storm || ice)
}

struct MorningRow: View {
    @ObservedObject var m = Model.shared
    var body: some View {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = m.tz
        return Group {
            if cal.component(.hour, from: Date()) >= 14, let t = tomorrowMorning() {
                HStack(spacing: 6) {
                    Image(systemName: "sunrise").foregroundStyle(t.severe ? Color.red : Color.orange)
                    Text("\(L("Domattina 7–9", "Tomorrow 7–9")): \(t.text)").fontWeight(.semibold)
                        .foregroundStyle(t.severe ? Color(red: 1, green: 0.42, blue: 0.40) : (t.danger ? Color(red: 1, green: 0.70, blue: 0.20) : Color.primary))
                }.font(.system(size: 11).monospacedDigit())
            }
        }
    }
}

struct HourlyChart: View {
    let pts: [HourPoint]
    @ObservedObject var m = Model.shared

    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = m.tz; return c }
    var step: Int { m.hours == 24 ? 6 : 12 }
    // Tacche sull'asse: ore tonde (0, 6, 12, 18 oppure 0, 12) nell'ora della città
    var marks: [Date] { pts.map(\.date).filter { cal.component(.hour, from: $0) % step == 0 } }
    // Mezzanotte = cambio di giorno
    var midnights: [Date] { pts.map(\.date).filter { cal.component(.hour, from: $0) == 0 } }
    // Stesso intervallo sull'asse X per i due grafici, così le linee di mezzanotte coincidono
    var dom: ClosedRange<Date> { (pts.first?.date ?? Date())...((pts.last?.date ?? Date()).addingTimeInterval(3600)) }
    // In °F la scala parte da zero sarebbe troppo schiacciata: la stringo attorno ai valori (in °C resta automatica)
    var tempDomain: ClosedRange<Double>? {
        guard appImperial else { return nil }
        let t = pts.map { tc($0.temp) }
        guard let lo = t.min(), let hi = t.max() else { return nil }
        return (((min(lo, 32) - 3) / 5).rounded(.down) * 5)...(((hi + 3) / 5).rounded(.up) * 5)
    }
    /// La curva e il riempimento diventano azzurri sotto 1 °C (soglia di rischio gelo); sopra restano arancioni.
    func gradStops(area: Bool) -> [Gradient.Stop] {
        let hot = Color.orange, cold = Color.cyan, thr = tc(1)
        let t = pts.map { tc($0.temp) }
        let lo0 = t.min() ?? thr, hi0 = t.max() ?? thr
        let base = tempDomain?.lowerBound ?? 0                       // dove parte il riempimento
        let top = area ? max(hi0, base) : hi0, bottom = area ? min(lo0, base) : lo0
        func st(_ c: Color, _ a: Double, _ l: Double) -> Gradient.Stop { .init(color: c.opacity(a), location: l) }
        if bottom >= thr { return area ? [st(hot, 0.35, 0), st(hot, 0.02, 1)] : [st(hot, 1, 0), st(hot, 1, 1)] }
        if top <= thr { return area ? [st(cold, 0.35, 0), st(cold, 0.02, 1)] : [st(cold, 1, 0), st(cold, 1, 1)] }
        let loc = min(max((top - thr) / (top - bottom), 0), 1)
        return area ? [st(hot, 0.35, 0), st(hot, 0.15, loc), st(cold, 0.30, loc), st(cold, 0.03, 1)]
                    : [st(hot, 1, 0), st(hot, 1, loc), st(cold, 1, loc), st(cold, 1, 1)]
    }
    func dayName(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = appLocale; f.timeZone = m.tz; f.dateFormat = "EEE d"
        return f.string(from: d).capitalized
    }

    func clamp(_ k: Int) -> Int { min(max(k, 0), 5) }
    func value(_ p: HourPoint, _ k: Int) -> Double {
        switch k {
        case 1: return prc(p.mm)
        case 2: return spd(p.wind)
        case 3: return spd(p.gust)
        case 4: return p.hum
        case 5: return p.cloud
        default: return Double(p.rain)
        }
    }
    func percent(_ k: Int) -> Bool { k == 0 || k == 4 || k == 5 }
    func barColor(_ k: Int) -> Color { [Color.blue, .blue, .mint, .orange, .cyan, .gray][k] }
    // Percentuali su 0–100; per mm e vento la scala segue i valori, con un minimo per non gonfiare quelli piccoli
    func top(_ k: Int) -> Double {
        if percent(k) { return 100 }
        var hi = pts.map { value($0, k) }.max() ?? 0
        let shown = [clamp(m.chartMetric), m.chartMetric2 < 0 ? -1 : clamp(m.chartMetric2)]
        if (k == 2 || k == 3) && shown.contains(2) && shown.contains(3) { hi = pts.map { value($0, 3) }.max() ?? hi }
        if k == 1 { return max(hi, appImperial ? 0.1 : 2) }
        return (max(hi, 20) / 10).rounded(.up) * 10
    }
    func axisText(_ v: Double, _ k: Int) -> String {
        if percent(k) { return "\(Int(v))%" }
        if k == 1 { return String(format: appImperial ? "%.2f" : "%.1f", v) }
        return "\(Int(v.rounded()))"
    }

    var hovered: HourPoint? {
        guard let h = m.hover else { return nil }
        return pts.last { $0.date <= h }
    }
    func hourLabel(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = appLocale; f.timeZone = m.tz; f.dateFormat = "EEE d, HH:mm"
        return f.string(from: d).capitalized
    }
    func hoverText(_ p: HourPoint, _ k: Int) -> String {
        let v: String
        switch k {
        case 1: v = "\(String(format: prcFmt, prc(p.mm))) \(prcUnit)"
        case 2, 3: v = "\(Int(value(p, k).rounded())) \(spdUnit)"
        case 4: v = "\(Int(p.hum))%"
        case 5: v = "\(Int(p.cloud))%"
        default: v = "\(p.rain)%"
        }
        return v
    }
    func hoverArea(_ proxy: ChartProxy) -> some View {
        GeometryReader { g in
            Rectangle().fill(.clear).contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        if m.hover == nil { m.onExpand?() }      // chi sta leggendo non deve vedersi chiudere il pannello
                        m.hover = proxy.value(atX: loc.x - g[proxy.plotAreaFrame].origin.x, as: Date.self)
                    case .ended: m.hover = nil
                    }
                }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Picker("", selection: Binding(get: { m.hours }, set: { m.hours = $0; m.onExpand?() })) {
                    Text(L("24 ore", "24 h")).tag(24); Text(L("48 ore", "48 h")).tag(48); Text(L("72 ore", "72 h")).tag(72)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 180)
                Spacer()
                if let h = hovered {
                    Text("\(hourLabel(h.date)) · \(tt(h.temp))°").font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(.yellow).lineLimit(1)
                } else if let lo = pts.map(\.temp).min(), let hi = pts.map(\.temp).max() {
                    Text("\(tt(lo))° – \(tt(hi))°").font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            Chart(pts) { p in
                AreaMark(x: .value("Ora", p.date), yStart: .value("base", tempDomain?.lowerBound ?? 0), yEnd: .value("°", tc(p.temp))).interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(stops: gradStops(area: true), startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Ora", p.date), y: .value("°", tc(p.temp))).interpolationMethod(.catmullRom)
                    .foregroundStyle(LinearGradient(stops: gradStops(area: false), startPoint: .top, endPoint: .bottom))
                ForEach(midnights, id: \.self) { d in
                    RuleMark(x: .value("Giorno", d)).foregroundStyle(.white.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1))
                }
                if let h = hovered { RuleMark(x: .value("Mouse", h.date)).foregroundStyle(.yellow).lineStyle(StrokeStyle(lineWidth: 1)) }
            }
            .chartXScale(domain: dom)
            .modifier(TempScale(domain: tempDomain))
            .chartOverlay { hoverArea($0) }
            .chartOverlay { proxy in
                GeometryReader { g in
                    let frame = g[proxy.plotAreaFrame]
                    ForEach(midnights, id: \.self) { d in
                        if let x = proxy.position(forX: d) {
                            Text(dayName(d)).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                                .frame(width: 50, alignment: .leading)
                                .position(x: frame.origin.x + x + 3 + 25, y: frame.origin.y + 7)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: marks) { v in
                    AxisGridLine()
                    AxisValueLabel { if let d = v.as(Date.self) { Text("\(cal.component(.hour, from: d))") } }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing) { v in
                    AxisValueLabel { if let d = v.as(Double.self) { Text("\(Int(d))°").frame(width: 34, alignment: .leading) } }
                }
            }
            .frame(height: 54)
            Divider().padding(.vertical, 4)
            lowerChart(clamp(m.chartMetric), second: false)
            if m.chartMetric2 >= 0 {
                Divider().padding(.vertical, 4)
                // mai due grafici uguali, anche con una scelta salvata in precedenza
                lowerChart(clamp(m.chartMetric2) == clamp(m.chartMetric) ? (clamp(m.chartMetric) == 5 ? 0 : 5) : clamp(m.chartMetric2), second: true)
            }
        }
    }

    // Grafico a barre con il suo menu; il secondo si aggiunge con "+ Confronta" e si chiude con la ×
    @ViewBuilder func lowerChart(_ k: Int, second: Bool) -> some View {
        // Riga ad altezza fissa: se cambiasse al passaggio del mouse il pannello si ridimensionerebbe (scatto)
        HStack(spacing: 6) {
            Menu {
                // la grandezza già mostrata nell'altro grafico non compare nell'elenco
                let other = second ? clamp(m.chartMetric) : (m.chartMetric2 < 0 ? -1 : clamp(m.chartMetric2))
                ForEach(Array(chartNames.enumerated()).filter { $0.offset != other }, id: \.offset) { (i, n) in
                    Button(i == k ? "✓ \(n)" : n) { m.onExpand?(); if second { m.chartMetric2 = i } else { m.chartMetric = i } }
                }
            } label: { Text(chartNames[k]).font(.system(size: 11)) }
            .controlSize(.small).fixedSize()
            .frame(width: 122, alignment: .leading)   // larghezza uguale: i valori dei due grafici restano in colonna
            if let h = hovered { Text(hoverText(h, k)).font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundStyle(.yellow).lineLimit(1) }
            Spacer(minLength: 0)
            if second {
                Button { m.onExpand?(); m.chartMetric2 = -1 } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(.secondary) }
                    .buttonStyle(.plain).help(L("Chiudi il confronto", "Close comparison"))
            } else if m.chartMetric2 < 0 {
                Button { m.onExpand?(); m.chartMetric2 = k == 5 ? 0 : 5 } label: { Label(L("Confronta", "Compare"), systemImage: "plus").font(.system(size: 10, weight: .medium)) }
                    .controlSize(.small).help(L("Aggiunge un secondo grafico", "Adds a second chart"))
            }
        }.frame(height: 20)
        Chart(pts) { p in
            BarMark(x: .value("Ora", p.date, unit: .hour), y: .value("v", value(p, k))).foregroundStyle(barColor(k))
            ForEach(midnights, id: \.self) { d in
                RuleMark(x: .value("Giorno", d)).foregroundStyle(.white.opacity(0.5)).lineStyle(StrokeStyle(lineWidth: 1))
            }
            if let h = hovered { RuleMark(x: .value("Mouse", h.date)).foregroundStyle(.yellow).lineStyle(StrokeStyle(lineWidth: 1)) }
            RuleMark(y: .value("mid", top(k) / 2)).foregroundStyle(.white.opacity(0.55)).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .chartYScale(domain: 0...top(k))
        .chartOverlay { hoverArea($0) }
        .chartXScale(domain: dom)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0, top(k) / 2, top(k)]) { v in
                AxisValueLabel { if let d = v.as(Double.self) { Text(axisText(d, k)).frame(width: 34, alignment: .leading) } }
            }
        }
        .frame(height: 30)
    }
}

// Barretta min–max della giornata, sulla stessa scala per tutti i giorni
struct TempBar: View {
    let tmin: Double, tmax: Double, gmin: Double, gmax: Double
    func col(_ t: Double) -> Color {
        let f = min(max((t + 5) / 30, 0), 1)                 // -5° ... 25°
        return Color(hue: 0.55 - 0.47 * f, saturation: 0.75, brightness: 1)
    }
    var body: some View {
        GeometryReader { g in
            let r = max(gmax - gmin, 1)
            let x0 = (tmin - gmin) / r * g.size.width, x1 = (tmax - gmin) / r * g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12)).frame(height: 4)
                Capsule().fill(LinearGradient(colors: [col(tmin), col(tmax)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(x1 - x0, 4), height: 4).offset(x: x0)
            }.frame(height: g.size.height)
        }.frame(height: 14)
    }
}

struct ZoomBar: View {
    @ObservedObject var m = Model.shared
    func set(_ v: Int) {
        let c = max(4, min(9, v))
        if c != m.radarZoom { m.radarZoom = c; m.onExpand?(); Task { await m.loadRadar() } }
    }
    var body: some View {
        VStack(spacing: 6) {
            Button { set(m.radarZoom + 1) } label: { Image(systemName: "plus.magnifyingglass").font(.system(size: 12)).frame(width: 22, height: 18) }
                .buttonStyle(.plain)
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                let frac = Double(m.radarZoom - 4) / 5          // 0 = più lontano, 1 = più vicino
                ZStack {
                    Capsule().fill(.white.opacity(0.25)).frame(width: 4, height: h - 14).position(x: w / 2, y: h / 2)
                    Capsule().fill(Color.accentColor).frame(width: 4, height: max(0, (h - 14) * frac))
                        .position(x: w / 2, y: h - 7 - (h - 14) * frac / 2)
                    Circle().fill(.white).frame(width: 14, height: 14).position(x: w / 2, y: 7 + (h - 14) * (1 - frac))
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    let f = 1 - min(max((v.location.y - 7) / (h - 14), 0), 1)
                    set(4 + Int((f * 5).rounded()))
                })
            }.frame(width: 22, height: 100)
            Button { set(m.radarZoom - 1) } label: { Image(systemName: "minus.magnifyingglass").font(.system(size: 12)).frame(width: 22, height: 18) }
                .buttonStyle(.plain)
        }
    }
}

struct RadarView: View {
    @ObservedObject var m = Model.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ZStack {
                if m.radarFrames.isEmpty {
                    RoundedRectangle(cornerRadius: 8).fill(.quaternary)
                    Text(m.radarFailed ? L("Radar non disponibile", "Radar unavailable") : L("Carico il radar…", "Loading radar…")).font(.system(size: 11)).foregroundStyle(.secondary)
                } else {
                    TimelineView(.periodic(from: .now, by: 0.7)) { ctx in
                        let n = m.radarFrames.count
                        let idx = min(Int(ctx.date.timeIntervalSinceReferenceDate / 0.7) % (n + 2), n - 1)
                        let f = m.radarFrames[idx]
                        ZStack(alignment: .topLeading) {
                            Image(nsImage: f.image).resizable().aspectRatio(contentMode: .fill)
                            Circle().fill(.white).frame(width: 7, height: 7).overlay(Circle().stroke(.black.opacity(0.6), lineWidth: 1.5))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            let mins = max(0, Int(ctx.date.timeIntervalSince(f.time) / 60))
                            Text(mins < 5 ? L("ora", "now") : L("\(mins) min fa", "\(mins) min ago"))
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.black.opacity(0.55), in: Capsule()).foregroundStyle(.white).padding(6)
                        }
                    }
                }
            }
            .frame(width: 364, height: 190).clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.4), lineWidth: 1))
            .overlay(alignment: .trailing) {
                ZoomBar().foregroundStyle(.white)
                    .padding(.vertical, 8).padding(.horizontal, 3)
                    .background(.black.opacity(0.5), in: Capsule()).padding(8)
            }
            .overlay(alignment: .bottomLeading) {
                let km = Int((radarW * 40_075_017 * cos(m.place.lat * .pi / 180) / (512 * pow(2.0, Double(m.radarZoom))) / 1000).rounded())
                Text("≈ \(appImperial ? Int((Double(km) * 0.621371).rounded()) : km) \(appImperial ? "mi" : "km")").font(.system(size: 9, weight: .medium).monospacedDigit())
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.black.opacity(0.55), in: Capsule()).foregroundStyle(.white).padding(6)
            }
            .overlay(alignment: .topTrailing) {
                if m.radarLoading && !m.radarFrames.isEmpty { ProgressView().controlSize(.small).padding(10) }
            }
            Text(L("Radar pioggia, ultime 2 ore", "Rain radar, last 2 hours") + " · © RainViewer · © Esri, HERE, Garmin, OpenStreetMap").font(.system(size: 8)).foregroundStyle(.tertiary)
        }
    }
}

struct CompareView: View {
    @ObservedObject var m = Model.shared

    /// Come String(format:) ma senza il "-0" quando il valore arrotondato è zero
    func fmt(_ v: Double, _ f: String) -> String {
        let t = String(format: f, v)
        return t.hasPrefix("-") && Double(t) == 0 ? String(t.dropFirst()) : t
    }
    func sign(_ v: Double, _ f: String) -> String {
        let t = String(format: f, abs(v))
        return (v >= 0 || Double(t) == 0 ? "+" : "−") + t
    }

    var body: some View {
        if m.days.isEmpty { EmptyView() } else {
        let d = m.days[min(m.cmpIndex, m.days.count - 1)]
        let years: [(String, HistDay?)] = (1...5).map { n in
            let id = m.sameDay(d.id, yearsBack: n)
            return (String((Int(d.id.prefix(4)) ?? 0) - n), id.flatMap { m.history[$0] })
        }
        let avail = years.compactMap { $0.1 }
        VStack(alignment: .leading, spacing: 8) {
            Menu {
                ForEach(Array(m.days.enumerated()), id: \.element.id) { (i, x) in
                    Button("\(x.wd) \(x.dn)") { m.cmpIndex = i; m.onExpand?() }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("\(L("Stesso giorno negli anni scorsi", "Same day in past years")): \(d.wd) \(d.dn)").font(.system(size: 12, weight: .semibold))
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                }
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()

            if m.history.isEmpty {
                Text(m.historyFailed ? L("Storico non disponibile", "History unavailable") : L("Carico lo storico…", "Loading history…")).font(.system(size: 11)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Grid(alignment: .trailing, horizontalSpacing: 4, verticalSpacing: 7) {
                    GridRow {
                        Text("").gridColumnAlignment(.leading)
                        Text(L("Prev.", "Fcst")).foregroundStyle(.orange)
                        ForEach(years, id: \.0) { Text($0.0) }
                    }.font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    GridRow {
                        Image(systemName: "cloud.sun").foregroundStyle(.secondary).gridColumnAlignment(.leading)
                        WIcon(code: d.code)
                        ForEach(years, id: \.0) { y in
                            if let c = y.1?.code { WIcon(code: c) } else { Text("–").foregroundStyle(.tertiary) }
                        }
                    }.font(.system(size: 15))
                    row("Max \(tempUnit)", tc(d.tmax), years.map { $0.1?.tmax.map(tc) }, "%.0f")
                    row("Min \(tempUnit)", tc(d.tmin), years.map { $0.1?.tmin.map(tc) }, "%.0f")
                    row(L("Pioggia \(prcUnit)", "Rain \(prcUnit)"), prc(d.precip), years.map { $0.1?.precip.map(prc) }, prcFmt)
                    row(L("Vento \(spdUnit)", "Wind \(spdUnit)"), spd(d.wind), years.map { $0.1?.wind.map(spd) }, "%.0f")
                }.font(.system(size: 12).monospacedDigit())

                // Sintesi rispetto alla media degli anni disponibili
                let dMax = avail.compactMap { $0.tmax }, dMin = avail.compactMap { $0.tmin }
                if !dMax.isEmpty, !dMin.isEmpty {
                    let a = d.tmax - dMax.reduce(0, +) / Double(dMax.count)
                    let b = d.tmin - dMin.reduce(0, +) / Double(dMin.count)
                    let mean = (a + b) / 2
                    let (txt, col): (String, Color) = mean >= 1.5 ? (L("Più caldo del solito", "Warmer than usual"), .orange) : (mean <= -1.5 ? (L("Più freddo del solito", "Colder than usual"), .cyan) : (L("In linea con gli ultimi anni", "In line with recent years"), .secondary))
                    HStack(spacing: 6) {
                        Text(txt).fontWeight(.semibold).foregroundStyle(col)
                        Text("max \(sign(dtc(a), "%.1f"))° · min \(sign(dtc(b), "%.1f"))° \(L("vs media", "vs avg of")) \(avail.count) \(L("anni", "years"))").foregroundStyle(.secondary)
                    }.font(.system(size: 10.5))
                }
            }
        }
        .frame(width: 364, alignment: .leading)
        }
    }

    @ViewBuilder func row(_ label: String, _ now: Double, _ hist: [Double?], _ f: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary).font(.system(size: 11)).gridColumnAlignment(.leading)
            Text(fmt(now, f)).fontWeight(.semibold)
            ForEach(0..<hist.count, id: \.self) { i in
                if let v = hist[i] { Text(fmt(v, f)) } else { Text("–").foregroundStyle(.tertiary) }
            }
        }
    }
}

struct WeatherView: View {
    @ObservedObject var m = Model.shared

    @ViewBuilder func trend(_ delta: Double?) -> some View {
        if let dl = delta {
            if dl >= 1 { Image(systemName: "arrow.up").foregroundStyle(.orange).frame(width: 14) }
            else if dl <= -1 { Image(systemName: "arrow.down").foregroundStyle(.cyan).frame(width: 14) }
            else { Image(systemName: "minus").foregroundStyle(.tertiary).frame(width: 14) }
        } else { Color.clear.frame(width: 14, height: 1) }
    }

    // Dopo il tramonto di oggi mostra alba e tramonto di domani (ora locale della città)
    func sunDay() -> (Bool, Day)? {
        guard let today = m.days.first else { return nil }
        let parts = today.sunset.split(separator: ":").compactMap { Int($0) }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = m.tz
        let c = cal.dateComponents([.hour, .minute], from: Date())
        if parts.count == 2, m.days.count > 1,
           (c.hour ?? 0) * 60 + (c.minute ?? 0) >= parts[0] * 60 + parts[1] { return (true, m.days[1]) }
        return (false, today)
    }

    // Prossimo cambio di condizioni meteo rispetto a ora
    func nextChange(_ cur: Int) -> (code: Int, label: String)? {
        let now = Date()
        guard let p = m.hourly.first(where: { $0.date > now && symbol($0.code) != symbol(cur) }) else { return nil }
        let h = Int((p.date.timeIntervalSince(now) / 3600).rounded())
        let label = h <= 0 ? L("a breve", "soon") : (h < 48 ? L("tra \(h) h", "in \(h) h") : L("tra \(h / 24) giorni", "in \(h / 24) days"))
        return (p.code, label)
    }

    // Quando piove nelle prossime 24 ore: prima finestra di ore con pioggia (>= 0,1 mm e probabilità >= 30%)
    func rainSummary() -> (String, Bool) {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = m.tz
        let start = cal.dateInterval(of: .hour, for: Date())?.start ?? Date()
        let pts = Array(m.hourly.filter { $0.date >= start }.prefix(25))
        func wet(_ p: HourPoint) -> Bool { p.mm >= 0.1 && p.rain >= 30 }
        guard let i = pts.firstIndex(where: wet) else { return (L("Nessuna pioggia nelle prossime 24 ore", "No rain in the next 24 hours"), false) }
        var j = i
        while j + 1 < pts.count && wet(pts[j + 1]) { j += 1 }
        let total = pts[i...j].map(\.mm).reduce(0, +)
        let snow = (71...77).contains(pts[i].code) || pts[i].code == 85 || pts[i].code == 86
        let what = snow ? L("Neve", "Snow") : L("Pioggia", "Rain")
        let f = DateFormatter(); f.locale = appLocale; f.timeZone = m.tz; f.dateFormat = "H"
        func hh(_ d: Date) -> String { f.string(from: d) }
        let end = pts[j].date.addingTimeInterval(3600)
        let mm = String(format: prcFmt, prc(total)) + " " + prcUnit
        var t: String
        if i == 0 {
            t = j == pts.count - 1 ? L("\(what) in corso", "\(what) ongoing") : L("\(what) in corso, fino alle \(hh(end))", "\(what) now, until \(hh(end))")
        } else {
            let sameDay = cal.isDate(pts[i].date, inSameDayAs: Date())
            let day = sameDay ? "" : L("domani ", "tomorrow ")
            t = L("\(what) \(day)dalle \(hh(pts[i].date)) alle \(hh(end))", "\(what) \(day)from \(hh(pts[i].date)) to \(hh(end))")
        }
        return (t + " · " + mm, true)
    }

    func pollenLevel(_ v: Double) -> (String, Color) {
        switch v {
        case ..<50: return (L("moderato", "moderate"), .yellow)
        case ..<150: return (L("alto", "high"), .orange)
        default: return (L("molto alto", "very high"), .red)
        }
    }

    // Prossimo evento solare (alba/tramonto) e minuti mancanti, nell'ora della città
    func nextSun() -> (sunrise: Bool, label: String)? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = m.tz; f.dateFormat = "yyyy-MM-dd HH:mm"
        let now = Date()
        var ev: [(Bool, Date)] = []
        for d in m.days.prefix(2) {
            if let a = f.date(from: d.id + " " + d.sunrise) { ev.append((true, a)) }
            if let b = f.date(from: d.id + " " + d.sunset) { ev.append((false, b)) }
        }
        guard let n = ev.filter({ $0.1 > now }).min(by: { $0.1 < $1.1 }) else { return nil }
        let mins = max(1, Int(n.1.timeIntervalSince(now) / 60))
        let h = mins / 60, r = mins % 60
        return (n.0, h > 0 ? L("tra \(h) h \(r) min", "in \(h) h \(r) min") : L("tra \(r) min", "in \(r) min"))
    }

    // Vista semplice: adesso, quando piove e 5 giorni (pioggia, temperature, gelo)
    @ViewBuilder func simpleView(_ c: Current) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(tt(c.temp))°").font(.system(size: 52, weight: .light))
                Text(descr(c.code)).font(.system(size: 13, weight: .medium))
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    WIcon(code: c.code).font(.system(size: 44))
                    if let nc = nextChange(c.code) {
                        Image(systemName: "arrow.right").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
                        WIcon(code: nc.code).font(.system(size: 28))
                    }
                }
                if let nc = nextChange(c.code) {
                    Text("\(descr(nc.code)) \(nc.label)").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing).lineLimit(2).frame(maxWidth: 140, alignment: .trailing)
                }
            }
        }
        let rs = rainSummary()
        HStack(spacing: 6) {
            Image(systemName: rs.1 ? "cloud.rain.fill" : "sun.max.fill").symbolRenderingMode(.multicolor)
            Text(rs.0)
        }.font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
        MorningRow()
        Divider()
        HStack(spacing: 6) {
            Image(systemName: "calendar").frame(width: 70, alignment: .leading)
            Image(systemName: "cloud.sun").frame(width: 30)
            Image(systemName: "drop.fill").foregroundStyle(.blue).frame(width: 50, alignment: .trailing)
            Text(prcUnit).frame(width: 60, alignment: .trailing)
            Spacer(minLength: 0)
            Text(L("Gelo", "Frost")).frame(width: 34)
            Text("Min").frame(width: 36, alignment: .trailing)
            Text("Max").frame(width: 36, alignment: .trailing)
        }.font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
        ForEach(m.days.prefix(5)) { d in
            HStack(spacing: 6) {
                Text("\(d.wd) \(d.dn)").fontWeight(.medium).foregroundStyle(holidayName(d.id) != nil ? holidayBlue : .primary).frame(width: 70, alignment: .leading)
                WIcon(code: d.code).frame(width: 30)
                Text("\(d.rain)%").foregroundStyle(.blue).frame(width: 50, alignment: .trailing)
                Text(d.precip > 0 ? String(format: prcFmt, prc(d.precip)) : "–").foregroundStyle(d.precip > 0 ? .primary : .tertiary).frame(width: 60, alignment: .trailing)
                Spacer(minLength: 0)
                Group {
                    if d.ice > 0 { Image(systemName: "snowflake").foregroundStyle(d.ice == 2 ? Color.orange : Color.cyan) }
                    else { Color.clear }
                }.frame(width: 34, height: 14)
                Text("\(tt(d.tmin))°").foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
                Text("\(tt(d.tmax))°").fontWeight(.semibold).frame(width: 36, alignment: .trailing)
            }.font(.system(size: 13).monospacedDigit()).padding(.vertical, 2)
        }
    }

    var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
            Menu {
                ForEach(m.places, id: \.name) { p in
                    Button(p == m.place ? "✓ \(placeLabel(p))" : placeLabel(p)) { m.onExpand?(); m.setPlace(p); m.onPlaceChange?() }
                }
                Divider()
                Button(L("Gestisci città…", "Manage cities…")) { m.onAddCity?() }
            } label: {
                HStack(spacing: 4) {
                    (Text(m.place.name).font(.system(size: 13, weight: .semibold))
                     + Text(placeDetail(m.place).map { "  " + $0 } ?? "").font(.system(size: 11)).foregroundColor(.secondary.opacity(0.7)))
                        .lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                }.foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                Spacer()
                Button { m.open = nil; m.simple.toggle() } label: {
                    Label(m.simple ? L("Completa", "Full") : L("Semplice", "Simple"), systemImage: m.simple ? "rectangle.expand.vertical" : "rectangle.compress.vertical")
                        .font(.system(size: 10, weight: .medium))
                }.controlSize(.small)
            }
            if m.simple, let c = m.current {
                simpleView(c)
            } else if let c = m.current {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .lastTextBaseline, spacing: 8) {
                            Text("\(tt(c.temp))°").font(.system(size: 52, weight: .light))
                            if let y = m.yTemp {
                                let d = c.temp - y
                                let dd = Int(dtc(d).rounded())
                                Text(abs(d) < 1 ? L("come ieri", "same as yesterday") : "\(dd > 0 ? "+" : "−")\(abs(dd))° \(L("rispetto a ieri", "vs yesterday"))")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(abs(d) < 1 ? Color.secondary : (d > 0 ? Color.orange : Color.cyan))
                            }
                        }
                        Text(descr(c.code)).font(.system(size: 13, weight: .medium))
                        HStack(spacing: 5) {
                            Text("\(L("Percepita", "Feels like")) \(tt(c.feels))°").foregroundStyle(.secondary)
                            Text(comfort(c.feels).0).fontWeight(.semibold).foregroundStyle(comfort(c.feels).1)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(comfort(c.feels).1.opacity(0.18), in: Capsule())
                            Text("· \(L("Umidità", "Humidity")) \(c.hum)%").foregroundStyle(.secondary)
                        }.font(.system(size: 11))
                        HStack(spacing: 4) {
                            Text("\(L("Vento", "Wind")) \(spdI(c.wind)) \(spdUnit)").foregroundStyle(.secondary)
                            Image(systemName: "arrow.up").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                                .rotationEffect(.degrees(c.dir + 180))
                            Text("\(L("da", "from")) \(compass(c.dir)) · \(L("raffiche", "gusts")) \(spdI(c.gust)) \(spdUnit)").foregroundStyle(.secondary)
                        }.font(.system(size: 11))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 6) {
                            WIcon(code: c.code).font(.system(size: 44))
                            if let nc = nextChange(c.code) {
                                Image(systemName: "arrow.right").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary)
                                WIcon(code: nc.code).font(.system(size: 28))
                            }
                        }
                        if let nc = nextChange(c.code) {
                            Text("\(descr(nc.code)) \(nc.label)").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing).lineLimit(2).frame(maxWidth: 120, alignment: .trailing)
                        }
                    }
                }
                if let t = sunDay() {
                    let nx = nextSun()
                    HStack(spacing: 6) {
                        Image(systemName: "sunrise.fill").symbolRenderingMode(.multicolor)
                        Text("\(L("Alba", "Sunrise")) \(t.1.sunrise)")
                        if let nx, nx.sunrise { Text(nx.label).fontWeight(.semibold).foregroundStyle(.orange) }
                        Spacer().frame(width: 10)
                        Image(systemName: "sunset.fill").symbolRenderingMode(.multicolor)
                        Text("\(L("Tramonto", "Sunset")) \(t.1.sunset)")
                        if let nx, !nx.sunrise { Text(nx.label).fontWeight(.semibold).foregroundStyle(.orange) }
                    }.font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    if let uv = m.days.first?.uv {
                        Image(systemName: "sun.max.trianglebadge.exclamationmark").symbolRenderingMode(.multicolor)
                        Text("UV \(Int(uv.rounded())) (\(uvInfo(uv)))")
                    }
                    if let a = m.aqi {
                        Spacer().frame(width: 12)
                        Image(systemName: "leaf.fill").foregroundStyle(aqiInfo(a).1)
                        Text("\(L("Aria", "Air")) \(aqiInfo(a).0)")
                        if let p = m.pm25 { Text("· PM2.5 \(Int(p.rounded()))").foregroundStyle(.tertiary) }
                    }
                }.font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                let rs = rainSummary()
                HStack(spacing: 6) {
                    Image(systemName: rs.1 ? "cloud.rain.fill" : "sun.max.fill").symbolRenderingMode(.multicolor)
                    Text(rs.0)
                }.font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                MorningRow()
                if !m.pollen.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "allergens").foregroundStyle(.yellow)
                        Text(L("Polline", "Pollen") + ":")
                        ForEach(m.pollen.prefix(2)) { p in
                            let lv = pollenLevel(p.value)
                            Text("\(p.name) \(lv.0)").foregroundStyle(lv.1)
                        }
                    }.font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Divider()
                let now = Date().addingTimeInterval(-3600)
                let next = Array(m.hourly.filter { $0.date >= now }.prefix(m.hours + 1))
                HStack {
                Picker("", selection: Binding(get: { m.mode }, set: { v in
                    m.mode = v; m.onExpand?()
                    if v == 1 { Task { await m.loadRadar() } }
                    if v == 2 { Task { await m.loadHistory() } }
                })) { Text(L("Prossime ore", "Next hours")).tag(0); Text(L("Radar pioggia", "Rain radar")).tag(1); Text(L("Storico", "History")).tag(2) }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 270)
                    Spacer()
                    Button { withAnimation(.easeInOut(duration: 0.15)) { m.altCols.toggle() } } label: {
                        Label(L("Colonne", "Columns"), systemImage: "arrow.left.arrow.right").font(.system(size: 10, weight: .medium))
                    }.controlSize(.small)
                    .help(L("Cambia i dati della tabella: vento/umidità/temperatura ⇄ raffiche/nuvolosità/sole", "Switch table data: wind/humidity/temperature ⇄ gusts/cloud cover/sun"))
                }
                Spacer().frame(height: 2)
                if m.mode == 1 { RadarView() }
                else if m.mode == 2 { CompareView() }
                else if next.count > 3 { HourlyChart(pts: next) }
                Divider()

                let gmin = m.days.map(\.tmin).min() ?? 0, gmax = m.days.map(\.tmax).max() ?? 1
                HStack(spacing: 3) {
                    Image(systemName: "calendar").frame(width: 48, alignment: .leading)
                    Image(systemName: "cloud.sun").frame(width: 24)
                    Image(systemName: "drop.fill").foregroundStyle(.blue).frame(width: 40, alignment: .leading)
                    if m.altCols {
                        Image(systemName: "wind").foregroundStyle(.orange).frame(width: 36, alignment: .leading)
                        Image(systemName: "cloud.fill").foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
                    } else {
                        Image(systemName: "wind").foregroundStyle(.secondary).frame(width: 36, alignment: .leading)
                        Image(systemName: "humidity.fill").foregroundStyle(.cyan).frame(width: 40, alignment: .leading)
                    }
                    Text(L("Gelo", "Frost")).font(.system(size: 9)).frame(width: 30, alignment: .leading)
                    if m.altCols { Image(systemName: "sun.max.fill").foregroundStyle(.yellow).frame(maxWidth: .infinity) }
                    else { Image(systemName: "thermometer.medium").frame(maxWidth: .infinity) }
                    Text("Min").frame(width: 30, alignment: .trailing)
                    Text("Max").frame(width: 30, alignment: .trailing)
                    Color.clear.frame(width: 14, height: 1)
                }.font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)

                ForEach(Array(m.days.enumerated()), id: \.element.id) { (i, d) in
                    VStack(spacing: 4) {
                        HStack(spacing: 3) {
                            HStack(spacing: 2) {
                                Text(d.wd).frame(width: 27, alignment: .leading).foregroundStyle(holidayName(d.id) != nil ? holidayBlue : .primary)
                                Text(d.dn).frame(width: 18, alignment: .leading).foregroundStyle(holidayName(d.id) != nil ? holidayBlue : .secondary)
                            }.frame(width: 48, alignment: .leading).font(.system(size: 12, weight: .medium).monospacedDigit())
                            WIcon(code: d.code).frame(width: 24)
                            Text("\(d.rain)%").foregroundStyle(.blue).frame(width: 40, alignment: .leading)
                            if m.altCols {
                                Text("\(spdI(d.gust))").frame(width: 36, alignment: .leading)
                                Text("\(d.cloud)%").frame(width: 40, alignment: .leading)
                            } else {
                                HStack(spacing: 2) {
                                    Text("\(spdI(d.wind))").frame(width: 20, alignment: .leading)
                                    Image(systemName: "arrow.up").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                                        .rotationEffect(.degrees(d.dir + 180))
                                }.frame(width: 36, alignment: .leading)
                                Text("\(d.hum)%").frame(width: 40, alignment: .leading)
                            }
                            Group {
                                if d.ice == 2 { Image(systemName: "snowflake").foregroundStyle(.orange) }
                                else if d.ice == 1 { Image(systemName: "snowflake").foregroundStyle(.cyan) }
                                else { Color.clear }
                            }.frame(width: 30, height: 14, alignment: .leading)
                            if m.altCols { Text(String(format: "%.1f h", d.sun)).lineLimit(1).foregroundStyle(d.sun < 0.5 ? .tertiary : .primary).frame(maxWidth: .infinity) }
                            else { TempBar(tmin: d.tmin, tmax: d.tmax, gmin: gmin, gmax: gmax).frame(maxWidth: .infinity).padding(.horizontal, 6) }
                            Text("\(tt(d.tmin))°").foregroundStyle(.secondary).frame(width: 30, alignment: .trailing)
                            Text("\(tt(d.tmax))°").fontWeight(.semibold).frame(width: 30, alignment: .trailing)
                            trend(i > 0 ? d.tmax - m.days[i - 1].tmax : nil)
                        }.font(.system(size: 12).monospacedDigit())
                        .contentShape(Rectangle())
                        .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { m.open = (m.open == d.id) ? nil : d.id } }
                        if m.open == d.id {
                            VStack(spacing: 7) {
                                HStack(spacing: 6) {
                                    Image(systemName: "sunrise.fill").symbolRenderingMode(.multicolor)
                                    Text(d.sunrise)
                                    Spacer().frame(width: 16)
                                    Image(systemName: "sunset.fill").symbolRenderingMode(.multicolor)
                                    Text(d.sunset)
                                    Spacer().frame(width: 16)
                                    Image(systemName: "sun.max.trianglebadge.exclamationmark").symbolRenderingMode(.multicolor)
                                    Text("UV \(Int(d.uv.rounded()))")
                                }.font(.system(size: 13, weight: .medium).monospacedDigit())
                                if let w = isoWeek(d.id) {
                                    Label("\(L("Settimana", "Week")) \(w)", systemImage: "calendar").font(.system(size: 11)).foregroundStyle(.secondary)
                                }
                                if d.precip > 0 {
                                    Label("\(L("Precipitazioni", "Precipitation")): \(String(format: prcFmt, prc(d.precip))) \(prcUnit)", systemImage: "drop.fill")
                                        .font(.system(size: 11)).foregroundStyle(.secondary)
                                }
                                if let h = holidayName(d.id) {
                                    Label(h, systemImage: "star.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(holidayBlue)
                                }
                                Text(L("Vento da \(compass(d.dir)) · raffiche fino a \(spdI(d.gust)) \(spdUnit)", "Wind from \(compass(d.dir)) · gusts up to \(spdI(d.gust)) \(spdUnit)"))
                                    .font(.system(size: 11)).foregroundStyle(.secondary).padding(.bottom, 4)
                                // Stesse colonne (e stessa spaziatura) delle righe giornaliere
                                ForEach(Array(d.slots.enumerated()), id: \.element.id) { (k, sl) in
                                    HStack(spacing: 3) {
                                        Text([L("Notte", "Night"), L("Matt.", "Morn."), L("Pom.", "Aft."), L("Sera", "Eve.")][min(k, 3)])
                                            .frame(width: 48, alignment: .leading).help("\(sl.label) \(sl.hours)")
                                        WIcon(code: sl.code).frame(width: 24)
                                        Text("\(sl.rain)%").foregroundStyle(.blue).frame(width: 40, alignment: .leading)
                                        if m.altCols {
                                            Text("\(spdI(sl.gust))").frame(width: 36, alignment: .leading)
                                            Text("\(sl.cloud)%").frame(width: 40, alignment: .leading)
                                        } else {
                                            Text("\(spdI(sl.wind))").frame(width: 36, alignment: .leading)
                                            Text("\(sl.hum)%").frame(width: 40, alignment: .leading)
                                        }
                                        Group {
                                            if sl.tmin <= 0 { Image(systemName: "snowflake").foregroundStyle(.cyan) }
                                            else { Color.clear }
                                        }.frame(width: 30, height: 14, alignment: .leading)
                                        if m.altCols { Text(String(format: "%.1f h", sl.sun)).lineLimit(1).foregroundStyle(sl.sun < 0.5 ? .tertiary : .primary).frame(maxWidth: .infinity) }
                                        else { TempBar(tmin: sl.tmin, tmax: sl.tmax, gmin: gmin, gmax: gmax).frame(maxWidth: .infinity).padding(.horizontal, 6) }
                                        Text("\(tt(sl.tmin))°").foregroundStyle(sl.tmin <= 0 ? Color.cyan : Color.secondary).frame(width: 30, alignment: .trailing)
                                        Text("\(tt(sl.tmax))°").fontWeight(.semibold).frame(width: 30, alignment: .trailing)
                                        trend(k > 0 ? sl.tmax - d.slots[k - 1].tmax : nil)
                                    }.lineLimit(1).font(.system(size: 12).monospacedDigit())
                                }
                            }
                            .padding(.horizontal, 6).padding(.vertical, 12).frame(maxWidth: .infinity)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8)).padding(.horizontal, -6)
                        }
                    }
                }
                Text(L("Gelo: minima ≤ \(tt(0))° · arancione = rischio ghiaccio · frecce = massima vs prima · date in blu = festività", "Frost: low ≤ \(tt(0))° · orange = ice risk · arrows = high vs previous day · blue dates = Italian holidays"))
                    .font(.system(size: 9)).foregroundStyle(.tertiary)
            } else {
                Text(m.error ?? L("Caricamento…", "Loading…")).foregroundStyle(.secondary)
            }
            if m.offline, let u = m.updated {
                Label("Offline · \(L("dati delle", "data from")) \(u.formatted(date: .omitted, time: .shortened))\(m.lastError.map { " (\($0))" } ?? "")", systemImage: "wifi.slash")
                    .font(.system(size: 10)).foregroundStyle(.orange)
            } else if let u = m.updated {
                Text("\(L("Aggiornato", "Updated")) \(u.formatted(date: .omitted, time: .shortened))").font(.system(size: 9)).foregroundStyle(.tertiary)
            }
        }
        .padding(16).frame(width: 396)
    }

    // Se il pannello è più alto dello schermo (giorno aperto) diventa scorrevole invece di uscire dallo schermo
    var body: some View {
        let maxH = max(300, (NSScreen.main?.visibleFrame.height ?? 800) - 24)
        ScrollView(.vertical, showsIndicators: m.contentH > maxH) {   // barra solo se il pannello supera lo schermo
            content.background(GeometryReader { g in Color.clear.preference(key: ContentHeightKey.self, value: g.size.height) })
        }
        .onPreferenceChange(ContentHeightKey.self) { h in DispatchQueue.main.async { if abs(m.contentH - h) > 0.5 { m.contentH = h } } }
        .frame(width: 396, height: m.contentH > 0 ? min(m.contentH, maxH) : nil)
        // Sfondo pieno: con quello traslucido di macOS, sopra una finestra bianca il testo chiaro spariva
        .background(Color(red: 0.12, green: 0.12, blue: 0.13))
        .environment(\.colorScheme, .dark)
    }
}
struct ContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// MARK: - App

// Ricerca (con scelta tra città omonime) ed elenco delle città salvate
@MainActor final class CityModel: ObservableObject {
    static let shared = CityModel()
    @Published var query = "" { didSet { if query != oldValue { search() } } }
    @Published var results: [Place] = []
    @Published var status = ""
    var onChange: (() -> Void)?
    private var task: Task<Void, Never>?

    nonisolated static func lookup(_ q: String, count: Int) async -> [Place]? {
        guard let enc = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let u = await URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(enc)&count=\(count)&language=\(appLang)&format=json"),
              let data = try? await URLSession.shared.data(from: u).0,
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return ((j["results"] as? [[String: Any]]) ?? []).compactMap { r in
            guard let name = r["name"] as? String, let lat = r["latitude"] as? Double, let lon = r["longitude"] as? Double else { return nil }
            let cc = r["country_code"] as? String
            var area = (cc == "IT" ? r["admin2"] : r["admin1"]) as? String ?? (r["admin1"] as? String)
            for p in ["Provincia di ", "Provincia del ", "Provincia dell'", "Città metropolitana di ", "Province of ", "Metropolitan City of "] { if area?.hasPrefix(p) == true { area = String(area!.dropFirst(p.count)) } }
            return Place(name: name, lat: lat, lon: lon, area: area, cc: cc)
        }
    }
    /// Le città salvate con le versioni precedenti non hanno provincia e paese: li cerca per nome e posizione
    func fillMissing() {
        Task { @MainActor in
            let m = Model.shared
            for p in m.places where p.cc == nil {
                guard let found = await Self.lookup(p.name, count: 10),
                      let f = found.first(where: { abs($0.lat - p.lat) < 0.05 && abs($0.lon - p.lon) < 0.05 }) else { continue }
                var new = p; new.area = f.area; new.cc = f.cc
                m.places = m.places.map { $0 == p ? new : $0 }
                if m.place == p { m.place = new; UserDefaults.standard.set(try? JSONEncoder().encode(new), forKey: "place") }
                objectWillChange.send()
            }
        }
    }

    func search() {
        task?.cancel(); results = []; status = ""
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return }
        status = L("Cerco…", "Searching…")
        task = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 300_000_000)      // aspetta che si smetta di scrivere
            if Task.isCancelled { return }
            let found = await Self.lookup(q, count: 6)
            if Task.isCancelled { return }
            guard let found else { status = L("Ricerca non riuscita: controlla la connessione.", "Search failed: check your connection."); return }
            results = found
            status = found.isEmpty ? L("Nessuna città trovata.", "No city found.") : ""
        }
    }
    func select(_ p: Place) {
        Model.shared.setPlace(p); query = ""; objectWillChange.send(); onChange?()
    }
    func remove(_ p: Place) {
        let m = Model.shared
        guard m.places.count > 1 else { return }
        let rest = m.places.filter { $0 != p }
        if m.place == p, let first = rest.first { m.setPlace(first) }
        m.places = rest
        objectWillChange.send(); onChange?()
    }
}

struct CitiesView: View {
    @ObservedObject var cm = CityModel.shared
    @ObservedObject var m = Model.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L("Aggiungi una città", "Add a city")).font(.headline)
            TextField(L("Scrivi le prime lettere…", "Start typing…"), text: $cm.query).textFieldStyle(.roundedBorder)
            ForEach(Array(cm.results.enumerated()), id: \.offset) { (_, p) in
                Button { cm.select(p) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name).fontWeight(.medium)
                            if let d = placeDetail(p) { Text(d).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer()
                        Image(systemName: "plus.circle.fill").foregroundStyle(Color.accentColor)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if !cm.status.isEmpty { Text(cm.status).font(.caption).foregroundStyle(.secondary) }
            Divider().padding(.vertical, 4)
            Text(L("Le tue città", "Your cities")).font(.headline)
            ForEach(Array(m.places.enumerated()), id: \.offset) { (_, p) in
                HStack {
                    Button { cm.select(p) } label: {
                        HStack {
                            Image(systemName: "checkmark").opacity(p == m.place ? 1 : 0).foregroundStyle(Color.accentColor)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(p.name).fontWeight(p == m.place ? .semibold : .regular)
                                if let d = placeDetail(p) { Text(d).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button { cm.remove(p) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless).disabled(m.places.count < 2)
                        .help(m.places.count < 2 ? L("Deve restare almeno una città", "At least one city must remain") : L("Rimuovi", "Remove"))
                }
            }
        }
        .padding(16).frame(width: 320)
    }
}

@MainActor final class Delegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    var cityWindow: NSWindow?
    var item: NSStatusItem!
    let pop = NSPopover()
    var closeTimer: Timer?
    let ud = UserDefaults.standard

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = item.button {
            b.image = NSImage(systemSymbolName: "cloud.sun.fill", accessibilityDescription: L("Meteo", "Weather"))
            b.imagePosition = .imageLeading
            b.title = " "
            b.target = self; b.action = #selector(click(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        Model.shared.onExpand = { [weak self] in self?.closeTimer?.invalidate() }
        Model.shared.onPlaceChange = { [weak self] in self?.updateStatus(); self?.refresh() }
        Model.shared.onAddCity = { [weak self] in self?.changeCity() }
        pop.behavior = .transient
        pop.appearance = NSAppearance(named: .darkAqua)
        let hc = NSHostingController(rootView: WeatherView())
        hc.sizingOptions = [.preferredContentSize]
        pop.contentViewController = hc

        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }

        if !ud.bool(forKey: "didAutoLogin") {            // primo avvio: attiva l'avvio al login
            ud.set(true, forKey: "didAutoLogin")
            try? SMAppService.mainApp.register()
        }
        // Opzioni di prova da riga di comando: --radar --zoom=5 --open
        let args = CommandLine.arguments
        if args.contains("--radar") { Model.shared.mode = 1 }
        if args.contains("--compare") { Model.shared.mode = 2 }
        if args.contains("--hover") {           // prova: simula il mouse sul grafico, 8 ore avanti
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { Model.shared.hover = Date().addingTimeInterval(8 * 3600) }
        }
        CityModel.shared.fillMissing()
        if args.contains("--cities") {          // prova: apre la finestra delle città
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.changeCity(); CityModel.shared.query = args.first { $0.hasPrefix("--q=") }.map { String($0.dropFirst(4)) } ?? "" }
        }
        if args.contains("--notifytest") {      // prova: stampa il permesso e manda una notifica
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                let nc = UNUserNotificationCenter.current()
                nc.getNotificationSettings { st in
                    FileHandle.standardError.write("permesso=\(st.authorizationStatus.rawValue) avvisi=\(st.alertSetting.rawValue) stile=\(st.alertStyle.rawValue)\n".data(using: .utf8)!)
                    let c = UNMutableNotificationContent(); c.title = "MeteoRocicando"; c.body = L("Notifica di prova: se la leggi, gli avvisi funzionano.", "Test notification: if you can read it, alerts work.")
                    nc.add(UNNotificationRequest(identifier: "prova", content: c, trigger: nil)) { e in FileHandle.standardError.write("invio=\(e.map { $0.localizedDescription } ?? "ok")\n".data(using: .utf8)!) }
                }
            }
        }
        if args.contains("--fakerain") {       // prova: pioggia tra 3 e 6 ore da adesso
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                let m = Model.shared, now = Date()
                m.hourly = m.hourly.map { p in
                    let k = p.date.timeIntervalSince(now) / 3600
                    return k > 2 && k < 6 ? HourPoint(id: p.id, date: p.date, temp: p.temp, rain: 80, code: 61, mm: 1.2) : p
                }
            }
        }
        if args.contains("--fakepollen") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { Model.shared.pollen = [PollenItem(id: "grass_pollen", name: L("Graminacee", "Grass"), value: 80), PollenItem(id: "birch_pollen", name: L("Betulla", "Birch"), value: 25)] }
        }
        if let n = args.first(where: { $0.hasPrefix("--expand=") }).flatMap({ Int($0.dropFirst(9)) }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { let m = Model.shared; if m.days.indices.contains(n) { m.open = m.days[n].id } }
        }
        if let h = args.first(where: { $0.hasPrefix("--hours=") }).flatMap({ Int($0.dropFirst(8)) }) { Model.shared.hours = h }
        if let z = args.first(where: { $0.hasPrefix("--zoom=") }).flatMap({ Int($0.dropFirst(7)) }) { Model.shared.radarZoom = z }
        if args.contains("--open") { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if let b = self.item.button { self.click(b) } } }
        updateStatus()
        refresh()
        Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { _ in Task { @MainActor in self.refresh() } }
    }

    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                            withCompletionHandler h: @escaping (UNNotificationPresentationOptions) -> Void) { h([.banner, .sound]) }

    func refresh() {
        Task { @MainActor in
            await Model.shared.load()
            updateStatus()
            checkEveningNotice()
        }
    }

    // Icona + temperatura nella barra: colore per freddo/caldo, simbolo arancione se c'è un avviso
    func updateStatus() {
        let m = Model.shared
        guard let b = item.button, let c = m.current else { return }
        b.image = NSImage(systemSymbolName: symbol(c.code), accessibilityDescription: L("Meteo", "Weather"))
        let t = Int(c.temp.rounded())
        let color: NSColor = t <= 0 ? .systemCyan : (t >= 30 ? .systemOrange : .labelColor)
        let s = NSMutableAttributedString(string: " \(tt(c.temp))°", attributes: [.foregroundColor: color, .font: NSFont.menuBarFont(ofSize: 0)])
        // Avviso: un simbolo che dice cosa succede (fulmine = temporale, fiocco = rischio ghiaccio)
        let storm = c.code >= 95, ice = m.days.prefix(2).contains { $0.ice == 2 }
        for (on, name) in [(storm, "cloud.bolt.fill"), (ice, "snowflake")] where on {
            let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .bold).applying(.init(paletteColors: [.systemOrange]))
            guard let img = NSImage(systemSymbolName: name, accessibilityDescription: L("Avviso", "Warning"))?.withSymbolConfiguration(cfg) else { continue }
            img.isTemplate = false
            let att = NSTextAttachment(); att.image = img
            att.bounds = CGRect(x: 0, y: -2, width: img.size.width, height: img.size.height)
            s.append(NSAttributedString(string: "  ")); s.append(NSAttributedString(attachment: att))
        }
        b.attributedTitle = s
        let what = [storm ? L("temporale", "thunderstorm") : nil, ice ? L("rischio ghiaccio", "ice risk") : nil].compactMap { $0 }.joined(separator: L(" e ", " and "))
        b.toolTip = what.isEmpty ? m.place.name : L("Avviso: ", "Warning: ") + what
    }

    // Dopo le 19 (ora della città) avvisa una volta al giorno se domani c'è qualcosa di rilevante
    func checkEveningNotice() {
        let m = Model.shared
        guard m.days.count > 1, !m.offline else { return }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = m.tz
        guard (cal.dateComponents([.hour], from: Date()).hour ?? 0) >= 19 else { return }
        let key = m.days[0].id + "|" + m.place.name
        guard ud.string(forKey: "lastNotice") != key else { return }
        let t = m.days[1], today = m.days[0]
        var parts: [String] = []
        if let tm = tomorrowMorning(), tm.danger { parts.append(L("alle 7–9: \(tm.text)", "at 7–9: \(tm.text)")) }
        if t.ice == 2 { parts.append(L("rischio ghiaccio (min \(tt(t.tmin))°)", "ice risk (low \(tt(t.tmin))°)")) }
        else if t.ice == 1 { parts.append(L("gelo (min \(tt(t.tmin))°)", "frost (low \(tt(t.tmin))°)")) }
        if t.rain >= 60 { parts.append(L("pioggia \(t.rain)%", "rain \(t.rain)%")) }
        if t.wind >= 35 { parts.append(L("vento \(spdI(t.wind)) \(spdUnit)", "wind \(spdI(t.wind)) \(spdUnit)")) }
        if t.code >= 95 { parts.append(L("temporale", "thunderstorm")) }
        let dt = t.tmax - today.tmax
        if abs(dt) >= 6 { parts.append(L("massima \(tt(t.tmax))° (\(dt > 0 ? "in rialzo" : "in calo"))", "high \(tt(t.tmax))° (\(dt > 0 ? "warmer" : "cooler"))")) }
        guard !parts.isEmpty else { return }
        let content = UNMutableNotificationContent()
        content.title = L("Domani a \(m.place.name)", "Tomorrow in \(m.place.name)")
        content.body = parts.joined(separator: " · ")
        let req = UNNotificationRequest(identifier: "sera-\(key)", content: content, trigger: nil)
        UNUserNotificationCenter.current().getNotificationSettings { st in
            guard st.authorizationStatus == .authorized else { return }      // senza permesso si riprova più tardi
            UNUserNotificationCenter.current().add(req) { e in if e == nil { UserDefaults.standard.set(key, forKey: "lastNotice") } }
        }
    }

    func buildMenu() -> NSMenu {
        let m = NSMenu()
        func add(_ title: String, _ sel: Selector, key: String = "") -> NSMenuItem {
            let i = NSMenuItem(title: title, action: sel, keyEquivalent: key); i.target = self; m.addItem(i); return i
        }
        _ = add(L("Aggiorna", "Refresh"), #selector(doRefresh))
        let sub = NSMenu()
        for p in Model.shared.places {
            let i = NSMenuItem(title: placeLabel(p), action: #selector(pickPlace(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = p.name
            i.state = (p == Model.shared.place) ? .on : .off
            sub.addItem(i)
        }
        sub.addItem(.separator())
        let c = NSMenuItem(title: L("Gestisci città…", "Manage cities…"), action: #selector(changeCity), keyEquivalent: ""); c.target = self; sub.addItem(c)
        let loc = NSMenuItem(title: L("Località", "Locations"), action: nil, keyEquivalent: ""); loc.submenu = sub; m.addItem(loc)
        let login = add(L("Avvia al login", "Launch at login"), #selector(toggleLogin))
        let st = SMAppService.mainApp.status
        login.state = st == .enabled ? .on : .off
        if st == .requiresApproval { login.title = L("Avvia al login (da approvare)", "Launch at login (needs approval)") }
        let lg = NSMenu()
        for (code, name) in [("it", "Italiano"), ("en", "English")] {
            let i = NSMenuItem(title: name, action: #selector(pickLang(_:)), keyEquivalent: ""); i.target = self; i.representedObject = code
            i.state = appLang == code ? .on : .off; lg.addItem(i)
        }
        let un = NSMenu()
        for (code, name) in [("metric", L("Metriche (°C, km/h)", "Metric (°C, km/h)")), ("us", L("Anglosassoni (°F, mph)", "Imperial (°F, mph)"))] {
            let i = NSMenuItem(title: name, action: #selector(pickUnits(_:)), keyEquivalent: ""); i.target = self; i.representedObject = code
            i.state = (code == "us") == appImperial ? .on : .off; un.addItem(i)
        }
        let uni = NSMenuItem(title: L("Unità", "Units"), action: nil, keyEquivalent: ""); uni.submenu = un; m.addItem(uni)
        let lgi = NSMenuItem(title: L("Lingua", "Language"), action: nil, keyEquivalent: ""); lgi.submenu = lg; m.addItem(lgi)
        m.addItem(.separator())
        _ = add(L("Esci", "Quit"), #selector(quit), key: "q")
        return m
    }

    @objc func click(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            item.menu = buildMenu(); sender.performClick(nil); item.menu = nil
            return
        }
        if pop.isShown { pop.performClose(nil); return }
        Model.shared.open = nil
        refresh()
        if Model.shared.mode == 1 { Task { await Model.shared.loadRadar() } }
        if Model.shared.mode == 2 { Task { await Model.shared.loadHistory() } }
        pop.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
        closeTimer?.invalidate()
        closeTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: false) { _ in Task { @MainActor in self.pop.performClose(nil) } }
    }

    @objc func pickPlace(_ s: NSMenuItem) {
        guard let p = Model.shared.places.first(where: { $0.name == s.representedObject as? String }) else { return }
        Model.shared.setPlace(p); updateStatus(); refresh()
    }

    @objc func pickUnits(_ s: NSMenuItem) {
        guard let c = s.representedObject as? String else { return }
        Model.shared.imperial = (c == "us")
        updateStatus()
    }

    @objc func pickLang(_ s: NSMenuItem) {
        guard let c = s.representedObject as? String, c != appLang else { return }
        Model.shared.lang = c
        Task { @MainActor in await Model.shared.load(); updateStatus() }
    }

    @objc func changeCity() {
        pop.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)
        let cm = CityModel.shared
        cm.query = ""
        cm.fillMissing()
        cm.onChange = { [weak self] in self?.updateStatus(); self?.refresh() }
        if cityWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: CitiesView()))
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            cityWindow = w
            w.center()
        }
        cityWindow?.title = L("Le tue città", "Your cities")
        cityWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func toggleLogin() {
        let svc = SMAppService.mainApp
        NSApp.activate(ignoringOtherApps: true)
        do {
            if svc.status == .enabled { try svc.unregister(); return }
            try svc.register()
        } catch {
            let e = NSAlert(); e.messageText = L("Impossibile attivare l'avvio al login", "Could not enable launch at login")
            e.informativeText = error.localizedDescription + L("\n\nControlla in Impostazioni di Sistema → Generali → Elementi login: se c'è una voce vecchia (per esempio con un nome precedente) eliminala, poi riprova. Puoi anche aggiungere MeteoRocicando a mano con il pulsante +. L'app deve stare in Applicazioni.", "\n\nCheck System Settings → General → Login Items: if there is an old entry (for example under a previous name), remove it and try again. You can also add MeteoRocicando by hand with the + button. The app must be in Applications.")
            e.addButton(withTitle: L("Apri Impostazioni", "Open Settings")); e.addButton(withTitle: "OK")
            if e.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
            return
        }
        if svc.status == .requiresApproval {
            let e = NSAlert(); e.messageText = L("Serve la tua approvazione", "Your approval is needed")
            e.informativeText = L("Abilita MeteoRocicando in Impostazioni di Sistema → Generali → Elementi login.", "Enable MeteoRocicando in System Settings → General → Login Items.")
            e.addButton(withTitle: L("Apri Impostazioni", "Open Settings")); e.addButton(withTitle: L("Annulla", "Cancel"))
            if e.runModal() == .alertFirstButtonReturn { SMAppService.openSystemSettingsLoginItems() }
        }
    }
    @objc func doRefresh() { refresh() }
    @objc func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let del = MainActor.assumeIsolated { Delegate() }
app.delegate = del
app.run()
