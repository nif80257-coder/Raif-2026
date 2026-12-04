import SwiftUI
import UIKit
import AVKit
import AVFoundation
import AppIntents
import Charts
import CoreSpotlight
import LocalAuthentication
import Photos
import ImageIO
import Network
import SafariServices
import UniformTypeIdentifiers
import UserNotifications
import CinemaxKit

// MARK: - Theme

/// The accent colours the viewer can pick from, kept next to the theme so the
/// settings screen and the whole interface agree on one list.
enum AccentPalette {
    static let entries: [(id: String, name: String, hex: UInt32)] = [
        ("hype", "Hype", 0xFF7C5C),
        ("raif", "Raif", 0xE8A24A),
        ("white", "الأبيض", 0xE5E5EA),
        ("violet", "البنفسجي", 0xC173E6),
        ("ocean", "المحيطي", 0x3B82F6),
        ("crimson", "القرمزي", 0xE64545),
        ("pink", "الوردي", 0xEC4899),
        ("amber", "الكهرماني", 0xF59E0B),
        ("emerald", "الزمردي", 0x22C55E),
        ("indigo", "الأرجواني", 0x8B5CF6)
    ]

    static func color(_ id: String) -> Color {
        let hex = entries.first { $0.id == id }?.hex ?? 0xE8A24A
        return Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// The colours a subtitle can take. libmpv reads its own colours as "#RRGGBB",
/// so the list keeps the number and writes the text from it, which stops the
/// panel's swatch and the player's text from drifting apart.
enum SubtitlePalette {
    static let entries: [(id: String, name: String, hex: UInt32)] = [
        ("white", "أبيض", 0xFFFFFF),
        ("yellow", "أصفر", 0xFFD60A),
        ("green", "أخضر", 0x8CE99A),
        ("cyan", "سماوي", 0x74D8FF),
        ("pink", "وردي", 0xFF9BC4)
    ]

    static let fallback = "white"

    /// The number the picked id stands for, and white for one this list lost.
    static func value(_ id: String) -> UInt32 {
        entries.first { $0.id == id }?.hex ?? 0xFFFFFF
    }

    /// The colour in the shape libmpv's "sub-color" takes.
    static func libmpvValue(_ id: String) -> String {
        String(format: "#%06X", value(id))
    }

    static func color(_ id: String) -> Color {
        let hex = value(id)
        return Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// One place that turns seconds into «12:34» or «1:02:03». Four screens kept
/// their own copy of this, so a change to the shape had to be made four times.
enum CinemaClock {
    static func text(_ seconds: Double) -> String {
        let total = Int(max(0, seconds).rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let rest = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, rest)
        }
        return String(format: "%d:%02d", minutes, rest)
    }
}

/// The word a count takes in Arabic. One, two, a few (3–10) and many (11+)
/// each have their own form, so a count never reads «٣ ملفًا» or «١١ ملف».
enum ArabicCount {
    static func text(
        _ count: Int,
        one: String,
        two: String,
        few: String,
        many: String
    ) -> String {
        let remainder = abs(count) % 100
        switch remainder {
        case 1: return "\(count) \(one)"
        case 2: return "\(count) \(two)"
        case 3...10: return "\(count) \(few)"
        default: return "\(count) \(many)"
        }
    }
}

/// The screen the app is really drawn on. `UIScreen.main` is deprecated from
/// iOS 26 and assumes a single display, while an app on iPad, Stage Manager or
/// a foldable has more than one; the window's own screen is the one to ask.
enum CinemaWindow {
    static var screen: UIScreen? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first { $0.activationState == .foregroundActive }
        return (active ?? scenes.first)?.screen
    }

    static var size: CGSize { screen?.bounds.size ?? CGSize(width: 390, height: 844) }
    static var width: CGFloat { size.width }
    static var height: CGFloat { size.height }
    static var scale: CGFloat { screen?.nativeScale ?? 3 }
}

/// The room the player's controls keep from the window's edges. A phone on its
/// side has the sensor housing and the home bar over both edges, so the 20 pt a
/// portrait screen needs put the two times under the housing.
enum PlayerInsets {
    static var horizontal: CGFloat {
        CinemaWindow.width > 600 ? 56 : 20
    }
}

/// The house palette: Hype's near-black violet field, a raised sheet, a coral
/// accent and a gold star. The accent and the canvas still come from settings, so
/// a viewer can recolour the app or go OLED-deep.
enum CinemaTheme {
    static var accent: Color {
        let stored = UserDefaults.standard.string(forKey: "cinemax.accent") ?? "hype"
        // The coral is the house accent now, so an install that never picked one
        // has no old default left to answer with.
        return AccentPalette.color(stored == "raif" ? "hype" : stored)
    }

    static var canvas: Color {
        UserDefaults.standard.bool(forKey: "cinemax.oled")
            ? .black
            : Color(red: 0.047, green: 0.039, blue: 0.063)
    }

    /// Deferred to `CinemaxPrefs.reduceMotion`, which also honours the system's Reduce Motion
    /// switch. This copy used to read only the app's own row, so the home hero kept rotating for
    /// a viewer who had turned motion off in Settings.
    static var reduceMotion: Bool {
        CinemaxPrefs.reduceMotion
    }

    /// The raised panel the rows sit on, above the page's own base.
    static let sheet = Color(red: 0.071, green: 0.063, blue: 0.09)
    static let surface = Color(red: 0.071, green: 0.063, blue: 0.09)
    static let elevated = Color(red: 0.09, green: 0.075, blue: 0.106)
    static let favourite = Color(red: 1.0, green: 0.357, blue: 0.498)
    static let gold = Color(red: 0.851, green: 0.635, blue: 0.31)
    static let muted = Color(red: 0.67, green: 0.64, blue: 0.706)
    static let tertiary = Color(red: 0.545, green: 0.518, blue: 0.592)
    static let hairline = Color.white.opacity(0.07)

    /// The poster's corner comes from settings: sharp, soft or round.
    static var posterRadius: CGFloat {
        switch UserDefaults.standard.string(forKey: "cinemax.corner") ?? "soft" {
        case "sharp": return 6
        case "round": return 24
        default: return 14
        }
    }

    static let cardRadius: CGFloat = 22
}

/// Touch-down response shared by every custom card: a soft spring and one haptic.
struct CinemaPressStyle: ButtonStyle {
    var scale: CGFloat = 0.96
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.tap() }
            }
    }
}

enum Haptics {
    /// Honours the "الاهتزاز" switch in settings.
    private static var enabled: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.haptics") as? Bool) ?? true
    }

    /// How firm the tap feels; the settings offer three levels.
    private static var style: UIImpactFeedbackGenerator.FeedbackStyle {
        switch UserDefaults.standard.string(forKey: "cinemax.hapticsLevel") ?? "light" {
        case "medium": return .medium
        case "heavy": return .heavy
        default: return .light
        }
    }

    static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    static func select() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

/// Watches the network so the interface can say plainly when it is offline.
@MainActor
final class ConnectivityMonitor: ObservableObject {
    static let shared = ConnectivityMonitor()

    @Published private(set) var online = true

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "cinemax.connectivity")

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let reachable = path.status == .satisfied
            Task { @MainActor in
                self?.online = reachable
            }
        }
        monitor.start(queue: queue)
    }
}

// MARK: - Models

struct CinemaItem: Identifiable, Codable, Hashable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let background: String?
    let releaseInfo: String?
    let rating: String?
    let overview: String?

    var posterURL: URL? { poster.flatMap { URL(string: $0) } }
    var backdropURL: URL? { (background ?? poster).flatMap { URL(string: $0) } }
}

struct Shelf: Identifiable, Codable {
    let id: String
    let title: String
    let items: [CinemaItem]
}

struct ShelvesPayload: Codable { let shelves: [Shelf] }
/// The intro, recap and end credits TheIntroDB answered with, in milliseconds.
struct SegmentsPayload: Codable {
    var intro: [Segment] = []
    var recap: [Segment] = []
    var credits: [Segment] = []

    /// One segment; a nil start is the beginning, a nil end runs to the end.
    struct Segment: Codable {
        let startMs: Double?
        let endMs: Double?
    }
}

struct StreamsPayload: Codable {
    let streams: [StreamChoice]
    let failures: [String]?
}

struct ProgressItem: Identifiable, Codable {
    let item: CinemaItem
    let positionMillis: Int64
    let durationMillis: Int64
    let episodeLabel: String?
    let fraction: Double

    var id: String { item.id + (episodeLabel ?? "") }
    var remainingMinutes: Int {
        max(0, Int((durationMillis - positionMillis) / 60_000))
    }
}

struct DetailPayload: Codable {
    let item: CinemaItem
    let genres: [String]
    let runtime: String?
    let director: [String]
    let cast: [String]
    let seasons: [Int]
    let episodes: [CinemaItem]
    /// Trailer links the meta addon offers.
    let trailers: [String]?
}

struct StreamChoice: Identifiable, Codable, Hashable {
    /// Replaced by the chosen rendition when the link is an adaptive HLS playlist.
    var url: String
    let addon: String
    let title: String
    let quality: String?
    /// Referer / User-Agent the host demands; nil for an open link.
    var headers: [String: String]? = nil
    /// A file size label, when the source reports one.
    var size: String? = nil
    /// A page the addon wants opened instead of a file, when there is no direct link.
    var externalUrl: String? = nil
    /// Why this row cannot be played here, shown instead of quietly dropping it.
    var note: String? = nil
    /// A torrent hash the source answered with, when it has no file this app opens.
    var infoHash: String? = nil
    var fileIdx: Int? = nil

    /// True when this row is a file this app can hand to a player: a page opens in
    /// the browser, and a torrent waits for an engine this app does not carry.
    /// True when the row is a torrent: the engine inside the app prepares it and
    /// the player is handed the local link it serves.
    var isTorrent: Bool {
        !(infoHash ?? "").isEmpty || url.hasPrefix("magnet:")
    }

    var isPlayable: Bool {
        externalUrl == nil && !url.isEmpty && !url.hasPrefix("magnet:")
    }

    var id: String { url.isEmpty ? "p2p:\(infoHash ?? title)" : url }
}

/// Asks the library where a title stopped, but never waits longer than the
/// given time: a slow answer must not hold the picture behind a black screen.
enum ResumePoint {
    static func first(id: String, videoId: String?, seconds: Double) async -> Int64 {
        await withTaskGroup(of: Int64?.self) { group in
            group.addTask {
                await CinemaAPI.shared.resume(itemId: id, videoId: videoId)
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(max(0.1, seconds) * 1_000_000_000))
                return nil
            }
            var point: Int64 = 0
            while let result = await group.next() {
                if let value = result, value > 0 {
                    point = value
                    group.cancelAll()
                    break
                }
            }
            return point
        }
    }
}

/// The quality and language filters the viewer last chose, kept so the next
/// left. An empty string means «الكل», which is not the same as never chosen.
enum SourceFilterMemory {
    /// A key the self test writes and clears, kept apart from the viewer's own.
    static let selftestKey = "cinemax.selftest.filter"

    static func saved(_ key: String) -> String? {
        guard let stored = UserDefaults.standard.string(forKey: key) else { return nil }
        return stored.isEmpty ? nil : stored
    }

    static func store(_ key: String, _ value: String?) {
        UserDefaults.standard.set(value ?? "", forKey: key)
    }
}

/// The link the viewer pinned for one title, kept per title: the film they
/// watch every week then opens with the source that really works for them,
/// above whatever the score would have put first today.
enum SourcePin {
    static func pinned(_ id: String) -> String? {
        UserDefaults.standard.string(forKey: "cinemax.pin." + id)
    }

    static func store(_ url: String?, for id: String) {
        guard let url, !url.isEmpty else {
            UserDefaults.standard.removeObject(forKey: "cinemax.pin." + id)
            return
        }
        UserDefaults.standard.set(url, forKey: "cinemax.pin." + id)
    }
}

/// The language a link says it carries, read from the words the addon prints in
/// its own stream title ("1080p · عربي · 2.1 GB"). Stremio has no language
/// field, so a link that says nothing stays «غير محدد» rather than being guessed:
/// claiming a film is dubbed when nobody said so is worse than saying nothing.
enum StreamLanguage {
    static let entries: [(id: String, name: String, words: [String])] = [
        ("ar", "عربي", ["عربي", "عربية", "عربى", "arabic", "arab"]),
        ("en", "إنجليزي", ["english", "إنجليزي", "انجليزي"]),
        ("hi", "هندي", ["hindi", "هندي"]),
        ("fr", "فرنسي", ["french", "français", "francais", "فرنسي"]),
        ("tr", "تركي", ["turkish", "türkçe", "turkce", "تركي"]),
        ("multi", "متعدد", ["multi", "dual audio", "متعدد"])
    ]

    static let unknown = "unknown"

    /// Every language this link claims. A word is matched whole for Latin
    /// text, so a film actually named «Hindi Medium» does not turn every row
    /// into a Hindi source; Arabic words are matched as they appear, because
    /// an Arabic title rarely carries one by accident.
    static func codes(for stream: StreamChoice) -> Set<String> {
        let text = (stream.title + " " + stream.addon).lowercased()
        let tokens = Set(
            text.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        )
        var found = Set<String>()
        for entry in entries where entry.words.contains(where: { word in
            word.unicodeScalars.contains { $0.value > 0x600 }
                ? text.contains(word)
                : tokens.contains(word)
        }) {
            found.insert(entry.id)
        }
        return found
    }

    static func name(_ id: String) -> String {
        if id == unknown { return "غير محدد" }
        return entries.first { $0.id == id }?.name ?? id
    }

    /// The single word a source row can show, or nothing when the link is
    /// silent about its language.
    static func primary(for stream: StreamChoice) -> String? {
        let codes = codes(for: stream)
        guard let match = entries.first(where: { codes.contains($0.id) }) else { return nil }
        return match.name
    }
}

/// One page of a catalogue, with the genres the addon offers for it.
struct CatalogPagePayload: Codable {
    let items: [CinemaItem]
    let hasMore: Bool
    let genres: [String]?
    /// Where the next page starts, as the addon counts it.
    let nextSkip: Int?
}

/// A subtitle one of the installed subtitle addons offers.
struct SubtitleChoice: Identifiable, Codable, Hashable {
    let id: String
    let url: String
    let lang: String
    let label: String
    let addon: String
}

struct InstalledAddonRow: Identifiable, Codable {
    let id: String
    let name: String
    let url: String
    let version: String
}

/// One catalogue an installed addon brings, as that addon's own page lists it.
struct AddonCatalogInfo: Codable, Hashable {
    let id: String
    let type: String
    let name: String
    var genres: [String]? = nil

    /// The same catalogue id can exist for several types, so both make the key.
    var key: String { id + "|" + type }
}

/// What one addon page shows: its capabilities, catalogues, version and age.
struct AddonProfile: Identifiable, Codable {
    let id: String
    let name: String
    let url: String
    let version: String
    let about: String
    let installedAt: Int64
    let resources: [String]
    let types: [String]
    let catalogs: [AddonCatalogInfo]
    let configurable: Bool

    private enum CodingKeys: String, CodingKey {
        case id, name, url, version
        case about = "description"
        case installedAt, resources, types, catalogs, configurable
    }
}

extension AddonProfile {
    /// A short list of what the addon answers, for the manager's rows.
    var capabilitySummary: String {
        let names: [String: String] = [
            "catalog": "كتالوجات", "stream": "مصادر",
            "subtitles": "ترجمة", "meta": "تفاصيل"
        ]
        var seen = Set<String>()
        let unique = resources.compactMap { names[$0] }.filter { seen.insert($0).inserted }
        return unique.isEmpty ? "بلا قدرات معلنة" : unique.joined(separator: " · ")
    }
}

/// A manifest read before installing, so a pasted link is checked first.
struct AddonPreview: Codable {
    let name: String
    let id: String
    let version: String
    let about: String
    let resources: [String]
    let types: [String]
    let catalogs: Int
    let configurable: Bool
    let installed: Bool

    private enum CodingKeys: String, CodingKey {
        case name, id, version
        case about = "description"
        case resources, types, catalogs, configurable, installed
    }
}

/// What the app measured about one source: its average answer time and its run of
/// failures, which is what decides whether it is asked at all right now.
struct SourceHealthRow: Identifiable, Codable {
    let name: String
    let ms: Int64
    let failures: Int
    let skipped: Bool

    var id: String { name }
}

/// One provider inside an installed Nuvio repository.
struct NuvioProviderRow: Identifiable, Codable {
    let key: String
    let name: String
    let description: String?
    let version: String
    let types: [String]
    let enabled: Bool
    let hasSettings: Bool?
    let disabledOnIos: Bool?

    var id: String { key }
}

/// A Nuvio provider repository, with every provider it offers.
struct NuvioRepositoryRow: Identifiable, Codable {
    let url: String
    let name: String
    let version: String
    let description: String?
    let providers: [NuvioProviderRow]

    var id: String { url }
    var enabledCount: Int { providers.filter(\.enabled).count }
}

/// When each repository and addon last answered on this device. The entry the
/// data layer returns carries no date, and a viewer still needs to see which
/// source was read the last time the app opened them, so the day is kept here.
enum RepositoryHistory {
    private static let prefix = "cinemax.repoRead."

    static func mark(_ url: String) {
        UserDefaults.standard.set(Date(), forKey: prefix + url)
    }

    static func markAll(_ urls: [String]) {
        for url in urls { mark(url) }
    }

    /// "قُرئ قبل ٣ دقائق", or the plain truth when it was never read.
    static func label(_ url: String) -> String {
        guard let date = UserDefaults.standard.object(forKey: prefix + url) as? Date else {
            return "لم يُقرأ بعد"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "ar")
        formatter.unitsStyle = .full
        return "قُرئ " + formatter.localizedString(for: date, relativeTo: Date())
    }

    static func forget(_ url: String) {
        UserDefaults.standard.removeObject(forKey: prefix + url)
    }
}

struct AddonCheckRow: Identifiable, Codable {
    let id: String
    let name: String
    let url: String
    let ok: Bool
    let ms: Int64
    let version: String
    let storedVersion: String

    var hasUpdate: Bool { ok && !version.isEmpty && version != storedVersion }
}

struct SuggestedAddonRow: Identifiable, Codable {
    let name: String
    let url: String

    var id: String { url }
}

struct CinemaError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// MARK: - Bridge

/// Answers a call exactly once. A bridge that reports both a done and an error
/// for the same call used to resume the same continuation twice, which traps the
/// app, and one that never answers left a screen waiting for its answer forever.
final class CinemaOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var answered = false

    /// True the first time only, so the caller resumes its continuation once.
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if answered { return false }
        answered = true
        return true
    }

    /// True once the call was answered, so a late partial update is dropped
    /// instead of arriving after the last one.
    var isAnswered: Bool {
        lock.lock()
        defer { lock.unlock() }
        return answered
    }
}

/// Thin async wrapper over the Kotlin data layer. Everything the interface shows
/// comes from the same addon store, caches and history the classic UI uses.
@MainActor
final class CinemaAPI {
    static let shared = CinemaAPI()
    private let bridge = CinemaxAppleBridge()

    var versionLabel: String { bridge.versionLabel() }

    var tmdbKey: String { bridge.tmdbKey() }

    func saveTmdbKey(_ value: String) {
        bridge.saveTmdbKey(value: value)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ json: String?) throws -> T {
        guard let json, let data = json.data(using: .utf8) else {
            throw CinemaError(message: "لم تصل بيانات")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    func shelves() async throws -> [Shelf] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[Shelf], Error>) in
            let once = CinemaOnce()
            bridge.loadShelves(onDone: { json in
                guard once.claim() else { return }
                do {
                    continuation.resume(returning: try self.decode(ShelvesPayload.self, json).shelves)
                } catch {
                    continuation.resume(throwing: error)
                }
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    /// The same cross-addon search, live: every source's hits arrive the moment
    /// it answers, and a newer token cancels the run before it, so an older
    /// answer never replaces a newer one.
    func searchStreaming(
        _ query: String,
        token: String,
        onPartial: @escaping ([CinemaItem]) -> Void
    ) async -> [CinemaItem] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[CinemaItem], Never>) in
            let once = CinemaOnce()
            bridge.searchStreaming(
                query: query,
                token: token,
                onUpdate: { json in
                    let shelves = (try? self.decode(ShelvesPayload.self, json).shelves) ?? []
                    onPartial(shelves.flatMap(\.items))
                },
                onDone: { json in
                    guard once.claim() else { return }
                    let shelves = (try? self.decode(ShelvesPayload.self, json).shelves) ?? []
                    continuation.resume(returning: shelves.flatMap(\.items))
                },
                onError: { _ in
                    guard once.claim() else { return }
                    continuation.resume(returning: [])
                }
            )
        }
    }

    /// Cancels a live search, so the sources behind the old query stop working.
    func cancelSearch(_ token: String) {
        bridge.cancelSearch(token: token)
    }

    func search(_ query: String) async throws -> [Shelf] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[Shelf], Error>) in
            let once = CinemaOnce()
            bridge.search(query: query, onDone: { json in
                guard once.claim() else { return }
                do {
                    continuation.resume(returning: try self.decode(ShelvesPayload.self, json).shelves)
                } catch {
                    continuation.resume(throwing: error)
                }
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    func detail(for item: CinemaItem) async throws -> DetailPayload {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<DetailPayload, Error>) in
            let once = CinemaOnce()
            bridge.loadDetail(itemId: item.id, type: item.type, onDone: { json in
                guard once.claim() else { return }
                do {
                    continuation.resume(returning: try self.decode(DetailPayload.self, json))
                } catch {
                    continuation.resume(throwing: error)
                }
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    /// A person's page: the titles TMDB credits them with. An addon only carries
    /// the name, so the person is found by that name before their page opens.
    func person(named name: String) async throws -> [Shelf] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[Shelf], Error>) in
            let once = CinemaOnce()
            bridge.loadPerson(name: name, onDone: { json in
                guard once.claim() else { return }
                do {
                    continuation.resume(returning: try self.decode(ShelvesPayload.self, json).shelves)
                } catch {
                    continuation.resume(throwing: error)
                }
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    /// The intro, recap and end credits TheIntroDB knows for this file: a free,
    /// open answer with no key, asked with the id, the episode and the file's
    /// length, which is what tells one release cut from another.
    func segments(
        itemId: String,
        type: String,
        season: Int,
        episode: Int,
        durationMs: Int64
    ) async -> SegmentsPayload {
        await withCheckedContinuation { (continuation: CheckedContinuation<SegmentsPayload, Never>) in
            let once = CinemaOnce()
            bridge.loadSegments(
                itemId: itemId,
                type: type,
                season: Int32(season),
                episode: Int32(episode),
                durationMs: durationMs,
                onDone: { json in
                    guard once.claim() else { return }
                    continuation.resume(returning: (try? self.decode(SegmentsPayload.self, json)) ?? SegmentsPayload())
                }
            )
        }
    }

    func streams(for id: String, type: String) async throws -> [StreamChoice] {
        try await streamsReport(for: id, type: type).streams
    }

    /// The links and, separately, which addon or provider failed to answer.
    /// A page opened again within a minute reuses the answer instead of asking
    /// every addon and provider all over again.
    func streamsReport(for id: String, type: String) async throws -> (streams: [StreamChoice], failures: [String]) {
        let key = id + "|" + type
        let known = CinemaAPI.cacheLock.withLock { CinemaAPI.streamCache[key] }
        if let cached = known, Date().timeIntervalSince(cached.at) < 60 {
            return (cached.streams, cached.failures)
        }
        let report = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<([StreamChoice], [String]), Error>) in
            let once = CinemaOnce()
            bridge.loadStreams(itemId: id, type: type, onDone: { json in
                guard once.claim() else { return }
                do {
                    let payload = try self.decode(StreamsPayload.self, json)
                    continuation.resume(returning: (payload.streams, payload.failures ?? []))
                } catch {
                    continuation.resume(throwing: error)
                }
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
        if !report.0.isEmpty {
            CinemaAPI.cacheLock.withLock {
                // The answer is kept for a minute, and only the newest ones stay:
                // a long session used to keep every title it ever opened, each with
                // its whole source list, for as long as the app was running.
                CinemaAPI.streamCache[key] = (report.0, report.1, Date())
                if CinemaAPI.streamCache.count > CinemaAPI.streamCacheLimit {
                    let newest = CinemaAPI.streamCache
                        .filter { Date().timeIntervalSince($0.value.at) < 60 }
                        .sorted { $0.value.at < $1.value.at }
                        .suffix(CinemaAPI.streamCacheLimit)
                    CinemaAPI.streamCache = Dictionary(
                        uniqueKeysWithValues: newest.map { ($0.key, $0.value) }
                    )
                }
            }
        }
        return report
    }

    /// Answers kept for a minute, keyed by "id|type". Two pages opened at once
    /// read and write it from different tasks, so its own lock guards it.
    nonisolated(unsafe) static var streamCache: [String: (streams: [StreamChoice], failures: [String], at: Date)] = [:]
    /// How many answers stay at once: each one carries its whole source list.
    static let streamCacheLimit = 30
    static let cacheLock = NSLock()

    func progress() async -> [ProgressItem] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[ProgressItem], Never>) in
            let once = CinemaOnce()
            bridge.loadProgress(onDone: { json in
                guard once.claim() else { return }
                let items = (try? self.decode([ProgressItem].self, json)) ?? []
                continuation.resume(returning: items)
            })
        }
    }

    func favorites() async -> [CinemaItem] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[CinemaItem], Never>) in
            let once = CinemaOnce()
            bridge.loadFavorites(onDone: { json in
                guard once.claim() else { return }
                let items = (try? self.decode([CinemaItem].self, json)) ?? []
                continuation.resume(returning: items)
            })
        }
    }

    func isFavorite(_ id: String) -> Bool { bridge.isFavorite(itemId: id) }

    func libraryCounts() async -> (progress: Int, favorites: Int) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(Int, Int), Never>) in
            let once = CinemaOnce()
            bridge.libraryCounts(onDone: { json in
                guard once.claim() else { return }
                let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
                continuation.resume(returning: (
                    (object?["progress"] as? NSNumber)?.intValue ?? 0,
                    (object?["favorites"] as? NSNumber)?.intValue ?? 0
                ))
            })
        }
    }

    func clearProgress() async -> (progress: Int, favorites: Int) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(Int, Int), Never>) in
            let once = CinemaOnce()
            bridge.clearWatchProgress(onDone: { json in
                guard once.claim() else { return }
                let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
                continuation.resume(returning: (
                    (object?["progress"] as? NSNumber)?.intValue ?? 0,
                    (object?["favorites"] as? NSNumber)?.intValue ?? 0
                ))
            })
        }
    }

    func clearFavorites() async -> (progress: Int, favorites: Int) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(Int, Int), Never>) in
            let once = CinemaOnce()
            bridge.clearFavorites(onDone: { json in
                guard once.claim() else { return }
                let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
                continuation.resume(returning: (
                    (object?["progress"] as? NSNumber)?.intValue ?? 0,
                    (object?["favorites"] as? NSNumber)?.intValue ?? 0
                ))
            })
        }
    }

    func removeProgress(itemId: String, videoLabel: String?) async -> (progress: Int, favorites: Int) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(Int, Int), Never>) in
            let once = CinemaOnce()
            bridge.removeProgress(itemId: itemId, videoLabel: videoLabel, onDone: { json in
                guard once.claim() else { return }
                let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
                continuation.resume(returning: (
                    (object?["progress"] as? NSNumber)?.intValue ?? 0,
                    (object?["favorites"] as? NSNumber)?.intValue ?? 0
                ))
            })
        }
    }

    func exportBackup() async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let once = CinemaOnce()
            bridge.exportBackup(onDone: { text in
                guard once.claim() else { return }
                continuation.resume(returning: text)
            })
        }
    }

    func importBackup(_ raw: String) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let once = CinemaOnce()
            bridge.importBackup(raw: raw, onDone: { summary in
                guard once.claim() else { return }
                continuation.resume(returning: summary)
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    /// How many episodes are marked watched and how many addons are installed.
    func extraCounts() async -> (watched: Int, addons: Int) {
        await withCheckedContinuation { (continuation: CheckedContinuation<(Int, Int), Never>) in
            let once = CinemaOnce()
            bridge.extraCounts(onDone: { json in
                guard once.claim() else { return }
                let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
                continuation.resume(returning: (
                    object?["watched"] as? Int ?? 0,
                    object?["addons"] as? Int ?? 0
                ))
            })
        }
    }

    /// Moves an addon in the priority order and answers the new list.
    func moveAddon(url: String, delta: Int) async -> [InstalledAddonRow] {
        let payload = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let once = CinemaOnce()
            bridge.moveAddon(url: url, delta: Int32(delta), onDone: { text in
                guard once.claim() else { return }
                continuation.resume(returning: text)
            })
        }
        return (try? JSONDecoder().decode([InstalledAddonRow].self, from: Data(payload.utf8))) ?? []
    }

    /// Titles TMDB lists as close to this one, for the bottom of the detail page.
    func similar(item: CinemaItem) async -> [CinemaItem] {
        let payload = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let once = CinemaOnce()
            bridge.loadSimilar(itemId: item.id, type: item.type, name: item.name, onDone: { text in
                guard once.claim() else { return }
                continuation.resume(returning: text)
            })
        }
        let decoded = try? JSONDecoder().decode(ShelvesPayload.self, from: Data(payload.utf8))
        return (decoded?.shelves.first?.items ?? []).filter { $0.id != item.id }
    }

    func saveProgress(item: CinemaItem, positionMs: Int64, durationMs: Int64, videoId: String?, videoLabel: String?) {
        guard let data = try? JSONEncoder().encode(item), let json = String(data: data, encoding: .utf8) else { return }
        bridge.saveProgress(
            itemJson: json,
            positionMillis: positionMs,
            durationMillis: durationMs,
            videoId: videoId,
            videoLabel: videoLabel
        )
    }

    func resume(itemId: String, videoId: String?) async -> Int64 {
        await withCheckedContinuation { (continuation: CheckedContinuation<Int64, Never>) in
            let once = CinemaOnce()
            bridge.resumeJson(itemId: itemId, videoId: videoId, onDone: { json in
                guard once.claim() else { return }
                let data = Data(json.utf8)
                let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                let value = (object?["positionMillis"] as? NSNumber)?.int64Value ?? 0
                continuation.resume(returning: value)
            })
        }
    }

    /// One page of a catalogue, with `skip` for the next one.
    func catalogPage(
        addonId: String,
        catalogId: String,
        type: String,
        skip: Int,
        genre: String?
    ) async throws -> CatalogPagePayload {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CatalogPagePayload, Error>) in
            let once = CinemaOnce()
            bridge.loadCatalogPage(
                addonId: addonId,
                catalogId: catalogId,
                type: type,
                skip: Int32(skip),
                genre: genre,
                onDone: { text in
                    guard once.claim() else { return }
                    do {
                        continuation.resume(returning: try self.decode(CatalogPagePayload.self, text))
                    } catch {
                        continuation.resume(throwing: error)
                    }
                },
                onError: { message in
                    guard once.claim() else { return }
                    continuation.resume(throwing: CinemaError(message: message))
                }
            )
        }
    }

    /// Prepares a torrent the source answered with and answers the local link the
    /// player opens. It returns only once the engine has the file ready to read.
    func torrentURL(infoHash: String, fileIdx: Int, filename: String?) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let once = CinemaOnce()
            bridge.streamTorrent(
                infoHash: infoHash,
                fileIdx: Int32(fileIdx),
                filename: filename,
                onDone: { link in
                    guard once.claim() else { return }
                    continuation.resume(returning: link)
                },
                onError: { message in
                    guard once.claim() else { return }
                    continuation.resume(throwing: CinemaError(message: message))
                }
            )
        }
    }

    /// Stops the prepared torrent once the player closes.
    func stopTorrent() {
        bridge.stopTorrent()
    }

    /// Starts the torrent engine with the app, so its peer discovery is not on
    /// the critical path of the first magnet the viewer taps.
    func warmTorrent() {
        bridge.warmTorrent()
    }

    /// Points every per-viewer store at one profile: favorites, resume points,
    /// watched episodes, search history and the home cache.
    func setProfile(_ id: String) {
        bridge.setProfile(id: id)
    }

    /// The profile the engine is reading, so a switch can be confirmed.
    func profileInForce() -> String {
        bridge.currentProfile()
    }

    /// A live source fetch: `onUpdate` fires each time an addon or provider answers,
    /// so the list fills while the slow ones are still thinking. The token it returns
    /// cancels the fetch when the viewer moves on to another title.
    @discardableResult
    func streamsFast(
        for id: String,
        type: String,
        onUpdate: @escaping (StreamsPayload) -> Void,
        onDone: @escaping (StreamsPayload) -> Void
    ) -> String {
        let token = UUID().uuidString
        // The caller of this fetch is often waiting on one answer: a bridge that
        // reports both a done and an error called it twice, and the second call
        // resumed a continuation that was already answered.
        let once = CinemaOnce()
        bridge.loadStreamsFast(
            itemId: id,
            type: type,
            token: token,
            onUpdate: { json in
                guard !once.isAnswered else { return }
                guard let payload = try? self.decode(StreamsPayload.self, json) else { return }
                onUpdate(payload)
            },
            onDone: { json in
                guard once.claim() else { return }
                let payload = (try? self.decode(StreamsPayload.self, json))
                    ?? StreamsPayload(streams: [], failures: [])
                onDone(payload)
            },
            onError: { message in
                guard once.claim() else { return }
                onDone(StreamsPayload(streams: [], failures: [message]))
            }
        )
        return token
    }

    func cancelStreams(_ token: String) {
        bridge.cancelStreams(token: token)
    }

    /// A source list with the cache deliberately skipped, for renewing a link whose
    /// signature is about to expire.
    func freshStreams(for id: String, type: String) async -> [StreamChoice] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[StreamChoice], Never>) in
            streamsFast(
                for: id,
                type: type,
                onUpdate: { _ in },
                onDone: { payload in
                    continuation.resume(returning: payload.streams)
                }
            )
        }
    }

    /// Every subtitle the installed subtitle addons offer for this id.
    func subtitles(itemId: String, type: String) async -> [SubtitleChoice] {
        let payload = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let once = CinemaOnce()
            bridge.loadSubtitles(itemId: itemId, type: type, onDone: { text in
                guard once.claim() else { return }
                continuation.resume(returning: text)
            })
        }
        return (try? JSONDecoder().decode([SubtitleChoice].self, from: Data(payload.utf8))) ?? []
    }

    // MARK: - Nuvio providers

    func nuvioRepositories() async -> [NuvioRepositoryRow] {
        let payload = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let once = CinemaOnce()
            bridge.nuvioRepositories(onDone: { text in
                guard once.claim() else { return }
                continuation.resume(returning: text)
            })
        }
        let rows = (try? JSONDecoder().decode([NuvioRepositoryRow].self, from: Data(payload.utf8))) ?? []
        // A repository that answered just now is the one the settings row can
        // call the newest, and that is the only date the bridge gives us.
        RepositoryHistory.markAll(rows.map(\.url))
        return rows
    }

    func addNuvioRepository(_ url: String) async throws -> [NuvioRepositoryRow] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[NuvioRepositoryRow], Error>) in
            let once = CinemaOnce()
            bridge.addNuvioRepository(url: url, onDone: { text in
                guard once.claim() else { return }
                let rows = (try? JSONDecoder().decode([NuvioRepositoryRow].self, from: Data(text.utf8))) ?? []
                continuation.resume(returning: rows)
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    func removeNuvioRepository(_ url: String) async -> [NuvioRepositoryRow] {
        let payload = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let once = CinemaOnce()
            bridge.removeNuvioRepository(url: url, onDone: { text in
                guard once.claim() else { return }
                continuation.resume(returning: text)
            })
        }
        return (try? JSONDecoder().decode([NuvioRepositoryRow].self, from: Data(payload.utf8))) ?? []
    }

    func setNuvioProvider(_ key: String, enabled: Bool) async -> [NuvioRepositoryRow] {
        let payload = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let once = CinemaOnce()
            bridge.setNuvioProvider(key: key, enabled: enabled, onDone: { text in
                guard once.claim() else { return }
                continuation.resume(returning: text)
            })
        }
        return (try? JSONDecoder().decode([NuvioRepositoryRow].self, from: Data(payload.utf8))) ?? []
    }

    func installedAddons() async -> [InstalledAddonRow] {
        let rows: [InstalledAddonRow] = await withCheckedContinuation { (continuation: CheckedContinuation<[InstalledAddonRow], Never>) in
            let once = CinemaOnce()
            bridge.installedAddons(onDone: { json in
                guard once.claim() else { return }
                continuation.resume(returning: (try? self.decode([InstalledAddonRow].self, json)) ?? [])
            })
        }
        // An addon that answered is one that is alive now, which is what its row
        // in settings shows.
        RepositoryHistory.markAll(rows.map(\.url))
        return rows
    }

    func suggestedAddons() async -> [SuggestedAddonRow] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[SuggestedAddonRow], Never>) in
            let once = CinemaOnce()
            bridge.suggestedAddons(onDone: { json in
                guard once.claim() else { return }
                continuation.resume(returning: (try? self.decode([SuggestedAddonRow].self, json)) ?? [])
            })
        }
    }

    func installAddon(_ url: String) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let once = CinemaOnce()
            bridge.installAddon(url: url, onDone: { name in
                guard once.claim() else { return }
                continuation.resume(returning: name)
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    func removeAddon(_ url: String) {
        bridge.removeAddon(url: url)
        // A manifest that is gone has no last read to show the next time.
        RepositoryHistory.forget(url)
    }

    func installAllSuggested() async -> String {
        await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
            let once = CinemaOnce()
            bridge.installAllSuggested(onDone: { json in
                guard once.claim() else { return }
                continuation.resume(returning: json)
            })
        }
    }

    func checkAddons() async -> [AddonCheckRow] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[AddonCheckRow], Never>) in
            let once = CinemaOnce()
            bridge.checkAddons(onDone: { json in
                guard once.claim() else { return }
                continuation.resume(returning: (try? self.decode([AddonCheckRow].self, json)) ?? [])
            })
            // Every addon is asked for its manifest, so a slow host can hold the
            // answer for a while — but not forever: a check that never answers
            // used to leave the row saying «جارٍ الفحص…» for the whole session.
            // The wait is a task, so it can be cancelled with the screen instead
            // of a queue block that outlives it.
            Task {
                try? await Task.sleep(nanoseconds: 45_000_000_000)
                guard once.claim() else { return }
                continuation.resume(returning: [])
            }
        }
    }

    func updateAddon(_ url: String) async throws -> String {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let once = CinemaOnce()
            bridge.updateAddon(url: url, onDone: { summary in
                guard once.claim() else { return }
                continuation.resume(returning: summary)
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    func updateAllAddons() async -> Int {
        await withCheckedContinuation { (continuation: CheckedContinuation<Int, Never>) in
            let once = CinemaOnce()
            bridge.updateAllAddons(onDone: { json in
                guard once.claim() else { return }
                let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
                continuation.resume(returning: (object?["updated"] as? NSNumber)?.intValue ?? 0)
            })
        }
    }

    /// How each source has been behaving: average answer time and failures in a row.
    func sourceHealth() async -> [SourceHealthRow] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[SourceHealthRow], Never>) in
            let once = CinemaOnce()
            bridge.sourceHealth(onDone: { json in
                guard once.claim() else { return }
                continuation.resume(returning: (try? self.decode([SourceHealthRow].self, json)) ?? [])
            })
        }
    }

    func resetSourceHealth() {
        bridge.resetSourceHealth()
    }

    /// Each playable link's own record, as the points its place takes.
    func sourceLinkHealth() async -> [String: Int] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[String: Int], Never>) in
            let once = CinemaOnce()
            bridge.sourceLinkHealth(onDone: { json in
                guard once.claim() else { return }
                let rows = (try? JSONDecoder().decode([String: Int].self, from: Data(json.utf8))) ?? [:]
                continuation.resume(returning: rows)
            })
        }
    }

    /// Writes what happened to one link, so the next list is ordered by it.
    func recordSourceResult(url: String, played: Bool, firstFrameMs: Int64 = 0) {
        bridge.recordSourceResult(url: url, played: played, firstFrameMs: firstFrameMs)
    }

    /// Every installed addon with what it can answer and its catalogues.
    func addonProfiles() async -> [AddonProfile] {
        await withCheckedContinuation { (continuation: CheckedContinuation<[AddonProfile], Never>) in
            let once = CinemaOnce()
            bridge.addonProfiles(onDone: { json in
                guard once.claim() else { return }
                continuation.resume(returning: (try? self.decode([AddonProfile].self, json)) ?? [])
            })
        }
    }

    /// Reads a manifest without installing it, so the link can be seen first.
    func previewAddon(_ url: String) async throws -> AddonPreview {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<AddonPreview, Error>) in
            let once = CinemaOnce()
            bridge.previewAddon(url: url, onDone: { json in
                guard once.claim() else { return }
                if let preview = try? self.decode(AddonPreview.self, json) {
                    continuation.resume(returning: preview)
                } else {
                    continuation.resume(throwing: CinemaError(message: "تعذر قراءة الإضافة"))
                }
            }, onError: { message in
                guard once.claim() else { return }
                continuation.resume(throwing: CinemaError(message: message))
            })
        }
    }

    func toggleFavorite(_ item: CinemaItem) -> Bool {
        guard let data = try? JSONEncoder().encode(item), let json = String(data: data, encoding: .utf8) else {
            return false
        }
        // The bridge answers on this same call stack; waiting on a semaphore would
        // block the main thread and deadlock if that ever changed, so the result is
        // simply read after the call returns.
        var result = false
        var answered = false
        bridge.toggleFavorite(itemJson: json, onDone: { state in
            result = state.boolValue
            answered = true
        })
        return answered ? result : false
    }
}

// MARK: - The free set

/// What CINEMAX offers on its own: free Stremio addons and Nuvio provider
/// repositories that answer with a link over plain http or peer-to-peer, with no
/// debrid and no proxy in the middle. Every URL was checked live before it was
/// listed, so a dead, deprecated or paywalled one is not here: WatchHub only
/// hands out links to legal services, Nuvio Streams answers 404 from its own
/// manifest host, and WebStreamr answers with a "deprecated" page. All three are
/// gone on purpose, and a source installed by an earlier build is removed by
/// `removeUnfree()` when it sits behind a debrid account or a proxy. Checked
/// again on 29 November 2026: StreamAR's host stopped answering altogether, and
/// MediaFusion and CineTorrent answered an empty list for two titles asked with
/// no configuration, so all three left the set too.
enum CuratedSources {
    struct Source: Identifiable {
        let id: String
        let name: String
        let url: String
        let note: String
        let isRepository: Bool
    }

    static let addons: [Source] = [
        Source(
            id: "cinemeta",
            name: "Cinemeta",
            url: "https://v3-cinemeta.strem.io/manifest.json",
            note: "كتالوج وبوسترات وأوصاف وبحث",
            isRepository: false
        ),
        Source(
            id: "opensubtitles",
            name: "OpenSubtitles v3",
            url: "https://opensubtitles-v3.strem.io/manifest.json",
            note: "ترجمات مجانية بلا حساب",
            isRepository: false
        ),
        Source(
            id: "torrentsdb",
            name: "TorrentsDB",
            url: "https://torrentsdb.com/eyJsYW5ndWFnZSI6WyJhcmFiaWMiXX0=/manifest.json",
            note: "P2P مجاني — تورنتات عربية أولًا",
            isRepository: false
        ),
        Source(
            id: "torrentio",
            name: "Torrentio",
            url: "https://torrentio.strem.fun/manifest.json",
            note: "P2P بلا وسيط — يحتاج جلسة نظير",
            isRepository: false
        ),
        Source(
            // Comet answered "client request invalid" for every title until it is
            // configured with a debrid account, so it is not offered any more.
            id: "anime-kitsu",
            name: "Anime Kitsu",
            url: "https://anime-kitsu.strem.fun/manifest.json",
            note: "أنمي مجاني بلا وسيط",
            isRepository: false
        ),
        Source(
            id: "plavio",
            name: "PlavioHD",
            url: "https://hd.plavio.site/u/w6y5YbrH9fnV25qbziG8Vw/manifest.json",
            note: "HTTP مجاني حتى 4K — العربية مُفعّلة افتراضيًا",
            isRepository: false
        ),
        Source(
            id: "yukistreams",
            name: "Yukistreams",
            url: "https://stremio.yukistreams.xyz/p.YAWNo7KXUmEgwsxB/manifest.json",
            note: "HTTP مجاني — آسيوي وأنمي وفيلم عالمي",
            isRepository: false
        ),
        Source(
            id: "muvibox",
            name: "Muvibox",
            url: "https://muvibox.znzcloud.my.id/manifest.json",
            note: "HTTP مجاني من Netflix وDisney بلا تورنت",
            isRepository: false
        ),
        Source(
            id: "torrentclaw",
            name: "TorrentClaw",
            url: "https://torrentclaw.com/api/stremio/manifest.json",
            note: "P2P مجاني + كتالوجات وبيانات وأدق الروابط",
            isRepository: false
        ),
        Source(
            id: "publicdomain",
            name: "Public Domain Movies",
            url: "https://caching.stremio.net/publicdomainmovies.now.sh/manifest.json",
            note: "أفلام ملكية عامة تبثّ قانونيًا وبلا حساب",
            isRepository: false
        ),
        Source(
            id: "pencarimovie",
            name: "PencariMovie",
            url: "https://stream.pencarimovie.com/66ff097863dedb7ccd8401d5ffe616f3/manifest.json",
            note: "HTTP مجاني من Telegram — أفلام ومسلسلات وكتالوجات",
            isRepository: false
        ),
        Source(
            // The catalogues are the point: elCinema publishes Now Playing,
            // Box Office, Ramadan, Shahid, WATCH IT, TOD and Netflix, all in
            // Arabic, and its manifest answers metadata only — no streams and
            // no account.
            id: "arabcinemeta",
            name: "ArabCinemeta",
            url: "https://arabcinemeta.osamayousry.com/c/rAEM3___ef_fCv-P_58BPWA/manifest.json",
            note: "كتالوجات elCinema العربية: يعرض الآن، الإيرادات، رمضان، شاهد، WATCH IT وTOD",
            isRepository: false
        ),
        Source(
            id: "subtito",
            name: "Subtito",
            url: "https://subtito.com/user/83ba7951-84b5-4fc2-ad15-2e3fb07c645d/KyYZqjuw/manifest.json",
            note: "ترجمات عربية وإنجليزية بلا حساب",
            isRepository: false
        ),
        Source(
            id: "submaker",
            name: "SubMaker",
            url: "https://submaker.elfhosted.com/addon/80108f395ff085c4db50b4cab0ec4021/manifest.json",
            note: "ترجمات عربية بلا حساب",
            isRepository: false
        ),
        Source(
            id: "subsource",
            name: "SubSource",
            url: "https://subsource.strem.top/c2tfOGRjZDUyY2NmZGI2ZjA1NTNjYjY2MGVlY2FjNjcxNGIwMjU3MDVhYjc4Nzk5OWUwMGY3MDM2MzAzMDEzZmZlYS9hcmFiaWMvaGlJbmNsdWRlL3R5cGU6MC8/manifest.json",
            note: "ترجمات عربية وإنجليزية بلا حساب",
            isRepository: false
        ),
        Source(
            id: "subdl",
            name: "SubDL",
            url: "https://subdl.strem.top/c3ViZGxfRnFOOWlxUnRIVGxmVzR4aTdRendkd2FIRW1GdXMzelE3SlZKVDR5YmJrTS9BUi9oaUluY2x1ZGUv/manifest.json",
            note: "ترجمات عربية بلا حساب",
            isRepository: false
        ),
        Source(
            id: "hdhub",
            name: "HdHub",
            url: "https://hdhub.thevolecitor.qzz.io/manifest.json",
            note: "أفلام ومسلسلات هندية بجودة عالية",
            isRepository: false
        ),
        Source(
            id: "penguplay",
            name: "PenguPlay",
            url: "https://pengu.uk/manifest.json",
            note: "٢٠+ مصدرًا — أفلام ومسلسلات وأنمي بفلاتر جودة",
            isRepository: false
        ),
        Source(
            id: "persianstreams",
            name: "Persian Streams",
            url: "https://stremio.alirostami.com/streams/manifest.json",
            note: "بث مباشر من مصادر إيرانية مع ترجمة",
            isRepository: false
        ),
        Source(
            id: "disneyarabic",
            name: "Disney Arabic Dub",
            url: "https://disney-arabic-dub.onrender.com/manifest.json",
            note: "دبلجة ديزني العربية — أفلام ومسلسلات",
            isRepository: false
        ),
        Source(
            id: "desiflix",
            name: "DesiFlix",
            url: "https://manifest.desitvhub.eu.org/manifest.json",
            note: "أفلام ومسلسلات هندية وباكستانية",
            isRepository: false
        ),
        Source(
            id: "movierulz",
            name: "M_Rulz (Telugu)",
            url: "https://stremio-movierulz-taupe.vercel.app/manifest.json",
            note: "أفلام تيلوغو وهندية",
            isRepository: false
        ),
        Source(
            id: "meteor",
            name: "Meteor",
            url: "https://meteorfortheweebs.midnightignite.me/manifest.json",
            note: "أنمي مجاني بلا وسيط",
            isRepository: false
        ),
        Source(
            id: "peerflix",
            name: "Peerflix",
            url: "https://addon.peerflix.mov/manifest.json",
            note: "P2P مجاني — يحتاج جلسة نظير",
            isRepository: false
        ),
        Source(
            id: "streamx",
            name: "StreamX",
            url: "https://streamx.electron.al/manifest.json",
            note: "P2P مجاني — يحتاج جلسة نظير",
            isRepository: false
        )
    ]

    static let repositories: [Source] = [
        Source(
            id: "yoru",
            name: "Yoru's Repo",
            url: "https://raw.githubusercontent.com/tapframe/nuvio-providers/refs/heads/main/manifest.json",
            note: "مزوّدات سكربتات مجانية",
            isRepository: true
        ),
        Source(
            id: "allinone",
            name: "All-in-One-Nuvio",
            url: "https://raw.githubusercontent.com/NuvioPlugin/All-in-One-Nuvio/main/manifest.json",
            note: "مزوّدات مجانية متعددة — فيها مزوّدات عربية",
            isRepository: true
        ),
        Source(
            id: "tuktuk",
            name: "TukTuk Cinema",
            url: "https://raw.githubusercontent.com/flavasava2022/Nuvio-providers/main/manifest.json",
            note: "مزوّد عربي وإنجليزي (عربي أولًا)",
            isRepository: true
        ),
        Source(
            // Thirty providers, every one answering with an http link or an
            // HLS playlist: Kisskh, 4KHDHub, HDHub4u, MovieBox, ShowBox,
            // VidSrc, VidLink and the rest. No debrid, no account.
            id: "michat88",
            name: "Michat88 Repo",
            url: "https://raw.githubusercontent.com/michat88/nuvio-providers/main/manifest.json",
            note: "٣٠ مزوّدًا مجانيًا — آسيوي وهندي وبث مباشر",
            isRepository: true
        ),
        Source(
            // Three providers, all direct http or mkv: MoviesDrive, HiAnime
            // and XDMovies.
            id: "phisher",
            name: "Phisher's Repo",
            url: "https://raw.githubusercontent.com/TechEnthusiast47/phisher-nuvio-providers/main/manifest.json",
            note: "ثلاثة مزوّدين مجانيين — أفلام وأنمي بجودة عالية",
            isRepository: true
        ),
        Source(
            // Twelve providers, every one an http or HLS link: FaselHD
            // (عربي), NetMirror for Netflix, Prime and Disney, VidLink,
            // VidEasy, Streamflix and the rest.
            id: "lionden",
            name: "LionDen Repo",
            url: "https://raw.githubusercontent.com/lions-can-code-everyday/Nuvio-Providers/main/manifest.json",
            note: "١٢ مزوّدًا مجانيًا — منها FaselHD العربي وNetflix وPrime",
            isRepository: true
        ),
        Source(
            // Nineteen providers: MovieBox, HDHub4u, KissKH, Cinejoy,
            // 321movies and the anime and Turkish drama sites. Direct links
            // only, no debrid and no account.
            id: "khoo",
            name: "Khoo Repo",
            url: "https://raw.githubusercontent.com/KhooLy/nuvio-providers/master/manifest.json",
            note: "١٩ مزوّدًا مجانيًا — MovieBox وKissKH وأنمي ودراما",
            isRepository: true
        ),
        Source(
            // One provider, MovieBox, which is the one Arabic-language list a
            // provider author still publishes. Its manifest was read live and
            // names no account and no debrid.
            id: "arabibz",
            name: "ArabibZ Repo",
            url: "https://raw.githubusercontent.com/ArabibZ/nuvio-providers/master/manifest.json",
            note: "MovieBox مجاني — أفلام ومسلسلات بترجمة عربية",
            isRepository: true
        ),
        // The lists below were added after reading each manifest from its own
        // host: every one answered with a scrapers array, and none of them names
        // a debrid account or a proxy. A repository whose host stops answering is
        // skipped at install and its row says so, so one dead list never blocks
        // the rest of the set.
        Source(
            // Fifty providers, every one Arabic: Cinemana, Akwam, FaselHD,
            // MyCima, Shahid4u, the Turkish drama sites and the Arabic anime
            // archives. The largest Arabic list published for Nuvio.
            id: "arabicnuvio",
            name: "Arabic Nuvio | الإضافات العربية",
            url: "https://raw.githubusercontent.com/SafaaSalam/Arabic-Nuvio/main/manifest.json",
            note: "٥٠+ مزوّدًا عربيًا — Cinemana وAkwam وFaselHD وMyCima والدراما التركية",
            isRepository: true
        ),
        Source(
            // Seventy-odd providers across French, English, Hindi and anime, with
            // the dead ones the author marked disabled left out at install.
            id: "niakvio",
            name: "NiakVIO",
            url: "https://raw.githubusercontent.com/niakw/NiakVIO/main/manifest.json",
            note: "٧٠+ مزوّدًا متعدد اللغات — أفلام ومسلسلات وأنمي",
            isRepository: true
        ),
        Source(
            id: "ptnuvio",
            name: "PT Nuvio Türkçe",
            url: "https://raw.githubusercontent.com/ptmy53/nuvio-plugins/main/manifest.json",
            note: "٦٠+ مزوّدًا تركيًا — دراما ومسلسلات وأفلام",
            isRepository: true
        ),
        Source(
            id: "gowaru",
            name: "Gowaru's Repo",
            url: "https://raw.githubusercontent.com/Gowaru/gowaru-nuvio-providers/main/manifest.json",
            note: "٣٥ مزوّدًا فرنسيًا — VF وVOSTFR وأنمي",
            isRepository: true
        ),
        Source(
            id: "allinone-flix",
            name: "All-in-One (flix-dlp)",
            url: "https://raw.githubusercontent.com/flix-dlp/All-in-One-Nuvio/main/manifest.json",
            note: "Castle VIP وNetMirror — مزوّدات متعددة اللغات",
            isRepository: true
        ),
        Source(
            id: "hansmega",
            name: "Han's Mega",
            url: "https://raw.githubusercontent.com/pnthancyb/hans-mega/main/manifest.json",
            note: "مزوّدات موحّدة — أفلام ومسلسلات",
            isRepository: true
        ),
        Source(
            id: "pluginstj",
            name: "Plugins-TJ",
            url: "https://raw.githubusercontent.com/Skywave22/Plugins-TJ/main/manifest.json",
            note: "مزوّدات آسيوية وهندية — SkyStream منقولة",
            isRepository: true
        ),
        Source(
            id: "bdix",
            name: "BDIX Nuvio",
            url: "https://raw.githubusercontent.com/mushfiqamin/nuvio-providers/main/manifest.json",
            note: "بث مباشر سريع — لمستخدمي بنغلاديش",
            isRepository: true
        ),
        Source(
            id: "hindihd",
            name: "Nuvio Hindi HD",
            url: "https://raw.githubusercontent.com/sagar2waghmare/nuvio-hindi-providers/main/manifest.json",
            note: "أفلام هندية 720p وأعلى",
            isRepository: true
        ),
        Source(
            id: "indofetch",
            name: "IndoFetch",
            url: "https://raw.githubusercontent.com/Dhimno/nuvio-provider/main/manifest.json",
            note: "مزوّدات إندونيسية — LK21 وIDLIX وKuramanime",
            isRepository: true
        ),
        Source(
            id: "nuviolatino",
            name: "Nuvio Latino",
            url: "https://raw.githubusercontent.com/MauroDanielCaruso/Nuvio-Providers-Latino/main/manifest.json",
            note: "مزوّدات إسبانية ولاتينية",
            isRepository: true
        ),
        Source(
            id: "nukiovuk",
            name: "Nuvio UK",
            url: "https://raw.githubusercontent.com/n0white/nuvio-uk-providers/main/manifest.json",
            note: "مزوّدات بريطانية وأوكرانية",
            isRepository: true
        ),
        Source(
            id: "streamflix",
            name: "Streamflix (vixsrc)",
            url: "https://raw.githubusercontent.com/maba72/nuvio-streamflix/main/manifest.json",
            note: "مزوّد HLS واحد — أفلام ومسلسلات",
            isRepository: true
        ),
        Source(
            id: "khdhubmovies",
            name: "4KHDHub Movies",
            url: "https://raw.githubusercontent.com/RealMezotic/nuvio-4khdhub-movies/main/manifest.json",
            note: "أفلام 4KHDHub بجودات متعددة",
            isRepository: true
        )
    ]

    static var all: [Source] { addons + repositories }

    /// Every id ever offered. A source is offered once and never again, so one
    /// the viewer removed on purpose is not put back, and a source added to the
    /// set later still reaches an install that already has the old ones.
    private static let offeredKey = "cinemax.curated.offered"

    /// Offers what is new in the set once, first launch and after an update.
    static func offerIfNeeded() async {
        let offered = Set(UserDefaults.standard.stringArray(forKey: offeredKey) ?? [])
        let installed = await installedIDs()
        let fresh = all.filter { !offered.contains($0.id) && !installed.contains($0.id) }
        // Marked as offered before anything is fetched: a failed source is not
        // asked again on every launch.
        UserDefaults.standard.set(all.map(\.id), forKey: offeredKey)
        guard !fresh.isEmpty else { return }
        let added = await install(fresh)
        if added > 0 {
            await EventLog.shared.add("addons", "المجموعة المجانية: \(added) جديدة")
        }
    }

    /// Installs whatever of the set is not installed yet, for the settings
    /// button: an explicit tap may put a removed source back.
    @discardableResult
    static func installMissing() async -> Int {
        let installedAddons = Set((await CinemaAPI.shared.installedAddons()).map(\.url))
        let installedRepos = Set((await CinemaAPI.shared.nuvioRepositories()).map(\.url))
        let missing = all.filter { source in
            source.isRepository
                ? !installedRepos.contains(source.url)
                : !installedAddons.contains(source.url)
        }
        let added = await install(missing)
        if added > 0 {
            await EventLog.shared.add("addons", "المجموعة المجانية: \(added) جديدة")
        }
        return added
    }

    /// Installs the given sources and answers how many landed. One URL that
    /// fails never stops the rest.
    @discardableResult
    static func install(_ sources: [Source]) async -> Int {
        var added = 0
        for source in sources {
            if source.isRepository {
                if (try? await CinemaAPI.shared.addNuvioRepository(source.url)) != nil {
                    added += 1
                }
            } else if (try? await CinemaAPI.shared.installAddon(source.url)) != nil {
                added += 1
            }
        }
        return added
    }

    /// Which of the set is already installed, for the settings rows.
    static func installedIDs() async -> Set<String> {
        let installedAddons = Set((await CinemaAPI.shared.installedAddons()).map(\.url))
        let installedRepos = Set((await CinemaAPI.shared.nuvioRepositories()).map(\.url))
        var ids = Set<String>()
        for source in all where installedAddons.contains(source.url) || installedRepos.contains(source.url) {
            ids.insert(source.id)
        }
        return ids
    }

    /// Every marker that names a paid service, a debrid account or a middleman
    /// in a source URL. A link behind one of these is not free: it answers only
    /// to a paid key or a private proxy, and it sat in the ready-made list of an
    /// earlier build in exactly that shape.
    private static let unfreeMarkers = [
        "realdebrid", "real-debrid", "alldebrid", "premiumize", "torbox", "debridlink",
        "easydebrid", "debrid", "offcloud", "put.io", "putio", "easynews", "seedr",
        "jackettio", "aiostreams", "autostream", "orion", "stremthru", "mediaflow"
    ]

    /// Sources an earlier build offered and this one does not: the host stopped
    /// answering, or the addon answered an empty list for every title asked with
    /// no configuration. They are removed from an install that already has them,
    /// so a row that can never play does not stay in the sheet for good.
    private static let retiredUrls = [
        "https://2ecbbd610840-stremio-ar.baby-beamup.club/manifest.json",
        "https://mediafusion.elfhosted.com/manifest.json",
        "https://150203dd784e-cinetorrent-addon.baby-beamup.club/manifest.json"
    ]

    /// Removes an installed source that sits behind a paid service or a proxy, or
    /// one this build retired, so the list holds only what plays for free over
    /// http or peer-to-peer. It runs once, before the free set is offered, and a
    /// source it removes is never put back: the ids offered are written after it.
    @discardableResult
    static func removeUnfree() async -> Int {
        let installed = await CinemaAPI.shared.installedAddons()
        var removed = 0
        for addon in installed {
            let lowered = addon.url.lowercased()
            let retired = retiredUrls.contains { $0.caseInsensitiveCompare(addon.url) == .orderedSame }
            guard retired || unfreeMarkers.contains(where: { lowered.contains($0) }) else { continue }
            await CinemaAPI.shared.removeAddon(addon.url)
            removed += 1
            await EventLog.shared.add(
                "addons",
                retired ? "حُذف \(addon.name): لم يعد يعطي شيئًا" : "حُذف \(addon.name): ليس مجانيًا"
            )
        }
        return removed
    }
}

// MARK: - Images

/// A small memory cache in front of URLSession: no third-party loader, and the
/// same image is never downloaded twice while scrolling. A poster is decoded to
/// the size it is drawn at rather than its own, and the cache is capped in bytes
/// as well as in images, because a handful of 4K stills is otherwise enough to
/// push the app into a memory warning halfway down a grid.
final class CinemaImageStore {
    static let shared = CinemaImageStore()
    private let cache = NSCache<NSURL, UIImage>()
    private let session = URLSession(configuration: .default)
    /// The largest side a poster is decoded to: a hero fills the width at the
    /// screen's own scale, and nothing is drawn larger than that.
    private let maxPixel = 1_200

    init() {
        cache.countLimit = 160
        cache.totalCostLimit = 96 * 1024 * 1024
        failed.countLimit = 200
    }

    /// A poster that failed is remembered for a while: a dead host was asked
    /// again on every scroll, so the grey card stayed grey and cost a request
    /// every time it appeared.
    private let failed = NSCache<NSURL, NSDate>()

    func cached(_ url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    func image(for url: URL) async -> UIImage? {
        if let cached = cached(url) { return cached }
        if let when = failed.object(forKey: url as NSURL),
           Date().timeIntervalSince(when as Date) < 300 {
            return nil
        }
        do {
            let (data, _) = try await session.data(from: url)
            // Decoding ran on the caller's actor, which is the main one inside a
            // grid: every poster that arrived while scrolling was decoded on the
            // main thread. The wait is the network, and decoding now happens off it.
            let maxPixel = self.maxPixel
            let decoded = await Task.detached(priority: .utility) {
                Self.decode(data, maxPixel: maxPixel)
            }.value
            guard let image = decoded else {
                failed.setObject(Date() as NSDate, forKey: url as NSURL)
                return nil
            }
            failed.removeObject(forKey: url as NSURL)
            let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? data.count
            cache.setObject(image, forKey: url as NSURL, cost: cost)
            return image
        } catch {
            failed.setObject(Date() as NSDate, forKey: url as NSURL)
            return nil
        }
    }

    /// Decodes a poster straight to the size it is drawn at. Skipping this is
    /// what makes a grid decode a full-resolution still for every card.
    private static func decode(_ data: Data, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return UIImage(data: data)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return UIImage(data: data)
        }
        return UIImage(cgImage: image)
    }

    /// Frees every poster held in memory, for the data screen's action.
    func clear() {
        cache.removeAllObjects()
        failed.removeAllObjects()
    }
}

struct RemoteImage: View {
    let url: URL?
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                CinemaTheme.elevated
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                }
            }
        }
        .task(id: url) {
            // A card that is reused for another title must drop the poster it
            // was showing: a nil link used to keep the previous film's picture.
            guard let url else {
                image = nil
                return
            }
            let loaded = await CinemaImageStore.shared.image(for: url)
            withAnimation(.easeInOut(duration: 0.25)) { image = loaded }
        }
    }
}

/// Two colours sampled from a poster, used to light the room behind the hero.
enum PaletteSampler {
    private static let cache = NSCache<NSURL, NSArray>()
    /// One Core Image context for every poster sampled: building a fresh one per
    /// slide cost more than the average it computed.
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    static func colors(for url: URL?) async -> [Color] {
        guard let url else { return [] }
        if let cached = cache.object(forKey: url as NSURL) as? [UIColor] {
            return cached.map(Color.init)
        }
        let image = await CinemaImageStore.shared.image(for: url)
        guard let image, let cgImage = image.cgImage else { return [] }
        let ciImage = CIImage(cgImage: cgImage)
        guard let filter = CIFilter(name: "CIAreaAverage") else { return [] }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgRect: ciImage.extent), forKey: kCIInputExtentKey)
        guard let output = filter.outputImage else { return [] }
        var bitmap = [UInt8](repeating: 0, count: 4)
        Self.context.render(
            output,
            toBitmap: &bitmap,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: nil
        )
        let base = UIColor(
            red: CGFloat(bitmap[0]) / 255,
            green: CGFloat(bitmap[1]) / 255,
            blue: CGFloat(bitmap[2]) / 255,
            alpha: 1
        )
        let lighter = base.withAlphaComponent(1).brightened(by: 0.35)
        let colors = [base, lighter]
        cache.setObject(colors as NSArray, forKey: url as NSURL)
        return colors.map(Color.init)
    }
}

private extension UIColor {
    func brightened(by amount: CGFloat) -> UIColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        guard getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else { return self }
        return UIColor(
            hue: hue,
            saturation: max(0.2, saturation * 0.9),
            brightness: min(1, brightness + amount),
            alpha: alpha
        )
    }
}

// MARK: - Ambient glow

/// The room light: two soft blobs that take their colour from the poster in view
/// and cross-fade when that poster changes.
struct AmbientGlow: View {
    let colors: [Color]

    @State private var appear = false

    private var palette: [Color] {
        colors.isEmpty ? [CinemaTheme.accent, Color.blue] : colors
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                ForEach(Array(palette.prefix(2).enumerated()), id: \.offset) { index, color in
                    Circle()
                        .fill(color.opacity(0.38))
                        .frame(width: proxy.size.width * 1.1)
                        .blur(radius: 130)
                        .offset(
                            x: index == 0 ? -proxy.size.width * 0.32 : proxy.size.width * 0.34,
                            y: index == 0 ? -proxy.size.height * 0.34 : -proxy.size.height * 0.02
                        )
                }
            }
            .opacity(appear ? 1 : 0)
            .animation(CinemaxPrefs.reduceMotion ? nil : .easeInOut(duration: 1.1), value: palette)
            .onAppear {
                if CinemaxPrefs.reduceMotion {
                    appear = true
                } else {
                    withAnimation(.easeInOut(duration: 1.6)) { appear = true }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Stream speed probe

/// Measures how fast a link really answers by pulling the first half-megabyte.
/// The result is used to put the fastest mirror first and to label each source,
/// which is the free alternative to a paid resolver.
final class StreamProber {
    static let shared = StreamProber()

    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 6
        configuration.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: configuration)
    }()

    func speed(for url: URL) async -> Double? {
        var request = URLRequest(url: url)
        // An eighth of a megabyte is enough to measure throughput: the probe
        // used to pull half a megabyte from up to eight hosts for one page,
        // which is megabytes of the viewer's data before a single tap.
        request.setValue("bytes=0-131071", forHTTPHeaderField: "Range")
        request.timeoutInterval = 6
        let start = Date()
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode < 400 else { return nil }
            let seconds = Date().timeIntervalSince(start)
            guard seconds > 0.05, !data.isEmpty else { return nil }
            return Double(data.count) / 1_048_576.0 / seconds
        } catch {
            return nil
        }
    }

    /// Probes the first links in parallel and remembers each answer for ten
    /// minutes, so reopening a page does not measure the same mirrors again.
    func speeds(for streams: [StreamChoice], limit: Int = 8) async -> [String: Double] {
        var result: [String: Double] = [:]
        var pending: [String] = []
        for stream in streams.prefix(limit) {
            let known = cacheLock.withLock { cache[stream.url] }
            if let entry = known, Date().timeIntervalSince(entry.at) < 600 {
                result[stream.url] = entry.speed
            } else if URL(string: stream.url) != nil {
                pending.append(stream.url)
            }
        }
        guard !pending.isEmpty else { return result }
        await withTaskGroup(of: (String, Double?).self) { group in
            for link in pending {
                guard let url = URL(string: link) else { continue }
                group.addTask { (link, await StreamProber.shared.speed(for: url)) }
            }
            for await outcome in group {
                if let speed = outcome.1 {
                    result[outcome.0] = speed
                    cacheLock.withLock { cache[outcome.0] = (speed, Date()) }
                }
            }
        }
        return result
    }

    private var cache: [String: (speed: Double, at: Date)] = [:]
    /// The cache is written when a probe lands while another page may already be
    /// reading it: a plain dictionary shared that way was a data race.
    private let cacheLock = NSLock()
}

// MARK: - Small components

struct CinemaPill: View {
    let text: String
    var tint: Color = .white

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(CinemaTheme.hairline))
            .foregroundStyle(tint)
    }
}

struct SectionHeader: View {
    let title: String
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                BeamRule()
            }
            Spacer()
            if let action {
                Button("المزيد", action: action)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CinemaTheme.accent)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 10)
    }
}

/// A poster with the marks the viewer's own history adds: a thin progress bar and
/// a pink heart for a saved title.
struct PosterCard: View {
    let item: CinemaItem
    var width: CGFloat = 132
    var progress: Double = 0
    var saved: Bool = false
    var onLongClick: (() -> Void)? = nil
    let onOpen: () -> Void

    /// What VoiceOver reads for this card: the title, its kind, its rating and
    /// how far it was watched. The artwork alone tells a screen reader nothing.
    private var accessibilityTitle: String {
        var parts = [item.name]
        if item.type == "movie" { parts.append("فيلم") }
        if item.type == "series" { parts.append("مسلسل") }
        if let rating = item.rating, !rating.isEmpty { parts.append("تقييم \(rating)") }
        if saved { parts.append("محفوظ") }
        if progress > 0.01 { parts.append("أُنجز \(Int(progress * 100)) بالمئة") }
        return parts.joined(separator: "، ")
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottom) {
                    RemoteImage(url: item.posterURL)
                        .frame(width: width, height: width * 1.5)
                        .clipShape(RoundedRectangle(cornerRadius: CinemaTheme.posterRadius, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: CinemaTheme.posterRadius, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.07), lineWidth: 1)
                        )
                        .overlay {
                            if saved || progress > 0.01 {
                                BorderBeam(
                                    cornerRadius: CinemaTheme.posterRadius,
                                    lineWidth: 1.1,
                                    duration: saved ? 4 : 5.5
                                )
                            }
                        }
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.55)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    .frame(height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: CinemaTheme.posterRadius, style: .continuous))

                    if progress > 0.01 {
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.22))
                                Capsule().fill(CinemaTheme.accent)
                                    .frame(width: max(3, proxy.size.width * progress))
                            }
                        }
                        .frame(height: 3)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 7)
                    }
                    if let rating = item.rating, !rating.isEmpty {
                        Text("★ \(rating)")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.55), in: Capsule())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(7)
                    }
                    if item.type == "movie" || item.type == "series" {
                        Text(item.type == "movie" ? "فيلم" : "مسلسل")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.black.opacity(0.55), in: Capsule())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .padding(7)
                    }
                    if saved {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(6)
                            .background(CinemaTheme.favourite, in: Circle())
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                            .padding(7)
                    }
                }
                Text(item.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(width: width)
        }
        .buttonStyle(CinemaPressStyle())
        // One element for the whole card: the poster, the badges and the title
        // used to be read one by one, and the picture by its file name.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityTitle))
        .accessibilityAddTraits(.isButton)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                onLongClick?()
            }
        )
    }
}

/// Landscape card used for a wide row: artwork, title and one meta line.
struct WideCard: View {
    let item: CinemaItem
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                RemoteImage(url: item.backdropURL ?? item.posterURL)
                    .frame(width: 248, height: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    )
                    .overlay(alignment: .bottomLeading) {
                        Text(item.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .padding(10)
                    }
            }
        }
        .buttonStyle(CinemaPressStyle())
    }
}

struct ContinueCard: View {
    let entry: ProgressItem
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottom) {
                    RemoteImage(url: entry.item.backdropURL ?? entry.item.posterURL)
                        .frame(width: 260, height: 146)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    VStack(spacing: 6) {
                        HStack {
                            if let label = entry.episodeLabel {
                                CinemaPill(text: label)
                            }
                            Spacer()
                            CinemaPill(text: "بقي \(entry.remainingMinutes) د")
                            CinemaPill(text: "\(Int(entry.fraction * 100))٪", tint: CinemaTheme.accent)
                        }
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.25))
                                Capsule().fill(CinemaTheme.accent)
                                    .frame(width: max(4, proxy.size.width * entry.fraction))
                            }
                        }
                        .frame(height: 4)
                    }
                    .padding(10)
                }
                Text(entry.item.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(width: 260)
        }
        .buttonStyle(CinemaPressStyle())
    }
}

struct ShimmerBlock: View {
    var height: CGFloat
    var width: CGFloat?
    @State private var offset: CGFloat = -1

    var body: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(CinemaTheme.elevated)
            .frame(width: width, height: height)
            .overlay(
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.09), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .scaleEffect(x: 0.5, anchor: .center)
                .offset(x: offset * (width ?? 200))
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .onAppear {
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                    offset = 1
                }
            }
    }
}

// MARK: - Hero

struct HeroCarousel: View {
    let items: [CinemaItem]
    let onOpen: (CinemaItem) -> Void
    let onPalette: ([Color]) -> Void
    var isSaved: (CinemaItem) -> Bool = { _ in false }
    var onToggleFavorite: (CinemaItem) -> Void = { _ in }

    @State private var index = 0
    @State private var autoTimer: Timer?

    var body: some View {
        TabView(selection: $index) {
            ForEach(Array(items.prefix(6).enumerated()), id: \.element.id) { offset, item in
                HeroSlide(
                    item: item,
                    saved: isSaved(item),
                    onOpen: { onOpen(item) },
                    onFavorite: { onToggleFavorite(item) },
                    onPalette: onPalette
                )
                .tag(offset)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: 440)
        .overlay(alignment: .bottom) {
            if items.count > 1 {
                HStack(spacing: 5) {
                    ForEach(0..<min(items.count, 6), id: \.self) { dot in
                        Button {
                            Haptics.select()
                            withAnimation(.easeInOut(duration: 0.3)) { index = dot }
                        } label: {
                            Capsule()
                                .fill(dot == index ? CinemaTheme.accent : Color.white.opacity(0.28))
                                .frame(width: dot == index ? 16 : 6, height: 4)
                                .animation(.easeInOut(duration: 0.2), value: index)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("الشريحة \(dot + 1)")
                    }
                }
                .padding(.bottom, 12)
            }
        }
        .onChange(of: index) { _, value in
            guard items.indices.contains(value) else { return }
            Task {
                let colors = await PaletteSampler.colors(for: items[value].posterURL)
                if !colors.isEmpty { onPalette(colors) }
            }
            scheduleAdvance()
        }
        .task { scheduleAdvance() }
        // A carousel that scrolled away keeps no timer behind it: the old one
        // fired eight seconds later on a view nobody was looking at.
        .onDisappear {
            autoTimer?.invalidate()
            autoTimer = nil
        }
    }

    /// Slides the hero onward by itself, so the top of the home screen is never
    /// static; any swipe restarts the countdown.
    private func scheduleAdvance() {
        autoTimer?.invalidate()
        guard items.count > 1, CinemaxPrefs.heroAutoRotate, !CinemaxPrefs.reduceMotion else { return }
        autoTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { _ in
            Task { @MainActor in
                let limit = min(items.count, 6)
                guard limit > 1 else { return }
                withAnimation(.easeInOut(duration: 0.55)) {
                    index = (index + 1) % limit
                }
            }
        }
    }
}

private struct HeroSlide: View {
    let item: CinemaItem
    var saved: Bool = false
    let onOpen: () -> Void
    var onFavorite: () -> Void = {}
    let onPalette: ([Color]) -> Void

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: item.backdropURL ?? item.posterURL)
                .overlay(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.35),
                            .init(color: CinemaTheme.canvas.opacity(0.75), location: 0.78),
                            .init(color: CinemaTheme.canvas, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    if let rating = item.rating, !rating.isEmpty {
                        CinemaPill(text: "★ \(rating)")
                    }
                    if let year = item.releaseInfo, !year.isEmpty {
                        CinemaPill(text: year, tint: CinemaTheme.muted)
                    }
                }
                Text(item.name)
                    .font(.system(size: 30, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.45), radius: 12, y: 4)

                if let overview = item.overview, !overview.isEmpty {
                    Text(overview)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .shadow(color: .black.opacity(0.4), radius: 6, y: 2)
                }

                HStack(spacing: 10) {
                    Button(action: onOpen) {
                        Label("مشاهدة", systemImage: "play.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 12)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(CinemaPressStyle())

                    Button(action: onFavorite) {
                        Image(systemName: saved ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(saved ? CinemaTheme.favourite : .white)
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(CinemaPressStyle())
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 26)
        }
        .task(id: item.id) {
            let colors = await PaletteSampler.colors(for: item.posterURL)
            if !colors.isEmpty { onPalette(colors) }
        }
    }
}

// MARK: - Home

/// The checks the app runs on its own, at most once a day: every installed
/// addon is asked for its manifest, and the result is kept so the sources
/// screen can say how many still answer without the viewer pressing anything.
@MainActor
enum DailyChecks {
    private static let checkedKey = "cinemax.lastAddonCheck"
    private static let aliveKey = "cinemax.lastAddonAlive"
    private static let totalKey = "cinemax.lastAddonTotal"
    private static var running = false

    static func addonManifests() {
        guard !running else { return }
        if let last = UserDefaults.standard.object(forKey: checkedKey) as? Date,
           Date().timeIntervalSince(last) < 24 * 3600 {
            return
        }
        running = true
        Task {
            let results = await CinemaAPI.shared.checkAddons()
            record(results)
            running = false
        }
    }

    /// Writes what a check found, and says so once when an addon really has a
    /// newer build: the daily check used to run silently, so a newer version of
    /// an installed addon was never mentioned.
    static func record(_ results: [AddonCheckRow]) {
        guard !results.isEmpty else { return }
        UserDefaults.standard.set(Date(), forKey: checkedKey)
        UserDefaults.standard.set(results.filter(\.ok).count, forKey: aliveKey)
        UserDefaults.standard.set(results.count, forKey: totalKey)
        let updates = results.filter(\.hasUpdate).count
        guard updates > 0, CinemaxPrefs.notifications else { return }
        let content = UNMutableNotificationContent()
        content.title = "إصدارات جديدة للإضافات"
        content.body = updates == 1
            ? "إضافة واحدة لها إصدار جديد — افتح المصادر للتحديث"
            : "\(updates) إضافات لها إصدار جديد — افتح المصادر للتحديث"
        content.sound = .default
        // One identifier, so a check tomorrow replaces today's note instead of
        // stacking a second copy of the same news.
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(
                identifier: "cinemax.addon.update",
                content: content,
                trigger: nil
            )
        )
    }

    /// «12 من 14 تعمل» for the sources screen, or nothing before a first check.
    static var addonSummary: String? {
        let total = UserDefaults.standard.integer(forKey: totalKey)
        guard total > 0 else { return nil }
        let alive = UserDefaults.standard.integer(forKey: aliveKey)
        return "\(alive) من \(total) تعمل"
    }

    static func forget() {
        UserDefaults.standard.removeObject(forKey: checkedKey)
        UserDefaults.standard.removeObject(forKey: aliveKey)
        UserDefaults.standard.removeObject(forKey: totalKey)
    }
}

@MainActor
final class HomeModel: ObservableObject {
    /// One model for the whole session: switching tabs must not throw the
    /// catalogues away and fetch them again.
    static let shared = HomeModel()

    @Published var shelves: [Shelf] = []
    @Published var continueWatching: [ProgressItem] = []
    @Published var favorites: Set<String> = []
    /// A row the app builds itself from what the viewer last opened.
    @Published var smartShelf: Shelf?
    @Published var loading = true
    @Published var error: String?
    /// The chips row's choice, kept across launches so the home opens as left.
    @Published var filter = "all" {
        didSet { UserDefaults.standard.set(filter, forKey: "cinemax.homeFilter") }
    }

    /// Rows the viewer put away from the home screen, by shelf id.
    @Published var hiddenShelves: Set<String> = Set(
        UserDefaults.standard.stringArray(forKey: "cinemax.hiddenShelves") ?? []
    ) {
        didSet { UserDefaults.standard.set(Array(hiddenShelves), forKey: "cinemax.hiddenShelves") }
    }

    private var lastLoaded: Date?
    private var lastPersonal: Date?
    private var smartSeed: String?
    private let cacheKey = "cinemax.shelves.cache.v1"

    init() {
        filter = UserDefaults.standard.string(forKey: "cinemax.homeFilter") ?? "all"
        // The last catalogues are painted immediately on launch, then refreshed.
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode([Shelf].self, from: data),
           !cached.isEmpty {
            shelves = cached
            loading = false
        }
    }

    /// Refetches at most once a minute unless forced; the personal rows (resume
    /// points, watchlist) refresh on every visit since they change while watching.
    func load(force: Bool = false) async {
        // The rows are kept for five minutes instead of one: coming back to the
        // app after a film refetched every catalogue, which is the reload the
        // viewer sees. Pull-to-refresh still asks at once.
        if !force, CinemaxPrefs.autoRefresh, let last = lastLoaded, Date().timeIntervalSince(last) < 300 {
            // The personal rows are the only thing that changes while watching,
            // and they are asked at most every twenty seconds: coming back to the
            // home screen asked for them again on every single appearance.
            if let asked = lastPersonal, Date().timeIntervalSince(asked) < 20 { return }
            lastPersonal = Date()
            await refreshPersonal()
            return
        }
        loading = shelves.isEmpty
        error = nil
        do {
            async let shelvesTask = CinemaAPI.shared.shelves()
            async let progressTask = CinemaAPI.shared.progress()
            async let favoritesTask = CinemaAPI.shared.favorites()
            let loaded = try await shelvesTask
            continueWatching = await progressTask
            favorites = Set(await favoritesTask.map(\.id))
            shelves = loaded
            if let data = try? JSONEncoder().encode(loaded) {
                UserDefaults.standard.set(data, forKey: cacheKey)
            }
            prefetchPosters(loaded)
            await loadSmartRow()
            lastLoaded = Date()
            CinemaxPrefs.markRefreshed()
            if loaded.isEmpty {
                error = "لا كتالوجات بعد. ثبّت المصادر الجاهزة من الإعدادات ← الإضافات."
            }
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
        // Once a day the addons are asked for their own manifests, so a source
        // that died is known before a viewer meets it in the middle of a film.
        DailyChecks.addonManifests()
    }

    /// Warms the poster cache for the rows a viewer sees first, so the home paints
    /// its artwork instead of grey blocks.
    private func prefetchPosters(_ shelves: [Shelf]) {
        let urls = shelves.prefix(3).flatMap { $0.items.prefix(6) }.compactMap(\.posterURL)
        guard !urls.isEmpty else { return }
        Task.detached(priority: .utility) {
            for url in urls {
                _ = await CinemaImageStore.shared.image(for: url)
            }
        }
    }

    /// Forgets the cached catalogues and forces the next visit to refetch, used
    /// after an addon is installed or removed. The rows on screen stay while the
    /// new ones load: emptying them here turned the home back into skeletons
    /// every time a title was saved or marked watched.
    func resetCache() {
        UserDefaults.standard.removeObject(forKey: cacheKey)
        lastLoaded = nil
        smartShelf = nil
        smartSeed = nil
        Task { await load(force: true) }
    }

    private func refreshPersonal() async {
        async let progressTask = CinemaAPI.shared.progress()
        async let favoritesTask = CinemaAPI.shared.favorites()
        continueWatching = await progressTask
        favorites = Set(await favoritesTask.map(\.id))
        await loadSmartRow()
    }

    /// Builds the "لأنك تشاهد" row from the title the viewer last opened. It only
    /// asks again when that title changes, so later visits cost nothing.
    private func loadSmartRow() async {
        guard let seed = continueWatching.first?.item, seed.type != "channel" else {
            smartShelf = nil
            smartSeed = nil
            return
        }
        if smartSeed == seed.id, smartShelf != nil { return }
        smartSeed = seed.id
        let titles = await CinemaAPI.shared.similar(item: seed)
        guard !titles.isEmpty else {
            smartShelf = nil
            return
        }
        smartShelf = Shelf(
            id: "smart:similar",
            title: "لأنك تشاهد \(seed.name)",
            items: Array(titles.prefix(18))
        )
    }

    func toggle(_ item: CinemaItem) {
        if CinemaAPI.shared.toggleFavorite(item) {
            favorites.insert(item.id)
        } else {
            favorites.remove(item.id)
        }
        // The library tab reads the same store through its own model, so it is
        // reloaded here instead of on the next visit to that tab, where the row
        // the viewer just saved was missing.
        Task { await LibraryModel.shared.load() }
    }

    /// Forgets one stop position, called from the "أكمل المشاهدة" row.
    func removeResume(_ entry: ProgressItem) {
        continueWatching.removeAll { $0.id == entry.id }
        Task {
            _ = await CinemaAPI.shared.removeProgress(
                itemId: entry.item.id,
                videoLabel: entry.episodeLabel
            )
        }
    }

    var heroItems: [CinemaItem] {
        let all = shelves.flatMap(\.items)
        switch filter {
        case "movie": return all.filter { $0.type == "movie" }
        case "series": return all.filter { $0.type == "series" }
        case "channel": return all.filter { $0.type == "channel" || $0.type == "tv" }
        default: return all
        }
    }

    var visibleShelves: [Shelf] {
        let base = shelves.filter { !hiddenShelves.contains($0.id) }
        // A viewer's own order wins; anything new follows in the addon's order.
        let order = rowOrder
        let ordered: [Shelf]
        if order.isEmpty {
            ordered = base
        } else {
            let ranked = base.enumerated().sorted { lhs, rhs in
                let left = order.firstIndex(of: lhs.element.id) ?? Int.max
                let right = order.firstIndex(of: rhs.element.id) ?? Int.max
                if left == right { return lhs.offset < rhs.offset }
                return left < right
            }
            ordered = ranked.map(\.element)
        }
        // The app's own row sits above the addon rows, since it is the most personal.
        var result = ordered
        if let smart = smartShelf, !smart.items.isEmpty, !hiddenShelves.contains(smart.id) {
            result.removeAll { $0.id == smart.id }
            result.insert(smart, at: 0)
        }
        switch filter {
        case "movie": return result.filter { $0.items.contains { $0.type == "movie" } }
        case "series": return result.filter { $0.items.contains { $0.type == "series" } }
        case "channel": return result.filter { $0.items.contains { $0.type == "channel" || $0.type == "tv" } }
        default: return result
        }
    }

    /// Moves a row up or down the home screen and remembers the order.
    func moveRow(_ shelf: Shelf, up: Bool) {
        var ids = visibleShelves.map(\.id)
        guard let index = ids.firstIndex(of: shelf.id) else { return }
        let target = up ? index - 1 : index + 1
        guard ids.indices.contains(target) else { return }
        ids.swapAt(index, target)
        rowOrder = ids
    }

    /// The viewer's own row order, by shelf id.
    var rowOrder: [String] {
        get { UserDefaults.standard.stringArray(forKey: "cinemax.rowOrder") ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: "cinemax.rowOrder") }
    }

    /// Puts a row away; settings can bring every row back.
    func hide(_ shelf: Shelf) {
        hiddenShelves.insert(shelf.id)
    }

    func unhideAll() {
        hiddenShelves = []
    }
}

/// Design 1 — the cinematic, glass, ambient-glow home.
struct CinematicHomeView: View {
    @Binding var selection: Int
    @ObservedObject private var model = HomeModel.shared
    @ObservedObject private var lists = ListsStore.shared
    @AppStorage("cinemax.showContinue") private var showContinue = true
    @AppStorage("cinemax.showHero") private var showHero = true
    @State private var glow: [Color] = [CinemaTheme.accent]
    @State private var detailItem: CinemaItem?
    @State private var gridShelf: Shelf?
    @State private var listItem: CinemaItem?

    private let filters: [(id: String, title: String)] = [
        ("all", "الكل"), ("movie", "أفلام"), ("series", "مسلسلات"), ("channel", "قنوات")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                filterBar
                if model.loading {
                    skeleton
                } else if let error = model.error, model.heroItems.isEmpty {
                    emptyState(error)
                } else if model.heroItems.isEmpty {
                    emptyState("لا عناوين من النوع المختار. جرّب «الكل» أو ثبّت مصدرًا آخر.")
                } else {
                    if showHero {
                        HeroCarousel(
                            items: model.heroItems,
                            onOpen: { detailItem = $0 },
                            onPalette: { glow = $0 },
                            isSaved: { model.favorites.contains($0.id) },
                            onToggleFavorite: { item in
                                Haptics.tap()
                                model.toggle(item)
                            }
                        )
                        .frame(height: 440)
                    }
                    if showContinue, !model.continueWatching.isEmpty {
                        SectionHeader(title: "أكمل المشاهدة")
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 12) {
                                ForEach(model.continueWatching) { entry in
                                    ContinueCard(entry: entry) { detailItem = entry.item }
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                Haptics.tap()
                                                model.removeResume(entry)
                                            } label: {
                                                Label("إزالة من قيد المشاهدة", systemImage: "trash")
                                            }
                                        }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    if let list = lists.lists.first(where: { !$0.items.isEmpty }) {
                        SectionHeader(title: "قوائمي · \(list.name) · \(list.items.count)")
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(alignment: .top, spacing: 12) {
                                ForEach(list.items.prefix(20)) { item in
                                    PosterCard(
                                        item: item,
                                        progress: model.continueWatching.first { $0.item.id == item.id }?.fraction ?? 0,
                                        saved: model.favorites.contains(item.id),
                                        onOpen: { detailItem = item }
                                    )
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            Haptics.tap()
                                            ListsStore.shared.remove(item, from: list.id)
                                        } label: {
                                            Label("إزالة من القائمة", systemImage: "minus.circle")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    ForEach(model.visibleShelves) { shelf in
                        SectionHeader(title: "\(shelf.title) · \(shelf.items.count)") {
                            Haptics.tap()
                            gridShelf = shelf
                        }
                        .contextMenu {
                            Button {
                                Haptics.tap()
                                withAnimation(.easeInOut(duration: 0.2)) { model.moveRow(shelf, up: true) }
                            } label: {
                                Label("نقل للأعلى", systemImage: "arrow.up")
                            }
                            Button {
                                Haptics.tap()
                                withAnimation(.easeInOut(duration: 0.2)) { model.moveRow(shelf, up: false) }
                            } label: {
                                Label("نقل للأسفل", systemImage: "arrow.down")
                            }
                            Button(role: .destructive) {
                                Haptics.tap()
                                withAnimation(.easeInOut(duration: 0.2)) { model.hide(shelf) }
                            } label: {
                                Label("إخفاء هذا الصف", systemImage: "eye.slash")
                            }
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(alignment: .top, spacing: 12) {
                                ForEach(shelf.items) { item in
                                    PosterCard(
                                        item: item,
                                        progress: model.continueWatching.first { $0.item.id == item.id }?.fraction ?? 0,
                                        saved: model.favorites.contains(item.id),
                                        onOpen: { detailItem = item }
                                    )
                                    .contextMenu {
                                        Button {
                                            Haptics.tap()
                                            listItem = item
                                        } label: {
                                            Label("أضف إلى قائمة", systemImage: "text.badge.plus")
                                        }
                                        Button {
                                            Haptics.tap()
                                            model.toggle(item)
                                        } label: {
                                            Label(
                                                model.favorites.contains(item.id)
                                                    ? "إزالة من المحفوظة"
                                                    : "أضف إلى المحفوظة",
                                                systemImage: "heart"
                                            )
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }
                Spacer(minLength: 120)
            }
        }
        .background(AmbientGlow(colors: glow).ignoresSafeArea())
        .refreshable { await model.load(force: true) }
        .task { await model.load() }
        .fullScreenCover(item: $detailItem) { item in
            DetailView(item: item, onFavorite: { model.toggle(item) })
        }
        .sheet(item: $gridShelf) { shelf in
            ShelfGridScreen(shelf: shelf, onOpen: { item in
                gridShelf = nil
                detailItem = item
            })
        }
        .sheet(item: $listItem) { ListsPickerSheet(item: $0) }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Brand.name.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(3)
                    .foregroundStyle(CinemaTheme.muted)
                Text("الرئيسية")
                    .font(.system(size: 34, weight: .heavy))
                    .foregroundStyle(.white)
                Text(CinemaxPrefs.lastRefreshLabel + " · " + "\(Set(model.shelves.flatMap(\.items).map(\.id)).count) عنوانًا")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
            }
            Spacer()
            Text(CinemaAPI.shared.versionLabel)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(CinemaTheme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.ultraThinMaterial, in: Capsule())
            Button {
                Haptics.tap()
                Task { await model.load(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                    .frame(width: 34, height: 34)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            Button {
                surprise()
            } label: {
                Image(systemName: "dice.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(CinemaTheme.accent)
                    .frame(width: 34, height: 34)
                    .background(CinemaTheme.accent.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(model.visibleShelves.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    /// A title the viewer has not started yet, taken from the rows already on screen:
    /// instant, free, and always something they can actually play.
    private func surprise() {
        Haptics.select()
        let started = Set(model.continueWatching.map(\.item.id))
        let all = model.visibleShelves.flatMap(\.items)
        let fresh = all.filter { !started.contains($0.id) }
        let pool = fresh.isEmpty ? all : fresh
        guard let pick = pool.randomElement() else { return }
        EventLog.shared.add("discover", "فاجئني: \(pick.name)")
        detailItem = pick
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters, id: \.id) { filter in
                    Button {
                        Haptics.select()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { model.filter = filter.id }
                    } label: {
                        Text(filter.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(model.filter == filter.id ? .black : .white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background {
                                Capsule()
                                    .fill(model.filter == filter.id ? CinemaTheme.accent : Color.white.opacity(0.08))
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 8)
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 16) {
            ShimmerBlock(height: 400, width: CinemaWindow.width - 32)
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(0..<4, id: \.self) { _ in ShimmerBlock(height: 200, width: 132) }
                }
                .padding(.horizontal, 20)
            }
        }
        .padding(.top, 8)
    }

    private func emptyState(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "film.stack")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(CinemaTheme.accent)
            Text("لا شيء لعرضه بعد")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
            Text(message)
                .font(.system(size: 14))
                .foregroundStyle(CinemaTheme.muted)
            // A failed load left the viewer with one way out, and it led to
            // settings: a source that was slow, not dead, had no retry at all.
            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    Task { await model.load(force: true) }
                } label: {
                    Label("أعد المحاولة", systemImage: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(CinemaTheme.accent, in: Capsule())
                }
                .buttonStyle(CinemaPressStyle())
                Button("افتح الإعدادات") { selection = 3 }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .buttonStyle(.plain)
            }
        }
        .padding(24)
    }
}


// MARK: - Round icon button

struct CircleButton: View {
    let system: String
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(CinemaTheme.hairline, lineWidth: 1))
        }
        .buttonStyle(CinemaPressStyle())
        .accessibilityLabel(Text(CircleButton.label(for: system)))
    }

    /// VoiceOver needs words, not SF Symbol names.
    static func label(for system: String) -> String {
        switch system {
        case "xmark": return "إغلاق"
        case "chevron.down": return "رجوع"
        case "list.bullet": return "الحلقات"
        case "speedometer": return "سرعة التشغيل"
        case "captions.bubble": return "الترجمة والصوت"
        case "square.and.arrow.up": return "مشاركة"
        case "heart", "heart.fill": return "الحفظ"
        case "textformat": return "نسخ الاسم"
        case "slider.horizontal.3": return "خيارات التشغيل"
        case "ellipsis": return "المزيد"
        case "pip.enter": return "نافذة عائمة"
        case "lock.fill": return "قفل الأدوات"
        case "lock.open.fill": return "فتح الأدوات"
        case "antenna.radiowaves.left.and.right": return "المصادر"
        case "rectangle.landscape.rotate": return "أفقي"
        case "rectangle.portrait.rotate": return "رأسي"
        default: return system
        }
    }
}

// MARK: - Player controls

/// The glyph SF Symbols actually draws for the skip step. Only a few numbers
/// exist (10, 15, 30, 45, 60, 75, 90), so any other step falls back to the
/// plain arrow instead of a button with nothing in it.
enum SkipGlyph {
    static func name(backward: Bool) -> String {
        let step = CinemaxPrefs.seekSeconds
        let numbered = [10, 15, 30, 45, 60, 75, 90].contains(step)
        guard numbered else { return backward ? "gobackward" : "goforward" }
        return "\(backward ? "gobackward" : "goforward").\(step)"
    }
}

/// A chapter the film's own file declares, so the timeline can mark where it starts.
struct PlayerChapter: Identifiable, Codable, Hashable {
    let timeMs: Int64
    let title: String

    var id: Int64 { timeMs }
    var seconds: Double { Double(timeMs) / 1000 }
}

/// One button of the player's top row: a bare glyph on a faint disc, with no
/// material and no border, so the film stays the brightest thing on screen.
struct PlayerTopButton: View {
    let system: String
    var size: CGFloat = 17
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: system)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(Color.black.opacity(0.32), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(CinemaPressStyle())
        .accessibilityLabel(Text(CircleButton.label(for: system)))
    }
}

// MARK: - Player deck

/// One panel with every tool the player has: the timeline, the transport and the
/// row of actions, drawn once along the bottom of the picture. Both players use
/// it, so the two screens cannot drift apart again, and the top edge carries
/// nothing but the way out and what is playing. A viewer never finds the same
/// button twice, and the film keeps the middle of the screen.
struct PlayerDeck<MenuContent: View>: View {
    /// Where the film is now, what it holds whole, and how far libmpv has
    /// already pulled; all three in seconds.
    var position: Double
    var duration: Double
    var buffered: Double = 0
    /// Where the file's own chapters begin, drawn as marks in the track.
    var marks: [Double] = []
    /// True while a finger is on the track, with the place it is touching.
    var scrubbing: Bool = false
    var scrubValue: Double = 0
    /// The chapter the film is inside, and the one-line note a tap left behind.
    var chapter: String?
    var note: String?
    var sleepSeconds: Int?
    var showsRemaining: Bool = false
    var playing: Bool = false
    var buffering: Bool = false
    var speed: Double = 1
    var hasEpisodes: Bool = false
    var hasChapters: Bool = false
    /// Offered only when the source list holds another link, or when Picture in
    /// Picture is the one this screen can start.
    var onSources: (() -> Void)? = nil
    var onPictureInPicture: (() -> Void)? = nil

    var onSeek: (Double) -> Void
    var onScrubChange: (Bool) -> Void = { _ in }
    var onPreview: (Double) -> Void = { _ in }
    var onToggleRemaining: () -> Void = {}
    var onPlayPause: () -> Void = {}
    var onBackward: () -> Void = {}
    var onForward: () -> Void = {}
    var onBackwardLong: (() -> Void)? = nil
    var onForwardLong: (() -> Void)? = nil
    var onOptions: () -> Void = {}
    var onEpisodes: (() -> Void)? = nil
    var onChapters: (() -> Void)? = nil
    @ViewBuilder var moreMenu: () -> MenuContent

    private var shownPosition: Double { scrubbing ? scrubValue : position }

    /// Frosted glass over a dark tint, with a line of the accent running along
    /// its top edge: the panel reads on a bright scene, never turns into a flat
    /// black bar, and looks lit rather than laid over the film.
    private var panel: some View {
        RoundedRectangle(cornerRadius: 30, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color.black.opacity(0.34))
            )
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [.clear, CinemaTheme.accent.opacity(0.55), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 1)
                .padding(.horizontal, 30)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.5), radius: 28, y: 14)
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            CinemaScrubber(
                value: position,
                duration: duration,
                onSeek: onSeek,
                onEditingChanged: onScrubChange,
                onPreview: onPreview,
                buffered: buffered,
                marks: marks
            )
            times
            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(height: 1)
            transport
            actions
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(panel)
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
        // A phone held upright gets the whole width; an iPad or a landscape
        // window gets the same deck in the middle instead of a bar stretched
        // from edge to edge under the picture.
        .frame(maxWidth: 560)
    }

    /// The chapter name, the note a tap left, and the sleep timer — each one
    /// only while it has something to say, so the panel never keeps an empty row.
    @ViewBuilder
    private var header: some View {
        if chapter != nil || note != nil || sleepSeconds != nil {
            HStack(spacing: 8) {
                if let chapter, !chapter.isEmpty {
                    Text(chapter)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(CinemaTheme.accent)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if let note {
                    Text(note)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                        .transition(.opacity)
                }
                if let sleepSeconds {
                    Label(CinemaScrubber.clock(Double(sleepSeconds)), systemImage: "moon.zzz.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                        .monospacedDigit()
                }
            }
        }
    }

    /// The two clocks, laid out left to right even in Arabic: time only runs one
    /// way, so a mirrored timeline feels broken under the thumb. A tap swaps the
    /// right-hand clock between what is left and what the film holds whole.
    private var times: some View {
        HStack(spacing: 8) {
            Text(CinemaScrubber.clock(shownPosition))
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .monospacedDigit()
            Spacer(minLength: 8)
            Button {
                Haptics.select()
                onToggleRemaining()
            } label: {
                Text(
                    showsRemaining
                        ? "−" + CinemaScrubber.clock(max(0, duration - position))
                        : CinemaScrubber.clock(duration)
                )
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .monospacedDigit()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("الوقت المتبقي أو الكامل"))
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    /// The three buttons the thumb reaches for without looking, in the middle
    /// of the panel: a step back, play or pause, a step forward.
    private var transport: some View {
        HStack(spacing: 24) {
            Spacer(minLength: 0)
            skip(backward: true)
            playPause
            skip(backward: false)
            Spacer(minLength: 0)
        }
    }

    private func skip(backward: Bool) -> some View {
        Button {
            if backward { onBackward() } else { onForward() }
        } label: {
            Image(systemName: SkipGlyph.name(backward: backward))
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .contentShape(Circle())
        }
        .buttonStyle(CinemaPressStyle())
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                if backward { onBackwardLong?() } else { onForwardLong?() }
            }
        )
        .accessibilityLabel(Text(backward ? "تأخير" : "تقديم"))
    }

    /// The one play button in the app, filled with the accent so it is the
    /// first thing the eye lands on. The spinner takes its glyph, never its
    /// place, so the row does not move while a link catches up.
    private var playPause: some View {
        Button {
            Haptics.tap()
            onPlayPause()
        } label: {
            ZStack {
                Circle()
                    .fill(CinemaTheme.accent)
                    .frame(width: 62, height: 62)
                    .shadow(color: CinemaTheme.accent.opacity(0.55), radius: 20, y: 6)
                Circle()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    .frame(width: 62, height: 62)
                if buffering {
                    ProgressView()
                        .tint(.black)
                        .scaleEffect(0.9)
                } else {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 25, weight: .heavy))
                        .foregroundStyle(.black)
                }
            }
            .frame(width: 62, height: 62)
            .contentShape(Circle())
        }
        .buttonStyle(CinemaPressStyle())
        .accessibilityLabel(Text(playing ? "إيقاف مؤقت" : "تشغيل"))
    }

    /// Everything that is not a transport: one row, equal widths, one place.
    /// A viewer who wants subtitles, another link or the next episode never has
    /// to look at two edges of the screen for the same thing.
    private var actions: some View {
        HStack(spacing: 0) {
            action(
                "slider.horizontal.3",
                speed == 1 ? "خيارات" : String(format: "%g×", speed),
                onOptions
            )
            if let onSources {
                action("arrow.triangle.2.circlepath", "مصدر آخر", onSources)
            }
            if hasEpisodes, let onEpisodes {
                action("rectangle.stack", "الحلقات", onEpisodes)
            } else if hasChapters, let onChapters {
                action("list.number", "الفصول", onChapters)
            }
            if let onPictureInPicture {
                action("pip.enter", "نافذة", onPictureInPicture)
            }
            Menu {
                moreMenu()
            } label: {
                deckLabel("ellipsis", "المزيد")
            }
            .accessibilityLabel(Text("المزيد"))
        }
    }

    private func action(_ system: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            run()
        } label: {
            deckLabel(system, title)
        }
        .buttonStyle(CinemaPressStyle())
        .accessibilityLabel(Text(title))
    }

    private func deckLabel(_ system: String, _ title: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: system)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .frame(height: 18)
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 42)
        .contentShape(Rectangle())
    }
}

/// The timeline the player draws itself: a thin track that thickens under the
/// finger, an accent fill and no thumb at all, so nothing round sits on top of
/// the picture. It is laid out left to right even in Arabic, because time only
/// runs one way and a scrubber that mirrors itself feels broken under the thumb.
struct CinemaScrubber: View {
    let value: Double
    let duration: Double
    let onSeek: (Double) -> Void
    var onEditingChanged: (Bool) -> Void = { _ in }
    /// Called with the place under the finger while it is still down, so the
    /// time label can follow the drag.
    var onPreview: (Double) -> Void = { _ in }
    /// Where the buffer ends, in seconds; 0 draws nothing ahead of the play head.
    var buffered: Double = 0
    /// Where the chapters begin, in seconds, drawn as thin marks in the track.
    var marks: [Double] = []

    @State private var dragging = false
    @State private var dragValue: Double = 0

    private var shown: Double { dragging ? dragValue : value }

    private var fraction: Double {
        guard duration > 1 else { return 0 }
        return max(0, min(1, shown / duration))
    }

    private var bufferFraction: Double {
        guard duration > 1 else { return 0 }
        return max(0, min(1, buffered / duration))
    }

    private func markFraction(_ seconds: Double) -> Double {
        guard duration > 1 else { return 0 }
        return max(0, min(1, seconds / duration))
    }

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let thickness: CGFloat = dragging ? 10 : 6
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(height: thickness)
                // What libmpv has already pulled, drawn behind the play head.
                if bufferFraction > fraction {
                    Capsule()
                        .fill(Color.white.opacity(0.34))
                        .frame(width: max(0, width * bufferFraction), height: thickness)
                }
                Capsule()
                    .fill(CinemaTheme.accent)
                    .frame(width: max(0, width * fraction), height: thickness)
                // A chapter begins where the film's own file says it begins.
                ForEach(Array(marks.enumerated()), id: \.offset) { entry in
                    Rectangle()
                        .fill(Color.black.opacity(0.6))
                        .frame(width: 2, height: thickness)
                        .offset(x: max(0, min(width - 2, width * markFraction(entry.element))))
                }
            }
            .frame(width: width, height: geometry.size.height, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard duration > 1 else { return }
                        if !dragging {
                            dragging = true
                            dragValue = value
                            Haptics.select()
                            onEditingChanged(true)
                        }
                        dragValue = target(gesture.location.x, width: width)
                        onPreview(dragValue)
                    }
                    .onEnded { gesture in
                        guard duration > 1 else { return }
                        let landed = target(gesture.location.x, width: width)
                        dragValue = landed
                        dragging = false
                        onEditingChanged(false)
                        onSeek(landed)
                    }
            )
            .animation(.easeOut(duration: 0.16), value: dragging)
        }
        .frame(height: 30)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(Text("شريط التقدم"))
        .accessibilityValue(Text(Self.clock(value)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onSeek(min(duration, value + 10))
            case .decrement: onSeek(max(0, value - 10))
            default: break
            }
        }
    }

    private func target(_ x: CGFloat, width: CGFloat) -> Double {
        let ratio = max(0, min(1, x / width))
        return ratio * duration
    }

    static func clock(_ seconds: Double) -> String {
        CinemaClock.text(seconds)
    }
}

// MARK: - Player

/// The libmpv surface as a SwiftUI view. The same controller the classic player
/// uses, so MKV, HEVC, AVI and embedded subtitle tracks all work here too.
struct MPVSurface: UIViewControllerRepresentable {
    let url: String
    var headers: [String: String] = [:]
    var startMs: Int64 = 0
    @Binding var controller: MPVViewController?

    func makeUIViewController(context: Context) -> MPVViewController {
        let player = MPVViewController()
        player.load(urlString: url, headersJson: Self.headersJson(headers), startMs: startMs)
        DispatchQueue.main.async { controller = player }
        return player
    }

    /// libmpv takes its request headers as a JSON object string.
    static func headersJson(_ headers: [String: String]) -> String {
        guard !headers.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: headers),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    func updateUIViewController(_ uiViewController: MPVViewController, context: Context) {}
}

struct TrackInfo: Decodable, Identifiable {
    let id: Int64
    let index: Int
    let language: String
    let title: String
    let codec: String
    let selected: Bool

    var label: String {
        let name = title.isEmpty ? (language.isEmpty ? codec : language) : title
        return name.isEmpty ? "مسار \(index + 1)" : name
    }
}

struct PlayerScreen: View {
    let title: String
    let url: String
    var item: CinemaItem? = nil
    var videoId: String? = nil
    var videoLabel: String? = nil
    /// The addon and quality this link came from, shown under the title.
    var sourceNote: String? = nil
    /// Referer / User-Agent a host demands before it serves the file.
    var headers: [String: String] = [:]
    /// Every source the detail page found, so a dead link can be replaced in place.
    var sources: [StreamChoice] = []
    /// The whole episode list, so the player can roll into the next one.
    var episodes: [CinemaItem] = []
    var type: String = "series"

    @Environment(\.dismiss) private var dismiss
    @State private var player: MPVViewController?
    @State private var playing = true
    @State private var position: Double = 0
    @State private var duration: Double = 0
    /// When the current source was handed to libmpv, to time its first frame.
    @State private var loadStartedAt = Date()
    /// Where the buffer ends, read from libmpv on every tick.
    @State private var bufferedMs: Int64 = 0
    /// The chapters the file declares, for the marks inside the timeline.
    @State private var chapters: [PlayerChapter] = []
    @State private var ticker: Timer?
    @State private var startMs: Int64 = 0
    @State private var ready = false
    @State private var showOptions = false
    /// True while the viewer drags the scrubber, so the poller leaves the thumb alone.
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0
    @State private var subtitleTracks: [TrackInfo] = []
    @State private var audioTracks: [TrackInfo] = []
    @State private var speed: Double = 1
    @State private var loopA: Double?
    @State private var loopB: Double?
    @State private var shotNote: String?
    @State private var subtitlesOff = false
    @State private var subtitleDelay: Double = 0
    /// How far the sound is shifted from the picture, in seconds.
    @State private var audioDelay: Double = 0
    /// A dub published as its own file or stream, played over the picture.
    @State private var externalAudio: String?
    /// Picture adjustments libmpv applies on the GPU; 0 leaves the file alone.
    @State private var pictureBrightness: Double = 0
    @State private var pictureContrast: Double = 0
    @State private var pictureSaturation: Double = 0
    @State private var subtitleSize = UserDefaults.standard.string(forKey: "cinemax.subtitleSize") ?? "medium"
    /// The subtitle colour, kept across films the way the size is.
    @State private var subtitleColor =
        UserDefaults.standard.string(forKey: "cinemax.subColor") ?? SubtitlePalette.fallback
    /// A dark box behind the subtitle line, for reading over a bright scene.
    @State private var subtitleBackdrop =
        (UserDefaults.standard.object(forKey: "cinemax.subBack") as? Bool) ?? false
    @State private var externalSubtitle: String?
    @State private var subtitleError = false
    @State private var addonSubtitles: [SubtitleChoice] = []
    @State private var loadingSubtitles = false
    /// Why the panel has nothing to pick yet, so the section is never just empty.
    @State private var subtitleNotice: String?
    /// True while the free subtitle addon is being installed from the panel.
    @State private var installingSubtitleAddon = false
    /// True once the subtitle addons were asked for this file, so they are not
    /// asked again on every tick.
    @State private var subtitlesRequested = false
    @State private var volume: Double = (UserDefaults.standard.object(forKey: "cinemax.volume") as? Double) ?? 100
    /// The picture's shape, which every title now opens fitted with bars. It is
    /// kept for the screen alone and never stored: a crop left behind by an
    /// earlier film is exactly what made the next one larger than the page.
    @State private var aspect = ""
    @State private var zoom: Double = 0
    @State private var subtitlePosition: Double = (UserDefaults.standard.object(forKey: "cinemax.subPos") as? Double) ?? 100
    @State private var buffering = false
    /// True when the sound plays with no picture at all, so the screen can say it.
    @State private var noPicture = false
    @State private var appliedInitial = false
    @State private var lastDoubleTap = Date.distantPast
    /// A short-lived answer to a double tap on the picture: which way it jumped
    /// and by how much, so a thumb over a dark scene can see that it landed.
    @State private var seekFlash: SeekFlash?

    private struct SeekFlash: Equatable {
        var forward: Bool
        var amount: Int
        var token: Int
    }

    /// The two lists the player opens over itself. One sheet modifier carries
    /// both: two of them on the same screen compete, and one never appears.
    private enum PlayerSheet: String, Identifiable {
        case episodes
        case chapters

        var id: String { rawValue }
    }

    /// True once a held skip button has already jumped three steps, so the
    /// release that follows does not jump a fourth time: a long press used to
    /// give 3× and then 1× again, which overshot by a whole step. The moment it
    /// happened is kept instead of a bare flag, so a hold that ended off the
    /// button expires rather than eating the next tap.
    @State private var skipHeldAt = Date.distantPast
    /// The picture's own width, measured where it is drawn, for the double tap.
    @State private var surfaceWidth: CGFloat = 0
    @State private var locked = false
    @State private var bufferTicks = 0
    /// Counts the half seconds between two resume points written while playing.
    @State private var saveTicks = 0
    @State private var didAutoSkipIntro = false
    /// True once the credits were skipped, so they are not skipped twice.
    @State private var didSkipCredits = false
    /// True once TheIntroDB was asked for this file.
    @State private var segmentsRequested = false
    /// The intro this file really has, when TheIntroDB knows it.
    @State private var introWindow: (start: Double, end: Double)?
    /// The end credits this file really has, when TheIntroDB knows them.
    @State private var creditsWindow: (start: Double, end: Double)?
    @State private var resumeHint: String?
    @AppStorage("cinemax.playerHints") private var hintsShown = false
    @State private var brightness: Double = 0.6
    @State private var savedBrightness: Double = 0.6
    @State private var playerSheet: PlayerSheet?
    @State private var episodeError = false
    @State private var sleepMinutes: Int?
    /// The moment the sleep timer runs out, kept apart from the minutes so the
    /// countdown keeps running while the options panel is closed.
    @State private var sleepDeadline: Date?
    @State private var sleepRemaining: Int = 0
    /// Tapping the picture hides every control, for a clean full-screen frame.
    @State private var controlsVisible = true
    @State private var showRemaining = false
    @State private var pool: [StreamChoice] = []
    @State private var poolIndex = 0
    @State private var playToken = 0
    /// True once this screen has started, so a return from the background never
    /// starts the film again.
    @State private var started = false
    /// The seconds left before the next episode rolls in, or nil when it is not
    /// offered. The screen asks instead of taking the film away while it is being
    /// watched, which is what an unannounced roll-over felt like.
    @State private var upNextCountdown: Int?
    /// True once the viewer said not now, so the end of the file closes the
    /// screen instead of rolling into the next episode.
    @State private var autoplayCancelled = false
    /// True once this link's own record has been written for the screen open.
    @State private var healthRecorded = false
    @State private var autoTries = 0
    @State private var loadTicks = 0
    @State private var playerError: String?
    @State private var diagnosticsText: String?
    @State private var currentURL = ""
    @State private var currentHeaders: [String: String] = [:]
    @State private var currentTitle = ""
    @State private var currentVideoId: String?
    @State private var currentVideoLabel: String?
    @State private var switching = false
    /// True once the same link was handed to the system player because libmpv
    /// drew nothing: the swap happens once per file, never in a loop.
    @State private var triedSystemEngine = false
    /// True when libmpv itself turned out to be the black screen, so closing the
    /// system player closes this screen instead of going back to black.
    @State private var libmpvUnusable = false
    /// The link handed to the system player, and whether this one was playing so
    /// it is taken back up when the viewer comes back.
    @State private var systemTakeover: SystemTakeover?
    @State private var pausedForSystem = false

    private var upNext: CinemaItem? {
        guard let currentVideoId,
              let index = episodes.firstIndex(where: { $0.id == currentVideoId }),
              index + 1 < episodes.count else { return nil }
        return episodes[index + 1]
    }

    private var autoplayNext: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.autoplayNext") as? Bool) ?? true
    }

    private var skipIntroEnabled: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.skipIntro") as? Bool) ?? true
    }

    /// The step the ±buttons take, chosen in Settings → التشغيل.
    private var seekStep: Double { Double(CinemaxPrefs.seekSeconds) }

    /// Episodes of this title already watched to the end, for the sheet's ticks.
    private var watchedEpisodeLabels: Set<String> {
        guard let item else { return [] }
        return Set(
            LibraryModel.shared.progress
                .filter { $0.item.id == item.id && $0.fraction >= 0.9 }
                .compactMap(\.episodeLabel)
        )
    }

    /// The speed this title was last watched at, kept per id so a series keeps it
    /// across episodes and a film keeps it the next evening.
    private func rememberedSpeed(for id: String?) -> Double? {
        guard let id else { return nil }
        let value = UserDefaults.standard.double(forKey: "cinemax.speed." + id)
        return value > 0 ? value : nil
    }

    private func saveSpeed(_ value: Double) {
        guard let id = videoId ?? item?.id else { return }
        UserDefaults.standard.set(value, forKey: "cinemax.speed." + id)
    }

    /// A subtitle saved beside a downloaded film, with the film's own name. The
    /// download keeps the two together, so the text opens with the film and
    /// nothing has to be found on the network.
    static func siblingSubtitle(for link: String) -> String? {
        guard let url = URL(string: link), url.isFileURL else { return nil }
        let base = url.deletingPathExtension()
        for ext in ["srt", "vtt", "ass", "ssa"] {
            let candidate = base.appendingPathExtension(ext)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate.path
            }
        }
        return nil
    }

    /// The surface builds its player a moment after the screen appears, so the
    /// remembered speed is pushed once that player exists, not before it.
    private func applyRememberedSpeed() {
        Task {
            for _ in 0..<24 {
                if player != nil { break }
                try? await Task.sleep(nanoseconds: 50_000_000)
            }
            player?.setSpeed(speed)
        }
    }

    // MARK: - Controls

    /// The top edge: the way out, what is playing and with which engine, and
    /// nothing else. Every other tool lives in the deck at the bottom, so the
    /// same button is never drawn on both edges of the picture.
    private var topControls: some View {
        HStack(spacing: 12) {
            PlayerTopButton(system: "xmark") { dismiss() }
            VStack(alignment: .leading, spacing: 3) {
                Text(currentTitle.isEmpty ? title : currentTitle)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(playbackCaption)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer(minLength: 10)
            if switching {
                ProgressView().tint(.white).scaleEffect(0.85)
            }
        }
    }

    /// Everything the options panel needs, loaded once before it opens. The
    /// buttons that call it already give their own tap, so it adds none. The
    /// preferences are re-read here, because a colour or a size changed in
    /// settings while the film runs must reach the film the moment it opens.
    private func openOptions() {
        let defaults = UserDefaults.standard
        subtitleSize = defaults.string(forKey: "cinemax.subtitleSize") ?? "medium"
        subtitleColor = defaults.string(forKey: "cinemax.subColor") ?? SubtitlePalette.fallback
        subtitleBackdrop = (defaults.object(forKey: "cinemax.subBack") as? Bool) ?? false
        subtitlePosition = (defaults.object(forKey: "cinemax.subPos") as? Double) ?? 100
        volume = (defaults.object(forKey: "cinemax.volume") as? Double) ?? 100
        player?.setSubtitleColor(SubtitlePalette.libmpvValue(subtitleColor))
        player?.setSubtitleFontSize(subtitleFontPoints(subtitleSize))
        player?.setSubtitlePosition(subtitlePosition)
        player?.setSubtitleBackdrop(subtitleBackdrop)
        player?.setVolumeLevel(volume)
        loadTracks()
        if addonSubtitles.isEmpty { loadAddonSubtitles() }
        showOptions = true
    }

    /// The point size libmpv draws for each of the three steps.
    private func subtitleFontPoints(_ size: String) -> Int {
        switch size {
        case "small": return 42
        case "large": return 66
        default: return 54
        }
    }

    /// What is playing and with which engine, under the title.
    private var playbackCaption: String {
        if let sourceNote, !sourceNote.isEmpty { return sourceNote + " · libmpv" }
        if let label = currentVideoLabel, !label.isEmpty { return label + " · libmpv" }
        return "libmpv"
    }

    @ViewBuilder
    private var moreActions: some View {
        // The libmpv log is one tap away while the film plays, not only after
        // it fails: a black picture with no message needs it most.
        Button {
            diagnosticsText = player?.diagnostics() ?? "لا رسائل من المشغّل"
        } label: {
            Label("تشخيص المشغّل", systemImage: "stethoscope")
        }
        Divider()
        if let item {
            // A source that works can be pinned while it plays, not only from
            // the list: the moment a viewer knows, they are in the film.
            Button {
                Haptics.select()
                let pinned = SourcePin.pinned(item.id) == currentURL
                SourcePin.store(pinned ? nil : currentURL, for: item.id)
                shotNote = pinned ? "أُلغي تثبيت المصدر" : "ثُبّت هذا المصدر للعنوان"
            } label: {
                Label(
                    SourcePin.pinned(item.id) == currentURL
                        ? "ألغِ تثبيت هذا المصدر"
                        : "ثبّت هذا المصدر",
                    systemImage: "pin"
                )
            }
            Divider()
        }
        if chapters.count > 1 {
            Button {
                Haptics.tap()
                // The file's own chapter list, read again in case the roll-over
                // opened a file with a different set.
                loadTracks()
                playerSheet = .chapters
            } label: {
                Label("الفصول (\(chapters.count))", systemImage: "list.number")
            }
            Divider()
        }
        if upNext != nil {
            Button {
                Haptics.tap()
                playNext()
            } label: {
                Label("الحلقة التالية", systemImage: "forward.end.fill")
            }
            Divider()
        }
        Button {
            Haptics.tap()
            let options = ["", "16:9", "4:3", "2.35:1"]
            let index = options.firstIndex(of: aspect) ?? 0
            let next = options[(index + 1) % options.count]
            aspect = next
            player?.setVideoAspect(next)
        } label: {
            Label("شكل الصورة: \(aspect.isEmpty ? "ملاءمة" : aspect)", systemImage: "aspectratio")
        }
        Menu {
            ForEach([0.5, 0.75, 1, 1.25, 1.5, 2], id: \.self) { value in
                Button(value == 1 ? "عادي" : String(format: "%g×", value)) {
                    speed = value
                    player?.setSpeed(value)
                    saveSpeed(value)
                }
            }
        } label: {
            Label("السرعة: \(String(format: "%g×", speed))", systemImage: "speedometer")
        }
        Button {
            handleLoop()
        } label: {
            Label(
                loopA == nil ? "تكرار مقطع" : (loopB == nil ? "تعيين نقطة ب" : "إلغاء التكرار"),
                systemImage: "repeat"
            )
        }
        Button {
            takeScreenshot()
        } label: {
            Label("لقطة من الفيلم", systemImage: "camera")
        }
        Button {
            Haptics.select()
            locked = true
            withAnimation(.easeInOut(duration: 0.2)) { controlsVisible = false }
        } label: {
            Label("قفل الأدوات", systemImage: "lock.fill")
        }
        Button {
            Haptics.tap()
            loadTracks()
            if addonSubtitles.isEmpty { loadAddonSubtitles() }
            showOptions = true
        } label: {
            Label("مصدر آخر وترجمة", systemImage: "captions.bubble")
        }
    }

    /// A jump of the length set in Settings → التشغيل.
    private func tapSkip(backward: Bool) {
        // A hold has just jumped three steps: this release is the same press,
        // not a second one. An older hold expires, so a press that ended off
        // the button never swallows the next tap.
        if Date().timeIntervalSince(skipHeldAt) < 0.8 {
            skipHeldAt = .distantPast
            return
        }
        Haptics.tap()
        seek(by: backward ? -seekStep : seekStep)
    }

    /// A press and hold that takes three of them.
    private func holdSkip(backward: Bool) {
        skipHeldAt = Date()
        Haptics.tap()
        seek(by: backward ? -seekStep * 3 : seekStep * 3)
    }

    /// The chips that belong to a moment rather than to the film: the opening a
    /// viewer can jump, the episode that is about to start. They float above the
    /// deck while they apply and leave no gap behind when they do not.
    @ViewBuilder
    private var momentChips: some View {
        if showsMomentChips {
            HStack(spacing: 8) {
                if startMs > 30_000, position < 120 {
                    chip("من البداية", system: "backward.end.fill") {
                        Haptics.tap()
                        position = 0
                        player?.seekTo(0)
                    }
                }
                if skipIntroEnabled, duration > 300, position > 5, position < 90 {
                    chip("تخطي المقدمة", system: "forward.fill") {
                        Haptics.tap()
                        seek(by: 85)
                    }
                }
                if upNext != nil, duration > 0, position > duration - 60 {
                    chip("الحلقة التالية", system: "forward.end.fill") {
                        Haptics.tap()
                        playNext()
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.bottom, 4)
            .transition(.opacity)
        }
    }

    // MARK: - The control deck
    private var playbackDeck: some View {
        PlayerDeck(
            position: position,
            duration: max(1, duration),
            buffered: Double(bufferedMs) / 1000,
            marks: chapters.map(\.seconds),
            scrubbing: scrubbing,
            scrubValue: scrubValue,
            chapter: currentChapterTitle,
            note: shotNote,
            sleepSeconds: sleepDeadline == nil ? nil : sleepRemaining,
            showsRemaining: showRemaining,
            playing: playing,
            buffering: buffering && duration > 1 && playerError == nil,
            speed: speed,
            hasEpisodes: episodes.count > 1,
            hasChapters: chapters.count > 1,
            onSources: pool.count > 1 ? { playNextSource() } : nil,
            onSeek: { target in
                position = target
                player?.seekTo(Int64(target * 1000))
            },
            onScrubChange: { editing in
                scrubbing = editing
                if !editing {
                    // Held a moment longer while libmpv catches up.
                    Task {
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        scrubbing = false
                    }
                }
            },
            onPreview: { target in scrubValue = target },
            onToggleRemaining: {
                Haptics.select()
                showRemaining.toggle()
            },
            onPlayPause: {
                Haptics.tap()
                playing.toggle()
                if playing { player?.playPlayback() } else { player?.pausePlayback() }
            },
            onBackward: { tapSkip(backward: true) },
            onForward: { tapSkip(backward: false) },
            onBackwardLong: { holdSkip(backward: true) },
            onForwardLong: { holdSkip(backward: false) },
            onOptions: { openOptions() },
            onEpisodes: { playerSheet = .episodes },
            onChapters: {
                loadTracks()
                playerSheet = .chapters
            }
        ) {
            moreActions
        }
    }

    // The deck draws these two taps now, through tapSkip and holdSkip above.

    /// The chapter the film is inside right now, when its own file declares any.
    private var currentChapterTitle: String? {
        let now = scrubbing ? scrubValue : position
        guard let index = chapters.lastIndex(where: { $0.seconds <= now }) else { return nil }
        let title = chapters[index].title.trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : title
    }

    /// True while one of the moment chips has something to say, so the row above
    /// the timeline never leaves an empty gap behind.
    private var showsMomentChips: Bool {
        if startMs > 30_000, position < 120 { return true }
        if skipIntroEnabled, duration > 300, position > 5, position < 90 { return true }
        if upNext != nil, duration > 0, position > duration - 60 { return true }
        return false
    }

    // The row that used to live here is drawn by PlayerDeck above.

    /// Three taps of one button: point A, point B, then off again.
    private func handleLoop() {
        Haptics.select()
        if loopA == nil {
            loopA = position
            shotNote = "نقطة أ عند \(clock(position))"
            return
        }
        if loopB == nil {
            guard position > (loopA ?? 0) + 3 else {
                shotNote = "حرّك الشريط ثم اختر نقطة ب"
                return
            }
            loopB = position
            player?.setABLoop(startMs: Int64((loopA ?? 0) * 1000), endMs: Int64(position * 1000))
            shotNote = "تكرار المقطع من أ إلى ب"
            return
        }
        loopA = nil
        loopB = nil
        player?.setABLoop(startMs: -1, endMs: -1)
        shotNote = "أُلغي التكرار"
    }

    /// Grabs the frame on screen, waits for libmpv to write it, then puts it in Photos.
    private func takeScreenshot() {
        Haptics.tap()
        guard let path = player?.captureFramePng() else {
            shotNote = "لا يوجد إطار الآن"
            return
        }
        Task {
            var exists = false
            for _ in 0..<30 {
                if FileManager.default.fileExists(atPath: path) {
                    exists = true
                    break
                }
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
            guard exists, let image = UIImage(contentsOfFile: path) else {
                await MainActor.run { shotNote = "تعذّر أخذ اللقطة" }
                return
            }
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                await MainActor.run { shotNote = "السماح بالصور مطلوب لحفظ اللقطة" }
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
                await MainActor.run {
                    shotNote = "حُفظت اللقطة في تطبيق الصور"
                    EventLog.shared.add("player", "لقطة شاشة من \(title)")
                }
            } catch {
                await MainActor.run { shotNote = "تعذّر الحفظ" }
            }
            try? FileManager.default.removeItem(atPath: path)
        }
    }

    /// Jumps past an opening sequence without a tap, when the viewer asked for it.
    private var autoSkipIntro: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.autoSkipIntro") as? Bool) ?? false
    }

    /// Shows the jump a double tap made, on the side it was tapped, and takes it
    /// away again by itself. The newer flash owns the screen: an old one that
    /// times out never clears the answer to a second tap.
    private func flashSeek(forward: Bool) {
        let token = Int(Date().timeIntervalSince1970 * 1000)
        withAnimation(.easeOut(duration: 0.15)) {
            seekFlash = SeekFlash(forward: forward, amount: Int(seekStep * 2), token: token)
        }
        Task {
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard seekFlash?.token == token else { return }
            withAnimation(.easeIn(duration: 0.2)) { seekFlash = nil }
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if ready {
                MPVSurface(url: currentURL, headers: currentHeaders, startMs: startMs, controller: $player)
                    .id(currentURL + "-" + String(startMs) + "-" + String(playToken))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                    .clipped()
                    // The picture fills the window, so its own width is the
                    // width the double tap is measured against: the main
                    // screen is deprecated and wrong on a foldable.
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { surfaceWidth = geo.size.width }
                                .onChange(of: geo.size.width) { _, value in
                                    surfaceWidth = value
                                }
                        }
                    )
                    .contentShape(Rectangle())
                    .highPriorityGesture(
                        SpatialTapGesture(count: 2)
                            .onEnded { value in
                                guard !locked else { return }
                                let width = max(1, surfaceWidth)
                                lastDoubleTap = Date()
                                if value.location.x < width * 0.33 {
                                    seek(by: -seekStep * 2)
                                    flashSeek(forward: false)
                                    Haptics.tap()
                                } else if value.location.x > width * 0.67 {
                                    seek(by: seekStep * 2)
                                    flashSeek(forward: true)
                                    Haptics.tap()
                                } else {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        controlsVisible.toggle()
                                    }
                                }
                            }
                    )
                    .onTapGesture {
                        // A double tap must not also flip the controls.
                        guard !locked else { return }
                        guard Date().timeIntervalSince(lastDoubleTap) > 0.4 else { return }
                        withAnimation(.easeInOut(duration: 0.2)) {
                            controlsVisible.toggle()
                            if !controlsVisible { showOptions = false }
                        }
                    }
            } else {
                // A player that has not opened yet says so instead of leaving a
                // black page that looks like the app has stopped.
                VStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("يفتح المصدر…")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            // The picture steps back a little while the controls are up, the way
            // the native players do it, so a white glyph never fights a bright
            // scene and the film is still the subject behind it.
            Color.black
                .opacity(controlsVisible && !locked ? 0.3 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.25), value: controlsVisible)
            // A quiet scrim over the picture instead of a hard edge, so the
            // top row and the timeline sit on the film rather than on the black.
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [.black.opacity(0.72), .black.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 170)
                .allowsHitTesting(false)
                Spacer(minLength: 0)
                LinearGradient(
                    colors: [.black.opacity(0), .black.opacity(0.88)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 280)
                .allowsHitTesting(false)
            }
            .ignoresSafeArea()
            .opacity(controlsVisible ? 1 : 0)
            VStack(spacing: 0) {
                topControls
                    .padding(.horizontal, PlayerInsets.horizontal)
                Spacer(minLength: 0)
                momentChips
                    .padding(.horizontal, PlayerInsets.horizontal)
                playbackDeck
            }
            .padding(.top, 4)
            .padding(.bottom, 8)
            .opacity(controlsVisible ? 1 : 0)
            .allowsHitTesting(controlsVisible)
            .animation(.easeInOut(duration: 0.22), value: controlsVisible)
            // The jump a double tap made, on the side it was tapped. It is drawn
            // with the controls but survives their hiding, because a viewer who
            // tapped a hidden picture still wants to know what the tap did.
            if let flash = seekFlash {
                VStack {
                    Spacer(minLength: 0)
                    HStack(spacing: 0) {
                        if flash.forward { Spacer(minLength: 0) }
                        HStack(spacing: 6) {
                            Image(systemName: flash.forward ? "goforward" : "gobackward")
                                .font(.system(size: 13, weight: .semibold))
                            Text("\(flash.amount) ث")
                                .font(.system(size: 13, weight: .bold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.5), in: Capsule())
                        if !flash.forward { Spacer(minLength: 0) }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(.horizontal, 34)
                    Spacer(minLength: 0)
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
            if let countdown = upNextCountdown, let next = upNext, controlsVisible {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        HStack(spacing: 10) {
                            RemoteImage(url: next.posterURL)
                                .frame(width: 34, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("الحلقة التالية")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                Text(next.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(countdown > 0 ? "تبدأ خلال \(countdown) ث" : "تبدأ الآن…")
                                    .font(.system(size: 10))
                                    .foregroundStyle(CinemaTheme.muted)
                                    .monospacedDigit()
                            }
                            Button {
                                Haptics.tap()
                                upNextCountdown = nil
                                playNext()
                            } label: {
                                Text("شغّل الآن")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(.white, in: Capsule())
                            }
                            .buttonStyle(CinemaPressStyle())
                            Button {
                                Haptics.select()
                                autoplayCancelled = true
                                upNextCountdown = nil
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(CinemaTheme.muted)
                                    .frame(width: 26, height: 26)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .background(
                            Color.black.opacity(0.55),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 170)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
            if let message = playerError, duration <= 1 {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(CinemaTheme.favourite)
                    Text("تعذّر تشغيل هذا المصدر")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                    HStack(spacing: 10) {
                        Button("أعد المحاولة") { retryPlayback() }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(CinemaTheme.accent, in: Capsule())
                            .buttonStyle(.plain)
                        if pool.count > 1 {
                            Button("مصدر آخر") { playNextSource() }
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(Color.white.opacity(0.12), in: Capsule())
                                .buttonStyle(.plain)
                        }
                        Button("إغلاق") { dismiss() }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .buttonStyle(.plain)
                    }
                    Button("تشخيص المشغل") {
                        diagnosticsText = player?.diagnostics() ?? "لا رسائل من المشغّل"
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CinemaTheme.accent)
                    .buttonStyle(.plain)
                }
                .padding(22)
                .frame(maxWidth: 330)
                .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
            }
            if locked {
                VStack {
                    HStack {
                        Spacer()
                        // The same flat button as the rest of the player, so the
                        // locked screen does not fall back to the old glass.
                        PlayerTopButton(system: "lock.open.fill") {
                            locked = false
                            withAnimation(.easeInOut(duration: 0.2)) { controlsVisible = true }
                        }
                        .padding(.trailing, 20)
                        .padding(.top, 8)
                    }
                    Spacer()
                    Text("الأدوات مقفلة — اضغط القفل للعودة")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.bottom, 26)
                }
            }
            if buffering, duration > 1, playerError == nil {
                HStack(spacing: 8) {
                    ProgressView().tint(.white)
                    Text("جارٍ التحميل…")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color.black.opacity(0.5), in: Capsule())
                .transition(.opacity)
            }
            if noPicture, duration > 5, playerError == nil {
                // The sound plays but there is no picture: the source has no
                // video track, or its video output never opened. Saying so is
                // better than a black frame the viewer cannot explain.
                Text("الصوت يعمل بلا صورة — المصدر بلا مسار فيديو")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.black.opacity(0.55), in: Capsule())
                    .transition(.opacity)
            }
            if let resumeHint {
                VStack {
                    Text(resumeHint)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.top, 56)
                    Spacer()
                }
                .task {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    withAnimation(.easeInOut(duration: 0.3)) { self.resumeHint = nil }
                }
            }
            if !hintsShown {
                VStack(spacing: 12) {
                    Text("إيماءات المشغّل")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                    ForEach([
                        "نقرة مزدوجة على يمين الصورة: تقديم",
                        "نقرة مزدوجة على يسارها: تأخير",
                        "ضغط مطوّل على ±: قفزة ثلاثة أضعاف",
                        "نقرة واحدة: إخفاء الأدوات وإظهارها"
                    ], id: \.self) { line in
                        Text("• " + line)
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button {
                        Haptics.tap()
                        withAnimation(.easeInOut(duration: 0.2)) { hintsShown = true }
                    } label: {
                        Text("فهمت")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 9)
                            .background(CinemaTheme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(20)
                .frame(maxWidth: 320)
                .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
            }
            Color.clear
                .frame(width: 0, height: 0)
                // A sheet of its own, not an overlay: the player's own gestures
                // would otherwise swallow the panel's scroll, and in landscape
                // the bottom of the list sat under the home bar.
                .sheet(isPresented: $showOptions) {
                    PlayerOptionsPanel(
                    subtitleTracks: subtitleTracks,                    audioTracks: audioTracks,
                    speed: speed,
                    subtitlesOff: subtitlesOff,
                    subtitleDelay: subtitleDelay,
                    audioDelay: audioDelay,
                    externalAudio: externalAudio,
                    pictureBrightness: pictureBrightness,
                    pictureContrast: pictureContrast,
                    pictureSaturation: pictureSaturation,
                    subtitleSize: subtitleSize,
                    subtitleColor: subtitleColor,
                    subtitleBackdrop: subtitleBackdrop,
                    externalSubtitle: externalSubtitle,
                    sourceLabel: currentSourceLabel,
                    canSwitchSource: pool.count > 1,
                    addonSubtitles: addonSubtitles,
                    loadingSubtitles: loadingSubtitles,
                    subtitleNotice: subtitleNotice,
                    installingSubtitleAddon: installingSubtitleAddon,
                    volume: volume,
                    brightness: brightness,
                    aspect: aspect,
                    zoom: zoom,
                    subtitlePosition: subtitlePosition,
                    rotationAllowed: CinemaxPrefs.allowRotation,
                    sleepMinutes: sleepMinutes,
                    sleepRemaining: sleepRemaining,
                    onClose: { showOptions = false },
                    onSubtitle: { track in
                        subtitlesOff = track == nil
                        if let track {
                            player?.setSubtitleTrack(track.id, ordinal: Int32(track.index))
                        } else {
                            player?.setSubtitleTrack(-1, ordinal: 0)
                        }
                        Haptics.select()
                        showOptions = false
                    },
                    onAudio: { track in
                        player?.setAudioTrack(track.id, ordinal: Int32(track.index))
                        Haptics.select()
                        showOptions = false
                    },
                    onSpeed: { value in
                        speed = value
                        player?.setSpeed(value)
                        saveSpeed(value)
                        Haptics.select()
                    },
                    onSubtitleDelay: { value in
                        subtitleDelay = value
                        player?.setSubtitleDelay(value)
                        Haptics.select()
                    },
                    onAudioDelay: { value in
                        audioDelay = value
                        player?.setAudioDelay(value)
                        Haptics.select()
                    },
                    onExternalAudio: { link in
                        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
                        if text.isEmpty {
                            externalAudio = nil
                            player?.setExternalAudio(nil)
                        } else {
                            // A name the viewer can recognise, not the whole URL.
                            let name = URL(string: text)?.lastPathComponent ?? ""
                            externalAudio = name.isEmpty ? text : name
                            player?.setExternalAudio(text)
                        }
                        Haptics.select()
                    },
                    onPicture: { brightness, contrast, saturation in
                        pictureBrightness = brightness
                        pictureContrast = contrast
                        pictureSaturation = saturation
                        player?.setPicture(
                            brightness: brightness,
                            contrast: contrast,
                            saturation: saturation
                        )
                    },
                    onSubtitleSize: { value in
                        subtitleSize = value
                        UserDefaults.standard.set(value, forKey: "cinemax.subtitleSize")
                        player?.setSubtitleFontSize(subtitleFontPoints(value))
                        Haptics.select()
                    },
                    onSubtitleColor: { value in
                        subtitleColor = value
                        UserDefaults.standard.set(value, forKey: "cinemax.subColor")
                        player?.setSubtitleColor(SubtitlePalette.libmpvValue(value))
                        Haptics.select()
                    },
                    onSubtitleBackdrop: { value in
                        subtitleBackdrop = value
                        UserDefaults.standard.set(value, forKey: "cinemax.subBack")
                        player?.setSubtitleBackdrop(value)
                        Haptics.select()
                    },
                    onVolume: { value in
                        volume = value
                        UserDefaults.standard.set(value, forKey: "cinemax.volume")
                        player?.setVolumeLevel(value)
                    },
                    onBrightness: { value in
                        brightness = value
                        applyBrightness(value)
                    },
                    onAspect: { value in
                        aspect = value
                        player?.setVideoAspect(value)
                        Haptics.select()
                    },
                    onZoom: { value in
                        zoom = value
                        player?.setVideoZoom(value)
                        Haptics.select()
                    },
                    onSubtitlePosition: { value in
                        subtitlePosition = value
                        UserDefaults.standard.set(value, forKey: "cinemax.subPos")
                        player?.setSubtitlePosition(value)
                    },
                    onRotate: { landscape in
                        Haptics.select()
                        // The picture is what the viewer asked for, so the panel
                        // steps aside instead of covering the turned film.
                        showOptions = false
                        OrientationManager.shared.rotate(toLandscape: landscape)
                    },
                    onSleep: { minutes in
                        if let minutes {
                            sleepMinutes = minutes
                            sleepRemaining = minutes * 60
                            sleepDeadline = Date().addingTimeInterval(Double(minutes) * 60)
                        } else {
                            sleepMinutes = nil
                            sleepDeadline = nil
                            sleepRemaining = 0
                        }
                        Haptics.select()
                    },
                    onSubtitleLink: { value in
                        applySubtitleLink(value)
                    },
                    onNextSource: { playNextSource() },
                    canSwitchToSystem: CinemaxPrefs.systemReadable(currentURL),
                    onSystemPlayer: {
                        Haptics.select()
                        showOptions = false
                        pausedForSystem = playing
                        if playing {
                            playing = false
                            player?.pausePlayback()
                        }
                        // The system player takes the link from here, and this one
                        // waits underneath at the same second.
                        player?.refreshState()
                        let takeover = SystemTakeover(
                            id: currentURL,
                            title: currentTitle,
                            url: currentURL,
                            headers: currentHeaders,
                            videoId: currentVideoId,
                            videoLabel: currentVideoLabel,
                            item: item,
                            episodes: episodes,
                            type: type,
                            sources: pool
                        )
                        // This panel is a sheet on its way out: the player waits for
                        // it rather than losing the presentation to it.
                        // This panel is a sheet on its way out: the player waits
                        // for it rather than losing the presentation to it. The
                        // wait is a task, so leaving the screen cancels it.
                        Task {
                            try? await Task.sleep(nanoseconds: 450_000_000)
                            systemTakeover = takeover
                        }
                    },
                    onAddonSubtitle: { choice in
                        applySubtitleLink(choice.url)
                    },
                    onInstallSubtitleAddon: { addSubtitleAddon() },
                    onDownload: {
                        startDownload()
                    },
                    onCopyLink: {
                        Haptics.select()
                        UIPasteboard.general.string = currentURL
                    },
                    onMarkWatched: {
                        Haptics.tap()
                        if let item {
                            let minutes: Int64 = 100 * 60 * 1000
                            CinemaAPI.shared.saveProgress(
                                item: item,
                                positionMs: minutes,
                                durationMs: minutes,
                                videoId: currentVideoId,
                                videoLabel: currentVideoLabel
                            )
                            Task { await LibraryModel.shared.load() }
                        }
                        resumeHint = "عُلم كمكتمل"
                        showOptions = false
                    }
                )
                .presentationDetents([.medium, .large])
                }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $playerSheet) { value in
            switch value {
            case .episodes:
                PlayerEpisodeSheet(
                    episodes: episodes,
                    currentVideoId: currentVideoId,
                    watchedLabels: watchedEpisodeLabels,
                    onPick: { episode in
                        playerSheet = nil
                        play(episode: episode)
                    },
                    onClose: { playerSheet = nil }
                )
                .presentationDetents([.medium, .large])
            case .chapters:
                PlayerChaptersSheet(
                    chapters: chapters,
                    currentSeconds: position,
                    onPick: { chapter in
                        playerSheet = nil
                        position = chapter.seconds
                        player?.seekTo(chapter.timeMs)
                    },
                    onClose: { playerSheet = nil }
                )
                .presentationDetents([.medium, .large])
            }
        }
        .alert("تعذّر جلب مصدر لهذه الحلقة", isPresented: $episodeError) {
            Button("حسنًا", role: .cancel) {}
        }
        .alert("رابط الترجمة غير صالح", isPresented: $subtitleError) {
            Button("حسنًا", role: .cancel) {}
        } message: {
            Text("الصق رابطًا كاملًا يبدأ بـ https و ينتهي بملف .srt أو .vtt")
        }
        .alert("تشخيص المشغل", isPresented: Binding(
            get: { diagnosticsText != nil },
            set: { if !$0 { diagnosticsText = nil } }
        )) {
            Button("نسخ") {
                UIPasteboard.general.string = diagnosticsText ?? ""
                diagnosticsText = nil
            }
            Button("إغلاق", role: .cancel) { diagnosticsText = nil }
        } message: {
            Text(diagnosticsText ?? "")
        }
        .fullScreenCover(item: $systemTakeover, onDismiss: {
            systemTakeover = nil
            // libmpv was the black screen itself, so going back to it would show
            // the same black page: the screen closes and the film stays watched.
            if libmpvUnusable {
                dismiss()
                return
            }
            // Only a film that was still running goes on; a finished one or a
            // deliberate pause stays where it is.
            if pausedForSystem {
                pausedForSystem = false
                if duration > 0, position < duration - 2 {
                    playing = true
                    player?.playPlayback()
                }
            }
        }) { takeover in
            SystemPlayerScreen(
                title: takeover.title,
                url: takeover.url,
                headers: takeover.headers,
                item: takeover.item,
                videoId: takeover.videoId,
                videoLabel: takeover.videoLabel,
                episodes: takeover.episodes,
                type: takeover.type,
                sources: takeover.sources
            )
        }
        .task {
            // The task runs again when the app comes back from the background,
            // and starting again reopened the film from its resume point; the
            // screen starts once.
            guard !started else { return }
            started = true
            UIApplication.shared.isIdleTimerDisabled = true
            try? AVAudioSession.sharedInstance().setActive(true)
            OrientationManager.shared.setPlayerRotation(CinemaxPrefs.allowRotation)
            if sources.isEmpty {
                currentURL = url
                currentHeaders = headers
            } else {
                pool = sources
                poolIndex = sources.firstIndex { $0.url == url } ?? 0
                currentURL = sources[poolIndex].url
                currentHeaders = sources[poolIndex].headers ?? headers
            }
            currentTitle = title
            currentVideoId = videoId
            currentVideoLabel = videoLabel
            speed = rememberedSpeed(for: videoId ?? item?.id) ?? CinemaxPrefs.defaultSpeed
            savedBrightness = screenBrightness
            brightness = savedBrightness
            if let item, CinemaxPrefs.autoResume {
                // The picture opens at once: waiting for the resume point held
                // the whole screen black whenever the library was slow to answer.
                let point = await ResumePoint.first(
                    id: item.id,
                    videoId: videoId,
                    seconds: 0.8
                )
                if point > 30_000 {
                    startMs = point
                    resumeHint = "استؤنف من \(clock(Double(point) / 1000))"
                }
            }
            ready = true
            startTicker()
            applyRememberedSpeed()
        }
        .task(id: currentVideoId) {
            // Warms the next episode's links so the roll-over is instant.
            guard let next = upNext else { return }
            _ = try? await CinemaAPI.shared.streamsReport(for: next.id, type: type)
        }
        .onDisappear {
            ticker?.invalidate()
            saveProgress()
            applyBrightness(savedBrightness)
            UIApplication.shared.isIdleTimerDisabled = false
            OrientationManager.shared.setPlayerRotation(false)
            try? AVAudioSession.sharedInstance().setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
        }
        .onChange(of: duration) { _, value in
            // The track list is only reliable once the file is demuxed.
            if value > 0 {
                if subtitleTracks.isEmpty, audioTracks.isEmpty { loadTracks() }
                if speed != 1 { player?.setSpeed(speed) }
                // The subtitle addons are asked once per file, so a film with
                // no Arabic track still gets one without opening any panel.
                if !subtitlesRequested {
                    subtitlesRequested = true
                    loadAddonSubtitles()
                }
                // The intro and the credits are asked for once the length is
                // known, because the answer depends on the release cut.
                if !segmentsRequested {
                    segmentsRequested = true
                    Task { await loadIntroSegments() }
                }
            }
        }
        .task(id: "\(controlsVisible)-\(playing)") {
            // The controls step aside after a few quiet seconds while playing.
            // The id carries `playing` as well, so controls that are up when
            // the film starts are re-armed instead of staying forever.
            guard controlsVisible, CinemaxPrefs.autoHideControls else { return }
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled, playing, !showOptions, playerSheet == nil else { return }
            withAnimation(.easeInOut(duration: 0.2)) { controlsVisible = false }
        }
    }

    /// Whether the viewer asked the end credits to be skipped as well.
    private var skipCredits: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.autoSkipCredits") as? Bool) ?? false
    }

    /// Where this episode sits in its series, read from the id the player holds:
    /// both an addon id ("tt1:1:2") and a TMDB row ("tmdb:1:series:1:2") end
    /// with the season and the episode.
    private var seasonEpisode: (season: Int, episode: Int)? {
        guard let id = currentVideoId else { return nil }
        let parts = id.split(separator: ":")
        guard parts.count >= 3,
              let season = Int(parts[parts.count - 2]),
              let number = Int(parts[parts.count - 1]) else { return nil }
        return (season, number)
    }

    /// Asks TheIntroDB once per file, and only once the length is known: it is
    /// what makes the answer name the release cut that is actually playing.
    private func loadIntroSegments() async {
        var waited = 0.0
        while duration <= 60, waited < 3 {
            try? await Task.sleep(nanoseconds: 500_000_000)
            waited += 0.5
            if Task.isCancelled { return }
        }
        guard duration > 60, let id = currentVideoId else { return }
        let kind = item?.type == "series" ? "series" : "movie"
        let position = seasonEpisode
        let payload = await CinemaAPI.shared.segments(
            itemId: id,
            type: kind,
            season: position?.season ?? 0,
            episode: position?.episode ?? 0,
            durationMs: Int64(duration * 1000)
        )
        if let intro = payload.intro.first(where: { $0.endMs != nil }) {
            if let end = intro.endMs, end > 0 {
                introWindow = (max(0, intro.startMs ?? 0), end)
            }
        }
        if let credits = payload.credits.first(where: { $0.startMs != nil }) {
            if let start = credits.startMs, start < duration {
                creditsWindow = (start, min(credits.endMs ?? duration, duration))
            }
        }
    }

    private func loadTracks() {
        guard let player else { return }
        let decoder = JSONDecoder()
        subtitleTracks = (try? decoder.decode(
            [TrackInfo].self,
            from: Data(player.embeddedSubtitleTracksJson().utf8)
        )) ?? []
        audioTracks = (try? decoder.decode(
            [TrackInfo].self,
            from: Data(player.embeddedAudioTracksJson().utf8)
        )) ?? []
        // The file's own chapters, which arrive with the track list: a file
        // without any simply leaves the timeline without marks.
        chapters = (try? decoder.decode(
            [PlayerChapter].self,
            from: Data(player.chaptersJson().utf8)
        )) ?? []
        applySubtitlePreferences()
    }

    /// Applies the subtitle language and size the viewer picked in settings.
    private func applySubtitlePreferences() {
        guard let player else { return }
        let defaults = UserDefaults.standard
        let language = defaults.string(forKey: "cinemax.subtitleLang") ?? "ar"
        let size = defaults.string(forKey: "cinemax.subtitleSize") ?? "medium"
        let auto = (defaults.object(forKey: "cinemax.subtitleAuto") as? Bool) ?? true

        let fontSize = subtitleFontPoints(size)
        player.setSubtitleFontSize(fontSize)
        // The colour comes from the same place as the size, so a film opened in
        // the classic screen looks the way the panel says it should.
        let color = defaults.string(forKey: "cinemax.subColor") ?? SubtitlePalette.fallback
        player.setSubtitleColor(SubtitlePalette.libmpvValue(color))

        guard auto, language != "off", !subtitlesOff else { return }
        guard let match = subtitleTracks.first(where: {
            $0.language.lowercased().hasPrefix(language)
        }) else { return }
        player.setSubtitleTrack(match.id, ordinal: Int32(match.index))
    }

    /// Writes the stop position back, so "أكمل المشاهدة" and resume stay accurate
    /// even when playback happened in this interface rather than the classic one.
    private func saveProgress() {
        guard let item, duration > 5 else { return }
        CinemaAPI.shared.saveProgress(
            item: item,
            positionMs: Int64(position * 1000),
            durationMs: Int64(duration * 1000),
            videoId: currentVideoId,
            videoLabel: currentVideoLabel
        )
    }

    /// Rolls into the next episode: asks the addons for its best link and rebuilds
    /// the surface with it. Returns false when there is nothing after this one.
    @discardableResult
    private func playNext() -> Bool {
        guard let next = upNext else { return false }
        return play(episode: next, closeOnFailure: true)
    }

    /// Switches to any episode of this series, whether the viewer picked it from
    /// the list or the player rolled on by itself.
    @discardableResult
    private func play(episode next: CinemaItem, closeOnFailure: Bool = false) -> Bool {
        saveProgress()
        switching = true
        ticker?.invalidate()
        Task {
            let streams = (try? await CinemaAPI.shared.streams(for: next.id, type: type)) ?? []
            // A link that belongs to another app cannot play here, so the roll
            // opens the first link this player can read instead of whatever the
            // addons answered with first.
            guard let best = streams.first(where: { $0.isPlayable }) else {
                switching = false
                if closeOnFailure { dismiss() } else { episodeError = true }
                return
            }
            position = 0
            duration = 0
            startMs = 0
            upNextCountdown = nil
            autoplayCancelled = false
            healthRecorded = false
            currentVideoId = next.id
            currentVideoLabel = next.name
            currentTitle = next.name
            currentURL = best.url
            currentHeaders = best.headers ?? [:]
            ready = true
            switching = false
            player = nil
            // The next episode is another file with its own tracks, so the
            // subtitle choice and the panel's volume are applied to it again.
            subtitleTracks = []
            audioTracks = []
            chapters = []
            bufferedMs = 0
            scrubValue = 0
            subtitlesRequested = false
            appliedInitial = false
            triedSystemEngine = false
            libmpvUnusable = false
            // The next episode has its own subtitle: the one chosen for the
            // episode before stayed named in the panel while nothing was loaded.
            externalSubtitle = nil
            startTicker()
            applyRememberedSpeed()
        }
        return true
    }

    /// The small action chips that float above the timeline.
    private func chip(_ title: String, system: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: system)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.42), in: Capsule())
        }
        .buttonStyle(CinemaPressStyle())
        .transition(.opacity)
    }

    private var screenBrightness: Double {
        Double(CinemaWindow.screen?.brightness ?? 0.6)
    }

    /// Dims the whole screen for a dark room, and puts it back when the player closes.
    private func applyBrightness(_ value: Double) {
        CinemaWindow.screen?.brightness = CGFloat(value)
    }

    private func startTicker() {
        ticker?.invalidate()
        // The clock for the first frame starts when the source is handed to the
        // player, so the number written to its record is the real wait.
        loadStartedAt = Date()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            Task { @MainActor in
                tickSleepTimer()
                guard let player else { return }
                player.refreshState()
                // A link that never produced a duration is the one case worth
                // reporting: the next source is tried on its own a couple of times
                // first, then the viewer gets the error and the choice.
                if player.durationMs == 0, player.errorMessage.isEmpty {
                    // A source that says nothing at all still has to be stopped:
                    // twenty seconds without a duration means it is not coming.
                    loadTicks += 1
                    if loadTicks > 40, playerError == nil {
                        playerError = "لم يبدأ هذا المصدر بالبث خلال ٢٠ ثانية"
                    }
                } else {
                    loadTicks = 0
                }
                if player.durationMs == 0, !player.errorMessage.isEmpty {
                    if pool.count > 1, autoTries < min(pool.count - 1, 3) {
                        autoTries += 1
                        playNextSource()
                        return
                    }
                    playerError = player.errorMessage
                }
                if !scrubbing {
                    position = Double(player.positionMs) / 1000
                }
                bufferedMs = player.cacheMs
                // The place the viewer reached is written every half minute while
                // the film plays, so a call, a crash or the app being closed never
                // loses it: before this it was only written on the way out.
                saveTicks += 1
                if saveTicks >= 60 {
                    saveTicks = 0
                    saveProgress()
                }
                if !appliedInitial {
                    // The panel's choices come back the way they were left.
                    player.setVolumeLevel(volume)
                    player.setVideoAspect(aspect)
                    player.setVideoZoom(zoom)
                    player.setSubtitlePosition(subtitlePosition)
                    player.setSubtitleColor(SubtitlePalette.libmpvValue(subtitleColor))
                    player.setSubtitleBackdrop(subtitleBackdrop)
                    player.setAudioDelay(audioDelay)
                    player.setExternalAudio(externalAudio)
                    player.setPicture(
                        brightness: pictureBrightness,
                        contrast: pictureContrast,
                        saturation: pictureSaturation
                    )
                    // A downloaded film keeps its subtitle beside it, named after
                    // it: the text opens with the film, offline, with no panel.
                    if let local = Self.siblingSubtitle(for: currentURL) {
                        player.setSubtitle(local)
                        externalSubtitle = local
                    }
                    appliedInitial = true
                }
                buffering = player.buffering
                noPicture = player.noPicture
                // A file that demuxes and plays sound but draws nothing is the
                // one black screen a source swap cannot cure: switching to the
                // next link loses a film that was already open. The same link is
                // handed to the system player once instead, which renders it
                // through AVPlayer and its own video output.
                if !triedSystemEngine,
                   player.videoOutputMissing,
                   duration > 5,
                   playerError == nil,
                   CinemaxPrefs.systemReadable(currentURL) {
                    triedSystemEngine = true
                    EventLog.shared.add(
                        "player",
                        "لا صورة من libmpv · نحوّل إلى مشغل النظام"
                    )
                    switchToSystemEngine()
                    return
                }
                // A source that keeps starving is swapped for the next one instead
                // of leaving the viewer watching a spinner.
                if buffering, duration > 1, pool.count > 1, !scrubbing {
                    bufferTicks += 1
                    if bufferTicks > 24, autoTries < 3 {
                        autoTries += 1
                        bufferTicks = 0
                        playNextSource()
                        return
                    }
                } else {
                    bufferTicks = 0
                }
                duration = max(1, Double(player.durationMs) / 1000)
                // The link's own record is written once, when its picture
                // opened or when it was given up on: the next list prefers a
                // link that really played and drops one that just failed.
                if !healthRecorded {
                    if duration > 1 {
                        healthRecorded = true
                        // How long this link took to its first frame, so the
                        // list ranks by what actually happened on this device.
                        let firstFrame = Int64(Date().timeIntervalSince(loadStartedAt) * 1000)
                        // A link that demuxed but never drew is not a link that
                        // played: recording it as a success kept the source
                        // that gives a black picture at the top of the list.
                        CinemaAPI.shared.recordSourceResult(
                            url: currentURL,
                            played: !player.videoOutputMissing,
                            firstFrameMs: max(0, firstFrame)
                        )
                    } else if playerError != nil {
                        healthRecorded = true
                        CinemaAPI.shared.recordSourceResult(url: currentURL, played: false)
                    }
                }
                // The real intro TheIntroDB knows replaces a blind guess that
                // jumped ahead 25–85 s on every file, whatever it held.
                if autoSkipIntro, !didAutoSkipIntro, let intro = introWindow,
                   position >= max(0, intro.start - 2), position < intro.end - 2 {
                    didAutoSkipIntro = true
                    position = intro.end
                    player.seekTo(Int64(intro.end * 1000))
                }
                // The end credits are read from the same answer: the file ends
                // there, so the next episode starts instead of the credits.
                if skipCredits, !didSkipCredits, let credits = creditsWindow,
                   position >= max(0, credits.start - 2), position < credits.end - 2 {
                    didSkipCredits = true
                    position = credits.end
                    player.seekTo(Int64(credits.end * 1000))
                }
                if player.ended {
                    saveProgress()
                    if autoplayNext, !autoplayCancelled, playNext() { return }
                    dismiss()
                }
                // The next episode is offered before this one ends, with a count
                // the viewer can stop: a roll-over that happens while they are
                // still watching must ask, never take the picture.
                if upNext != nil, duration > 60, position > duration - 32, !autoplayCancelled {
                    upNextCountdown = min(20, max(0, Int((duration - position).rounded())))
                } else if upNextCountdown != nil {
                    upNextCountdown = nil
                }
            }
        }
    }

    /// Starts the download of the link on screen. The subtitle in use travels with
    /// the film, so the file on the device plays with its Arabic text offline, and
    /// a refused link says so instead of closing the panel as if it were saved.
    private func startDownload() {
        Haptics.tap()
        DownloadManager.shared.start(
            title: (item?.name ?? title) + " — " + currentURL.suffix(6),
            urlString: currentURL,
            headers: currentHeaders,
            subtitleUrl: externalSubtitle ?? addonSubtitles.first?.url
        )
        shotNote = DownloadManager.shared.refusal?.isEmpty == false
            ? DownloadManager.shared.refusal
            : "أُضيف إلى التنزيل"
        showOptions = false
    }

    private var currentSourceLabel: String? {
        guard pool.indices.contains(poolIndex) else { return sourceNote }
        let choice = pool[poolIndex]
        let parts = [choice.addon, choice.quality].compactMap { $0 }
        return parts.isEmpty ? sourceNote : parts.joined(separator: " · ")
    }

    /// Asks the installed subtitle addons for this exact video, and takes the
    /// first Arabic one by itself when the file carries none: an Arabic-first
    /// app should not open a film silent while a subtitle is a tap away.
    /// The free subtitle addon, the same one the app's own source list offers:
    /// installed from the player so a phone with no subtitle addon still has
    /// options instead of an empty «الترجمة» section.
    private static let freeSubtitleAddonURL = "https://opensubtitles-v3.strem.io/manifest.json"

    /// Installs the free subtitle addon from inside the player and asks it again
    /// for this file, with every failure said out loud in the same section.
    private func addSubtitleAddon() {
        guard !installingSubtitleAddon else { return }
        installingSubtitleAddon = true
        subtitleNotice = nil
        Task {
            do {
                let name = try await CinemaAPI.shared.installAddon(Self.freeSubtitleAddonURL)
                subtitleNotice = "أُضيفت \(name)، وتُجلب ترجماتها الآن."
                loadingSubtitles = false
                loadAddonSubtitles()
            } catch {
                subtitleNotice = "تعذر إضافة إضافة الترجمة: " + error.localizedDescription
            }
            installingSubtitleAddon = false
        }
    }

    private func loadAddonSubtitles() {
        // A file on the device has no addon behind it: asking the subtitle
        // servers about a file path only costs a round trip and answers nothing.
        guard !currentURL.hasPrefix("file:") else { return }
        guard let id = currentVideoId ?? item?.id else { return }
        loadingSubtitles = true
        let kind = type
        Task {
            let found = await CinemaAPI.shared.subtitles(itemId: id, type: kind)
            addonSubtitles = found
            loadingSubtitles = false
            // An empty answer is not the same as no addon: the panel says which
            // one happened, so the viewer knows what to do next. A message the
            // install button just wrote stays until the answer is not empty.
            if found.isEmpty {
                if subtitleNotice == nil {
                    subtitleNotice = "لا توجد ترجمة لهذا الملف من إضافاتك بعد."
                }
            } else {
                subtitleNotice = nil
            }
            autoPickArabicSubtitle(found)
        }
    }

    /// Picks an Arabic subtitle from the addons when nothing else is on screen:
    /// the preferred language is Arabic, the file has no Arabic track, and the
    /// viewer has neither switched subtitles off nor loaded one already.
    private func autoPickArabicSubtitle(_ found: [SubtitleChoice]) {
        let defaults = UserDefaults.standard
        let language = defaults.string(forKey: "cinemax.subtitleLang") ?? "ar"
        let auto = (defaults.object(forKey: "cinemax.subtitleAuto") as? Bool) ?? true
        guard auto, !subtitlesOff, externalSubtitle == nil else { return }
        guard language.hasPrefix("ar") else { return }
        guard !subtitleTracks.contains(where: { $0.language.lowercased().hasPrefix("ar") }) else { return }
        guard let arabic = found.first(where: { $0.lang.lowercased().hasPrefix("ar") }) else { return }
        player?.setSubtitle(arabic.url)
        externalSubtitle = arabic.label.isEmpty ? arabic.url : arabic.label
        resumeHint = "ترجمة عربية من \(arabic.addon)"
        EventLog.shared.add("subtitle", "ترجمة عربية تلقائية من \(arabic.addon)")
    }

    /// Rebuilds the surface for the same link, for a stream that stalled on open.
    private func retryPlayback() {
        playerError = nil
        autoTries = 0
        loadTicks = 0
        // A fresh attempt gets its own chance in the other engine as well.
        triedSystemEngine = false
        libmpvUnusable = false
        playToken += 1
        Haptics.tap()
    }

    /// Steps to the next source in the same list, the quickest cure for a dead link.
    private func playNextSource() {
        guard pool.count > 1 else { return }
        saveProgress()
        poolIndex = (poolIndex + 1) % pool.count
        playerError = nil
        autoTries = 0
        loadTicks = 0
        didAutoSkipIntro = false
        didSkipCredits = false
        segmentsRequested = false
        introWindow = nil
        creditsWindow = nil
        // The new file has tracks of its own, and the surface behind it is a new
        // player: the subtitle choice, the volume and the picture's shape are
        // applied to it again instead of being carried over from the dead link.
        subtitleTracks = []
        audioTracks = []
        // The marks and the buffer belong to the file that is leaving, so the
        // next one starts with an empty timeline instead of the old chapters.
        chapters = []
        bufferedMs = 0
        scrubValue = 0
        subtitlesRequested = false
        appliedInitial = false
        triedSystemEngine = false
        libmpvUnusable = false
        // The subtitle picked for the dead link belonged to its timing: keeping
        // it named one the new file never loads.
        externalSubtitle = nil
        // The new link opens where the dead one stopped, a second before it, so a
        // swap in the middle of a film never sends the viewer back to the start.
        startMs = position > 5 ? Int64((position - 1) * 1000) : 0
        position = 0
        duration = 0
        upNextCountdown = nil
        autoplayCancelled = false
        healthRecorded = false
        currentURL = pool[poolIndex].url
        currentHeaders = pool[poolIndex].headers ?? [:]
        playToken += 1
        ticker?.invalidate()
        startTicker()
        Haptics.tap()
    }

    /// Hands the playing link to the system player without losing the film:
    /// libmpv is paused underneath so it keeps its place, and the cover opens
    /// over it. It exists for the link that demuxes but never draws.
    private func switchToSystemEngine() {
        libmpvUnusable = true
        pausedForSystem = false
        playing = false
        player?.pausePlayback()
        let takeover = SystemTakeover(
            id: currentURL,
            title: currentTitle,
            url: currentURL,
            headers: currentHeaders,
            videoId: currentVideoId,
            videoLabel: currentVideoLabel,
            item: item,
            episodes: episodes,
            type: type,
            sources: pool
        )
        // The takeover opens one presentation later than the panel that asked for
        // it; a task carries the wait so leaving the film cancels it.
        Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            systemTakeover = takeover
        }
    }

    /// Loads a subtitle the viewer found elsewhere. libmpv fetches http links itself,
    /// so nothing has to sit in memory first.
    private func applySubtitleLink(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            player?.setSubtitle(nil)
            externalSubtitle = nil
            Haptics.select()
            return
        }
        guard let url = URL(string: text), url.scheme != nil else {
            subtitleError = true
            return
        }
        player?.setSubtitle(text)
        externalSubtitle = url.lastPathComponent.isEmpty ? text : url.lastPathComponent
        Haptics.select()
        showOptions = false
    }

    /// Counts the sleep timer down and stops playback the moment it runs out, so
    /// the viewer can doze off without the episode rolling on all night.
    private func tickSleepTimer() {
        guard let deadline = sleepDeadline else { return }
        let left = deadline.timeIntervalSinceNow
        guard left > 0 else {
            sleepDeadline = nil
            sleepMinutes = nil
            sleepRemaining = 0
            playing = false
            player?.pausePlayback()
            Haptics.tap()
            return
        }
        sleepRemaining = Int(left.rounded(.up))
    }

    private func seek(by seconds: Double) {
        guard duration > 0 else { return }
        position = min(max(0, position + seconds), max(0, duration - 0.5))
        player?.seekTo(Int64(position * 1000))
    }

    /// One formatter for the whole screen: building a new one on every pass cost
    /// more than the label it printed, and the label is redrawn twice a second.
    private static let wallClock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    /// The wall clock time this file will end at, shown beside the remaining time.
    private var finishClock: String {
        guard duration > 0 else { return "--:--" }
        let end = Date().addingTimeInterval(max(0, duration - position))
        return Self.wallClock.string(from: end)
    }

    private func clock(_ seconds: Double) -> String {
        CinemaClock.text(seconds)
    }
}

/// Picture in Picture for the system player. Apple's own control bar is turned
/// off, so the button that starts it belongs to the app, and it is built from an
/// invisible layer of the very same player: that is what gives the promised PiP
/// back without bringing back the bar that covered the title.
@MainActor
final class CinemaxPictureInPicture: NSObject, @preconcurrency AVPictureInPictureControllerDelegate {
    static let shared = CinemaxPictureInPicture()

    private var controller: AVPictureInPictureController?
    private var layer: AVPlayerLayer?
    /// The view the layer lives in. It is kept so the next job removes it: each
    /// episode used to add another invisible view to the window and keep its PiP
    /// controller alive, which is a leak for every episode watched.
    private var holder: UIView?

    var isPossible: Bool { controller?.isPictureInPicturePossible ?? false }

    /// Attaches a layer of this player to the tree, which is what PiP draws from.
    func attach(_ player: AVPlayer) {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        detach()
        let layer = AVPlayerLayer(player: player)
        layer.frame = CGRect(x: 0, y: 0, width: 2, height: 2)
        layer.opacity = 0
        self.layer = layer
        let pip = AVPictureInPictureController(playerLayer: layer)
        pip?.delegate = self
        pip?.canStartPictureInPictureAutomaticallyFromInline = true
        controller = pip
        let host = Self.host(layer)
        holder = host
        // The layer lives in the key window, far from the controls but in a view
        // that is on screen, since PiP ignores a layer outside a window.
        keyWindow()?.addSubview(host)
    }

    /// Drops the previous job's layer, controller and view: the player it drew
    /// from is gone, and keeping them leaks a view and a controller per episode.
    private func detach() {
        controller?.stopPictureInPicture()
        controller?.delegate = nil
        controller = nil
        layer?.player = nil
        layer?.removeFromSuperlayer()
        layer = nil
        holder?.removeFromSuperview()
        holder = nil
    }

    private func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }?
            .keyWindow
    }

    /// Puts the layer into a view so it is a visible part of the window.
    private static func host(_ layer: AVPlayerLayer) -> UIView {
        let holder = UIView(frame: CGRect(x: 0, y: 0, width: 2, height: 2))
        holder.isUserInteractionEnabled = false
        holder.addSubview(layerView(layer))
        return holder
    }

    private static func layerView(_ layer: AVPlayerLayer) -> UIView {
        let view = UIView(frame: layer.frame)
        view.layer.addSublayer(layer)
        return view
    }

    /// Lets go of the hidden layer, its view and the player it kept alive when
    /// the screen closes: a layer left in the window held the film's buffers,
    /// and its sound, for the rest of the session.
    func finish() {
        detach()
    }

    /// Starts PiP, only when the viewer asked for it and it is possible now.
    func start() {        guard let controller, controller.isPictureInPicturePossible else { return }
        controller.startPictureInPicture()
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void
    ) {
        // The player is still on screen underneath, so the restore finishes at
        // once instead of leaving the system animation waiting.
        completionHandler(true)
    }
}

/// A link handed from the libmpv player to the system player, so Picture in
/// Picture and AirPlay work without leaving the film behind.
struct SystemTakeover: Identifiable {
    let id: String
    let title: String
    let url: String
    let headers: [String: String]
    let videoId: String?
    let videoLabel: String?
    let item: CinemaItem?
    let episodes: [CinemaItem]
    let type: String
    /// The whole source list, so the system player replaces a dead link instead
    /// of giving up on the film when the first host fails.
    let sources: [StreamChoice]
}

/// The system player: AVPlayer with Apple's own controls, AirPlay and Picture in
/// Picture. It plays HLS and MP4 natively and leaves odd containers to libmpv.
struct SystemPlayerScreen: View {
    let title: String
    let url: String
    var headers: [String: String] = [:]
    var item: CinemaItem? = nil
    var videoId: String? = nil
    var videoLabel: String? = nil
    /// The whole episode list, so the player rolls into the next one by itself
    /// instead of stopping and leaving the viewer to find it.
    var episodes: [CinemaItem] = []
    var type: String = "series"
    /// Every link the detail page found, so a dead host is replaced here instead
    /// of the film stopping on the first failure.
    var sources: [StreamChoice] = []

    @Environment(\.dismiss) private var dismiss
    @State private var player = AVPlayer()
    @State private var startMs: Int64 = 0
    @State private var ready = false
    @State private var position: Double = 0
    @State private var duration: Double = 0
    @State private var errorText: String?
    @State private var ticker: Timer?
    @State private var finished = false
    /// What is really on screen now: a roll-over replaces it without closing.
    @State private var stageTitle = ""
    @State private var stageURL = ""
    @State private var stageHeaders: [String: String] = [:]
    @State private var stageVideoId: String?
    @State private var stageVideoLabel: String?
    @State private var switching = false
    /// True once this screen has started, so a return from the background never
    /// starts the film again.
    @State private var started = false
    @State private var nextNote: String?
    /// The links already tried, so a failure never sends the player back to the
    /// host that just died.
    @State private var attempts: Set<String> = []
    /// The links of the episode on screen, replaced on every roll-over so a
    /// failure never falls back to a source of another episode.
    @State private var pool: [StreamChoice] = []
    @State private var showOptions = false
    @State private var speed = 1.0
    /// Counts the half seconds between two resume points written while playing.
    @State private var saveTicks = 0
    /// Counts the half seconds a link has gone without a duration, so a source
    /// that never opens is swapped instead of leaving a black screen.
    @State private var stalledTicks = 0
    @State private var sleepMinutes: Int?
    @State private var sleepDeadline: Date?
    @State private var sleepRemaining = 0
    /// One sheet for the episode list and the card: two `.sheet` modifiers on the
    /// same screen compete for the presentation, and one never appears.
    @State private var sheet: SystemSheet?
    /// Whether the film is running, for the transport's own button, which is what
    /// the screen has now that Apple's control bar is turned off.
    @State private var isPlaying = false
    /// True while the viewer drags the timeline, so the poller leaves it alone.
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0
    /// What the item has already downloaded, so the timeline shows the buffer.
    @State private var bufferedMs: Int64 = 0
    /// True once this link's own record has been written for the screen open.
    @State private var healthRecorded = false
    /// The tools step aside by themselves, the way they do in the libmpv player.
    @State private var controlsVisible = true
    /// Whether the right-hand time reads what is left or what is whole.
    @State private var showRemaining = false

    private enum SystemSheet: Identifiable {
        case episodes
        case card(ShareImage)

        var id: String {
            switch self {
            case .episodes: return "episodes"
            case .card(let entry): return "card:" + entry.id.uuidString
            }
        }
    }

    /// Jumps along the film, clamped to what it actually holds.
    private func jump(by seconds: Double) {
        var goal = max(0, position + seconds)
        if duration > 1 { goal = min(goal, duration) }
        position = goal
        player.seek(to: CMTime(value: CMTimeValue(goal * 1000), timescale: 1000))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if ready {
                SystemPlayerSurface(player: player)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                    .clipped()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            controlsVisible.toggle()
                            if !controlsVisible { showOptions = false }
                        }
                    }
                    // A double tap on either side jumps the same way the libmpv
                    // player does, which this screen was missing: the gesture a
                    // viewer already knows did nothing here.
                    .highPriorityGesture(
                        SpatialTapGesture(count: 2)
                            .onEnded { value in
                                let width = max(1, CinemaWindow.width)
                                let step = Double(CinemaxPrefs.seekSeconds) * 2
                                if value.location.x < width * 0.33 {
                                    Haptics.tap()
                                    jump(by: -step)
                                } else if value.location.x > width * 0.67 {
                                    Haptics.tap()
                                    jump(by: step)
                                }
                            }
                    )
            } else {
                ProgressView().tint(CinemaTheme.accent)
            }
            // The picture steps back while the tools are up, so a white glyph
            // stays readable over a bright scene.
            Color.black
                .opacity(controlsVisible ? 0.3 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.25), value: controlsVisible)
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [.black.opacity(0.72), .black.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 170)
                .allowsHitTesting(false)
                Spacer(minLength: 0)
                LinearGradient(
                    colors: [.black.opacity(0), .black.opacity(0.88)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 250)
                .allowsHitTesting(false)
            }
            .ignoresSafeArea()
            .opacity(controlsVisible ? 1 : 0)

            VStack {
                HStack(spacing: 12) {
                    PlayerTopButton(system: "xmark") { dismiss() }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(stageTitle.isEmpty ? title : stageTitle)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(attempts.isEmpty
                             ? "مشغل النظام · الصورة داخل الصورة و AirPlay"
                             : "مشغل النظام · المحاولة \(attempts.count)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 10)
                }
                .padding(.horizontal, PlayerInsets.horizontal)
                .padding(.top, 4)
                .opacity(controlsVisible ? 1 : 0)
                .allowsHitTesting(controlsVisible)
                .animation(.easeInOut(duration: 0.22), value: controlsVisible)
                Spacer()
                if let nextNote {
                    Text(nextNote)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.42), in: Capsule())
                        .padding(.bottom, 176)
                }
                if let errorText {
                    VStack(spacing: 10) {
                        Text("تعذّر تشغيل هذا المصدر في مشغل النظام")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                        Text(errorText)
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                        Text("بدّل إلى مشغل libmpv من الإعدادات ← التشغيل.")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                        HStack(spacing: 10) {
                            Button("أعد المحاولة") {
                                Haptics.tap()
                                attempts.removeAll()
                                start(
                                    title: stageTitle,
                                    url: stageURL,
                                    headers: stageHeaders,
                                    videoId: stageVideoId,
                                    videoLabel: stageVideoLabel,
                                    startAt: 0
                                )
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(CinemaTheme.accent, in: Capsule())
                            .buttonStyle(.plain)
                            Button("إغلاق") { dismiss() }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(CinemaTheme.muted)
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.bottom, 40)
                }
            }
            // The old row that used to sit here is drawn by the deck below.
            // The same deck the libmpv player wears, so both engines read as
            // one app: the top edge is the way out and the title, everything a
            // viewer taps lives here and nowhere else.
            if errorText == nil {
                PlayerDeck(
                    position: position,
                    duration: max(1, duration),
                    buffered: Double(bufferedMs) / 1000,
                    scrubbing: scrubbing,
                    scrubValue: scrubValue,
                    note: nextNote,
                    showsRemaining: showRemaining,
                    playing: isPlaying,
                    speed: speed,
                    hasEpisodes: !episodes.isEmpty,
                    onPictureInPicture: AVPictureInPictureController.isPictureInPictureSupported()
                        ? { CinemaxPictureInPicture.shared.start() }
                        : nil,
                    onSeek: { target in
                        position = target
                        player.seek(
                            to: CMTime(value: CMTimeValue(target * 1000), timescale: 1000)
                        )
                    },
                    onScrubChange: { editing in
                        scrubbing = editing
                        if !editing {
                            Task {
                                try? await Task.sleep(nanoseconds: 700_000_000)
                                scrubbing = false
                            }
                        }
                    },
                    onPreview: { target in scrubValue = target },
                    onToggleRemaining: {
                        Haptics.select()
                        showRemaining.toggle()
                    },
                    onPlayPause: {
                        Haptics.tap()
                        if player.rate > 0 { player.pause() } else { player.play() }
                    },
                    onBackward: {
                        Haptics.tap()
                        jump(by: -Double(CinemaxPrefs.seekSeconds))
                    },
                    onForward: {
                        Haptics.tap()
                        jump(by: Double(CinemaxPrefs.seekSeconds))
                    },
                    onOptions: { showOptions = true },
                    onEpisodes: { sheet = .episodes }
                ) {
                    if let next = upNext {
                        Button {
                            roll(to: next)
                        } label: {
                            Label("الحلقة التالية", systemImage: "forward.end.fill")
                        }
                    }
                    Button {
                        buildCard()
                    } label: {
                        Label("بطاقة المشاركة", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        showOptions = true
                    } label: {
                        Label("خيارات المشغل", systemImage: "slider.horizontal.3")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .opacity(controlsVisible ? 1 : 0)
                .allowsHitTesting(controlsVisible)
                .animation(.easeInOut(duration: 0.22), value: controlsVisible)
            }
            if showOptions {
                SystemOptionsSheet(
                    title: stageTitle,
                    speed: speed,
                    sleepMinutes: sleepMinutes,
                    sleepRemaining: sleepRemaining,
                    canShareCard: item != nil,
                    onSpeed: { value in
                        speed = value
                        saveSpeed(value)
                        player.defaultRate = Float(value)
                        if player.rate > 0 { player.rate = Float(value) }
                        Haptics.select()
                    },
                    onSleep: { minutes in setSleep(minutes) },
                    onCard: {
                        showOptions = false
                        buildCard()
                    },
                    onClose: { showOptions = false }
                )
            }
        }
        .preferredColorScheme(.dark)
        .task(id: "\(controlsVisible)-\(isPlaying)") {
            // The tools step aside four seconds after the last interaction, so
            // the film is never covered by its own controls. The id carries the
            // playing state, so a film that starts after the screen opens arms
            // the timer instead of leaving the tools up for good.
            guard controlsVisible, CinemaxPrefs.autoHideControls else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, isPlaying, !showOptions, sheet == nil else { return }
            withAnimation(.easeInOut(duration: 0.22)) { controlsVisible = false }
        }
        .task {
            // The task runs again when the app comes back from the background,
            // and starting again reopened the film from its resume point; the
            // screen starts once.
            guard !started else { return }
            started = true
            UIApplication.shared.isIdleTimerDisabled = true
            try? AVAudioSession.sharedInstance().setActive(true)
            OrientationManager.shared.setPlayerRotation(CinemaxPrefs.allowRotation)
            var beginAt: Int64 = 0
            if let item, CinemaxPrefs.autoResume {
                beginAt = await CinemaAPI.shared.resume(itemId: item.id, videoId: videoId)
            }
            pool = sources
            start(
                title: title,
                url: url,
                headers: headers,
                videoId: videoId,
                videoLabel: videoLabel,
                startAt: beginAt
            )
        }
        .onDisappear {
            ticker?.invalidate()
            // The system player kept a hidden layer in the window for Picture
            // in Picture; left there, it held the film's player alive.
            CinemaxPictureInPicture.shared.finish()
            UIApplication.shared.isIdleTimerDisabled = false
            OrientationManager.shared.setPlayerRotation(false)
            try? AVAudioSession.sharedInstance().setActive(
                false,
                options: .notifyOthersOnDeactivation
            )
            saveProgress()
        }
        .sheet(item: $sheet) { value in
            switch value {
            case .episodes:
                PlayerEpisodeSheet(
                    episodes: episodes,
                    currentVideoId: stageVideoId,
                    watchedLabels: watchedLabels,
                    onPick: { entry in
                        sheet = nil
                        roll(to: entry)
                    },
                    onClose: { sheet = nil }
                )
                .presentationDetents([.medium, .large])
            case .card(let entry):
                ShareSheet(items: [entry.image])
            }
        }
    }

    /// A time as a viewer reads it, for the timeline in the system player.
    private func clockLabel(_ seconds: Double) -> String {
        CinemaClock.text(seconds)
    }

    /// Points the screen at one episode and plays it from the start, whether it is
    /// the first one or the one that follows it.
    private func start(
        title: String,
        url: String,
        headers: [String: String],
        videoId: String?,
        videoLabel: String?,
        startAt: Int64
    ) {
        stageTitle = title
        stageURL = url
        stageHeaders = headers
        stageVideoId = videoId
        stageVideoLabel = videoLabel
        startMs = max(0, startAt)
        finished = false
        healthRecorded = false
        errorText = nil
        duration = 0
        position = 0
        ready = false
        speed = rememberedSpeed(for: videoId ?? item?.id) ?? CinemaxPrefs.defaultSpeed
        prepare()
        startTicker()
    }

    /// The episode after the one on screen, when this title has one.
    private var upNext: CinemaItem? {
        guard let stageVideoId,
              let index = episodes.firstIndex(where: { $0.id == stageVideoId }),
              index + 1 < episodes.count else { return nil }
        return episodes[index + 1]
    }

    private var autoplayNext: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.autoplayNext") as? Bool) ?? true
    }

    /// The next link this engine can read, skipping the ones already tried so a
    /// failure never sends the player back to the host that just died.
    private var nextSource: StreamChoice? {
        let candidates = pool.filter {
            $0.isPlayable && !attempts.contains($0.url) && $0.url != stageURL
        }
        return candidates.first { CinemaxPrefs.systemReadable($0.url) }
    }

    /// Replaces a dead link with the next source, and only shows the error when
    /// nothing is left to try.
    private func tryFailover() {
        guard !switching else { return }
        attempts.insert(stageURL)
        guard let next = nextSource else {
            errorText = player.currentItem?.error?.localizedDescription ?? "فشل تحميل المصدر"
            EventLog.shared.add("player", "لا مصدر آخر يعمل لهذا العنوان")
            return
        }
        attempts.insert(next.url)
        EventLog.shared.add("player", "فشل المصدر · تجربة \(next.addon)")
        // The replacement opens where the dead link stopped instead of starting
        // the episode again, which is what makes a swap usable mid-film.
        let keep = position > 5 ? Int64((position - 1) * 1000) : 0
        start(
            title: stageTitle,
            url: next.url,
            headers: next.headers ?? [:],
            videoId: stageVideoId,
            videoLabel: stageVideoLabel,
            startAt: keep
        )
    }

    /// Episodes already watched to the end, for the list's ticks.
    private var watchedLabels: Set<String> {
        guard let item else { return [] }
        return Set(
            LibraryModel.shared.progress
                .filter { $0.item.id == item.id && $0.fraction >= 0.9 }
                .compactMap(\.episodeLabel)
        )
    }

    /// Writes the sleep timer's end, or clears it.
    private func setSleep(_ minutes: Int?) {
        Haptics.select()
        sleepMinutes = minutes
        if let minutes {
            sleepDeadline = Date().addingTimeInterval(Double(minutes) * 60)
            sleepRemaining = minutes * 60
        } else {
            sleepDeadline = nil
            sleepRemaining = 0
        }
    }

    /// The speed this title was last watched at, kept per id the way libmpv's
    /// player keeps it, so a series holds one speed across its episodes.
    private func rememberedSpeed(for id: String?) -> Double? {
        guard let id else { return nil }
        let value = UserDefaults.standard.double(forKey: "cinemax.speed." + id)
        return value > 0 ? value : nil
    }

    private func saveSpeed(_ value: Double) {
        guard let id = stageVideoId ?? item?.id else { return }
        UserDefaults.standard.set(value, forKey: "cinemax.speed." + id)
    }

    /// Draws this title as a card and hands it to the share sheet without
    /// leaving the film.
    private func buildCard() {
        guard let target = item else { return }
        Task { @MainActor in
            guard let image = await CinemaCards.title(target) else {
                nextNote = "تعذّر إنشاء البطاقة"
                return
            }
            sheet = .card(ShareImage(image: image))
            EventLog.shared.add("card", "بطاقة \(target.name)")
        }
    }

    /// Rolls into the next episode: asks the addons for a link, picks the one this
    /// engine can read, and swaps the player without closing the screen.
    private func roll(to next: CinemaItem) {
        guard !switching else { return }
        switching = true
        nextNote = "جارٍ جلب مصدر \(next.name)…"
        let list = episodes
        Task {
            let streams = await CinemaAPI.shared.freshStreams(for: next.id, type: type)
            let playable = streams.filter { $0.isPlayable }
            // The next file opens best in the engine that reads its container, and
            // the system player only takes what it plays natively.
            // The next file must be one this engine reads: a container only
            // libmpv understands would open a player that fails at once.
            let chosen = playable.first { CinemaxPrefs.systemReadable($0.url) }
            await MainActor.run {
                switching = false
                nextNote = nil
                guard let chosen else {
                    // The next episode is a container this engine cannot read: the
                    // note says so instead of opening a player that will fail.
                    nextNote = "الحلقة التالية بصيغة لا يقرأها هذا المشغل — افتحها في libmpv"
                    return
                }
                EventLog.shared.add("next", "\(next.name) · \(chosen.addon)")
                // The new episode's own links replace the old list, so a failure
                // here never falls back to a source of the episode before it.
                pool = playable
                attempts = [chosen.url]
                start(
                    title: next.name,
                    url: chosen.url,
                    headers: chosen.headers ?? [:],
                    videoId: next.id,
                    videoLabel: next.name,
                    startAt: 0
                )
                if list.count > 1 { Haptics.select() }
            }
        }
    }

    /// The colour the viewer chose for subtitles, handed to AVPlayer's own
    /// renderer. Captions packed as a picture in the file ignore it, which is
    /// the one case the system player cannot restyle; text and WebVTT obey it.
    private static func subtitleStyleRules() -> [AVTextStyleRule] {
        let id = UserDefaults.standard.string(forKey: "cinemax.subColor") ?? SubtitlePalette.fallback
        let hex = SubtitlePalette.value(id)
        let attributes: [String: Any] = [
            kCMTextMarkupAttribute_ForegroundColorARGB as String: [
                1.0,
                Double((hex >> 16) & 0xFF) / 255,
                Double((hex >> 8) & 0xFF) / 255,
                Double(hex & 0xFF) / 255
            ]
        ]
        guard let rule = AVTextStyleRule(textMarkupAttributes: attributes) else { return [] }
        return [rule]
    }

    private func prepare() {
        let link: URL
        if stageURL.hasPrefix("/") {
            link = URL(fileURLWithPath: stageURL)
        } else if let remote = URL(string: stageURL) {
            link = remote
        } else {
            errorText = "الرابط غير صالح"
            return
        }
        let asset = stageHeaders.isEmpty
            ? AVURLAsset(url: link)
            : AVURLAsset(url: link, options: ["AVURLAssetHTTPHeaderFieldsKey": stageHeaders])
        let item = AVPlayerItem(asset: asset)
        // The system player has no panel for subtitle styling, so it borrows the
        // colour the libmpv player saved: a viewer who picked yellow expects
        // yellow whichever engine opens the link.
        item.textStyleRules = Self.subtitleStyleRules()
        let fresh = AVPlayer(playerItem: item)
        fresh.allowsExternalPlayback = true
        if #available(iOS 15.0, *) {
            fresh.audiovisualBackgroundPlaybackPolicy = .continuesIfPossible
        }
        player = fresh
        // Picture in Picture draws from a layer of this very player, and Apple's
        // own bar is turned off here, so the layer is kept ready for the app's
        // button: without it the promised PiP had nothing to start from.
        CinemaxPictureInPicture.shared.attach(fresh)
        if startMs > 0 {
            fresh.seek(to: CMTime(value: startMs, timescale: 1000))
        }
        fresh.play()
        // The speed this title was last watched at follows the film here too, and
        // a paused player keeps it as its default for the next press of play.
        fresh.defaultRate = Float(speed)
        if abs(speed - 1) > 0.01 { fresh.rate = Float(speed) }
        ready = true
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            Task { @MainActor in
                guard let current = player.currentItem else { return }
                let total = current.duration.seconds
                if total.isFinite, total > 0 { duration = total }
                let now = player.currentTime().seconds
                if now.isFinite { position = now }
                // The buffer ahead is the item's own loaded ranges, so the
                // timeline says what waits while the film plays.
                if let loaded = current.loadedTimeRanges.last?.timeRangeValue {
                    let end = (loaded.start + loaded.duration).seconds
                    if end.isFinite { bufferedMs = Int64(max(0, end) * 1000) }
                }
                isPlaying = player.rate > 0
                if player.currentItem?.duration.seconds.isFinite == true { duration = player.currentItem?.duration.seconds ?? duration }
                // The link's own record is written once, when its picture
                // opened or when it was given up on: the next list prefers a
                // link that really played and drops one that just failed.
                if !healthRecorded {
                    if duration > 1 {
                        healthRecorded = true
                        CinemaAPI.shared.recordSourceResult(url: stageURL, played: true)
                    } else if errorText != nil {
                        healthRecorded = true
                        CinemaAPI.shared.recordSourceResult(url: stageURL, played: false)
                    }
                }
                // A link that never produces a duration is the black screen the
                // viewer stared at: after twenty-four seconds it is swapped for
                // the next source instead of being waited on forever.
                if duration <= 1, errorText == nil, !switching {
                    stalledTicks += 1
                    if stalledTicks >= 48 {
                        stalledTicks = 0
                        EventLog.shared.add("player", "مصدر بلا صورة · تجربة التالي")
                        tryFailover()
                    }
                } else {
                    stalledTicks = 0
                }
                // The resume point is written while the film plays as well as on
                // the way out, so a call or a crash mid-episode keeps the place.
                saveTicks += 1
                if saveTicks >= 60 {
                    saveTicks = 0
                    saveProgress()
                }
                if current.status == .failed, errorText == nil {
                    // A host that died is not the end of the film: the next link
                    // that this engine can read takes its place.
                    tryFailover()
                }
                // The sleep timer counts down on the same tick, so it needs no
                // timer of its own and stops the film while the screen is open.
                if let deadline = sleepDeadline {
                    let left = deadline.timeIntervalSinceNow
                    sleepRemaining = max(0, Int(left.rounded(.up)))
                    if left <= 0 {
                        sleepDeadline = nil
                        sleepMinutes = nil
                        sleepRemaining = 0
                        player.pause()
                        nextNote = "توقف بمؤقت النوم"
                    }
                }
                if duration > 1, position >= duration - 1.5, !finished {
                    finished = true
                    saveProgress()
                    // A series rolls into the next episode by itself; a film, and a
                    // series the viewer turned off, closes the screen.
                    if autoplayNext, let next = upNext {
                        roll(to: next)
                    } else {
                        dismiss()
                    }
                }
            }
        }
    }

    private func saveProgress() {
        guard let item, duration > 0 else { return }
        CinemaAPI.shared.saveProgress(
            item: item,
            positionMs: Int64(position * 1000),
            durationMs: Int64(duration * 1000),
            videoId: stageVideoId,
            videoLabel: stageVideoLabel
        )
    }
}

struct SystemPlayerSurface: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> SystemPlayerHost {
        let host = SystemPlayerHost()
        host.player = player
        return host
    }

    func updateUIViewController(_ controller: SystemPlayerHost, context: Context) {
        controller.player = player
    }
}

/// The system player fills the page only when its own controller is pinned inside
/// one: handed to SwiftUI on its own it kept the size it was made at, so the
/// picture was drawn as a small strip in the corner of a black page while the
/// rest of the screen stayed empty. The child is pinned to the host's edges and
/// its frame is set again on every layout pass, so a rotation or a sheet that
/// grows never leaves the picture behind at the old size.
final class SystemPlayerHost: UIViewController {
    private let surface = AVPlayerViewController()

    var player: AVPlayer? {
        get { surface.player }
        set {
            if surface.player !== newValue { surface.player = newValue }
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        // The app draws its own header, scrubber and panels, so Apple's bar is
        // turned off: with both on, the title and the AirPlay control sat on top
        // of each other and half the words were unreadable.
        surface.showsPlaybackControls = false
        surface.videoGravity = .resizeAspect
        surface.allowsPictureInPicturePlayback = true
        surface.canStartPictureInPictureAutomaticallyFromInline = true
        surface.entersFullScreenWhenPlaybackBegins = false
        surface.view.backgroundColor = .black
        surface.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(surface)
        view.addSubview(surface.view)
        NSLayoutConstraint.activate([
            surface.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            surface.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            surface.view.topAnchor.constraint(equalTo: view.topAnchor),
            surface.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        surface.didMove(toParent: self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        surface.view.frame = view.bounds
        if surface.videoGravity != .resizeAspect {
            surface.videoGravity = .resizeAspect
        }
    }
}

/// Hands the link to another installed app through the system share sheet.
struct ExternalPlayerScreen: View {
    let title: String
    let url: String

    @Environment(\.dismiss) private var dismiss
    @State private var sharing = false

    var body: some View {
        ZStack {
            CinemaTheme.canvas.ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "play.rectangle.on.rectangle")
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(CinemaTheme.accent)
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                Text("المشغل الخارجي: تُمرَّر هذه الرابط إلى تطبيق آخر (VLC أو Infuse أو أي مشغل مثبّت) عبر ورقة المشاركة.")
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                Button {
                    Haptics.tap()
                    sharing = true
                } label: {
                    Text("اختر تطبيقًا")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(CinemaTheme.accent, in: Capsule())
                }
                .buttonStyle(CinemaPressStyle())
                Button("إغلاق") { dismiss() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                    .buttonStyle(.plain)
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
        .task { OrientationManager.shared.setPlayerRotation(CinemaxPrefs.allowRotation) }
        .onDisappear { OrientationManager.shared.setPlayerRotation(false) }
        .sheet(isPresented: $sharing) {
            if let link = URL(string: url) {
                ShareSheet(items: [link])
            }
        }
    }
}

/// The player's own control panel: subtitle and audio tracks packed in the file,
/// plus playback speed. Everything here talks straight to libmpv.
struct PlayerOptionsPanel: View {
    let subtitleTracks: [TrackInfo]
    let audioTracks: [TrackInfo]
    let speed: Double
    let subtitlesOff: Bool
    let subtitleDelay: Double
    /// How far the sound is shifted from the picture, in seconds.
    let audioDelay: Double
    /// The extra dub playing over the picture, when one was loaded.
    let externalAudio: String?
    /// The GPU picture adjustments: brightness, contrast and saturation.
    let pictureBrightness: Double
    let pictureContrast: Double
    let pictureSaturation: Double
    let subtitleSize: String
    /// The colour the viewer picked for the subtitle text, a SubtitlePalette id.
    let subtitleColor: String
    /// Whether a dark box is drawn behind the subtitle line.
    let subtitleBackdrop: Bool
    let externalSubtitle: String?
    let sourceLabel: String?
    let canSwitchSource: Bool
    let addonSubtitles: [SubtitleChoice]
    let loadingSubtitles: Bool
    /// Why nothing can be picked yet, when the addons answered nothing at all.
    let subtitleNotice: String?
    /// True while the free subtitle addon is being installed from this panel.
    let installingSubtitleAddon: Bool
    let volume: Double
    let brightness: Double
    let aspect: String
    let zoom: Double
    let subtitlePosition: Double
    let rotationAllowed: Bool
    let sleepMinutes: Int?
    let sleepRemaining: Int

    let onClose: () -> Void
    let onSubtitle: (TrackInfo?) -> Void
    let onAudio: (TrackInfo) -> Void
    let onSpeed: (Double) -> Void
    let onSubtitleDelay: (Double) -> Void
    let onAudioDelay: (Double) -> Void
    let onExternalAudio: (String) -> Void
    let onPicture: (Double, Double, Double) -> Void
    let onSubtitleSize: (String) -> Void
    let onSubtitleColor: (String) -> Void
    let onSubtitleBackdrop: (Bool) -> Void
    let onVolume: (Double) -> Void
    let onBrightness: (Double) -> Void
    let onAspect: (String) -> Void
    let onZoom: (Double) -> Void
    let onSubtitlePosition: (Double) -> Void
    let onRotate: (Bool) -> Void
    let onSleep: (Int?) -> Void
    let onSubtitleLink: (String) -> Void
    let onNextSource: () -> Void
    /// Only offered when the link is one the system player can read, where it
    /// brings Picture in Picture and AirPlay.
    let canSwitchToSystem: Bool
    let onSystemPlayer: () -> Void
    let onAddonSubtitle: (SubtitleChoice) -> Void
    /// Installs the free subtitle addon and asks it for this file again.
    let onInstallSubtitleAddon: () -> Void
    let onDownload: () -> Void
    let onCopyLink: () -> Void
    let onMarkWatched: () -> Void

    private let speeds: [Double] = [0.5, 0.75, 1, 1.25, 1.5, 2]
    @State private var subtitleLink = ""
    /// The audio file or stream waiting in the field, pasted or typed.
    @State private var audioLink = ""
    private let subtitleSizes: [(String, String)] = [
        ("small", "صغير"), ("medium", "متوسط"), ("large", "كبير")
    ]
    private let aspects: [(String, String)] = [
        ("", "ملاءمة"), ("fill", "قص الحواف"), ("16:9", "16:9"), ("4:3", "4:3"), ("2.35:1", "2.35:1")
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("خيارات التشغيل")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                        Spacer()
                        CircleButton(system: "xmark") { onClose() }
                    }

                    Button {
                        onMarkWatched()
                    } label: {
                        Label("علّم هذا التشغيل كمكتمل", systemImage: "checkmark.circle")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(CinemaTheme.accent.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    if !subtitleTracks.isEmpty {
                        label("الترجمة")
                        Button { onSubtitle(nil) } label: {
                            optionRow("بدون", selected: subtitlesOff)
                        }
                        .buttonStyle(.plain)
                        ForEach(subtitleTracks) { track in
                            Button { onSubtitle(track) } label: {
                                optionRow(track.label, selected: track.selected && !subtitlesOff)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if !audioTracks.isEmpty {
                        label("الصوت")
                        ForEach(audioTracks) { track in
                            Button { onAudio(track) } label: {
                                optionRow(track.label, selected: track.selected)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // The file carries no track of its own: switching subtitles off
                    // must still be a choice here, or the only way back is to stop
                    // the film.
                    if subtitleTracks.isEmpty, !addonSubtitles.isEmpty {
                        Button { onSubtitle(nil) } label: {
                            optionRow("بدون", selected: subtitlesOff)
                        }
                        .buttonStyle(.plain)
                    }

                    // Nothing to pick yet: say why and offer the free subtitle
                    // addon right here, so «الترجمة» is never a dead end.
                    if !loadingSubtitles, addonSubtitles.isEmpty, subtitleTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(subtitleNotice ?? "لا توجد ترجمة لهذا الملف بعد.")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button {
                                onInstallSubtitleAddon()
                            } label: {
                                HStack(spacing: 6) {
                                    if installingSubtitleAddon {
                                        ProgressView().tint(CinemaTheme.accent)
                                    }
                                    Text(
                                        installingSubtitleAddon
                                            ? "جارٍ إضافة الإضافة…"
                                            : "أضف إضافة ترجمة مجانية"
                                    )
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(CinemaTheme.accent.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(installingSubtitleAddon)
                        }
                    }

                    if loadingSubtitles {
                        HStack(spacing: 8) {
                            ProgressView().tint(CinemaTheme.accent)
                            Text("جارٍ جلب الترجمات من إضافاتك…")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    } else if !addonSubtitles.isEmpty {
                        label("ترجمات من إضافاتك (\(addonSubtitles.count))")
                        ForEach(addonSubtitles.prefix(24)) { choice in
                            Button { onAddonSubtitle(choice) } label: {
                                optionRow(
                                    "\(choice.label) · \(choice.addon)",
                                    selected: externalSubtitle == choice.label
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    label("سرعة التشغيل")
                    HStack(spacing: 8) {
                        ForEach(speeds, id: \.self) { value in
                            Button {
                                onSpeed(value)
                            } label: {
                                Text(value == 1 ? "عادي" : String(format: "%g×", value))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(abs(speed - value) < 0.01 ? .black : .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background {
                                        Capsule().fill(
                                            abs(speed - value) < 0.01
                                                ? CinemaTheme.accent
                                                : Color.white.opacity(0.1)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if subtitleTracks.isEmpty && audioTracks.isEmpty {
                        Text("هذا الملف لا يحتوي مسارات مدمجة.")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                    }

                    label("تأخير الترجمة")
                    HStack(spacing: 10) {
                        Button {
                            onSubtitleDelay(subtitleDelay - 0.5)
                        } label: {
                            Text("− 0.5")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.1), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Text(String(format: "%+.1f ث", subtitleDelay))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .frame(minWidth: 62)
                        Button {
                            onSubtitleDelay(subtitleDelay + 0.5)
                        } label: {
                            Text("+ 0.5")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.1), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button("تصفير") { onSubtitleDelay(0) }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                    }

                    label("حجم الترجمة")
                    HStack(spacing: 8) {
                        ForEach(subtitleSizes, id: \.0) { entry in
                            Button {
                                onSubtitleSize(entry.0)
                            } label: {
                                Text(entry.1)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(subtitleSize == entry.0 ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background {
                                        Capsule().fill(
                                            subtitleSize == entry.0
                                                ? CinemaTheme.accent
                                                : Color.white.opacity(0.1)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // The five colours the text can take. The picked one wears the
                    // accent ring and a tick, so a glance says which is in force.
                    label("لون الترجمة")
                    HStack(spacing: 10) {
                        ForEach(SubtitlePalette.entries, id: \.0) { entry in
                            Button {
                                onSubtitleColor(entry.0)
                            } label: {
                                Circle()
                                    .fill(SubtitlePalette.color(entry.0))
                                    .frame(width: 26, height: 26)
                                    .overlay {
                                        Circle().strokeBorder(
                                            subtitleColor == entry.0
                                                ? CinemaTheme.accent
                                                : Color.white.opacity(0.22),
                                            lineWidth: subtitleColor == entry.0 ? 2.5 : 1
                                        )
                                    }
                                    .overlay {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 11, weight: .heavy))
                                            .foregroundStyle(.black.opacity(0.85))
                                            .opacity(subtitleColor == entry.0 ? 1 : 0)
                                    }
                                    .padding(3)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(entry.1)
                        }
                        Spacer(minLength: 0)
                    }

                    Toggle(isOn: Binding(
                        get: { subtitleBackdrop },
                        set: { onSubtitleBackdrop($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("خلفية داكنة تحت الترجمة")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white)
                            Text("تجعل النص مقروءًا فوق المشاهد الساطعة")
                                .font(.system(size: 10))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }
                    .tint(CinemaTheme.accent)

                    label("ترجمة من رابط")
                    HStack(spacing: 8) {
                        Image(systemName: "link")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                        TextField("رابط ملف .srt أو .vtt", text: $subtitleLink)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("تحميل") {
                            let text = subtitleLink.trimmingCharacters(in: .whitespacesAndNewlines)
                            subtitleLink = ""
                            onSubtitleLink(text)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                        .disabled(subtitleLink.trimmingCharacters(in: .whitespaces).isEmpty)
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(CinemaTheme.elevated.opacity(0.7), in: Capsule())

                    if let externalSubtitle {
                        HStack(spacing: 8) {
                            Image(systemName: "captions.bubble.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.accent)
                            Text(externalSubtitle)
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                                .lineLimit(1)
                            Spacer()
                            Button("إزالة") { onSubtitleLink("") }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CinemaTheme.favourite)
                                .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                    }

                    label("نسبة العرض")
                    HStack(spacing: 8) {
                        ForEach(aspects, id: \.0) { entry in
                            Button {
                                onAspect(entry.0)
                            } label: {
                                Text(entry.1)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(aspect == entry.0 ? .black : .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background {
                                        Capsule().fill(aspect == entry.0 ? CinemaTheme.accent : Color.white.opacity(0.1))
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    // One tap puts the picture back: fit, no crop, no zoom, which
                    // is what a stretched frame after a rotation needs.
                    Button {
                        Haptics.select()
                        onAspect("")
                        onZoom(0)
                    } label: {
                        Label("إعادة ضبط الصورة", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                    }
                    .buttonStyle(.plain)

                    label("تكبير الصورة")
                    HStack(spacing: 10) {
                        Button {
                            onZoom(max(-0.5, zoom - 0.05))
                        } label: {
                            Text("−")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 32)
                                .background(Color.white.opacity(0.1), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Text("\(Int((1 + zoom) * 100))%")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .frame(minWidth: 54)
                            .monospacedDigit()
                        Button {
                            onZoom(min(0.5, zoom + 0.05))
                        } label: {
                            Text("+")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 32)
                                .background(Color.white.opacity(0.1), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button("ملاءمة") { onZoom(0) }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .buttonStyle(.plain)
                    }

                    label("موضع الترجمة")
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.up.and.down")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                        Slider(
                            value: Binding(get: { subtitlePosition }, set: { onSubtitlePosition($0) }),
                            in: 0...150
                        )
                        .tint(CinemaTheme.accent)
                        Text("\(Int(subtitlePosition))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .frame(width: 34)
                            .monospacedDigit()
                    }

                    label("الصوت")
                    HStack(spacing: 10) {
                        Button {
                            onVolume(volume > 0 ? 0 : 100)
                        } label: {
                            Image(systemName: volume <= 0
                                  ? "speaker.slash.fill"
                                  : (volume > 120 ? "speaker.wave.3.fill" : "speaker.wave.1.fill"))
                                .font(.system(size: 13))
                                .foregroundStyle(volume <= 0 ? CinemaTheme.favourite : CinemaTheme.muted)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Slider(
                            value: Binding(get: { volume }, set: { onVolume($0) }),
                            in: 0...200
                        )
                        .tint(CinemaTheme.accent)
                        Text("\(Int(volume))%")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .frame(width: 40)
                    }

                    label("تأخير الصوت")
                    HStack(spacing: 8) {
                        Button {
                            onAudioDelay(audioDelay - 0.25)
                        } label: {
                            Text("− 0.25")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.1), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Text(String(format: "%+.2f ث", audioDelay))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .frame(minWidth: 62)
                            .monospacedDigit()
                        Button {
                            onAudioDelay(audioDelay + 0.25)
                        } label: {
                            Text("+ 0.25")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.1), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Button("تصفير") { onAudioDelay(0) }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .buttonStyle(.plain)
                    }

                    label("صوت من رابط")
                    HStack(spacing: 8) {
                        Image(systemName: "waveform")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                        TextField("رابط ملف صوت أو دبلجة منشورة وحدها", text: $audioLink)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("تحميل") {
                            let text = audioLink.trimmingCharacters(in: .whitespacesAndNewlines)
                            audioLink = ""
                            onExternalAudio(text)
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                        .disabled(audioLink.trimmingCharacters(in: .whitespaces).isEmpty)
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.white.opacity(0.06), in: Capsule())

                    if let externalAudio {
                        HStack(spacing: 8) {
                            Image(systemName: "waveform.and.mic")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.accent)
                            Text(externalAudio)
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                                .lineLimit(1)
                            Spacer()
                            Button("إزالة") { onExternalAudio("") }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CinemaTheme.favourite)
                                .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                    }

                    label("الصورة")
                    VStack(spacing: 10) {
                        pictureSlider("سطوع", value: pictureBrightness) { value in
                            onPicture(value, pictureContrast, pictureSaturation)
                        }
                        pictureSlider("تباين", value: pictureContrast) { value in
                            onPicture(pictureBrightness, value, pictureSaturation)
                        }
                        pictureSlider("تشبع", value: pictureSaturation) { value in
                            onPicture(pictureBrightness, pictureContrast, value)
                        }
                    }
                    Button {
                        onPicture(0, 0, 0)
                    } label: {
                        Label("إعادة ضبط الصورة", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .buttonStyle(.plain)

                    label("سطوع الشاشة")
                    HStack(spacing: 10) {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                        Slider(
                            value: Binding(get: { brightness }, set: { onBrightness($0) }),
                            in: 0.1...1
                        )
                        .tint(CinemaTheme.accent)
                        Text("\(Int(brightness * 100))%")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .frame(width: 40)
                    }

                    if let sourceLabel {
                        HStack(spacing: 8) {
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                            Text(sourceLabel)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(CinemaTheme.muted)
                                .lineLimit(1)
                            Spacer()
                            Button("تنزيل") { onDownload() }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CinemaTheme.muted)
                                .buttonStyle(.plain)
                            if canSwitchToSystem {
                                Button("PiP") { onSystemPlayer() }
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                    .buttonStyle(.plain)
                            }
                            Button("نسخ") { onCopyLink() }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CinemaTheme.muted)
                                .buttonStyle(.plain)
                            if canSwitchSource {
                                Button("مصدر آخر") { onNextSource() }
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                    }

                    if rotationAllowed {
                        label("اتجاه الشاشة")
                        HStack(spacing: 8) {
                            Button {
                                onRotate(true)
                            } label: {
                                Label("أفقي", systemImage: "rectangle.landscape.rotate")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color.white.opacity(0.1), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Button {
                                onRotate(false)
                            } label: {
                                Label("رأسي", systemImage: "rectangle.portrait.rotate")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(Color.white.opacity(0.1), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            Text("أو دوّر الجهاز")
                                .font(.system(size: 10))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }

                    HStack(spacing: 6) {
                        label("مؤقت النوم")
                        Spacer()
                        if sleepMinutes != nil {
                            Text("يتبقى \(remainingClock)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CinemaTheme.accent)
                                .monospacedDigit()
                        }
                    }
                    HStack(spacing: 8) {
                        ForEach([15, 30, 45, 60], id: \.self) { minutes in
                            Button {
                                onSleep(minutes)
                            } label: {
                                Text("\(minutes) د")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(sleepMinutes == minutes ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background {
                                        Capsule().fill(
                                            sleepMinutes == minutes ? CinemaTheme.accent : Color.white.opacity(0.1)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            onSleep(nil)
                        } label: {
                            Text("إيقاف")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(sleepMinutes == nil ? CinemaTheme.accent : CinemaTheme.muted)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .frame(maxHeight: min(460, CinemaWindow.height * 0.82))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
            )
            .padding(16)
        }
    }

    /// The time left on the sleep timer, as m:ss or h:mm:ss.
    private var remainingClock: String {
        CinemaClock.text(Double(max(0, sleepRemaining)))
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(CinemaTheme.muted)
    }

    /// One of the three picture sliders, -100…100 with 0 as the file's own.
    private func pictureSlider(
        _ title: String,
        value: Double,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(CinemaTheme.muted)
                .frame(width: 42, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { onChange($0) }), in: -100...100)
                .tint(CinemaTheme.accent)
            Text("\(Int(value))")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CinemaTheme.muted)
                .frame(width: 34)
                .monospacedDigit()
        }
    }

    private func optionRow(_ text: String, selected: Bool) -> some View {
        HStack {
            Text(text)
                .font(.system(size: 14, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? CinemaTheme.accent : .white)
            Spacer()
            if selected {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(CinemaTheme.accent)
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The series' episodes inside the player, so a viewer can jump to another one
/// without leaving playback for the detail page.
struct PlayerEpisodeSheet: View {
    let episodes: [CinemaItem]
    let currentVideoId: String?
    var watchedLabels: Set<String> = []
    let onPick: (CinemaItem) -> Void
    let onClose: () -> Void

    @State private var query = ""

    private var visible: [CinemaItem] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return episodes }
        return episodes.filter { $0.name.searchContains(text) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("الحلقات")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(episodes.count)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.08), in: Capsule())
                Spacer()
                CircleButton(system: "xmark") { onClose() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
                TextField("ابحث عن حلقة", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(CinemaTheme.surface, in: Capsule())
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 8) {
                        ForEach(visible) { episode in
                            Button {
                                Haptics.select()
                                onPick(episode)
                            } label: {
                                HStack(spacing: 10) {
                                    Text(episode.name)
                                        .font(.system(
                                            size: 14,
                                            weight: episode.id == currentVideoId ? .bold : .regular
                                        ))
                                        .foregroundStyle(episode.id == currentVideoId ? CinemaTheme.accent : .white)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    if watchedLabels.contains(episode.name) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(CinemaTheme.accent.opacity(0.8))
                                    }
                                    Spacer(minLength: 8)
                                    if episode.id == currentVideoId {
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(CinemaTheme.accent)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    Color.white.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                            .id(episode.id)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
                .onAppear {
                    // Opening on the episode that is playing saves a long scroll.
                    if let current = currentVideoId {
                        proxy.scrollTo(current, anchor: .center)
                    }
                }
            }
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

/// The chapters the film's own file declares, so a viewer can jump to a scene
/// instead of guessing a time. A file without chapters never opens this list.
struct PlayerChaptersSheet: View {
    let chapters: [PlayerChapter]
    /// Where the film is now, so its chapter is the one that reads as current.
    let currentSeconds: Double
    let onPick: (PlayerChapter) -> Void
    let onClose: () -> Void

    private var currentIndex: Int? {
        chapters.lastIndex { $0.seconds <= currentSeconds }
    }

    private func isCurrent(_ chapter: PlayerChapter) -> Bool {
        chapters.firstIndex(of: chapter) == currentIndex
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("الفصول")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(chapters.count)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.08), in: Capsule())
                Spacer()
                CircleButton(system: "xmark") { onClose() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 10)

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 8) {
                        ForEach(chapters) { chapter in
                            Button {
                                Haptics.select()
                                onPick(chapter)
                            } label: {
                                HStack(spacing: 10) {
                                    Text(CinemaScrubber.clock(chapter.seconds))
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(
                                            isCurrent(chapter) ? CinemaTheme.accent : CinemaTheme.muted
                                        )
                                        .monospacedDigit()
                                        .frame(width: 58, alignment: .leading)
                                    Text(
                                        chapter.title.isEmpty
                                            ? "الفصل \(chapters.firstIndex(of: chapter).map { $0 + 1 } ?? 1)"
                                            : chapter.title
                                    )
                                    .font(.system(
                                        size: 14,
                                        weight: isCurrent(chapter) ? .bold : .regular
                                    ))
                                    .foregroundStyle(isCurrent(chapter) ? CinemaTheme.accent : .white)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    Spacer(minLength: 8)
                                    if isCurrent(chapter) {
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(CinemaTheme.accent)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    Color.white.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                            .id(chapter.id)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                }
                .onAppear {
                    // Opening on the chapter that is playing saves a long scroll.
                    if let index = currentIndex {
                        proxy.scrollTo(chapters[index].id, anchor: .center)
                    }
                }
            }
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

// MARK: - Detail

@MainActor
final class DetailModel: ObservableObject {
    @Published var detail: DetailPayload?
    @Published var loading = true
    @Published var streams: [StreamChoice] = []
    @Published var loadingStreams = false
    @Published var failures: [String] = []
    @Published var error: String?

    /// The fetch currently filling the list, so a new title cancels the old one.
    private var streamToken: String?
    /// How long the first source took to appear, which is the number a viewer feels.
    @Published var firstResultSeconds: Double?
    private var streamStartedAt: Date?

    func load(item: CinemaItem) async {
        loading = true
        // The details and the sources do not depend on each other, so both go out at
        // once instead of the sources waiting for the metadata to come back.
        async let detailTask = CinemaAPI.shared.detail(for: item)
        startStreams(id: item.id, type: item.type)
        do {
            detail = try await detailTask
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    /// What the list on screen belongs to, so opening the same title again within
    /// a minute shows the links it already had instead of fetching every source
    /// once more.
    private var loadedFor: (id: String, type: String, at: Date)?

    /// Starts a live fetch that fills the list while the addons are still answering.
    func startStreams(id: String, type: String, force: Bool = false) {
        // The same title reopened within a minute keeps its list: coming back
        // from the player refetched every source for nothing.
        if !force, let loadedFor, loadedFor.id == id, loadedFor.type == type,
           Date().timeIntervalSince(loadedFor.at) < 60, !streams.isEmpty {
            loadingStreams = false
            return
        }
        if let token = streamToken { CinemaAPI.shared.cancelStreams(token) }
        loadedFor = (id, type, Date())
        // A new title starts from an empty list, so the rows on screen never
        // belong to the title before it.
        streams = []
        failures = []
        loadingStreams = true
        firstResultSeconds = nil
        streamStartedAt = Date()
        EventLog.shared.add("sources", "جلب \(type) \(id)")
        streamToken = CinemaAPI.shared.streamsFast(
            for: id,
            type: type,
            onUpdate: { [weak self] payload in
                Task { @MainActor in self?.apply(payload) }
            },
            onDone: { [weak self] payload in
                Task { @MainActor in
                    self?.apply(payload)
                    self?.loadingStreams = false
                    self?.streamToken = nil
                    EventLog.shared.add(
                        "sources",
                        "انتهى: \(payload.streams.count) رابط، \(payload.failures?.count ?? 0) فشل"
                    )
                    if let first = payload.failures?.first {
                        // The page shows one Arabic word per failure; the whole
                        // message, URL included, is kept here for a report.
                        EventLog.shared.add("sources", "تفصيل: " + first)
                    }
                }
            }
        )
    }

    /// Kept for pull-to-refresh, which asks every source again and waits for the
    /// last addon before it stops.
    func loadStreams(id: String, type: String) async {
        startStreams(id: id, type: type, force: true)
        for _ in 0..<120 where streamToken != nil {
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        loadingStreams = false
    }

    /// The bridge always sends the whole ordered list, so this replaces it wholesale
    /// and keeps the order the scoring already chose.
    private func apply(_ payload: StreamsPayload) {
        streams = payload.streams
        failures = payload.failures ?? []
        if !streams.isEmpty {
            loadingStreams = false
            if firstResultSeconds == nil, let started = streamStartedAt {
                let seconds = Date().timeIntervalSince(started)
                firstResultSeconds = seconds
                EventLog.shared.add(
                    "sources",
                    String(format: "أول مصدر بعد %.1f ث (%d رابط)", seconds, payload.streams.count)
                )
            }
        }
    }
}

/// What the viewer decided about sources once, kept for every title: links they hid,
/// addons they switched off and groups they folded. An addon switched off here is
/// not even asked next time, which is the fastest source of all.
enum SourcePrefs {
    private static let hiddenKey = "cinemax.hiddenSources"
    private static let offKey = "cinemax.offSourceAddons"
    private static let foldedKey = "cinemax.foldedSourceGroups"

    static var hidden: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: hiddenKey) ?? [])
    }

    static func hide(_ url: String, _ value: Bool) {
        var current = hidden
        if value { current.insert(url) } else { current.remove(url) }
        UserDefaults.standard.set(Array(current), forKey: hiddenKey)
    }

    static func resetHiding() {
        UserDefaults.standard.removeObject(forKey: hiddenKey)
    }

    static var offAddons: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: offKey) ?? [])
    }

    /// The native side reads the same key, so a switched-off addon is skipped at fetch.
    static func setAddon(_ name: String, on: Bool) {
        var current = offAddons
        if on { current.remove(name) } else { current.insert(name) }
        UserDefaults.standard.set(Array(current), forKey: offKey)
    }

    static func resetAddons() {
        UserDefaults.standard.removeObject(forKey: offKey)
    }

    static var folded: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: foldedKey) ?? [])
    }

    static func fold(_ group: String, _ value: Bool) {
        var current = folded
        if value { current.insert(group) } else { current.remove(group) }
        UserDefaults.standard.set(Array(current), forKey: foldedKey)
    }

    /// What the native side measured for each addon on this device: its average
    /// answer time. The sources list uses it to prefer what actually works here.
    static func addonLatency() -> [String: Int64] {
        guard let raw = UserDefaults.standard.string(forKey: "cinemax.sourceHealth.v1"),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: HealthEntry].self, from: data) else {
            return [:]
        }
        return decoded.mapValues { $0.ms }
    }

    private struct HealthEntry: Codable {
        var ms: Int64 = 0
        var failures: Int = 0
        var last: Int64 = 0
    }
}

/// One sheet for both the trailer page and the lists picker. Two `.sheet`
/// modifiers on the same view compete for the presentation and one of them loses,
/// so the page keeps a single sheet whose content is chosen by the case.
enum DetailSheet: Identifiable {
    case trailer(URL)
    case lists(CinemaItem)
    case web(URL)
    /// A card drawn in the app, shown in the share sheet.
    case card(UIImage)
    /// A person from the cast list, opened by the name an addon gave for them.
    case person(String)
    /// One genre of this title, opened as a grid of everything the installed
    /// catalogues carry in it.
    case genre(String)

    var id: String {
        switch self {
        case .trailer(let url): return "trailer:" + url.absoluteString
        case .lists(let item): return "lists:" + item.id
        case .web(let url): return "web:" + url.absoluteString
        case .card: return "card"
        case .person(let name): return "person:" + name
        case .genre(let name): return "genre:" + name
        }
    }
}

struct DetailView: View {
    let item: CinemaItem
    var onFavorite: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @StateObject private var model = DetailModel()
    @State private var saved = false
    @State private var season: Int?
    @State private var episode: CinemaItem?
    @State private var playing: StreamChoice?
    /// The engine the chosen link opens with, decided the moment it is picked so
    /// an adaptive link goes to the system player and a file stays with libmpv.
    @State private var playbackEngine = "mpv"
    @State private var qualityFilter: String? = SourceFilterMemory.saved("cinemax.lastQuality")
    /// The language the viewer asked for, read from the words each link carries.
    @State private var languageFilter: String? = SourceFilterMemory.saved("cinemax.lastLanguage")
    @State private var addonFilter: String?
    /// The link the viewer pinned for this title, read once with the page.
    @State private var pinnedURL: String?
    @AppStorage("cinemax.sourcesCollapsed") private var sourcesCollapsed = false
    @State private var speeds: [String: Double] = [:]
    @State private var probeTask: Task<Void, Never>?
    @State private var shared = false
    @State private var buildingCard = false
    @State private var marked = false
    @State private var episodeQuery = ""
    @State private var similar: [CinemaItem] = []
    @State private var similarPick: CinemaItem?
    @State private var copied: String?
    @State private var detailSheet: DetailSheet?
    /// True while an adaptive link's rendition is being chosen, so the page says
    /// it is opening instead of looking frozen.
    @State private var opening = false
    /// The title this page has already loaded. A full-screen player closes back
    /// onto the page and SwiftUI runs its task again, which refetched every
    /// source and reset the chosen season and episode; this keeps what was there.
    @State private var loadedItemID: String?
    @State private var hiddenSources: Set<String> = SourcePrefs.hidden
    @State private var offAddons: Set<String> = SourcePrefs.offAddons
    @State private var foldedGroups: Set<String> = SourcePrefs.folded
    @State private var expandedGroups: Set<String> = []
    /// Each playable link's own record, as the points its place takes.
    @State private var linkHealth: [String: Int] = [:]
    @State private var addonLatency: [String: Int64] = [:]
    @AppStorage("cinemax.sourcesCompact") private var compactSources = false
    @AppStorage("cinemax.prefetchNext") private var prefetchNext = true
    /// Races the top links before the film opens. Off by default: the race waits
    /// for one of three range requests before any picture, and a dead link is now
    /// replaced in place from the same second, so waiting for it is wasted.
    @AppStorage("cinemax.raceSources2") private var raceSources = false
    @State private var prefetchedEpisode: String?
    /// True once the page picked the episode to open on by itself, so a page with
    /// no source for that episode never asks again in a loop.
    @State private var autoPicked = false

    private var playlist: [CinemaItem] {
        guard let detail = model.detail, !detail.episodes.isEmpty else { return [] }
        let text = episodeQuery.trimmingCharacters(in: .whitespaces)
        let base = detail.episodes.filter { entry in
            guard !text.isEmpty else { return true }
            return entry.name.searchContains(text)
        }
        // The season on screen is the one chosen or, before anything is chosen,
        // the first one the page shows. Without this a series listed every
        // episode of every season at once while its first chip looked selected.
        guard let onScreen = season ?? model.detail?.seasons.first else { return base }
        // Episode ids end with ":season:episode" both for addons ("tt1:1:2") and for
        // TMDB ("tmdb:123:series:1:2"), so the season is the second-to-last piece.
        return base.filter { episode in
            let parts = episode.id.split(separator: ":")
            guard parts.count >= 2, let value = Int(parts[parts.count - 2]) else { return false }
            return value == onScreen
        }
    }

    /// The episode a series opens on: the first of this season not watched yet,
    /// or the first of the season when every one of them is watched.
    private func episodeToOpenOn() -> CinemaItem? {
        guard item.type == "series", let detail = model.detail else { return nil }
        let number = currentSeason
        let inSeason = detail.episodes.filter { entry in
            guard let number else { return true }
            let parts = entry.id.split(separator: ":")
            guard parts.count >= 2, let value = Int(parts[parts.count - 2]) else { return false }
            return value == number
        }
        guard !inSeason.isEmpty else { return nil }
        return inSeason.first { !watched($0) } ?? inSeason.first
    }

    var body: some View {
        ZStack(alignment: .top) {
            CinemaTheme.canvas.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    backdrop
                    if model.loading {
                        ShimmerBlock(height: 110, width: nil).padding(.horizontal, 20)
                    } else {
                        meta
                        if !playlist.isEmpty { episodes }
                    }
                    sources
                    if !similar.isEmpty { similarRow }
                    Spacer(minLength: 60)
                }
            }
            topBar
            if shared {
                Text("تم نسخ الرابط")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 54)
            }
            if marked {
                Text("عُلم كمشاهد")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(CinemaTheme.accent.opacity(0.85), in: Capsule())
                    .padding(.top, 100)
            }
            if opening {
                HStack(spacing: 8) {
                    ProgressView().tint(CinemaTheme.accent)
                    Text("جارٍ فتح المصدر…")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.top, 54)
            }
            if let copied {
                Text(copied)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.top, 100)
                    .task {
                        try? await Task.sleep(nanoseconds: 1_600_000_000)
                        withAnimation(.easeInOut(duration: 0.2)) { self.copied = nil }
                    }
            }
        }
        .task {
            // The page is loaded once per title: coming back from the player
            // ran this again, which fetched every source a second time and
            // reset the season and the episode the viewer had picked.
            if loadedItemID != item.id {
                loadedItemID = item.id
                await model.load(item: item)
                // Each link's own record is read with the page, so the list is
                // ordered by what really played for this viewer before.
                linkHealth = await CinemaAPI.shared.sourceLinkHealth()
                // A pinned link is this viewer's own choice for this title, so
                // it is read with the page and stays above the score.
                pinnedURL = SourcePin.pinned(item.id)
                // The heart shows what the library really holds: before this it
                // always opened empty, so a saved title looked unsaved and a tap
                // on it removed it while the page said it was never saved.
                saved = HomeModel.shared.favorites.contains(item.id)
                // A season the viewer was on last time comes back with the page.
                let remembered = UserDefaults.standard.integer(forKey: "cinemax.season." + item.id)
                if remembered > 0, let seasons = model.detail?.seasons,
                   seasons.contains(remembered) {
                    season = remembered
                }
                // A series opens on the episode that follows the last one
                // watched, and asks for its links: a series id alone answers no
                // source, which left the watch button greyed out until an
                // episode was tapped by hand.
                if episode == nil, let next = episodeToOpenOn() {
                    episode = next
                    await model.loadStreams(id: next.id, type: item.type)
                }
            }
            prefetchNextEpisode()
        }
        .refreshable {
            await model.loadStreams(id: episode?.id ?? item.id, type: item.type)
        }
        .onAppear {
            // The source decisions are shared by every title, so they are re-read
            // whenever the page opens instead of only once.
            hiddenSources = SourcePrefs.hidden
            offAddons = SourcePrefs.offAddons
            foldedGroups = SourcePrefs.folded
            addonLatency = SourcePrefs.addonLatency()
        }
        .task(id: item.id) {
            similar = await CinemaAPI.shared.similar(item: item)
        }
        .onChange(of: model.streams) { _, streams in
            // The list grows with every addon's answer, so each answer used to
            // start another round of measuring: a dozen rounds of half-megabyte
            // downloads froze the screen along with the link. The measuring waits
            // for a full second of quiet and then reads the top six rows only.
            prefetchNextEpisode()
            probeTask?.cancel()
            probeTask = Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard !Task.isCancelled else { return }
                let pending = Array(streams.filter { speeds[$0.url] == nil }.prefix(6))
                guard !pending.isEmpty else { return }
                let measured = await StreamProber.shared.speeds(for: pending)
                guard !Task.isCancelled else { return }
                await MainActor.run { speeds.merge(measured) { _, fresh in fresh } }
            }
        }
        .fullScreenCover(item: $playing, onDismiss: { playing = nil }) { choice in
            Group {
                switch playbackEngine {
                case "system":
                    SystemPlayerScreen(
                        title: item.name,
                        url: choice.url,
                        headers: choice.headers ?? [:],
                        item: item,
                        videoId: episode?.id,
                        videoLabel: episode?.name,
                        episodes: model.detail?.episodes ?? [],
                        type: item.type,
                        sources: playableStreams
                    )
                case "external":
                    ExternalPlayerScreen(title: item.name, url: choice.url)
                default:
                    PlayerScreen(
                        title: item.name,
                        url: choice.url,
                        item: item,
                        videoId: episode?.id,
                        videoLabel: episode?.name,
                        sourceNote: [choice.addon, choice.quality].compactMap { $0 }.joined(separator: " · "),
                        headers: choice.headers ?? [:],
                        sources: playableStreams,
                        episodes: model.detail?.episodes ?? [],
                        type: item.type
                    )
                }
            }
        }
        .sheet(item: $detailSheet) { sheet in
            switch sheet {
            case .trailer(let url):
                SafariView(url: url)
                    .ignoresSafeArea()
            case .lists(let entry):
                ListsPickerSheet(item: entry)
            case .web(let url):
                SafariView(url: url)
                    .ignoresSafeArea()
            case .card(let image):
                ShareSheet(items: [image])
            case .person(let name):
                CinemaPersonScreen(name: name)
            case .genre(let name):
                CinemaGenreScreen(genre: name, type: model.detail?.item.type ?? item.type)
            }
        }
    }

    /// Titles TMDB puts next to this one, tapping through to their own page.
    private var similarRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: "أعمال مشابهة")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(similar) { entry in
                        PosterCard(
                            item: entry,
                            width: CinemaxPrefs.posterMinWidth,
                            onOpen: { similarPick = entry }
                        )
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .fullScreenCover(item: $similarPick) { entry in
            DetailView(item: entry)
        }
    }

    /// Records the title as fully watched, for what was seen somewhere else.
    private func markWatched() {
        let minutes: Int64 = 100 * 60 * 1000
        CinemaAPI.shared.saveProgress(
            item: item,
            positionMs: minutes,
            durationMs: minutes,
            videoId: episode?.id,
            videoLabel: episode?.name
        )
        Haptics.tap()
        withAnimation(.easeInOut(duration: 0.2)) { marked = true }
        Task {
            await LibraryModel.shared.load()
            HomeModel.shared.resetCache()
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            withAnimation(.easeInOut(duration: 0.2)) { marked = false }
        }
    }

    /// The stop position this title already has, so the primary button says أكمل.
    private var resumeEntry: ProgressItem? {
        LibraryModel.shared.progress.first { $0.item.id == item.id }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            CircleButton(system: "chevron.down") { dismiss() }
            Spacer()
            CircleButton(system: "textformat") {
                Haptics.tap()
                UIPasteboard.general.string = model.detail?.item.name ?? item.name
                shared = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                    shared = false
                }
            }
            CircleButton(system: "photo.on.rectangle") {
                Haptics.tap()
                buildCard()
            }
            CircleButton(system: "square.and.arrow.up") {
                Haptics.tap()
                share()
            }
            CircleButton(system: "text.badge.plus") {
                Haptics.tap()
                detailSheet = .lists(model.detail?.item ?? item)
            }
            CircleButton(system: saved ? "heart.fill" : "heart", tint: saved ? CinemaTheme.favourite : .white) {
                onFavorite()
                saved.toggle()
                Haptics.tap()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var backdrop: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: item.backdropURL ?? item.posterURL)
                .frame(height: 300)
                .overlay(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.3),
                            .init(color: CinemaTheme.canvas, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            VStack(alignment: .leading, spacing: 10) {
                Text(item.name)
                    .font(.system(size: 26, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if let rating = item.rating, !rating.isEmpty {
                        CinemaPill(text: "★ \(rating)")
                    }
                    if let year = item.releaseInfo, !year.isEmpty {
                        CinemaPill(text: year, tint: CinemaTheme.muted)
                    }
                    if let runtime = model.detail?.runtime {
                        CinemaPill(text: runtime, tint: CinemaTheme.muted)
                    }
                    if let episodes = model.detail?.episodes, !episodes.isEmpty {
                        CinemaPill(text: "\(episodes.count) حلقة", tint: CinemaTheme.muted)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .frame(height: 300)
    }

    private var meta: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button {
                    playBest()
                } label: {
                    Label(resumeEntry == nil ? "مشاهدة" : "أكمل", systemImage: "play.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(.white, in: Capsule())
                }
                .buttonStyle(CinemaPressStyle())
                .disabled(model.streams.isEmpty)
                .opacity(model.streams.isEmpty ? 0.5 : 1)

                Button {
                    onFavorite()
                    saved.toggle()
                } label: {
                    Label(saved ? "محفوظ" : "حفظ", systemImage: saved ? "checkmark" : "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(CinemaPressStyle())
            }

            HStack(spacing: 8) {
                Button {
                    markWatched()
                } label: {
                    Label("علّم كمشاهد", systemImage: "checkmark.circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(CinemaTheme.surface, in: Capsule())
                }
                .buttonStyle(.plain)

                if resumeEntry != nil {
                    Button {
                        Haptics.select()
                        Task {
                            _ = await CinemaAPI.shared.removeProgress(
                                itemId: item.id,
                                videoLabel: episode?.name
                            )
                            await LibraryModel.shared.load()
                        }
                    } label: {
                        Label("مسح موضع التوقف", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(CinemaTheme.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if let trailer = model.detail?.trailers?.first, let url = URL(string: trailer) {
                    Button {
                        Haptics.tap()
                        detailSheet = .trailer(url)
                    } label: {
                        Label("الإعلان", systemImage: "film")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            if let genres = model.detail?.genres, !genres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(genres.prefix(8), id: \.self) { genre in
                            Button {
                                Haptics.select()
                                detailSheet = .genre(genre)
                            } label: {
                                CinemaPill(text: genre, tint: CinemaTheme.accent)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if let cast = model.detail?.cast, !cast.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Text("بطولة")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                        ForEach(cast.prefix(8), id: \.self) { person in
                            Button {
                                Haptics.select()
                                detailSheet = .person(person)
                            } label: {
                                CinemaPill(text: person, tint: .white)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    UIPasteboard.general.string = person
                                    copied = "نُسخ \(person)"
                                } label: {
                                    Label("انسخ الاسم", systemImage: "doc.on.doc")
                                }
                            }
                        }
                    }
                }
            }

            if let directors = model.detail?.director, !directors.isEmpty {
                Text("إخراج: \(directors.prefix(3).joined(separator: "، "))")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .textSelection(.enabled)
            }

            if let overview = model.detail?.item.overview ?? item.overview, !overview.isEmpty {
                Text(overview)
                    .font(.system(size: 14))
                    .lineSpacing(5)
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(6)
            }

            HStack(spacing: 14) {
                if let episodes = model.detail?.episodes, !episodes.isEmpty {
                    Label("\(episodes.count) حلقة", systemImage: "rectangle.stack")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(CinemaTheme.muted)
                }
                if let imdb = imdbID,
                   let page = URL(string: "https://www.imdb.com/title/\(imdb)/") {
                    Link(destination: page) {
                        Label("IMDb", systemImage: "arrow.up.right.square")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                    }
                }
                Spacer()
            }
        }
        .padding(.horizontal, 20)
    }

    /// A short Arabic reason for a source's failure. The engine's own message is
    /// English with a full URL inside it, which is not something a viewer should
    /// read on the page: the source's name and one word are enough, and the whole
    /// text is kept in the event log for a report.
    private func reason(_ failure: String) -> String {
        let name = failure.split(separator: ":").first.map(String.init) ?? failure
        let lowered = failure.lowercased()
        let cause: String
        if lowered.contains("timeout") || lowered.contains("timed out")
            || lowered.contains("deadline") || lowered.contains("مهلة") {
            cause = "انتهت المهلة"
        } else if lowered.contains("invalid") || lowered.contains("غير صالح")
            || lowered.contains("config") {
            cause = "يحتاج إعدادًا"
        } else if lowered.contains("403") || lowered.contains("forbidden")
            || lowered.contains("401") || lowered.contains("unauthorized") {
            cause = "الخادم رفض"
        } else if lowered.contains("404") || lowered.contains("not found") {
            cause = "غير موجود"
        } else if lowered.contains("dns") || lowered.contains("offline")
            || lowered.contains("network") || lowered.contains("connect") {
            cause = "تعذر الاتصال"
        } else {
            cause = "لم يستجب"
        }
        return "\(name.trimmingCharacters(in: .whitespaces)): \(cause)"
    }

    /// The failures as one readable line, three at most.
    private var failureNote: String {
        model.failures.prefix(3).map(reason).joined(separator: " · ")
    }

    private var imdbID: String? {
        let id = model.detail?.item.id ?? item.id
        return id.hasPrefix("tt") ? String(id.split(separator: ":").first ?? "") : nil
    }

    /// Draws the title as a card and hands it to the share sheet, so the film is
    /// sent to a friend as a picture rather than as a bare link.
    private func buildCard() {
        guard !buildingCard else { return }
        buildingCard = true
        Task { @MainActor in
            let badge = saved ? "من مكتبتك" : nil
            let image = await CinemaCards.title(
                model.detail?.item ?? item,
                badge: badge
            )
            buildingCard = false
            guard let image else {
                copied = "تعذّر إنشاء البطاقة"
                return
            }
            detailSheet = .card(image)
            EventLog.shared.add("card", "بطاقة \(item.name)")
        }
    }

    private func share() {
        let id = model.detail?.item.id ?? item.id
        let link: String
        if let imdb = imdbID {
            link = "https://www.imdb.com/title/\(imdb)/"
        } else {
            link = id
        }
        UIPasteboard.general.string = link
        shared = true
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            shared = false
        }
    }

    private var episodes: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let seasons = model.detail?.seasons, seasons.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(seasons, id: \.self) { value in
                            Button {
                                Haptics.select()
                                season = value
                                episode = nil
                                UserDefaults.standard.set(value, forKey: "cinemax.season." + item.id)
                            } label: {
                                Text("الموسم \(value)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle((season ?? seasons.first) == value ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill((season ?? seasons.first) == value
                                                       ? CinemaTheme.accent
                                                       : Color.white.opacity(0.08))
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            if let summary = seasonSummary {
                Text(summary)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(CinemaTheme.muted)
                    .padding(.horizontal, 20)
            }
            if (model.detail?.episodes.count ?? 0) > 3 {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                    TextField("ابحث عن حلقة", text: $episodeQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                    if !episodeQuery.isEmpty {
                        Button {
                            episodeQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(CinemaTheme.surface, in: Capsule())
                .padding(.horizontal, 20)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(playlist) { entry in
                        Button {
                            Haptics.tap()
                            episode = entry
                            Task {
                                qualityFilter = nil
                                languageFilter = nil
                                await model.loadStreams(id: entry.id, type: item.type)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                RemoteImage(url: entry.posterURL ?? entry.backdropURL)
                                    .frame(width: 168, height: 96)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(
                                                episode?.id == entry.id ? CinemaTheme.accent : CinemaTheme.hairline,
                                                lineWidth: episode?.id == entry.id ? 2 : 1
                                            )
                                    )
                                    .overlay(alignment: .topTrailing) {
                                        if watched(entry) {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 15, weight: .bold))
                                                .foregroundStyle(.white)
                                                .background(CinemaTheme.accent, in: Circle())
                                                .padding(6)
                                        }
                                    }
                                Text(entry.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                if let date = entry.releaseInfo, !date.isEmpty {
                                    Text(date)
                                        .font(.system(size: 9))
                                        .foregroundStyle(CinemaTheme.muted)
                                        .lineLimit(1)
                                }
                            }
                            .frame(width: 168)
                        }
                        .buttonStyle(CinemaPressStyle())
                        .contextMenu {
                            Button {
                                Haptics.tap()
                                toggleWatched(entry)
                            } label: {
                                Label(
                                    watched(entry) ? "إلغاء تعليم المشاهدة" : "علّم كمشاهد",
                                    systemImage: "checkmark.circle"
                                )
                            }
                            Button {
                                Haptics.select()
                                UIPasteboard.general.string = entry.name
                                copied = "نُسخ اسم الحلقة"
                            } label: {
                                Label("نسخ اسم الحلقة", systemImage: "doc.on.doc")
                            }
                            Button {
                                Haptics.tap()
                                downloadEpisode(entry)
                            } label: {
                                Label("تنزيل هذه الحلقة", systemImage: "arrow.down.circle")
                            }
                            Button {
                                Haptics.tap()
                                downloadUpcoming(after: entry)
                            } label: {
                                Label("تنزيل ٣ حلقات بعدها", systemImage: "square.stack.3d.down.right")
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func watched(_ episode: CinemaItem) -> Bool {
        LibraryModel.shared.progress.contains { entry in
            entry.item.id == item.id && entry.fraction >= 0.9 && entry.episodeLabel == episode.name
        }
    }

    /// Downloads one episode: asks its addons for a link the same way pressing
    /// play does, then hands it to the queue on the device.
    private func downloadEpisode(_ entry: CinemaItem) {
        copied = "جارٍ جلب مصدر \(entry.name)…"
        Task {
            let streams = await CinemaAPI.shared.freshStreams(for: entry.id, type: item.type)
            guard let best = streams.first(where: { $0.isPlayable }) else {
                await MainActor.run { copied = "لا رابط قابل للتنزيل لهذه الحلقة" }
                return
            }
            await MainActor.run {
                DownloadManager.shared.start(
                    title: "\(item.name) · \(entry.name)",
                    urlString: best.url,
                    headers: best.headers ?? [:]
                )
                // The queue refuses a link it cannot fetch, and saying "أُضيفت"
                // over a refusal is the reason a download looked like it vanished.
                if let refusal = DownloadManager.shared.refusal, !refusal.isEmpty {
                    copied = refusal
                } else {
                    copied = "أُضيفت \(entry.name) إلى التنزيل"
                    Haptics.select()
                }
            }
        }
    }

    /// Queues the three episodes that follow the one tapped, inside the season
    /// on screen: a season has its own numbering, so the whole episode list
    /// would have queued the first episodes of the next season.
    private func downloadUpcoming(after entry: CinemaItem) {
        let entries = playlist
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        let upcoming = Array(entries.dropFirst(index + 1).prefix(3))
        guard !upcoming.isEmpty else {
            copied = "لا حلقات بعد \(entry.name)"
            return
        }
        copied = "جارٍ جلب مصادر \(upcoming.count) حلقات…"
        Task {
            var picks: [(title: String, url: String, headers: [String: String])] = []
            for next in upcoming {
                let streams = await CinemaAPI.shared.freshStreams(for: next.id, type: item.type)
                // isPlayable, not "no external URL": a torrent row has no page but
                // no file either, and picking it queued nothing and said nothing.
                guard let best = streams.first(where: { $0.isPlayable }) else { continue }
                picks.append(("\(item.name) · \(next.name)", best.url, best.headers ?? [:]))
            }
            await MainActor.run {
                var added = 0
                for pick in picks {
                    DownloadManager.shared.start(
                        title: pick.title,
                        urlString: pick.url,
                        headers: pick.headers
                    )
                    if DownloadManager.shared.refusal == nil { added += 1 }
                }
                copied = added == 0
                    ? (DownloadManager.shared.refusal ?? "لم يُعثر على رابط لحلقة قادمة")
                    : "أُضيفت \(added) من \(upcoming.count) حلقات إلى التنزيل"
                EventLog.shared.add("download", "حلقات بعد \(entry.name): \(added)/\(upcoming.count)")
                if added > 0 { Haptics.select() }
            }
        }
    }

    /// Marks one episode watched, or takes that mark back.
    private func toggleWatched(_ entry: CinemaItem) {
        if watched(entry) {
            Task {
                _ = await CinemaAPI.shared.removeProgress(
                    itemId: item.id,
                    videoLabel: entry.name
                )
                await LibraryModel.shared.load()
            }
        } else {
            let minutes: Int64 = 100 * 60 * 1000
            CinemaAPI.shared.saveProgress(
                item: item,
                positionMs: minutes,
                durationMs: minutes,
                videoId: entry.id,
                videoLabel: entry.name
            )
            Task { await LibraryModel.shared.load() }
        }
    }

    /// The season on screen, so the summary line follows the chips.
    private var currentSeason: Int? {
        season ?? model.detail?.seasons.first
    }

    private var seasonSummary: String? {
        guard let value = currentSeason, let detail = model.detail else { return nil }
        let inSeason = detail.episodes.filter { entry in
            let parts = entry.id.split(separator: ":")
            guard parts.count >= 2, let number = Int(parts[parts.count - 2]) else { return false }
            return number == value
        }
        guard !inSeason.isEmpty else { return nil }
        let seen = inSeason.filter { watched($0) }.count
        return "شوهدت \(seen) من \(inSeason.count) حلقة في هذا الموسم"
    }

    /// The addons that returned a source here, for the filter chips. A switched-off
    /// addon leaves the chips row with its links.
    private var addonNames: [String] {
        Array(Set(model.streams.filter { !offAddons.contains($0.addon) }.map(\.addon))).sorted()
    }

    /// The languages this page's links actually claim, so the chips only offer
    /// what is here: an empty row of languages would be noise.
    private var languageOrder: [String] {
        var present = Set<String>()
        var unknown = false
        for stream in model.streams where !offAddons.contains(stream.addon) {
            let codes = StreamLanguage.codes(for: stream)
            if codes.isEmpty {
                unknown = true
            } else {
                present.formUnion(codes)
            }
        }
        var order = StreamLanguage.entries.map(\.id).filter { present.contains($0) }
        if unknown { order.append(StreamLanguage.unknown) }
        return order
    }

    /// Links the viewer can actually see: not hidden, and not from a stopped addon.
    private var visibleStreamCount: Int {
        model.streams.filter {
            !hiddenSources.contains($0.url) && !offAddons.contains($0.addon)
        }.count
    }

    private func addonChip(_ title: String, _ value: String?) -> some View {
        Button {
            Haptics.select()
            withAnimation(.easeInOut(duration: 0.15)) { addonFilter = value }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(addonFilter == value ? .black : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background {
                    Capsule().fill(
                        addonFilter == value ? CinemaTheme.accent : Color.white.opacity(0.08)
                    )
                }
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let value {
                Button {
                    toggleAddon(value)
                } label: {
                    Label("إطفاء \(value)", systemImage: "power")
                }
            }
        }
    }

    // MARK: - Source controls

    /// One menu for everything the viewer can do to the list itself.
    private var sourcesMenu: some View {
        Menu {
            Button {
                Haptics.tap()
                Task { await model.loadStreams(id: episode?.id ?? item.id, type: item.type) }
            } label: {
                Label("إعادة جلب المصادر", systemImage: "arrow.clockwise")
            }
            if !hiddenSources.isEmpty {
                Button {
                    Haptics.tap()
                    showAllSources()
                } label: {
                    Label("إظهار \(hiddenSources.count) رابطًا مخفيًا", systemImage: "eye")
                }
            }
            if !offAddons.isEmpty {
                Button {
                    Haptics.tap()
                    offAddons = []
                    SourcePrefs.resetAddons()
                } label: {
                    Label("تشغيل \(offAddons.count) إضافة متوقفة", systemImage: "power")
                }
            }
            Button {
                Haptics.select()
                compactSources.toggle()
            } label: {
                Label(
                    compactSources ? "عرض عريض" : "عرض مضغوط",
                    systemImage: compactSources ? "rectangle.expand.vertical" : "rectangle.compress.vertical"
                )
            }
        } label: {
            Label("خيارات المصادر", systemImage: "slider.horizontal.3")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CinemaTheme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
        }
    }

    private func groupKey(_ quality: String) -> String { "quality:" + quality }

    /// A quality group shows its first forty rows and the rest on request: a source
    /// list of three hundred links must not build three hundred views to open.
    private func groupLimit(_ quality: String) -> Int {
        expandedGroups.contains(quality) ? Int.max : 40
    }

    private func foldGroup(_ quality: String) {
        let key = groupKey(quality)
        if foldedGroups.contains(key) {
            foldedGroups.remove(key)
        } else {
            foldedGroups.insert(key)
        }
        SourcePrefs.fold(key, foldedGroups.contains(key))
    }

    private func hide(_ stream: StreamChoice) {
        Haptics.tap()
        hiddenSources.insert(stream.url)
        SourcePrefs.hide(stream.url, true)
    }

    private func showAllSources() {
        hiddenSources = []
        SourcePrefs.resetHiding()
    }

    /// Switches one addon's links on or off everywhere, and stops asking it.
    private func toggleAddon(_ name: String) {
        Haptics.select()
        let turningOff = !offAddons.contains(name)
        if turningOff {
            offAddons.insert(name)
        } else {
            offAddons.remove(name)
        }
        SourcePrefs.setAddon(name, on: !turningOff)
        if turningOff, addonFilter == name { addonFilter = nil }
    }

    /// The link this title last played with, marked in the list.
    private var lastPlayedURL: String? {
        UserDefaults.standard.string(forKey: "cinemax.lastSource." + item.id)
    }

    /// Remembers the chosen link so the next visit marks it.
    private func remember(_ stream: StreamChoice) {
        UserDefaults.standard.set(stream.url, forKey: "cinemax.lastSource." + item.id)
    }

    /// The watch button does not trust the first row blindly: with racing on, the top
    /// few links are probed in parallel and the first that really serves bytes plays.
    private func playBest() {
        // Nothing was answered for the series id: the page opens on the episode
        // it should, asks for that episode's links, and then plays them.
        if playableStreams.isEmpty {
            guard !autoPicked, let next = episodeToOpenOn() else { return }
            autoPicked = true
            episode = next
            Task {
                await model.loadStreams(id: next.id, type: item.type)
                await MainActor.run {
                    if playableStreams.isEmpty {
                        copied = "لا رابط لهذه الحلقة"
                    } else {
                        playBest()
                    }
                }
            }
            return
        }
        guard let first = playableStreams.first else { return }
        guard raceSources, playableStreams.count > 1 else {
            play(first)
            return
        }
        Task {
            let candidates = Array(playableStreams.prefix(3))
            let winner = await StreamRacer.shared.firstPlayable(candidates) ?? first
            await MainActor.run {
                if winner.url != first.url {
                    EventLog.shared.add("race", "فاز \(winner.addon) على \(first.addon)")
                    Haptics.select()
                }
                play(winner)
            }
        }
    }

    /// Remembers the chosen link so the next visit marks it, and picks an adaptive
    /// link's rendition before the player opens instead of letting it guess.
    private func play(_ stream: StreamChoice) {
        remember(stream)
        guard StreamExpiry.isExpiring(stream.url) else {
            launchPlayback(stream)
            return
        }
        // The signature on this link is nearly gone: ask the addon for a fresh one and
        // play that instead of handing the player a URL that will 403 mid-film.
        EventLog.shared.add("sources", "رابط قارب على الانتهاء من \(stream.addon)")
        Task {
            let fresh = await CinemaAPI.shared.freshStreams(
                for: episode?.id ?? item.id,
                type: item.type
            )
            let replacement = fresh.first { $0.addon == stream.addon && $0.isPlayable }
                ?? fresh.first { $0.isPlayable }
                ?? stream
            await MainActor.run {
                if replacement.url != stream.url {
                    EventLog.shared.add("sources", "جُدّد رابط \(replacement.addon)")
                }
                launchPlayback(replacement)
            }
        }
    }

    private func launchPlayback(_ stream: StreamChoice) {
        // The film opens at once. Picking an adaptive link's rendition first was
        // a network request of several seconds before any picture appeared, and
        // both players adapt a master playlist themselves; the setting turns the
        // pre-pick back on when a fixed rendition is wanted.
        guard CinemaxPrefs.hlsRendition, HLSParser.shared.isHLS(stream.url) else {
            playbackEngine = CinemaxPrefs.engine(for: stream.url)
            withAnimation(.easeInOut(duration: 0.15)) { playing = stream }
            return
        }
        // Choosing a rendition is a network request of a few seconds; the page
        // says so instead of looking frozen with nothing on it.
        opening = true
        Task {
            let resolved = await HLSParser.shared.bestStream(
                for: stream.url,
                headers: stream.headers ?? [:],
                preferredQuality: CinemaxPrefs.preferredQuality
            )
            await MainActor.run {
                var chosen = stream
                if let resolved {
                    chosen.url = resolved.url
                    EventLog.shared.add("hls", "\(resolved.label) ← \(stream.addon)")
                }
                playbackEngine = CinemaxPrefs.engine(for: chosen.url)
                opening = false
                withAnimation(.easeInOut(duration: 0.15)) { playing = chosen }
            }
        }
    }

    /// Warms the next episode's sources while the viewer is still deciding, so the
    /// next tap shows a ready list instead of asking every addon again.
    private func prefetchNextEpisode() {
        guard prefetchNext, let detail = model.detail, !detail.episodes.isEmpty else { return }
        let anchor = episode?.id ?? item.id
        guard let index = detail.episodes.firstIndex(where: { $0.id == anchor }),
              index + 1 < detail.episodes.count else { return }
        let next = detail.episodes[index + 1]
        guard prefetchedEpisode != next.id else { return }
        prefetchedEpisode = next.id
        Task {
            _ = try? await CinemaAPI.shared.streamsReport(for: next.id, type: item.type)
            EventLog.shared.add("prefetch", "جهّز مصادر \(next.name)")
        }
    }

    private var qualityOrder: [String] {
        let known = ["4K", "1080p", "720p", "480p"]
        let present = Set(model.streams.map { stream -> String in
            guard let quality = stream.quality else { return "أخرى" }
            return known.contains(quality) ? quality : "أخرى"
        })
        return known.filter { present.contains($0) } + (present.contains("أخرى") ? ["أخرى"] : [])
    }

    private func qualityWeight(_ quality: String?) -> Double {
        switch quality ?? "" {
        case "4K": return 8
        case "1080p": return 6
        case "720p": return 4
        case "480p": return 2
        default: return 1
        }
    }

    /// Quality stays the main signal; the measured speed breaks ties upwards, so a
    /// fast 1080p can pass a crawling 4K but quality is never ignored.
    private func streamScore(_ stream: StreamChoice) -> Double {
        var score = qualityWeight(stream.quality)
        // With the automatic engine, a link the system player reads leads: it plays
        // with the correct shape in both orientations, so a container only libmpv
        // reads should not win the button unless it is genuinely better.
        if CinemaxPrefs.playerEngine == "auto", CinemaxPrefs.systemReadable(stream.url) {
            score += 2
        }
        if let speed = speeds[stream.url] {
            score += min(speed, 20.0) / 5.0
        }
        // A tier the viewer asked for climbs above the rest without hiding anything.
        if let preferred = preferredTier, stream.quality == preferred {
            score += 3
        }
        // What this device measured beats any guess: an addon that answers quickly
        // is worth up to three points, an adaptive link a little, a proxy less.
        if let ms = addonLatency[stream.addon], ms > 0 {
            score += max(0, Double(3_000 - min(ms, 3_000)) / 1_000.0)
        }
        if HLSParser.shared.isHLS(stream.url) { score += 0.4 }
        if isProxied(stream) { score -= 1 }
        // What this link itself did last time: a recent failure drops it below
        // the rest, a link that played rises, and both stay small next to the
        // quality, so nothing that works is hidden by its own history.
        if let health = linkHealth[stream.url] {
            score += Double(health) / 50.0
        }
        return score
    }

    private var preferredTier: String? {
        let value = CinemaxPrefs.preferredQuality
        return value == "auto" ? nil : value
    }

    private func isProxied(_ stream: StreamChoice) -> Bool {
        let url = stream.url.lowercased()
        let title = (stream.title + " " + stream.addon).lowercased()
        let host = url.split(separator: "/").dropFirst(2).first.map(String.init) ?? ""
        return title.contains("proxy") || host.contains("prox")
            || url.contains("proxy") || url.contains("?proxy") || url.contains("&proxy")
    }

    /// Rows the player may use: a link this app can open, never a page for the
    /// browser and never a torrent that waits for an engine it has not got.
    private var playableStreams: [StreamChoice] {
        filteredStreams.filter { $0.isPlayable }
    }

    private var filteredStreams: [StreamChoice] {
        let known = ["4K", "1080p", "720p", "480p"]
        let list = model.streams.filter { stream in
            if hiddenSources.contains(stream.url) { return false }
            if offAddons.contains(stream.addon) { return false }
            if let addonFilter, stream.addon != addonFilter { return false }
            if let languageFilter {
                let codes = StreamLanguage.codes(for: stream)
                if languageFilter == StreamLanguage.unknown {
                    if !codes.isEmpty { return false }
                } else if !codes.contains(languageFilter), !codes.contains("multi") {
                    // A link that says "متعدد" answers for every language asked.
                    return false
                }
            }
            guard let qualityFilter else { return true }
            let tier = stream.quality.flatMap { known.contains($0) ? $0 : nil } ?? "أخرى"
            return tier == qualityFilter
        }
        // The score of every row is measured once, not once per comparison: the
        // sort used to call streamScore inside its own comparator, which lowercased
        // two URLs and read the speed and expiry of both on every step.
        var scores: [String: Double] = [:]
        for stream in list { scores[stream.url] = streamScore(stream) }
        // The viewer picks whether quality or the measured speed leads the list.
        var sorted: [StreamChoice]
        // Speeds are compared in fixed steps of a twentieth of a megabyte, so the
        // ordering is a strict weak order. The old tolerance form mixed speeds
        // and scores and was not transitive, which Swift treats as undefined
        // behaviour: it could crash, and it reordered rows on every pass.
        func speedBucket(_ value: Double) -> Int {
            guard value.isFinite else { return 0 }
            return Int((max(-1_000_000, min(1_000_000, value)) * 20).rounded())
        }
        if CinemaxPrefs.speedFirst {
            sorted = list.sorted { lhs, rhs in
                let left = speedBucket(speeds[lhs.url] ?? 0)
                let right = speedBucket(speeds[rhs.url] ?? 0)
                if left != right { return left > right }
                return (scores[lhs.url] ?? 0) > (scores[rhs.url] ?? 0)
            }
        } else {
            sorted = list.sorted { (scores[$0.url] ?? 0) > (scores[$1.url] ?? 0) }
        }
        // The link this title played with last time goes back to the top.
        if let remembered = lastPlayedURL,
           let index = sorted.firstIndex(where: { $0.url == remembered }),
           index > 0 {
            let entry = sorted.remove(at: index)
            sorted.insert(entry, at: 0)
        }
        // A pinned link is the viewer's own choice, so it leads even the link
        // that played last: the source that works for them is the first tap.
        if let pinned = pinnedURL,
           let index = sorted.firstIndex(where: { $0.url == pinned }),
           index > 0 {
            let entry = sorted.remove(at: index)
            sorted.insert(entry, at: 0)
        }
        return sorted
    }

    private struct StreamGroup: Identifiable {
        let id: String
        let streams: [StreamChoice]
    }

    private var groupedStreams: [StreamGroup] {
        var order: [String] = []
        var buckets: [String: [StreamChoice]] = [:]
        for stream in filteredStreams {
            let key = stream.quality ?? "أخرى"
            if buckets[key] == nil {
                buckets[key] = []
                order.append(key)
            }
            buckets[key]?.append(stream)
        }
        return order.map { StreamGroup(id: $0, streams: buckets[$0] ?? []) }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                Haptics.select()
                withAnimation(.easeInOut(duration: 0.2)) { sourcesCollapsed.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(
                        episode == nil
                            ? "مصادر المشاهدة (\(model.streams.count))"
                            : "مصادر \(episode?.name ?? "") (\(model.streams.count))"
                    )
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    Image(systemName: sourcesCollapsed ? "chevron.left" : "chevron.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(CinemaTheme.muted)
                    Spacer()
                    Text(sourcesCollapsed ? "إظهار" : "إخفاء")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !sourcesCollapsed, !model.loadingStreams {
                HStack(spacing: 6) {
                    Text(
                        ArabicCount.text(
                            visibleStreamCount,
                            one: "رابط",
                            two: "رابطان",
                            few: "روابط",
                            many: "رابطًا"
                        )
                        + " من "
                        + ArabicCount.text(
                            addonNames.count,
                            one: "مصدر",
                            two: "مصدران",
                            few: "مصادر",
                            many: "مصدرًا"
                        )
                    )
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(CinemaTheme.muted)
                    if !model.failures.isEmpty {
                        Text("· \(model.failures.count) لم يستجب")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(CinemaTheme.favourite)
                    }
                    if let seconds = model.firstResultSeconds {
                        Text(String(format: "· أول مصدر في %.1f ث", seconds))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(CinemaTheme.accent)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)

                HStack(spacing: 10) {
                    sourcesMenu
                    Text(compactSources ? "عرض مضغوط" : "عرض عريض")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    if !hiddenSources.isEmpty {
                        Text("· \(hiddenSources.count) مخفي")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    if !offAddons.isEmpty {
                        Text("· \(offAddons.count) إضافة متوقفة")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(CinemaTheme.favourite)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                if !model.failures.isEmpty {
                    Text(failureNote)
                        .font(.system(size: 10))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineLimit(2)
                        .padding(.horizontal, 20)
                }
            }
            if sourcesCollapsed {
                EmptyView()
            } else if model.loadingStreams {
                HStack(spacing: 8) {
                    ProgressView().tint(CinemaTheme.accent)
                    Text("جارٍ جلب المصادر… أول ما يصل يظهر فورًا")
                        .font(.system(size: 13))
                        .foregroundStyle(CinemaTheme.muted)
                }
                .padding(.horizontal, 20)
                Text("كل إضافة تُسأل بالتوازي، وأي إضافة تتأخر أكثر من ٧ ثوانٍ يُكمل البحث بدونها.")
                    .font(.system(size: 10))
                    .foregroundStyle(CinemaTheme.muted)
                    .padding(.horizontal, 20)
            } else if model.streams.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("لا يوجد رابط مباشر لهذا العنوان من إضافاتك.")
                        .font(.system(size: 13))
                        .foregroundStyle(CinemaTheme.muted)
                    if !model.failures.isEmpty {
                        Text(failureNote)
                            .font(.system(size: 10))
                            .foregroundStyle(CinemaTheme.favourite)
                            .lineLimit(3)
                    }
                    Button {
                        Haptics.tap()
                        Task {
                            await model.loadStreams(id: episode?.id ?? item.id, type: item.type)
                        }
                    } label: {
                        Text("أعد المحاولة")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background(CinemaTheme.accent, in: Capsule())
                    }
                    .buttonStyle(CinemaPressStyle())
                }
                .padding(.horizontal, 20)
            } else if filteredStreams.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("كل الروابط مخفية أو إضافتها متوقفة.")
                        .font(.system(size: 13))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        Button {
                            Haptics.tap()
                            showAllSources()
                        } label: {
                            Text("إظهار كل الروابط")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(CinemaTheme.accent, in: Capsule())
                        }
                        .buttonStyle(CinemaPressStyle())
                        if !offAddons.isEmpty {
                            Button {
                                Haptics.tap()
                                offAddons = []
                                SourcePrefs.resetAddons()
                            } label: {
                                Text("تشغيل كل الإضافات")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
                            }
                            .buttonStyle(CinemaPressStyle())
                        }
                    }
                }
                .padding(.horizontal, 20)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        qualityChip("الكل", nil)
                        ForEach(qualityOrder, id: \.self) { quality in
                            qualityChip(quality, quality)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                if languageOrder.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            languageChip("كل اللغات", nil)
                            ForEach(languageOrder, id: \.self) { code in
                                languageChip(StreamLanguage.name(code), code)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                if addonNames.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            addonChip("كل الإضافات", nil)
                            ForEach(addonNames, id: \.self) { name in
                                addonChip(name, name)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                // Both containers are lazy: the page used to build every one of
                // the fifty-four rows, each with its own poster and buttons, the
                // moment it opened instead of as the list scrolled into view.
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(groupedStreams) { group in
                        LazyVStack(alignment: .leading, spacing: 8) {
                            Button {
                                Haptics.select()
                                withAnimation(.easeInOut(duration: 0.15)) { foldGroup(group.id) }
                            } label: {
                                HStack(spacing: 6) {
                                    Image(
                                        systemName: foldedGroups.contains(groupKey(group.id))
                                            ? "chevron.left"
                                            : "chevron.down"
                                    )
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(CinemaTheme.muted)
                                    Text("\(group.id) · \(group.streams.count)")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.muted)
                                    Spacer()
                                    if foldedGroups.contains(groupKey(group.id)) {
                                        Text("فتح")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(CinemaTheme.accent)
                                    }
                                }
                                .padding(.horizontal, 20)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if !foldedGroups.contains(groupKey(group.id)) {
                                ForEach(group.streams.prefix(groupLimit(group.id))) { stream in
                                    sourceRow(stream)
                                }
                                if group.streams.count > groupLimit(group.id) {
                                    Button {
                                        Haptics.select()
                                        withAnimation(.easeInOut(duration: 0.15)) {
                                            _ = expandedGroups.insert(group.id)
                                        }
                                    } label: {
                                        Text(
                                            "عرض بقية \(group.id) (\(group.streams.count - groupLimit(group.id)))"
                                        )
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.accent)
                                        .padding(.vertical, 4)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func qualityChip(_ title: String, _ value: String?) -> some View {
        Button {
            Haptics.select()
            withAnimation(.easeInOut(duration: 0.15)) { qualityFilter = value }
            SourceFilterMemory.store("cinemax.lastQuality", value)
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(qualityFilter == value ? .black : .white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background {
                    Capsule().fill(qualityFilter == value ? CinemaTheme.accent : Color.white.opacity(0.08))
                }
        }
        .buttonStyle(.plain)
    }

    /// A language the links on this page carry. «عربي» keeps the rows that say
    /// Arabic or «متعدد», because a dubbed row labelled multi is Arabic too when
    /// the film is an Arabic release.
    private func languageChip(_ title: String, _ value: String?) -> some View {
        Button {
            Haptics.select()
            withAnimation(.easeInOut(duration: 0.15)) { languageFilter = value }
            SourceFilterMemory.store("cinemax.lastLanguage", value)
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(languageFilter == value ? .black : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background {
                    Capsule().fill(languageFilter == value ? CinemaTheme.accent : Color.white.opacity(0.08))
                }
        }
        .buttonStyle(.plain)
    }

    private func sourceRow(_ stream: StreamChoice) -> some View {
        Button {
            Haptics.tap()
            // A torrent row is prepared by the engine inside the app now: the
            // player is handed the local link the engine serves, and a source the
            // engine cannot prepare says why instead of doing nothing at all.
            if stream.isTorrent, !stream.isPlayable, stream.externalUrl == nil {
                guard let hash = stream.infoHash, !hash.isEmpty else {
                    copied = "هذا المصدر لا يحمل رابطًا مباشرًا ولا بصمة تورنت."
                    return
                }
                copied = "جارٍ تحضير التورنت…"
                let fileIdx = stream.fileIdx ?? -1
                let name = stream.title
                Task { @MainActor in
                    do {
                        let link = try await CinemaAPI.shared.torrentURL(
                            infoHash: hash,
                            fileIdx: fileIdx,
                            filename: name
                        )
                        var local = stream
                        local.url = link
                        local.headers = nil
                        local.note = "P2P من الجهاز"
                        copied = nil
                        play(local)
                    } catch {
                        copied = "تعذر تشغيل التورنت: " + error.localizedDescription
                    }
                }
                return
            }
            // A torrent row has no file this app opens: the magnet is handed to
            // a torrent client the viewer already installed, and a phone without
            // one is told exactly that, instead of the tap doing nothing at all.
            if !stream.isPlayable, stream.externalUrl == nil {
                let hash = stream.infoHash ?? ""
                let magnet = stream.url.hasPrefix("magnet:")
                    ? stream.url
                    : (hash.isEmpty ? "" : "magnet:?xt=urn:btih:" + hash)
                if let url = URL(string: magnet) {
                    UIApplication.shared.open(url, options: [:]) { opened in
                        guard !opened else { return }
                        Task { @MainActor in
                            copied = "مصدر تورنت: ثبّت تطبيق تورنت ليفتح الرابط، أو اختر مصدرًا مباشرًا."
                        }
                    }
                } else {
                    copied = "هذا المصدر يحتاج محرّك تورنت، ولا رابط فيه."
                }
                return
            }
            // A row that only points at a page opens that page, instead of trying to
            // play something that was never a file and failing without a word.
            if let external = stream.externalUrl, let url = URL(string: external) {
                detailSheet = .web(url)
                return
            }
            play(stream)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(stream.addon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(stream.title)
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineLimit(2)
                }
                Spacer()
                if stream.url == playableStreams.first?.url, stream.url != lastPlayedURL {
                    CinemaPill(text: "موصى به")
                }
                if stream.url == lastPlayedURL {
                    CinemaPill(text: "آخر ما شغّلت", tint: CinemaTheme.muted)
                }
                if stream.url == pinnedURL {
                    CinemaPill(text: "مثبّت")
                }
                if let size = stream.size {
                    CinemaPill(text: size, tint: CinemaTheme.muted)
                }
                if let speed = speeds[stream.url] {
                    CinemaPill(text: String(format: "⚡ %.1f MB/s", speed), tint: speed > 1.5 ? CinemaTheme.accent : CinemaTheme.muted)
                }
                if let quality = stream.quality {
                    CinemaPill(text: quality)
                }
                // The language the addon printed in its own title, so a viewer
                // sees «عربي» before opening anything.
                if let language = StreamLanguage.primary(for: stream) {
                    CinemaPill(text: language, tint: CinemaTheme.muted)
                }
                if let note = stream.note {
                    CinemaPill(text: note, tint: CinemaTheme.muted)
                }
                if StreamExpiry.isExpiring(stream.url) {
                    CinemaPill(text: "ينتهي قريبًا", tint: CinemaTheme.favourite)
                }
                if isProxied(stream) {
                    CinemaPill(text: "بروكسي", tint: CinemaTheme.muted)
                }
                if playing?.url == stream.url {
                    ProgressView().tint(CinemaTheme.accent)
                } else if stream.externalUrl != nil {
                    Image(systemName: "safari")
                        .font(.system(size: 20))
                        .foregroundStyle(CinemaTheme.muted)
                } else {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .padding(compactSources ? 10 : 14)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        playing?.url == stream.url ? CinemaTheme.accent : CinemaTheme.hairline,
                        lineWidth: playing?.url == stream.url ? 1.5 : 1
                    )
            )
        }
        .buttonStyle(CinemaPressStyle())
        .accessibilityElement(children: .ignore)
        // A row with no quality said «… .  » with an empty piece at the end,
        // which VoiceOver read as a pause before the hint.
        .accessibilityLabel(
            [stream.addon, stream.title, stream.quality ?? ""]
                .filter { !$0.isEmpty }
                .joined(separator: ". ")
        )
        .accessibilityHint("تشغيل هذا المصدر")
        .contextMenu {
            Button {
                Haptics.select()
                let next = pinnedURL == stream.url ? nil : stream.url
                pinnedURL = next
                SourcePin.store(next, for: item.id)
            } label: {
                Label(
                    pinnedURL == stream.url ? "ألغِ تثبيت هذا المصدر" : "ثبّت هذا المصدر",
                    systemImage: pinnedURL == stream.url ? "pin.slash" : "pin"
                )
            }
            Button {
                Haptics.tap()
                hide(stream)
            } label: {
                Label("إخفاء هذا الرابط", systemImage: "eye.slash")
            }
            Button {
                toggleAddon(stream.addon)
            } label: {
                Label("إطفاء \(stream.addon)", systemImage: "power")
            }
            Divider()
            Button {
                DownloadManager.shared.start(
                    title: item.name,
                    urlString: stream.url,
                    headers: stream.headers ?? [:]
                )
                Haptics.tap()
            } label: {
                Label("تنزيل على الجهاز", systemImage: "arrow.down.circle")
            }
            Button {
                UIPasteboard.general.string = stream.url
                Haptics.tap()
            } label: {
                Label("نسخ الرابط", systemImage: "doc.on.doc")
            }
        }
    }
}

// MARK: - Event log

/// A ring buffer of what the app did and what went wrong, kept on the device, so a
/// problem can be reported with its history instead of a guess.
@MainActor
final class EventLog: ObservableObject {
    static let shared = EventLog()

    struct Entry: Identifiable, Codable {
        let id: String
        let at: Date
        let tag: String
        let text: String
    }

    @Published private(set) var entries: [Entry] = []

    private let limit = 200
    private let key = "cinemax.eventLog.v1"

    /// One formatter for the exported history: building one per line did the
    /// same work two hundred times for one paragraph of text.
    private static let stamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm:ss"
        return formatter
    }()

    private init() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let stored = try? JSONDecoder().decode([Entry].self, from: data) else { return }
        entries = stored
    }

    func add(_ tag: String, _ text: String) {
        entries.insert(Entry(id: UUID().uuidString, at: Date(), tag: tag, text: text), at: 0)
        if entries.count > limit {
            entries.removeLast(entries.count - limit)
        }
        persist()
    }

    func clear() {
        entries = []
        persist()
    }

    /// The whole history as plain text, ready to be pasted into a message.
    var text: String {
        let formatter = Self.stamp
        return entries
            .map { "\(formatter.string(from: $0.at)) [\($0.tag)] \($0.text)" }
            .joined(separator: "\n")
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Instant search

/// A small index of everything the app already knows about: the rows on screen,
/// the library, the viewer's lists and the downloads. Typing is answered from
/// memory before the addons reply, and it keeps answering with no network.
@MainActor
final class SearchIndex: ObservableObject {
    static let shared = SearchIndex()

    private struct Entry {
        let item: CinemaItem
        let normalized: String
        let words: [String]
        /// The synopsis, folded: an Arabic description is what makes an Arabic
        /// query find a title whose name is still in English.
        let about: String
    }

    @Published private(set) var count = 0

    private var entries: [String: Entry] = [:]
    private var builtAt: Date?

    /// Rebuilds at most every two minutes, so it tracks new rows without work.
    func refresh() {
        if let builtAt, Date().timeIntervalSince(builtAt) < 120 { return }
        rebuild()
    }

    func rebuild() {
        var fresh: [String: Entry] = [:]
        func add(_ item: CinemaItem) {
            guard !item.name.isEmpty else { return }
            let normalized = Self.normalize(item.name)
            guard !normalized.isEmpty else { return }
            fresh[item.id] = Entry(
                item: item,
                normalized: normalized,
                words: normalized.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == ":" }).map(String.init),
                about: Self.normalize(item.overview ?? "")
            )
        }
        HomeModel.shared.shelves.forEach { $0.items.forEach(add) }
        if let smart = HomeModel.shared.smartShelf { smart.items.forEach(add) }
        LibraryModel.shared.favorites.forEach(add)
        LibraryModel.shared.progress.forEach { add($0.item) }
        ListsStore.shared.lists.forEach { $0.items.forEach(add) }
        entries = fresh
        count = fresh.count
        builtAt = Date()
    }

    /// Folds the letters Arabic is typed with and without: hamza, taa marbuta,
    /// alef maqsura, diacritics and tatweel all end up as one letter. It is
    /// shared with the self test, which proves the folding before a search runs.
    static func normalize(_ text: String) -> String {
        var value = text.folding(
            options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
            locale: nil
        )
        let folds = [
            ("أ", "ا"), ("إ", "ا"), ("آ", "ا"), ("ٱ", "ا"),
            ("ة", "ه"), ("ى", "ي"), ("ؤ", "و"), ("ئ", "ي"), ("ـ", "")
        ]
        for (from, to) in folds {
            value = value.replacingOccurrences(of: from, with: to)
        }
        value = value.filter { character in
            guard let scalar = character.unicodeScalars.first else { return false }
            return !(0x064B...0x0652).contains(scalar.value)
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func search(_ query: String, limit: Int = 24) -> [CinemaItem] {
        let needle = Self.normalize(query.trimmingCharacters(in: .whitespacesAndNewlines))
        guard needle.count >= 2 else { return [] }
        var scored: [(item: CinemaItem, score: Double)] = []
        for entry in entries.values {
            guard let score = match(needle, entry) else { continue }
            scored.append((entry.item, score))
        }
        return scored
            .sorted {
                $0.score == $1.score
                    ? $0.item.name.localizedCompare($1.item.name) == .orderedAscending
                    : $0.score > $1.score
            }
            .prefix(limit)
            .map(\.item)
    }

    private func match(_ needle: String, _ entry: Entry) -> Double? {
        let rating = Double(entry.item.rating?.replacingOccurrences(of: ",", with: ".") ?? "") ?? 0
        if entry.normalized == needle { return 120 }
        if entry.normalized.hasPrefix(needle) { return 100 + rating / 100 }
        if entry.words.contains(where: { $0.hasPrefix(needle) }) { return 80 + rating / 100 }
        if entry.normalized.contains(needle) { return 60 + rating / 100 }
        if entry.words.contains(where: { $0.contains(needle) }) { return 45 + rating / 100 }
        // A title whose name is still English is found by its translated Arabic
        // synopsis, lower than a name hit but above the loose letter order.
        if !entry.about.isEmpty, entry.about.contains(needle) { return 30 + rating / 100 }
        // Every typed letter appears in order: this forgives a missed vowel or two.
        if needle.count >= 3, isSubsequence(needle, of: entry.normalized) { return 20 + rating / 100 }
        return nil
    }

    private func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        var cursor = haystack.startIndex
        for character in needle {
            guard let found = haystack[cursor...].firstIndex(of: character) else { return false }
            cursor = haystack.index(after: found)
        }
        return true
    }
}

// MARK: - Search

@MainActor
final class SearchModel: ObservableObject {
    static let shared = SearchModel()

    @Published var results: [CinemaItem] = []
    @Published var loading = false
    @Published var error: String?

    private var task: Task<Void, Never>?
    private var generation = 0

    /// Answers a query from every installed source at once, and paints each
    /// source's hits the moment it arrives instead of waiting for the slowest one.
    /// A newer query cancels the run before it, so an old answer can never
    /// replace a fresh one.
    func run(_ query: String) async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else {
            stop()
            results = []
            lastQuery = nil
            return
        }
        // The same search within a minute is answered from memory. The spinner is
        // stopped with it: before this it stayed on while nothing was fetched,
        // and the "يبحث في كل المصادر" line sat under a list already painted.
        if let last = lastQuery, last.text == text.lowercased(),
           Date().timeIntervalSince(last.at) < 60 {
            task?.cancel()
            task = nil
            loading = false
            error = nil
            results = last.results
            return
        }
        stop()
        generation += 1
        let current = generation
        let token = "search-\(current)"
        loading = true
        error = nil
        let running = Task { [weak self] in
            guard let self else { return }
            let found = await CinemaAPI.shared.searchStreaming(text, token: token) { partial in
                Task { @MainActor in
                    guard self.generation == current else { return }
                    self.results = partial
                }
            }
            await MainActor.run {
                guard self.generation == current else { return }
                self.results = found
                self.lastQuery = (text.lowercased(), found, Date())
                self.loading = false
            }
        }
        task = running
        await running.value
    }

    /// Stops the live search: the sources behind the old query are cancelled
    /// instead of finishing an answer nobody is waiting for.
    func stop() {
        task?.cancel()
        task = nil
        CinemaAPI.shared.cancelSearch("search-\(generation)")
        loading = false
    }

    private var lastQuery: (text: String, results: [CinemaItem], at: Date)?
}

/// The one thing that makes an Arabic query answer: a free TMDB key. The source
/// addons index their catalogues by their English titles, so without a key an
/// Arabic search comes back empty for a reason the screen should say.
struct ArabicSearchHint: View {
    var onSettings: () -> Void = {}

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "character.book.closed")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(CinemaTheme.accent)
            Text("العربية تحتاج مفتاح TMDB")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
            Text("إضافات المصادر تُبحث بعناوينها الإنجليزية. أضف مفتاح TMDB المجاني من الإعدادات ← TMDB لتعود العناوين العربية بوصفها المترجم. والبحث داخل ما حمّلته يعمل بلا مفتاح.")
                .font(.system(size: 13))
                .foregroundStyle(CinemaTheme.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
            Button(action: onSettings) {
                Label("افتح الإعدادات", systemImage: "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(CinemaTheme.accent, in: Capsule())
            }
            .buttonStyle(CinemaPressStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(
            CinemaTheme.surface,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 20)
    }
}

struct SearchView: View {
    @State private var query = ""
    @ObservedObject private var model = SearchModel.shared
    @State private var detailItem: CinemaItem?
    @Environment(\.dismiss) private var dismiss
    /// The search opens with the keyboard up: it is a sheet for searching, and
    /// making the viewer tap the field first is a step for nothing.
    @FocusState private var typing: Bool
    @State private var listItem: CinemaItem?
    @State private var searchTask: Task<Void, Never>?
    @State private var history: [String] = CinemaxPrefs.searchHistory
    @ObservedObject private var index = SearchIndex.shared
    @State private var instant: [CinemaItem] = []
    @AppStorage("cinemax.searchKind") private var kind = "all"
    @AppStorage("cinemax.searchSort") private var sort = "best"

    /// True when the query is typed in Arabic, which the source addons rarely
    /// index: their catalogues answer by their English titles.
    private var arabicTyped: Bool {
        query.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) }
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: CinemaxPrefs.posterMinWidth), spacing: 12)]
    }

    private var visible: [CinemaItem] {
        switch kind {
        case "movie": return model.results.filter { $0.type == "movie" }
        case "series": return model.results.filter { $0.type == "series" }
        case "channel": return model.results.filter { $0.type == "channel" || $0.type == "tv" }
        default: return model.results
        }
    }

    /// Best match first: prefix, then contained, then word matches, then rating.
    private var ranked: [CinemaItem] {
        let list = visible
        switch sort {
        case "az":
            return list.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        case "new":
            return list.sorted { yearValue($0) > yearValue($1) }
        default:
            // Every item is scored once and the query is folded once. The
            // comparison used to fold the query and every name again for each
            // pair, which is what made typing hitch on a long result list.
            let text = SearchIndex.normalize(query)
            guard !text.isEmpty else { return list }
            var scores: [String: Double] = [:]
            scores.reserveCapacity(list.count)
            for item in list { scores[item.id] = score(item, needle: text) }
            return list.sorted { (scores[$0.id] ?? 0) > (scores[$1.id] ?? 0) }
        }
    }

    private func yearValue(_ item: CinemaItem) -> Int {
        guard let raw = item.releaseInfo else { return 0 }
        return Int(raw.prefix(4)) ?? 0
    }

    private func score(_ item: CinemaItem, needle text: String) -> Double {
        // The same folding the local index uses, so «أَلْف» and «الف» rank alike.
        guard !text.isEmpty else { return 0 }
        let name = SearchIndex.normalize(item.name)
        var value = 0.0
        if name.hasPrefix(text) { value += 6 }
        if name.contains(text) { value += 4 }
        for token in text.split(separator: " ") where name.contains(token) {
            value += 1.5
        }
        // An Arabic synopsis from TMDB finds a title whose name is English.
        let about = SearchIndex.normalize(item.overview ?? "")
        if !about.isEmpty, about.contains(text) { value += 1 }
        if let rating = item.rating,
           let number = Double(rating.replacingOccurrences(of: ",", with: ".")) {
            value += number / 10
        }
        return value
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(CinemaTheme.muted)
                        TextField("ابحث عن فيلم أو مسلسل", text: $query)
                            .textFieldStyle(.plain)
                            .foregroundStyle(.white)
                            .submitLabel(.search)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .focused($typing)
                            .onSubmit {
                                Haptics.tap()
                                searchTask?.cancel()
                                searchTask = Task {
                                    await model.run(query)
                                    if query.trimmingCharacters(in: .whitespaces).count >= 2,
                                       !model.results.isEmpty {
                                        CinemaxPrefs.rememberSearch(query)
                                        history = CinemaxPrefs.searchHistory
                                    }
                                }
                            }
                        if !query.isEmpty {
                            Button {
                                Haptics.tap()
                                // The sources behind the cleared query keep
                                // working otherwise, and their late answer would
                                // repaint the list the viewer just emptied.
                                model.stop()
                                query = ""
                                model.results = []
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(CinemaTheme.hairline, lineWidth: 1))
                    .padding(.horizontal, 20)

                    if !history.isEmpty && query.isEmpty {
                        recentSearches
                    }

                    kindChips

                    sortChips

                    if !instantResults.isEmpty {
                        instantResultsSection
                    }

                    if model.loading {
                        HStack(spacing: 8) {
                            ProgressView().tint(CinemaTheme.accent)
                            // The rate of answers is not something the bridge
                            // reports, so the line counts results and nothing
                            // it cannot back up.
                            Text(model.results.isEmpty
                                 ? "يبحث في كل المصادر…"
                                 : "يُتابع · \(model.results.count) نتيجة")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(CinemaTheme.muted)
                            Spacer()
                            Button("إيقاف") {
                                Haptics.tap()
                                model.stop()
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 20)
                    }

                    if let error = model.error, ranked.isEmpty, !model.loading {
                        // A search that failed used to print one grey line and
                        // nothing else: the viewer had to retype the query.
                        VStack(alignment: .leading, spacing: 12) {
                            Text(error)
                                .font(.system(size: 13))
                                .foregroundStyle(CinemaTheme.muted)
                            Button {
                                Haptics.tap()
                                searchTask?.cancel()
                                searchTask = Task { await model.run(query) }
                            } label: {
                                Label("أعد المحاولة", systemImage: "arrow.clockwise")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 9)
                                    .background(CinemaTheme.accent, in: Capsule())
                            }
                            .buttonStyle(CinemaPressStyle())
                        }
                        .padding(20)
                    } else if ranked.isEmpty {
                        if !model.loading {
                            if arabicTyped, CinemaAPI.shared.tmdbKey.isEmpty {
                                ArabicSearchHint {
                                    typing = false
                                    dismiss()
                                    // The sheet closes first, then the settings
                                    // screen opens where the key lives.
                                    CinemaNavigator.shared.tab = 5
                                }
                            } else {
                                emptyState
                            }
                        }
                    } else {
                        Text(
                            ArabicCount.text(
                                ranked.count,
                                one: "نتيجة",
                                two: "نتيجتان",
                                few: "نتائج",
                                many: "نتيجة"
                            )
                            + (model.loading ? " حتى الآن" : "")
                        )
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(CinemaTheme.muted)
                            .padding(.horizontal, 20)
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                            ForEach(ranked) { item in
                                PosterCard(
                                    item: item,
                                    width: CinemaxPrefs.posterMinWidth,
                                    saved: HomeModel.shared.favorites.contains(item.id),
                                    onLongClick: {
                                        Haptics.tap()
                                        HomeModel.shared.toggle(item)
                                    },
                                    onOpen: { detailItem = item }
                                )
                                .contextMenu {
                                    Button {
                                        Haptics.tap()
                                        listItem = item
                                    } label: {
                                        Label("أضف إلى قائمة", systemImage: "text.badge.plus")
                                    }
                                    Button {
                                        Haptics.tap()
                                        HomeModel.shared.toggle(item)
                                    } label: {
                                        Label(
                                            HomeModel.shared.favorites.contains(item.id)
                                                ? "إزالة من المحفوظة"
                                                : "أضف إلى المحفوظة",
                                            systemImage: "heart"
                                        )
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    Spacer(minLength: 120)
                }
                .padding(.top, 8)
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("البحث")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        typing = false
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
            }
            .task {
                index.refresh()
                typing = true
            }
            .onChange(of: query) { _, value in
                // The index is rebuilt once when the screen opens, not on every
                // letter: rebuilding it per keystroke is what made typing wait.
                instant = index.search(value)
                searchTask?.cancel()
                searchTask = Task {
                    try? await Task.sleep(nanoseconds: 320_000_000)
                    guard !Task.isCancelled else { return }
                    // A half-typed query is not a search the viewer made, so it
                    // is no longer written into the recent searches: «م», «مت»,
                    // «متر» used to fill the row with prefixes.
                    await model.run(value)
                }
            }
        }
        .fullScreenCover(item: $detailItem) { DetailView(item: $0) }
        .sheet(item: $listItem) { ListsPickerSheet(item: $0) }
    }

    /// What the index found, minus anything the addons already returned.
    private var instantResults: [CinemaItem] {
        let known = Set(model.results.map(\.id))
        return instant.filter { !known.contains($0.id) }
    }

    private var instantResultsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(CinemaTheme.accent)
                Text("فوري من مكتبتك وإضافاتك")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                Text("\(instantResults.count)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                Spacer()
            }
            .padding(.horizontal, 20)

            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(instantResults) { item in
                    PosterCard(
                        item: item,
                        width: CinemaxPrefs.posterMinWidth,
                        saved: HomeModel.shared.favorites.contains(item.id),
                        onOpen: { detailItem = item }
                    )
                    .contextMenu {
                        Button {
                            Haptics.tap()
                            listItem = item
                        } label: {
                            Label("أضف إلى قائمة", systemImage: "text.badge.plus")
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private var recentSearches: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("آخر ما بحثت عنه")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                Spacer()
                Button("مسح") {
                    CinemaxPrefs.clearSearchHistory()
                    history = []
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(CinemaTheme.muted)
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(history, id: \.self) { entry in
                        Button {
                            Haptics.select()
                            query = entry
                        } label: {
                            Text(entry)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(CinemaTheme.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                Haptics.tap()
                                CinemaxPrefs.removeSearch(entry)
                                history = CinemaxPrefs.searchHistory
                            } label: {
                                Label("حذف هذا البحث", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var kindChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach([("all", "الكل"), ("movie", "أفلام"), ("series", "مسلسلات"), ("channel", "قنوات")], id: \.0) { entry in
                    Button {
                        Haptics.select()
                        withAnimation(.easeInOut(duration: 0.15)) { kind = entry.0 }
                    } label: {
                        Text(entry.1)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(kind == entry.0 ? .black : .white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background {
                                Capsule().fill(kind == entry.0 ? CinemaTheme.accent : Color.white.opacity(0.08))
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private var sortChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach([("best", "الأفضل"), ("new", "الأحدث"), ("az", "أبجدي")], id: \.0) { entry in
                    Button {
                        Haptics.select()
                        withAnimation(.easeInOut(duration: 0.15)) { sort = entry.0 }
                    } label: {
                        Text(entry.1)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(sort == entry.0 ? .black : .white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background {
                                Capsule().fill(
                                    sort == entry.0 ? CinemaTheme.accent : Color.white.opacity(0.08)
                                )
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkle.magnifyingglass")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(CinemaTheme.accent)
            Text(query.isEmpty ? "اكتب حرفين على الأقل للبحث في كل إضافاتك" : "لا نتائج لهذا البحث")
                .font(.system(size: 14))
                .foregroundStyle(CinemaTheme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }
}

// MARK: - Library

@MainActor
final class LibraryModel: ObservableObject {
    static let shared = LibraryModel()

    @Published var favorites: [CinemaItem] = []
    @Published var progress: [ProgressItem] = []
    @Published var segment = 0

    func load() async {
        async let favoritesTask = CinemaAPI.shared.favorites()
        async let progressTask = CinemaAPI.shared.progress()
        favorites = await favoritesTask
        progress = await progressTask
    }
}

struct LibraryView: View {
    @ObservedObject private var model = LibraryModel.shared
    @ObservedObject private var lists = ListsStore.shared
    @State private var detailItem: CinemaItem?
    @State private var listItem: CinemaItem?
    @AppStorage("cinemax.librarySort") private var sort = "recent"
    @State private var query = ""
    @State private var typeFilter = "all"

    private let typeFilters: [(id: String, title: String)] = [
        ("all", "الكل"), ("movie", "أفلام"), ("series", "مسلسلات")
    ]

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: CinemaxPrefs.posterMinWidth), spacing: 12)]
    }

    private var favorites: [CinemaItem] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let scoped = model.favorites.filter(matchesScope)
        let filtered = text.isEmpty
            ? scoped
            : scoped.filter { $0.name.searchContains(text) }
        switch sort {
        case "az": return filtered.sorted { $0.name < $1.name }
        case "rating": return filtered.sorted { ratingValue($0) > ratingValue($1) }
        default: return filtered
        }
    }

    /// The sort button cycles newest → alphabetical → best rated.
    private var sortLabel: String {
        switch sort {
        case "az": return "أبجدي"
        case "rating": return "التقييم"
        case "remaining": return "المتبقي"
        default: return "الأحدث"
        }
    }

    private func ratingValue(_ item: CinemaItem) -> Double {
        guard let raw = item.rating else { return 0 }
        return Double(raw.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var progress: [ProgressItem] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let scoped = model.progress.filter { matchesScope($0.item) }
        let filtered = text.isEmpty
            ? scoped
            : scoped.filter { $0.item.name.searchContains(text) }
        switch sort {
        case "az": return filtered.sorted { $0.item.name < $1.item.name }
        case "remaining": return filtered.sorted { $0.remainingMinutes < $1.remainingMinutes }
        default: return filtered
        }
    }

    /// Narrows the library to films or series, alongside the free-text search.
    private func matchesScope(_ item: CinemaItem) -> Bool {
        typeFilter == "all" || item.type == typeFilter
    }

    private func scopeSuffix(_ id: String) -> String {
        let source = model.segment == 1 ? model.progress.map(\.item) : model.favorites
        let count = id == "all" ? source.count : source.filter { $0.type == id }.count
        return count > 0 ? " · \(count)" : ""
    }

    /// A saved title that is also started shows its progress bar here.
    private func resumeFraction(_ item: CinemaItem) -> Double {
        model.progress.first { $0.item.id == item.id }?.fraction ?? 0
    }

    private var filterNotice: String? {
        let source = model.segment == 1 ? model.progress.map(\.item) : model.favorites
        guard !source.isEmpty, favorites.isEmpty, progress.isEmpty else { return nil }
        return "لا نتائج لهذا الفلتر"
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("", selection: $model.segment) {
                        Text("المحفوظة (\(model.favorites.count))").tag(0)
                        Text("قيد المشاهدة (\(model.progress.count))").tag(1)
                        Text("قوائمي (\(lists.lists.count))").tag(3)
                        Text("التنزيلات (\(DownloadManager.shared.jobs.count))").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                        TextField("ابحث في مكتبتك", text: $query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                        Button {
                            Haptics.select()
                            withAnimation(.easeInOut(duration: 0.15)) {
                                switch sort {
                                case "recent": sort = "az"
                                case "az": sort = "rating"
                                case "rating": sort = "remaining"
                                default: sort = "recent"
                                }
                            }
                        } label: {
                            Text(sortLabel)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CinemaTheme.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(CinemaTheme.surface, in: Capsule())
                    .padding(.horizontal, 20)

                    if model.segment == 0 || model.segment == 1 {
                    HStack(spacing: 8) {
                        ForEach(typeFilters, id: \.id) { filter in
                            Button {
                                Haptics.select()
                                withAnimation(.easeInOut(duration: 0.15)) { typeFilter = filter.id }
                            } label: {
                                Text(filter.title + scopeSuffix(filter.id))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(typeFilter == filter.id ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background {
                                        Capsule().fill(
                                            typeFilter == filter.id ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    }

                    if model.segment == 3 {
                        ListsView(query: $query)
                    } else if model.segment == 2 {
                        DownloadsView()
                    } else if model.segment == 0 {
                        if favorites.isEmpty {
                            empty(
                                filterNotice ?? "لا شيء محفوظ بعد",
                                filterNotice == nil ? "اضغط ♥ على أي عنوان ليظهر هنا." : "غيّر الفلتر أو امسح البحث."
                            )
                        } else {
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                                ForEach(favorites) { item in
                                    PosterCard(
                                        item: item,
                                        width: CinemaxPrefs.posterMinWidth,
                                        progress: resumeFraction(item),
                                        saved: true,
                                        onLongClick: {
                                            Haptics.tap()
                                            listItem = item
                                        },
                                        onOpen: { detailItem = item }
                                    )
                                    .contextMenu {
                                        Button {
                                            Haptics.tap()
                                            listItem = item
                                        } label: {
                                            Label("أضف إلى قائمة", systemImage: "text.badge.plus")
                                        }
                                        Button(role: .destructive) {
                                            Haptics.tap()
                                            removeFavorite(item)
                                        } label: {
                                            Label("إزالة من المحفوظة", systemImage: "heart.slash")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    } else {
                        if progress.isEmpty {
                            empty(
                                filterNotice ?? "لا شيء قيد المشاهدة",
                                filterNotice == nil ? "أي فيلم تبدأه يظهر هنا مع موضع التوقف." : "غيّر الفلتر أو امسح البحث."
                            )
                        } else {
                            HStack(spacing: 6) {
                                Text("\(progress.count) عنوانًا")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text("· \(progress.reduce(0) { $0 + $1.remainingMinutes }) دقيقة متبقية")
                                    .font(.system(size: 11))
                                    .foregroundStyle(CinemaTheme.muted)
                                Spacer()
                            }
                            .padding(.horizontal, 20)
                            LazyVStack(spacing: 12) {
                                ForEach(progress) { entry in
                                    ContinueCard(entry: entry) { detailItem = entry.item }
                                        .contextMenu {
                                            Button {
                                                Haptics.tap()
                                                listItem = entry.item
                                            } label: {
                                                Label("أضف إلى قائمة", systemImage: "text.badge.plus")
                                            }
                                            Button(role: .destructive) {
                                                Haptics.tap()
                                                removeResume(entry)
                                            } label: {
                                                Label("إزالة من قيد المشاهدة", systemImage: "trash")
                                            }
                                        }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    Spacer(minLength: 120)
                }
                .padding(.top, 8)
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .navigationTitle("مكتبتي")
            .task { await model.load() }
            .refreshable { await model.load() }
        }
        .fullScreenCover(item: $detailItem) { DetailView(item: $0) }
        .sheet(item: $listItem) { ListsPickerSheet(item: $0) }
    }

    private func removeFavorite(_ item: CinemaItem) {
        _ = CinemaAPI.shared.toggleFavorite(item)
        model.favorites.removeAll { $0.id == item.id }
        HomeModel.shared.favorites.remove(item.id)
    }

    /// Forgets one stop position, for a title the viewer has given up on.
    private func removeResume(_ entry: ProgressItem) {
        model.progress.removeAll { $0.id == entry.id }
        HomeModel.shared.resetCache()
        Task {
            _ = await CinemaAPI.shared.removeProgress(itemId: entry.item.id, videoLabel: entry.episodeLabel)
            await model.load()
        }
    }

    private func empty(_ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
            Text(subtitle).font(.system(size: 13)).foregroundStyle(CinemaTheme.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
        .padding(.horizontal, 30)
    }
}

// MARK: - Root

/// First launch: what the app needs before it can play anything, on one screen.
struct OnboardingView: View {
    var onAddons: () -> Void
    var onClose: () -> Void

    private let points: [(icon: String, title: String, detail: String)] = [
        (
            "puzzlepiece.extension.fill",
            "ثبّت إضافاتك",
            "المصادر الجاهزة تُثبَّت من الإعدادات ← الإضافات، أو الصق رابط manifest لأي إضافة Stremio."
        ),
        (
            "star.bubble.fill",
            "مفتاح TMDB المجاني",
            "يعطيك صفوفًا عربية بوصف وتقييم، و«أعمال مشابهة» في أسفل كل صفحة."
        ),
        (
            "play.rectangle.fill",
            "أي صيغة تعمل",
            "مشغّل libmpv يفتح MKV و HEVC مع الترجمة والصوت المدمج، وسرعة وتأخير ونسبة عرض."
        ),
        (
            "arrow.down.circle.fill",
            "نزّل للمشاهدة بلا شبكة",
            "تنزيل متوازٍ يُخبرك عند اكتماله، وتجده في مكتبتك ← التنزيلات."
        )
    ]

    var body: some View {
        ZStack {
            CinemaTheme.canvas.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text(Brand.name.uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(4)
                        .foregroundStyle(CinemaTheme.muted)
                    Text("قبل أول مشاهدة")
                        .font(.system(size: 30, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("خطوات صغيرة، وبعدها كل شيء يعمل من داخل التطبيق.")
                        .font(.system(size: 13))
                        .foregroundStyle(CinemaTheme.muted)

                    VStack(spacing: 10) {
                        ForEach(points, id: \.title) { point in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: point.icon)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                    .frame(width: 34, height: 34)
                                    .background(
                                        CinemaTheme.accent.opacity(0.14),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(point.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text(point.detail)
                                        .font(.system(size: 11))
                                        .foregroundStyle(CinemaTheme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(12)
                            .background(
                                CinemaTheme.surface,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                        }
                    }

                    Button {
                        Haptics.tap()
                        onAddons()
                    } label: {
                        Text("افتح الإضافات")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(CinemaTheme.accent, in: Capsule())
                    }
                    .buttonStyle(CinemaPressStyle())

                    Button {
                        Haptics.tap()
                        onClose()
                    } label: {
                        Text("لاحقًا")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                .padding(22)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Siri and Shortcuts

// MARK: - Spotlight

/// Puts the viewer's own library into the system's search: a saved or started
/// title appears on the Spotlight screen and opens its page with one tap.
enum SpotlightIndexer {
    private static let prefix = "item:"

    static func reindex(favorites: [CinemaItem], progress: [ProgressItem], lists: [CinemaList]) {
        var seen = Set<String>()
        var entries: [CSSearchableItem] = []

        func add(_ item: CinemaItem, keyword: String) {
            guard seen.insert(item.id).inserted else { return }
            let attributes = CSSearchableItemAttributeSet(contentType: .movie)
            attributes.title = item.name
            attributes.contentDescription = [item.releaseInfo, item.overview]
                .compactMap { $0 }
                .joined(separator: " · ")
            attributes.keywords = [
                Brand.name,
                keyword,
                item.type == "series" ? "مسلسل" : "فيلم"
            ]
            if let poster = item.posterURL {
                attributes.thumbnailURL = poster
            }
            entries.append(
                CSSearchableItem(
                    uniqueIdentifier: prefix + item.id,
                    domainIdentifier: "cinemax.library",
                    attributeSet: attributes
                )
            )
        }

        progress.forEach { add($0.item, keyword: "قيد المشاهدة") }
        favorites.forEach { add($0, keyword: "محفوظ") }
        lists.forEach { list in
            list.items.forEach { add($0, keyword: list.name) }
        }
        guard !entries.isEmpty else { return }
        CSSearchableIndex.default().indexSearchableItems(entries) { _ in }
    }
}

/// A wish Siri leaves in the defaults; the app picks it up the moment it comes
/// forward and clears it, so a phrase never fires twice.
enum CinemaPendingCommand {
    private static let key = "cinemax.pendingCommand"

    static func put(_ value: String) {
        UserDefaults.standard.set(value, forKey: key)
    }

    static func take() -> String? {
        let value = UserDefaults.standard.string(forKey: key)
        if value != nil { UserDefaults.standard.removeObject(forKey: key) }
        return value
    }
}

/// "أكمل آخر ما شاهدت" — Siri and Shortcuts can say it in Arabic or English.
struct CinemaResumeIntent: AppIntent {
    static var title: LocalizedStringResource = "أكمل آخر ما شاهدت"
    static var description = IntentDescription("يفتح CINEMAX على آخر عنوان كنت تشاهده.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        CinemaPendingCommand.put("resume")
        return .result()
    }
}

/// "فاجئني" — opens the app on a title the viewer has not started.
struct CinemaSurpriseIntent: AppIntent {
    static var title: LocalizedStringResource = "فاجئني بعنوان"
    static var description = IntentDescription("يفتح CINEMAX على عنوان لم تبدأه بعد.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        CinemaPendingCommand.put("surprise")
        return .result()
    }
}

/// "ابحث" — brings the app forward on its search screen.
struct CinemaSearchIntent: AppIntent {
    static var title: LocalizedStringResource = "ابحث في CINEMAX"
    static var description = IntentDescription("يفتح شاشة البحث في CINEMAX.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        CinemaPendingCommand.put("search")
        return .result()
    }
}

struct CinemaAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CinemaResumeIntent(),
            phrases: [
                "أكمل آخر حلقة في \(.applicationName)",
                "Resume watching in \(.applicationName)"
            ],
            shortTitle: "أكمل المشاهدة",
            systemImageName: "play.circle.fill"
        )
        AppShortcut(
            intent: CinemaSurpriseIntent(),
            phrases: [
                "فاجئني في \(.applicationName)",
                "Surprise me in \(.applicationName)"
            ],
            shortTitle: "فاجئني",
            systemImageName: "dice.fill"
        )
        AppShortcut(
            intent: CinemaSearchIntent(),
            phrases: [
                "ابحث في \(.applicationName)",
                "Search \(.applicationName)"
            ],
            shortTitle: "ابحث",
            systemImageName: "magnifyingglass"
        )
    }
}

/// A tab asked for from a screen that cannot change the tab itself, such as the
/// Arabic search hint, which has to open the settings screen for a TMDB key.
@MainActor
final class CinemaNavigator: ObservableObject {
    static let shared = CinemaNavigator()

    @Published var tab: Int?
}

/// One title's share of the time watched on this device.
private struct WatchedTitle: Identifiable {
    let item: CinemaItem
    let hours: Double

    var id: String { item.id }
}

/// What this phone watched, counted from the progress it already keeps: the hours,
/// the split between films and series, and the titles that took the most time. No
/// account stands behind it and nothing is uploaded — the numbers are read from the
/// positions saved on this device, so a title left half watched counts as half.
struct WatchStatsScreen: View {
    @ObservedObject private var library = LibraryModel.shared

    private var watched: [ProgressItem] {
        library.progress.filter { $0.durationMillis > 0 && $0.positionMillis > 0 }
    }

    private var hours: Double { hours(of: watched) }

    private var films: [ProgressItem] { watched.filter { $0.item.type != "series" } }

    private var episodes: [ProgressItem] { watched.filter { $0.item.type == "series" } }

    /// One row per title: a series with six episodes is still one thing watched,
    /// and its episodes are counted apart.
    private var titles: Int { Set(watched.map { $0.item.id }).count }

    private var episodeCount: Int {
        Set(episodes.filter { $0.episodeLabel != nil }.map(\.id)).count
    }

    private var top: [WatchedTitle] {
        var totals: [String: (item: CinemaItem, millis: Int64)] = [:]
        for entry in watched {
            let watchedMs = min(entry.positionMillis, entry.durationMillis)
            if var current = totals[entry.item.id] {
                current.millis += watchedMs
                totals[entry.item.id] = current
            } else {
                totals[entry.item.id] = (entry.item, watchedMs)
            }
        }
        return totals.values
            .map { WatchedTitle(item: $0.item, hours: Double($0.millis) / 3_600_000) }
            .sorted { $0.hours > $1.hours }
            .prefix(6)
            .map { $0 }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if watched.isEmpty {
                    empty
                } else {
                    numbers
                    split
                    ranking
                }
                Text("كل ما هنا محسوب من سجل هذا الجهاز: لا حساب، ولا رفع، ولا خدمة خارجية.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("إحصاءات المشاهدة")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
        .task {
            // Read every time the screen opens: the list on screen may be older
            // than the film that was just closed.
            await library.load()
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("لا يوجد ما شوهد على هذا الجهاز بعد.")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
            Text("افتح فيلمًا واتركه قليلًا ثم عد: الساعات هنا تُحسب من موضعك في كل عنوان.")
                .font(.system(size: 12))
                .foregroundStyle(CinemaTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var numbers: some View {
        HStack(spacing: 10) {
            tile(label: "ساعة", value: hoursLabel(hours))
            tile(label: "عنوانًا", value: "\(titles)")
            tile(label: "حلقة", value: "\(episodeCount)")
        }
    }

    private func tile(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(CinemaTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var split: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("كم أخذ كل نوع")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            bar(title: "أفلام", value: hours(of: films))
            bar(title: "مسلسلات", value: hours(of: episodes))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func bar(title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
                Text(hoursLabel(value) + " ساعة")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CinemaTheme.accent)
            }
            GeometryReader { proxy in
                let total = hours
                let share = total > 0 ? min(1, max(0, value / total)) : 0
                Capsule()
                    .fill(Color.white.opacity(0.08))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(CinemaTheme.accent)
                            .frame(width: proxy.size.width * CGFloat(share))
                    }
            }
            .frame(height: 6)
        }
    }

    private var ranking: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("أكثر ما أخذ وقتك")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            ForEach(top) { entry in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.item.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(entry.item.type == "series" ? "مسلسل" : "فيلم")
                            .font(.system(size: 10))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    Spacer(minLength: 8)
                    Text(hoursLabel(entry.hours) + " ساعة")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// The hours a set of entries took: a title left at a third counts a third,
    /// and a position past the end is capped at the file's own length.
    private func hours(of entries: [ProgressItem]) -> Double {
        entries.reduce(0) { total, entry in
            total + Double(min(entry.positionMillis, entry.durationMillis)) / 3_600_000
        }
    }

    private func hoursLabel(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

struct CinemaRootView: View {
    @AppStorage("cinemax.tab") private var selection = 0
    @AppStorage("cinemax.appLock") private var appLock = false
    @AppStorage("cinemax.corner") private var corner = "soft"
    @Environment(\.scenePhase) private var scenePhase
    @State private var unlocked = false
    @AppStorage("cinemax.accent") private var accent = "raif"
    @AppStorage("cinemax.oled") private var oled = false
    @AppStorage("cinemax.onboarded") private var onboarded = false
    @ObservedObject private var network = ConnectivityMonitor.shared
    @ObservedObject private var navigator = CinemaNavigator.shared
    @State private var showOnboarding = false
    @State private var voiceItem: CinemaItem?

    var body: some View {
        ZStack(alignment: .bottom) {
            CinemaTheme.canvas.ignoresSafeArea()
            Group {
                switch selection {
                case 0: HomeView(selection: $selection)
                case 1: HypeCatalogScreen(type: "series")
                case 2: HypeCatalogScreen(type: "movie")
                case 3: LibraryView()
                case 4: HypeRecentScreen()
                default: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Rebuilds the screens when the accent or the canvas changes, so the new
            // colour reaches every view instead of only newly created ones.
            .id(accent + (oled ? "-oled" : "-soft") + "-" + corner)
            HypeTabBar(selection: $selection)
        }
        .overlay(alignment: .top) {
            if !network.online {
                HStack(spacing: 8) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 12, weight: .semibold))
                    Text("لا يوجد اتصال — ما حفظته يبقى متاحًا")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(CinemaTheme.favourite.opacity(0.9), in: Capsule())
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: network.online)
        .preferredColorScheme(.dark)
        .environment(\.layoutDirection, .rightToLeft)
        .tint(CinemaTheme.accent)
        .task {
            // One move to the Hype interface: the coral accent and its home become
            // the house look, unless the viewer had picked a colour or a layout of
            // their own. The flag makes this run exactly once.
            if !UserDefaults.standard.bool(forKey: "cinemax.hype.v1") {
                UserDefaults.standard.set(true, forKey: "cinemax.hype.v1")
                if UserDefaults.standard.string(forKey: "cinemax.accent") == "raif" {
                    UserDefaults.standard.set("hype", forKey: "cinemax.accent")
                    accent = "hype"
                } else if UserDefaults.standard.string(forKey: "cinemax.accent") == nil {
                    accent = "hype"
                }
                if UserDefaults.standard.string(forKey: "cinemax.design") == nil
                    || UserDefaults.standard.string(forKey: "cinemax.design") == "cinematic" {
                    UserDefaults.standard.set("hype", forKey: "cinemax.design")
                }
            }
            // The Hype interface is what was asked for, so it is set once more
            // here for a layout left from an earlier build. A design the viewer
            // picks after this stays their own.
            if !UserDefaults.standard.bool(forKey: "cinemax.hype.v2") {
                UserDefaults.standard.set(true, forKey: "cinemax.hype.v2")
                UserDefaults.standard.set("hype", forKey: "cinemax.design")
                UserDefaults.standard.set("hype", forKey: "cinemax.accent")
                accent = "hype"
            }
            // The picture opens with the engine that reads the link: the system
            // player for what it plays natively (HLS, MP4) with the correct shape
            // in both orientations, libmpv for the containers only it reads. Set
            // once, so an engine the viewer picks afterwards stays their own.
            if !UserDefaults.standard.bool(forKey: "cinemax.engine.v1") {
                UserDefaults.standard.set(true, forKey: "cinemax.engine.v1")
                let engine = UserDefaults.standard.string(forKey: "cinemax.playerEngine")
                if engine == nil || engine == "mpv" {
                    UserDefaults.standard.set("auto", forKey: "cinemax.playerEngine")
                }
            }
            // A ratio or a zoom left by an older build is what stretches a
            // picture: the player no longer stores either, so a crop answered by
            // an earlier version is cleared here and the next film opens fitted.
            // "fill" is deliberately not allowed any more: cropping the picture
            // is what made it come out larger than the page in portrait.
            let allowedAspects = ["", "auto", "fit", "16:9", "4:3", "2.35:1"]
            if let stored = UserDefaults.standard.string(forKey: "cinemax.aspect"),
               !allowedAspects.contains(stored) {
                UserDefaults.standard.set("", forKey: "cinemax.aspect")
            }
            let storedZoom = (UserDefaults.standard.object(forKey: "cinemax.zoom") as? Double) ?? 0
            if storedZoom < -0.5 || storedZoom > 0.5 {
                UserDefaults.standard.set(0, forKey: "cinemax.zoom")
            }
            if !onboarded { showOnboarding = true }
            if appLock { authenticate() }
            handlePendingCommand()
            await LibraryModel.shared.load()
            // A paid service or a proxy behind an installed source is not free:
            // it is removed once, before the free set is offered, so the list
            // holds only what plays over http or peer-to-peer. The version is part
            // of the key: a source a later build retires is removed on an install
            // that already ran the earlier one, which a single flag skipped for
            // good (the three retired today would never have left).
            if !UserDefaults.standard.bool(forKey: "cinemax.free.v2") {
                UserDefaults.standard.set(true, forKey: "cinemax.free.v2")
                await CuratedSources.removeUnfree()
            }
            // First launch: the free set is offered once, and an addon the viewer
            // removes afterwards is never put back behind their back.
            await CuratedSources.offerIfNeeded()
            HomeModel.shared.resetCache()
            SpotlightIndexer.reindex(
                favorites: LibraryModel.shared.favorites,
                progress: LibraryModel.shared.progress,
                lists: ListsStore.shared.lists
            )
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                if appLock { authenticate() }
                handlePendingCommand()
            }
        }
        .onChange(of: navigator.tab) { _, value in
            // A screen that cannot change the tab asks for one here, and the ask
            // is cleared so the same tab can be asked for again later.
            guard let value else { return }
            navigator.tab = nil
            selection = value
        }
        .overlay {
            if appLock, !unlocked {
                ZStack {
                    CinemaTheme.canvas.ignoresSafeArea()
                    VStack(spacing: 14) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 40, weight: .light))
                            .foregroundStyle(CinemaTheme.accent)
                        Text("\(Brand.name) مقفل")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                        Text("افتح بقفل الجهاز أو Face ID للمتابعة")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                            .multilineTextAlignment(.center)
                        Button {
                            Haptics.tap()
                            authenticate()
                        } label: {
                            Text("فتح")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 26)
                                .padding(.vertical, 11)
                                .background(CinemaTheme.accent, in: Capsule())
                        }
                        .buttonStyle(CinemaPressStyle())
                    }
                    .padding(24)
                }
                .transition(.opacity)
            }
        }
        .sheet(isPresented: $showOnboarding) {
            OnboardingView(
                onAddons: {
                    onboarded = true
                    showOnboarding = false
                    selection = 3
                },
                onClose: {
                    onboarded = true
                    showOnboarding = false
                }
            )
        }
        .fullScreenCover(item: $voiceItem) { item in
            DetailView(item: item)
        }
    }

    /// Runs a wish left by Siri or the Shortcuts app: the last stop position, or a
    /// title the viewer has not begun. Nothing happens when neither exists.
    private func handlePendingCommand() {
        guard let command = CinemaPendingCommand.take() else { return }
        Task {
            await LibraryModel.shared.load()
            await HomeModel.shared.load()
            await MainActor.run {
                switch command {
                case "resume":
                    voiceItem = LibraryModel.shared.progress.first?.item
                case "surprise":
                    let started = Set(LibraryModel.shared.progress.map(\.item.id))
                    let all = HomeModel.shared.visibleShelves.flatMap(\.items)
                    let fresh = all.filter { !started.contains($0.id) }
                    voiceItem = (fresh.isEmpty ? all : fresh).randomElement()
                case "search":
                    selection = 1
                default:
                    // A title tapped in the system's search arrives as "item:<id>".
                    if command.hasPrefix("item:") {
                        let wanted = String(command.dropFirst("item:".count))
                        let pool = LibraryModel.shared.favorites
                            + LibraryModel.shared.progress.map(\.item)
                            + ListsStore.shared.lists.flatMap(\.items)
                        voiceItem = pool.first { $0.id == wanted }
                    }
                }
                if voiceItem == nil { Haptics.tap() }
            }
        }
    }

    /// Asks for the device passcode or Face ID; a device with neither stays open
    /// rather than locking the viewer out of their own app.
    private func authenticate() {
        let context = LAContext()
        var failure: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &failure) else {
            unlocked = true
            return
        }
        context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: "لفتح CINEMAX"
        ) { success, _ in
            Task { @MainActor in unlocked = success }
        }
    }
}


// MARK: - Home designs

/// The home surface, chosen in Settings → التصميم. Three complete directions are
/// shipped together so one can be adopted after comparing them on a device.
struct HomeView: View {
    @Binding var selection: Int
    @AppStorage("cinemax.design") private var design = "cinematic"

    var body: some View {
        switch design {
        case "hype":
            HypeHomeView(selection: $selection)
        case "wall":
            PosterWallHomeView(selection: $selection)
        case "panorama":
            PanoramaHomeView(selection: $selection)
        default:
            CinematicHomeView(selection: $selection)
        }
    }
}

/// The filter chips shared by every home design.
struct FilterChipsBar: View {
    @ObservedObject var model: HomeModel

    private let filters: [(id: String, title: String)] = [
        ("all", "الكل"), ("movie", "أفلام"), ("series", "مسلسلات"), ("channel", "قنوات")
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(filters, id: \.id) { filter in
                    Button {
                        Haptics.select()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { model.filter = filter.id }
                    } label: {
                        Text(filter.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(model.filter == filter.id ? .black : .white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .background {
                                Capsule()
                                    .fill(model.filter == filter.id ? CinemaTheme.accent : Color.white.opacity(0.08))
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 8)
    }
}

// MARK: - Hype interface

/// The name the interface wears: ours, spelled here once, so the wordmark, the
/// settings header and the system's search all follow it. The look is Hype's; the
/// name on it stays CINEMAX.
enum Brand {
    static let name = "CINEMAX"
    static let first = "cine"
    static let second = "max"
}

/// The day's own film: one title, the same all day and in every launch, and a
/// different one tomorrow. It is seeded by the day rather than drawn by luck, so
/// the day has a film to open instead of a slot machine.
enum DailyFeature {
    /// The last pick and the day it belongs to: the band asks for it on every
    /// layout pass, and sorting the whole pool there would run hundreds of times
    /// a second for a value that only changes at midnight.
    private static var cached: (day: Int, count: Int, pick: CinemaItem?)?
    private static var weekday: (day: Int, label: String)?

    static func pick(from items: [CinemaItem], day: Date = Date()) -> CinemaItem? {
        let calendar = Calendar(identifier: .gregorian)
        let number = Int(calendar.startOfDay(for: day).timeIntervalSince1970 / 86_400)
        if let cached, cached.day == number, cached.count == items.count {
            return cached.pick
        }
        var pool = items.filter { !$0.name.isEmpty }
        guard !pool.isEmpty else {
            cached = (number, items.count, nil)
            return nil
        }
        pool.sort { $0.id < $1.id }
        let chosen = pool[abs(number) % pool.count]
        cached = (number, items.count, chosen)
        return chosen
    }

    /// The Arabic name of the day, so the band reads «فيلم اليوم · الخميس».
    /// The formatter and its answer are kept for the day: a formatter built on
    /// every pass is the second cost on the same band.
    static func label(_ day: Date = Date()) -> String {
        let calendar = Calendar(identifier: .gregorian)
        let number = Int(calendar.startOfDay(for: day).timeIntervalSince1970 / 86_400)
        if let weekday, weekday.day == number { return weekday.label }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ar")
        formatter.dateFormat = "EEEE"
        let label = formatter.string(from: day)
        weekday = (number, label)
        return label
    }
}

/// A slim band under the search: the day's film, its poster, and one tap to it.
struct DailyTitleBand: View {
    let item: CinemaItem
    let weekday: String
    let onOpen: () -> Void

    private var meta: String {
        var parts: [String] = []
        if let year = item.releaseInfo, !year.isEmpty { parts.append(year) }
        if let rating = item.rating, !rating.isEmpty { parts.append("★ \(rating)") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                RemoteImage(url: item.posterURL)
                    .frame(width: 44, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10, weight: .semibold))
                        Text("فيلم اليوم · \(weekday)")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(CinemaTheme.accent)
                    Text(item.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !meta.isEmpty {
                        Text(meta)
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.tertiary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .padding(10)
            .background(
                CinemaTheme.elevated,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(CinemaPressStyle())
    }
}

/// Three titles for one evening: a film, a series and a third, drawn from the
/// rows already loaded. An evening is a decision, not a scroll: the sheet makes
/// it, and the line can be sent to whoever is coming.
struct WatchPartySheet: View {
    let pool: [CinemaItem]
    let onOpen: (CinemaItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var picks: [CinemaItem] = []

    private var text: String {
        let names = picks.map { "• \($0.name)" }.joined(separator: "\n")
        return "سهرة CINEMAX اليوم:\n\(names)\n\nاخترتها من مكتبتي."
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("سهرة الليلة")
                            .font(.system(size: 24, weight: .heavy))
                            .foregroundStyle(.white)
                        Text("فيلم ومسلسل وثالث — بلا حيرة")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    Spacer()
                    CircleButton(system: "xmark") { dismiss() }
                }

                ForEach(picks) { item in
                    Button {
                        Haptics.tap()
                        dismiss()
                        onOpen(item)
                    } label: {
                        HStack(spacing: 12) {
                            RemoteImage(url: item.posterURL)
                                .frame(width: 54, height: 81)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.type == "series" ? "مسلسل" : "فيلم")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                Text(item.name)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(meta(item))
                                    .font(.system(size: 11))
                                    .foregroundStyle(CinemaTheme.tertiary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.left")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        .padding(10)
                        .background(
                            CinemaTheme.surface,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                    }
                    .buttonStyle(CinemaPressStyle())
                }

                HStack(spacing: 10) {
                    Button {
                        Haptics.select()
                        draw()
                    } label: {
                        Label("أعد الاختيار", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                            .background(Color.white.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(CinemaPressStyle())
                    if !picks.isEmpty {
                        ShareLink(item: text) {
                            Label("شارك السهرة", systemImage: "square.and.arrow.up")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 16)
                                .frame(height: 44)
                                .background(CinemaTheme.accent, in: Capsule())
                        }
                    }
                }
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .task {
            if picks.isEmpty { draw() }
        }
    }

    private func meta(_ item: CinemaItem) -> String {
        var parts: [String] = []
        if let year = item.releaseInfo, !year.isEmpty { parts.append(year) }
        if let rating = item.rating, !rating.isEmpty { parts.append("★ \(rating)") }
        return parts.joined(separator: " · ")
    }

    /// One film, one series, and one more, all different, so an evening has a
    /// shape instead of three films in a row.
    private func draw() {
        let films = pool.filter { $0.type == "movie" }
        let series = pool.filter { $0.type == "series" }
        var chosen: [CinemaItem] = []
        if let film = films.randomElement() { chosen.append(film) }
        if let show = series.randomElement() { chosen.append(show) }
        let rest = pool.filter { item in !chosen.contains { $0.id == item.id } }
        if let third = rest.randomElement() { chosen.append(third) }
        picks = chosen
    }
}

/// The Hype look: a coral wordmark over a pill search, one full-bleed hero with
/// its eyebrow, chips and a white play pill, then a raised sheet of rows that
/// scrolls under a five-tab bar.
struct HypeLogo: View {
    var body: some View {
        HStack(spacing: 7) {
            PlayGlyph()
                .frame(width: 26, height: 24)
            HStack(spacing: 0) {
                Text(Brand.first)
                    .foregroundStyle(.white)
                Text(Brand.second)
                    .foregroundStyle(CinemaTheme.accent)
            }
            .font(.system(size: 23, weight: .heavy))
        }
        // The wordmark is read left to right whatever the interface's language:
        // inside an Arabic layout the two halves were laid out from the right, so
        // "cine" and "max" came out as "maxcine" and the mark no longer spelled
        // the app's own name.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityLabel(Brand.name)
    }
}

/// The two-tone play triangle of the wordmark.
struct PlayGlyph: View {
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 0))
                    path.addLine(to: CGPoint(x: width * 0.62, y: height / 2))
                    path.addLine(to: CGPoint(x: 0, y: height))
                    path.closeSubpath()
                }
                .fill(CinemaTheme.favourite)
                Path { path in
                    path.move(to: CGPoint(x: width * 0.55, y: 0))
                    path.addLine(to: CGPoint(x: width, y: height / 2))
                    path.addLine(to: CGPoint(x: width * 0.55, y: height))
                    path.closeSubpath()
                }
                .fill(CinemaTheme.accent)
            }
        }
    }
}

/// A poster the way Hype draws it: 2:3 artwork, a two-line title and one meta
/// line with a gold star.
struct HypeCard: View {
    let item: CinemaItem
    var width: CGFloat = 136
    var progress: Double = 0
    var saved = false
    let onOpen: () -> Void
    /// A quick save from the poster itself, so a title is kept or dropped
    /// without opening it first.
    var onToggleSaved: (() -> Void)? = nil

    /// What VoiceOver reads: the title, the meta line, and how far it was watched.
    private var accessibilityTitle: String {
        var parts = [item.name]
        if !meta.isEmpty { parts.append(meta) }
        if saved { parts.append("محفوظ") }
        if progress > 0.01 { parts.append("أُنجز \(Int(progress * 100)) بالمئة") }
        return parts.joined(separator: "، ")
    }

    private var meta: String {
        var parts: [String] = []
        if let year = item.releaseInfo, !year.isEmpty { parts.append(year) }
        if let rating = item.rating, !rating.isEmpty { parts.append("★ \(rating)") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .bottomLeading) {
                    RemoteImage(url: item.posterURL)
                        .frame(width: width, height: width * 1.5)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    if progress > 0 {
                        Capsule()
                            .fill(CinemaTheme.accent)
                            .frame(width: max(8, width * progress), height: 3)
                            .padding(6)
                    }
                }
                // The rating sits on the artwork: it is the one number a viewer
                // compares between two posters, and the meta line under a title
                // is read second.
                .overlay(alignment: .topLeading) {
                    if let rating = item.rating, !rating.isEmpty {
                        Text("★ \(rating)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.92), in: Capsule())
                            .padding(6)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if saved {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(CinemaTheme.favourite)
                            .padding(6)
                            .background(.black.opacity(0.5), in: Circle())
                            .padding(6)
                    }
                }
                Text(item.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(width: width, alignment: .leading)
                Text(meta)
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.tertiary)
                    .lineLimit(1)
                    .frame(width: width, alignment: .leading)
            }
            .frame(width: width, alignment: .leading)
        }
        .buttonStyle(CinemaPressStyle())
        .contextMenu {
            if let onToggleSaved {
                Button {
                    onToggleSaved()
                } label: {
                    Label(
                        saved ? "إزالة من المحفوظة" : "حفظ",
                        systemImage: saved ? "heart.slash" : "heart"
                    )
                }
            }
        }
        // One element for the card, so a screen reader says the title and its
        // meta instead of reading the artwork and each badge separately.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityTitle))
        .accessibilityAddTraits(.isButton)
    }
}

/// One row: a bold heading with an inline gray subtitle, then the posters. The
/// first row on the page carries the ghost rank numerals Hype puts behind them.
struct HypeRow: View {
    let title: String
    var subtitle: String = ""
    let items: [CinemaItem]
    var ranked = false
    var fraction: (String) -> Double = { _ in 0 }
    var saved: (String) -> Bool = { _ in false }
    let onOpen: (CinemaItem) -> Void
    var onMore: (() -> Void)? = nil

    /// A row arrives folded: eight posters side by side say what the row holds,
    /// and the rest is one tap away instead of a strip that scrolls for pages.
    private static let foldedCount = 8

    @State private var expanded = false

    private var canUnfold: Bool { items.count > Self.foldedCount }

    private var shown: [CinemaItem] {
        expanded ? items : Array(items.prefix(Self.foldedCount))
    }

    private let grid = [GridItem(.adaptive(minimum: 108), spacing: 14)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if expanded {
                LazyVGrid(columns: grid, alignment: .leading, spacing: 18) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                        card(item, index: index)
                    }
                }
                .padding(.horizontal, 2)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                            card(item, index: index)
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(CinemaTheme.tertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if canUnfold {
                Button {
                    Haptics.select()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        expanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(expanded ? "طيّ" : "عرض الكل")
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            if let onMore {
                Button {
                    Haptics.tap()
                    onMore()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(CinemaTheme.muted)
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func card(_ item: CinemaItem, index: Int) -> some View {
        if ranked, index < 10 {
            ZStack(alignment: .bottomLeading) {
                Text("\(index + 1)")
                    .font(.system(size: 92, weight: .heavy))
                    .foregroundStyle(.white.opacity(0.10))
                    .offset(x: -8, y: 22)
                HypeCard(
                    item: item,
                    progress: fraction(item.id),
                    saved: saved(item.id),
                    onOpen: { onOpen(item) }
                )
                .padding(.leading, 30)
            }
        } else {
            HypeCard(
                item: item,
                progress: fraction(item.id),
                saved: saved(item.id),
                onOpen: { onOpen(item) }
            )
        }
    }
}

/// A quiet panel for a page with nothing in it yet.
struct HypeEmpty: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(CinemaTheme.accent)
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
            Text(detail)
                .font(.system(size: 13))
                .foregroundStyle(CinemaTheme.muted)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
        )
    }
}

/// Design 4 — the Hype interface: wordmark and pill search, one hero, a raised
/// sheet of rows, and a five-tab bar under it.
struct HypeHomeView: View {
    @Binding var selection: Int
    @ObservedObject private var model = HomeModel.shared
    @ObservedObject private var lists = ListsStore.shared
    @AppStorage("cinemax.showHero") private var showHero = true
    @State private var heroIndex = 0
    @State private var detailItem: CinemaItem?
    /// One sheet only: SwiftUI keeps one presentation per view, so the episode
    /// list and the search would fight for it and one would never appear.
    @State private var panel: HypeSheet?

    private enum HypeSheet: Identifiable {
        case shelf(Shelf)
        case search
        case party
        /// Browse by genre across every installed catalogue.
        case genres
        /// Who is watching: favorites, history and lists per profile.
        case profiles

        var id: String {
            switch self {
            case .shelf(let shelf): return "shelf:" + shelf.id
            case .search: return "search"
            case .party: return "party"
            case .genres: return "genres"
            case .profiles: return "profiles"
            }
        }
    }

    private var hero: CinemaItem? {
        guard !model.heroItems.isEmpty else { return nil }
        return model.heroItems[min(max(0, heroIndex), model.heroItems.count - 1)]
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                header
                // The day's own film sits under the search, so opening the app
                // has a beginning instead of a wall of rows to choose from.
                if let daily = DailyFeature.pick(from: model.visibleShelves.flatMap(\.items)) {
                    DailyTitleBand(item: daily, weekday: DailyFeature.label()) {
                        Haptics.tap()
                        detailItem = daily
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 10)
                }
                if showHero, let hero {
                    heroBlock(hero)
                        .id(hero.id)
                        .transition(.opacity)
                }
                sheet
                Spacer(minLength: 120)
            }
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .refreshable { await model.load(force: true) }
        .task { await model.load() }
        .task(id: model.heroItems.count) {
            guard !CinemaTheme.reduceMotion, model.heroItems.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.5)) {
                    heroIndex = (heroIndex + 1) % max(1, model.heroItems.count)
                }
            }
        }
        .fullScreenCover(item: $detailItem) { item in
            DetailView(item: item, onFavorite: { model.toggle(item) })
        }
        .sheet(item: $panel) { value in
            switch value {
            case .shelf(let shelf):
                ShelfGridScreen(shelf: shelf, onOpen: { item in
                    panel = nil
                    detailItem = item
                })
            case .search:
                SearchView()
            case .genres:
                CinemaGenresScreen()
            case .profiles:
                CinemaProfilesScreen()
            case .party:
                WatchPartySheet(pool: model.visibleShelves.flatMap(\.items)) { item in
                    panel = nil
                    detailItem = item
                }
                .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                HypeLogo()
                Spacer(minLength: 0)
                Button {
                    Haptics.tap()
                    selection = 3
                } label: {
                    bubble("arrow.down.circle.fill", accent: true)
                }
                .buttonStyle(.plain)
                Menu {
                    Button {
                        selection = 3
                    } label: {
                        Label("المحفوظة", systemImage: "heart")
                    }
                    Button {
                        selection = 4
                    } label: {
                        Label("الأخير", systemImage: "clock")
                    }
                    Button {
                        Haptics.tap()
                        panel = .genres
                    } label: {
                        Label("تصفح بالأنواع", systemImage: "square.grid.2x2")
                    }
                    Button {
                        Haptics.tap()
                        panel = .profiles
                    } label: {
                        Label("الملفات · \(ProfilesStore.shared.current.name)", systemImage: "person.2")
                    }
                    Button {
                        surprise()
                    } label: {
                        Label("فاجئني بفيلم", systemImage: "dice")
                    }
                    Button {
                        Haptics.tap()
                        panel = .party
                    } label: {
                        Label("سهرة الليلة", systemImage: "popcorn")
                    }
                    Button {
                        selection = 5
                    } label: {
                        Label("الإعدادات", systemImage: "slider.horizontal.3")
                    }
                    if !lists.lists.isEmpty {
                        Divider()
                        ForEach(lists.lists) { list in
                            Button {
                                selection = 3
                            } label: {
                                Label("\(list.name) · \(list.items.count)", systemImage: "text.badge.plus")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "list.bullet")
                            .font(.system(size: 12, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 56, height: 38)
                    .background(
                        CinemaTheme.elevated,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
                    )
                }
            }
            HStack(spacing: 8) {
                Button {
                    Haptics.tap()
                    panel = .search
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 14, weight: .semibold))
                        Text("ابحث عن فيلم أو مسلسل")
                            .font(.system(size: 14))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(CinemaTheme.muted)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(CinemaTheme.elevated.opacity(0.8), in: Capsule())
                    .overlay(Capsule().strokeBorder(CinemaTheme.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                // Browsing by genre sits beside the search box: it is the other
                // way into the catalogue, and it was reachable from nowhere.
                Button {
                    Haptics.tap()
                    panel = .genres
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 13, weight: .semibold))
                        Text("الأنواع")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(CinemaTheme.accent)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(CinemaTheme.elevated.opacity(0.8), in: Capsule())
                    .overlay(Capsule().strokeBorder(CinemaTheme.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("تصفح بالأنواع")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 14)
    }

    /// A title the viewer has not started yet, taken from the rows on screen.
    private func surprise() {
        Haptics.select()
        let started = Set(model.continueWatching.map(\.item.id))
        let all = model.visibleShelves.flatMap(\.items)
        let fresh = all.filter { !started.contains($0.id) }
        guard let pick = (fresh.isEmpty ? all : fresh).randomElement() else { return }
        EventLog.shared.add("discover", "فاجئني: \(pick.name)")
        detailItem = pick
    }

    private func bubble(_ name: String, accent: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(accent ? CinemaTheme.accent : CinemaTheme.muted)
            .frame(width: 40, height: 38)
            .background(
                accent ? CinemaTheme.accent.opacity(0.18) : CinemaTheme.elevated,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
            )
    }

    // MARK: Hero

    private func heroBlock(_ item: CinemaItem) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: item.backdropURL)
                .frame(height: 460)
                .frame(maxWidth: .infinity)
                .clipped()
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.50), location: 0.0),
                    .init(color: .black.opacity(0.10), location: 0.32),
                    .init(color: CinemaTheme.canvas.opacity(0.35), location: 0.62),
                    .init(color: CinemaTheme.canvas, location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 10) {
                Text(eyebrow(item))
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(CinemaTheme.tertiary)
                    .lineLimit(2)
                Text(item.name)
                    .font(.system(size: 33, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if let year = item.releaseInfo, !year.isEmpty { chip(year) }
                    if let rating = item.rating, !rating.isEmpty { chip("★ \(rating)") }
                    Text(item.type == "series" ? "مسلسل" : "فيلم")
                        .font(.system(size: 13))
                        .foregroundStyle(CinemaTheme.muted)
                }
                if let overview = item.overview, !overview.isEmpty {
                    Text(overview)
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineSpacing(3)
                        .lineLimit(2)
                }
                HStack(spacing: 10) {
                    Button {
                        Haptics.tap()
                        detailItem = item
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                            Text(item.type == "series" ? "اعرض الحلقات" : "شاهد")
                                .font(.system(size: 16, weight: .bold))
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 24)
                        .frame(height: 48)
                        .background(
                            Color(red: 0.96, green: 0.95, blue: 0.97),
                            in: Capsule()
                        )
                    }
                    .buttonStyle(CinemaPressStyle())
                    Button {
                        Haptics.tap()
                        detailItem = item
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 14, weight: .semibold))
                            Text("التفاصيل")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(height: 48)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                    }
                    .buttonStyle(CinemaPressStyle())
                    Button {
                        Haptics.tap()
                        model.toggle(item)
                    } label: {
                        Image(systemName: model.favorites.contains(item.id) ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(
                                model.favorites.contains(item.id) ? CinemaTheme.favourite : .white
                            )
                            .frame(width: 48, height: 48)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 0)
                }
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .frame(height: 460)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
    }

    private func eyebrow(_ item: CinemaItem) -> String {
        var parts = [item.type == "series" ? "مسلسل" : "فيلم"]
        if model.favorites.contains(item.id) { parts.append("محفوظ") }
        parts.append("من مكتبتك")
        parts.append("يُحدَّث مع مصادرك")
        return parts.joined(separator: "  ·  ").uppercased()
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(
                Color.white.opacity(0.10),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.white.opacity(0.22), lineWidth: 1)
            )
    }

    // MARK: Sheet of rows

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 24) {
            if model.loading {
                HStack(spacing: 14) {
                    ForEach(0..<3, id: \.self) { _ in
                        ShimmerBlock(height: 204, width: 136)
                    }
                }
            } else if model.visibleShelves.isEmpty {
                HypeEmpty(
                    icon: "puzzlepiece.extension",
                    title: "لا شيء بعد",
                    detail: "ثبّت إضافة كتالوج من الإعدادات ← الإضافات، وسيصل أول صف من البوسترات."
                )
            } else {
                if !model.continueWatching.isEmpty {
                    HypeRow(
                        title: "أكمل المشاهدة",
                        subtitle: "من حيث توقفت",
                        items: model.continueWatching.map(\.item),
                        fraction: { id in
                            model.continueWatching.first { $0.item.id == id }?.fraction ?? 0
                        },
                        saved: { model.favorites.contains($0) },
                        onOpen: { detailItem = $0 }
                    )
                }
                ForEach(Array(model.visibleShelves.enumerated()), id: \.element.id) { index, shelf in
                    HypeRow(
                        title: shelf.title,
                        subtitle: "\(shelf.items.count) عنوانًا",
                        items: shelf.items,
                        ranked: index == 0,
                        fraction: { id in
                            model.continueWatching.first { $0.item.id == id }?.fraction ?? 0
                        },
                        saved: { model.favorites.contains($0) },
                        onOpen: { detailItem = $0 },
                        onMore: { panel = .shelf(shelf) }
                    )
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 22)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            CinemaTheme.sheet,
            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
        )
        .padding(.horizontal, 6)
        .padding(.top, -14)
    }
}

/// التبويب الأول للنوعين: الأفلام والمسلسلات كما وصلت من المصادر، في شبكة
/// بوسترات واحدة مع بحث سريع.
struct HypeCatalogScreen: View {
    let type: String
    @ObservedObject private var model = HomeModel.shared
    @State private var query = ""
    /// What the viewer asked to see first: the newest, the best rated, or by name.
    /// Kept between launches, so a page reopens in the order it was left in.
    @AppStorage("cinemax.catalogSort") private var sort = "new"
    @State private var detailItem: CinemaItem?

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 14)]

    private var title: String { type == "movie" ? "أفلام" : "مسلسلات" }

    private let sorts: [(id: String, title: String)] = [
        ("new", "الأحدث"), ("rating", "الأعلى تقييمًا"), ("az", "أبجدي")
    ]

    /// The rows in the order the viewer asked for, from what the sources answered.
    private var sorted: [CinemaItem] {
        switch sort {
        case "rating":
            return items.sorted { ratingValue($0) > ratingValue($1) }
        case "az":
            return items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        default:
            return items.sorted { ($0.releaseInfo ?? "") > ($1.releaseInfo ?? "") }
        }
    }

    private func ratingValue(_ item: CinemaItem) -> Double {
        Double(item.rating?.replacingOccurrences(of: ",", with: ".") ?? "") ?? 0
    }

    /// Keeps or drops a title from the poster's own long press.
    private func toggleSaved(_ item: CinemaItem) {
        Haptics.tap()
        _ = CinemaAPI.shared.toggleFavorite(item)
        Task {
            await HomeModel.shared.load()
            // The saved list is a screen of its own; it would show the old set
            // until the app was relaunched.
            await LibraryModel.shared.load()
        }
    }

    private var items: [CinemaItem] {
        let text = query.trimmingCharacters(in: .whitespaces)
        var seen = Set<String>()
        return model.shelves
            .flatMap(\.items)
            .filter { $0.type == type }
            .filter { item in
                guard seen.insert(item.id).inserted else { return false }
                return text.isEmpty || item.name.searchContains(text)
            }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 30, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("\(items.count) عنوانًا من أول صفحة لكل إضافة")
                        .font(.system(size: 13))
                        .foregroundStyle(CinemaTheme.tertiary)
                }
                .padding(.top, 8)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    TextField("ابحث في \(title)", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundStyle(.white)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(CinemaTheme.elevated.opacity(0.8), in: Capsule())
                .overlay(Capsule().strokeBorder(CinemaTheme.hairline, lineWidth: 1))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sorts, id: \.id) { option in
                            Button {
                                Haptics.select()
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                    sort = option.id
                                }
                            } label: {
                                Text(option.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(sort == option.id ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill(
                                            sort == option.id ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if items.isEmpty {
                    HypeEmpty(
                        icon: "square.stack.3d.up",
                        title: model.loading ? "جارٍ الجلب…" : "لا \(title) بعد",
                        detail: "الأفلام والمسلسلات تأتي من صفوف إضافاتك. ثبّت مصدرًا من الإعدادات أو أضف إضافة كتالوج."
                    )
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                        ForEach(sorted) { item in
                            HypeCard(
                                item: item,
                                width: 104,
                                saved: HomeModel.shared.favorites.contains(item.id),
                                onOpen: { detailItem = item },
                                onToggleSaved: { toggleSaved(item) }
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .task { await model.load() }
        .refreshable { await model.load(force: true) }
        .fullScreenCover(item: $detailItem) { DetailView(item: $0) }
    }
}

/// ما بدأه المشاهد ولم يكمله، في صفحة واحدة.
struct HypeRecentScreen: View {
    @ObservedObject private var library = LibraryModel.shared
    @State private var detailItem: CinemaItem?
    /// The order the rows are read in here too, kept between launches.
    @AppStorage("cinemax.recentSort") private var recentSort = "recent"

    private let recentSorts: [(id: String, title: String)] = [
        ("recent", "الأحدث"), ("rating", "الأعلى تقييمًا"), ("az", "أبجدي")
    ]

    private func recentRating(_ item: CinemaItem) -> Double {
        Double(item.rating?.replacingOccurrences(of: ",", with: ".") ?? "") ?? 0
    }

    /// Keeps or drops a title from the poster's own long press.
    private func toggleSaved(_ item: CinemaItem) {
        Haptics.tap()
        _ = CinemaAPI.shared.toggleFavorite(item)
        Task { await LibraryModel.shared.load() }
    }

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 14)]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("الأخير")
                        .font(.system(size: 30, weight: .heavy))
                        .foregroundStyle(.white)
                    Text(
                        library.progress.isEmpty
                            ? "ما تبدأ مشاهدته يظهر هنا"
                            : "\(library.progress.count) عنوانًا بدأت مشاهدته"
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(CinemaTheme.tertiary)
                }
                .padding(.top, 8)

                if library.progress.isEmpty {
                    HypeEmpty(
                        icon: "clock",
                        title: "لا شيء بعد",
                        detail: "افتح أي عنوان وابدأ المشاهدة، وسيظهر هنا مع موضع توقفك بالضبط."
                    )
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(recentSorts, id: \.id) { option in
                                Button {
                                    Haptics.select()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                        recentSort = option.id
                                    }
                                } label: {
                                    Text(option.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(recentSort == option.id ? .black : .white)
                                        .padding(.horizontal, 13)
                                        .padding(.vertical, 7)
                                        .background {
                                            Capsule().fill(
                                                recentSort == option.id
                                                    ? CinemaTheme.accent
                                                    : Color.white.opacity(0.08)
                                            )
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                        ForEach(
                            recentSort == "recent"
                                ? library.progress
                                : library.progress.sorted { left, right in
                                    switch recentSort {
                                    case "rating":
                                        return recentRating(left.item) > recentRating(right.item)
                                    default:
                                        return left.item.name.localizedStandardCompare(right.item.name)
                                            == .orderedAscending
                                    }
                                }
                        ) { entry in
                            HypeCard(
                                item: entry.item,
                                width: 104,
                                progress: entry.fraction,
                                saved: HomeModel.shared.favorites.contains(entry.item.id),
                                onOpen: { detailItem = entry.item },
                                onToggleSaved: { toggleSaved(entry.item) }
                            )
                            .contextMenu {
                                Button(role: .destructive) {
                                    Haptics.tap()
                                    Task {
                                        _ = await CinemaAPI.shared.removeProgress(
                                            itemId: entry.item.id,
                                            videoLabel: entry.episodeLabel
                                        )
                                        await LibraryModel.shared.load()
                                    }
                                } label: {
                                    Label("إزالة من الأخير", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .task { await library.load() }
        .fullScreenCover(item: $detailItem) { DetailView(item: $0) }
    }
}

/// Hype's bottom bar: five equal columns, the active one white.
struct HypeTabBar: View {
    @Binding var selection: Int

    private let tabs: [(icon: String, title: String)] = [
        ("house", "الرئيسية"),
        ("tv", "مسلسلات"),
        ("film", "أفلام"),
        ("heart", "المحفوظة"),
        ("clock", "الأخير")
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, tab in
                Button {
                    Haptics.select()
                    selection = index
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: selection == index ? tab.icon + ".fill" : tab.icon)
                            .font(.system(size: 20, weight: .regular))
                        Text(tab.title)
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundStyle(selection == index ? .white : CinemaTheme.tertiary)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            // Settings stay one tap away in every design: the tab bar is the one
            // thing on screen in all of them, and a design without it would hide
            // the settings screen entirely.
            Button {
                Haptics.select()
                selection = 5
            } label: {
                Image(systemName: selection == 5 ? "gearshape.fill" : "gearshape")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(selection == 5 ? .white : CinemaTheme.tertiary)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 10)
        .padding(.bottom, 4)
        .background(alignment: .top) {
            CinemaTheme.canvas
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(CinemaTheme.hairline)
                        .frame(height: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

/// Design 2 — the poster wall: search first, dense three-column grids, counters,
/// no hero and no glow. The opposite trade-off to the cinematic home.
struct PosterWallHomeView: View {
    @Binding var selection: Int
    @ObservedObject private var model = HomeModel.shared
    @State private var detailItem: CinemaItem?
    @State private var query = ""

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 10)]

    private var shelves: [Shelf] {
        guard !query.isEmpty else { return model.visibleShelves }
        return model.visibleShelves.compactMap { shelf in
            let hits = shelf.items.filter { $0.name.searchContains(query) }
            return hits.isEmpty ? nil : Shelf(id: shelf.id, title: shelf.title, items: hits)
        }
    }

    private var total: Int { model.shelves.reduce(0) { $0 + $1.items.count } }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("استكشف")
                        .font(.system(size: 34, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("\(total) عنوانًا محمّلًا من \(model.shelves.count) إضافة")
                        .font(.system(size: 13))
                        .foregroundStyle(CinemaTheme.muted)
                    Text("كل إضافة تعرض أول صفحة فقط؛ الأرقام هنا لما وصل الآن لا لكل ما تحتويه الإضافات.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted.opacity(0.8))
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(CinemaTheme.muted)
                    TextField("ابحث داخل ما لديك", text: $query)
                        .textFieldStyle(.plain)
                        .foregroundStyle(.white)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(CinemaTheme.muted)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(CinemaTheme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(CinemaTheme.hairline, lineWidth: 1))
                .padding(.horizontal, 20)

                FilterChipsBar(model: model)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        counter("\(Set(model.shelves.flatMap(\.items).filter { $0.type == "movie" }.map(\.id)).count)", "فيلمًا وصل")
                        counter("\(Set(model.shelves.flatMap(\.items).filter { $0.type == "series" }.map(\.id)).count)", "مسلسلاً وصل")
                        counter("\(model.channels)", "قناة")
                    }
                    // No addon publishes how large its library is, so the number
                    // here is what its first page handed over. Calling it a
                    // library total made 105 films and 120 series look wrong.
                    Text("الأعداد لما وصل من أول صفحة في كل إضافة أو مصدر، لا إجمالي مكتباتها.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.tertiary)
                        .lineLimit(2)
                }
                .padding(.horizontal, 20)

                if model.loading {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(0..<12, id: \.self) { _ in ShimmerBlock(height: 170, width: nil) }
                    }
                    .padding(.horizontal, 20)
                } else if shelves.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("لا شيء هنا بعد")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                        Text("ثبّت المصادر الجاهزة أو أضف إضافة من الإعدادات ← الإضافات.")
                            .font(.system(size: 13))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                } else {
                    ForEach(shelves) { shelf in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(shelf.title)
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("\(shelf.items.count)")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                                ForEach(shelf.items) { item in
                                    PosterCard(
                                        item: item,
                                        width: 104,
                                        progress: model.continueWatching.first { $0.item.id == item.id }?.fraction ?? 0,
                                        saved: model.favorites.contains(item.id),
                                        onOpen: { detailItem = item }
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                Spacer(minLength: 120)
            }
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .task { await model.load() }
        .refreshable { await model.load(force: true) }
        .fullScreenCover(item: $detailItem) { DetailView(item: $0) }
    }

    private func counter(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(CinemaTheme.accent)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(CinemaTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(CinemaTheme.elevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private extension HomeModel {
    var channels: Int {
        shelves.flatMap(\.items).filter { $0.type == "channel" || $0.type == "tv" }.count
    }
}

/// Design 3 — the panorama: one full-bleed backdrop with the title over it, then
/// wide 16:9 cards instead of posters. Fewer, larger pictures per screen.
struct PanoramaHomeView: View {
    @Binding var selection: Int
    @ObservedObject private var model = HomeModel.shared
    @AppStorage("cinemax.showContinue") private var showContinue = true
    @State private var detailItem: CinemaItem?
    @State private var glow: [Color] = [CinemaTheme.accent]

    private var spotlight: CinemaItem? { model.heroItems.first }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                hero
                FilterChipsBar(model: model)
                    .padding(.top, 14)
                if model.loading {
                    HStack(spacing: 12) {
                        ForEach(0..<2, id: \.self) { _ in ShimmerBlock(height: 140, width: 248) }
                    }
                    .padding(.horizontal, 20)
                } else {
                    if showContinue, !model.continueWatching.isEmpty {
                        SectionHeader(title: "أكمل المشاهدة")
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 12) {
                                ForEach(model.continueWatching) { entry in
                                    ContinueCard(entry: entry) { detailItem = entry.item }
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                Haptics.tap()
                                                model.removeResume(entry)
                                            } label: {
                                                Label("إزالة من قيد المشاهدة", systemImage: "trash")
                                            }
                                        }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    ForEach(model.visibleShelves) { shelf in
                        SectionHeader(title: shelf.title)
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 12) {
                                ForEach(shelf.items) { item in
                                    WideCard(item: item) { detailItem = item }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }
                Spacer(minLength: 120)
            }
        }
        .background(AmbientGlow(colors: glow).ignoresSafeArea())
        .task { await model.load() }
        .refreshable { await model.load(force: true) }
        .fullScreenCover(item: $detailItem) { DetailView(item: $0) }
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: spotlight?.backdropURL ?? spotlight?.posterURL)
                .frame(height: 520)
                .overlay(
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.15), location: 0.0),
                            .init(color: CinemaTheme.canvas.opacity(0.85), location: 0.72),
                            .init(color: CinemaTheme.canvas, location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            VStack(alignment: .leading, spacing: 12) {
                Text(Brand.name.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(4)
                    .foregroundStyle(.white.opacity(0.65))
                if let item = spotlight {
                    Text(item.name)
                        .font(.system(size: 34, weight: .heavy))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .shadow(color: .black.opacity(0.5), radius: 14, y: 6)
                    HStack(spacing: 8) {
                        if let rating = item.rating, !rating.isEmpty { CinemaPill(text: "★ \(rating)") }
                        if let year = item.releaseInfo, !year.isEmpty { CinemaPill(text: year, tint: CinemaTheme.muted) }
                        CinemaPill(text: item.type == "series" ? "مسلسل" : "فيلم", tint: CinemaTheme.muted)
                    }
                    Button { detailItem = item } label: {
                        Label("ابدأ المشاهدة", systemImage: "play.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 13)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(CinemaPressStyle())
                    .padding(.top, 4)
                } else if model.loading {
                    ShimmerBlock(height: 26, width: 240)
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 24)
        }
        .frame(height: 520)
        .task(id: spotlight?.id) {
            guard let url = spotlight?.posterURL else { return }
            let colors = await PaletteSampler.colors(for: url)
            if !colors.isEmpty { glow = colors }
        }
    }
}


// MARK: - Settings hub

/// A grouped settings row: icon, title, one line of context, and a chevron.
struct SettingsRow: View {
    let icon: String
    let title: String
    let detail: String
    var value: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(CinemaTheme.accent)
                .frame(width: 34, height: 34)
                .background(CinemaTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(CinemaTheme.muted)
            }
            Image(systemName: "chevron.left")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CinemaTheme.muted.opacity(0.7))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
        )
    }
}

/// One titled group of rows.
struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CinemaTheme.muted)
                .padding(.leading, 4)
            VStack(spacing: 10) { content() }
        }
    }
}

/// What the app has measured about each source: how fast an addon answers and
/// how many times in a row it failed, plus how many links carry a track record
/// of their own. It is the evidence the source list is ordered by, shown
/// instead of guessed at.
struct SourceHealthScreen: View {
    @State private var rows: [SourceHealthRow] = []
    @State private var linkCount = 0
    @State private var loading = true
    @State private var cleared = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                summary

                if loading {
                    ProgressView()
                        .tint(CinemaTheme.accent)
                        .padding(20)
                        .frame(maxWidth: .infinity)
                } else if rows.isEmpty {
                    Text("لا سجل بعد: هذه الأرقام تُكتب من التشغيل الحقيقي، فأول فيلم يبدأ بتعبئتها.")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                        .padding(.horizontal, 20)
                        .lineSpacing(4)
                } else {
                    VStack(spacing: 10) {
                        ForEach(rows) { row in
                            HStack(spacing: 12) {
                                Image(systemName: symbol(row))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(tint(row))
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.name)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(detail(row))
                                        .font(.system(size: 11))
                                        .foregroundStyle(CinemaTheme.muted)
                                }
                                Spacer(minLength: 8)
                                if !row.skipped, row.ms > 0 {
                                    Text(verdict(row.ms))
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.muted)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.white.opacity(0.07), in: Capsule())
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
                            )
                        }
                    }
                    .padding(.horizontal, 20)

                    Button {
                        Haptics.tap()
                        CinemaAPI.shared.resetSourceHealth()
                        cleared = true
                        Task { await load() }
                    } label: {
                        Text(cleared ? "مُسح سجل الإضافات" : "امسح سجل الإضافات")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.favourite)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 20)
                }

                Spacer(minLength: 60)
            }
            .padding(.top, 8)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("حالة المصادر")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("ما قاسه التطبيق فعلًا")
                .font(.system(size: 11, weight: .semibold))
                .tracking(2)
                .foregroundStyle(CinemaTheme.muted)
            Text("حالة المصادر")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(.white)
            Text(
                ArabicCount.text(
                    rows.count,
                    one: "إضافة",
                    two: "إضافتان",
                    few: "إضافات",
                    many: "إضافة"
                )
                + " لها سجل · "
                + ArabicCount.text(
                    linkCount,
                    one: "رابط",
                    two: "رابطان",
                    few: "روابط",
                    many: "رابطًا"
                )
                + " له سجل"
            )
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CinemaTheme.accent)
            Text("السرعة هي متوسط زمن الإجابة، والفشل يُحسب متتاليًا: إضافة فشلت ثلاثًا تستريح ثم تُسأل من جديد.")
                .font(.system(size: 11))
                .foregroundStyle(CinemaTheme.muted)
                .lineSpacing(4)
        }
        .padding(.horizontal, 20)
    }

    private func symbol(_ row: SourceHealthRow) -> String {
        if row.skipped { return "pause.circle.fill" }
        return row.failures > 0 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
    }

    private func tint(_ row: SourceHealthRow) -> Color {
        if row.skipped { return CinemaTheme.muted }
        return row.failures > 0 ? CinemaTheme.favourite : CinemaTheme.accent
    }

    private func detail(_ row: SourceHealthRow) -> String {
        if row.skipped { return "متوقفة مؤقتًا بعد فشل متكرر" }
        if row.ms <= 0 { return row.failures > 0 ? "\(row.failures) فشل" : "لم تُقس بعد" }
        return "\(row.ms) ms · \(row.failures) فشل"
    }

    private func verdict(_ ms: Int64) -> String {
        if ms < 800 { return "سريعة" }
        if ms < 2_500 { return "متوسطة" }
        return "بطيئة"
    }

    private func load() async {
        let health = await CinemaAPI.shared.sourceHealth()
        // The fastest answer first, the resting ones last: the row a viewer
        // cares about is the one that is about to be asked.
        rows = health.sorted { lhs, rhs in
            if lhs.skipped != rhs.skipped { return !lhs.skipped }
            if lhs.ms == 0 { return false }
            if rhs.ms == 0 { return true }
            return lhs.ms < rhs.ms
        }
        linkCount = await CinemaAPI.shared.sourceLinkHealth().count
        loading = false
    }
}

/// Everything that feeds the catalogue in one place: the Stremio addons, the
/// Nuvio repositories behind them, the metadata key, the manifest check and the
/// sharing tools. Four separate entries in settings hid how they relate; here
/// the counts sit together and every action is one tap away.
struct SourcesHubScreen: View {
    @AppStorage("cinemax.autoRefresh") private var autoRefresh = true
    @State private var addons: [InstalledAddonRow] = []
    @State private var repos: [NuvioRepositoryRow] = []
    @State private var checking = false
    @State private var checkNote: String?
    @State private var loading = true

    private var providerCount: Int {
        repos.reduce(0) { $0 + $1.providers.count }
    }

    private var enabledProviders: Int {
        repos.reduce(0) { $0 + $1.enabledCount }
    }

    private var tmdbState: String {
        CinemaAPI.shared.tmdbKey.isEmpty ? "غير مضبوط" : "مضبوط"
    }

    /// When the manifests were last asked, so the row says how fresh its answer
    /// is instead of looking like a result from days ago.
    private var lastCheckLabel: String {
        guard let date = UserDefaults.standard.object(forKey: "cinemax.lastAddonCheck") as? Date else {
            return "يسأل كل manifest عن نفسه ويقول أيّها يعمل وأيّها سقط"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "ar")
        formatter.unitsStyle = .full
        return "قُرئ " + formatter.localizedString(for: date, relativeTo: Date())
    }

    /// What the check row says: the result just measured, or the last one the
    /// app took on its own with its date.
    private var checkDetail: String {
        if let checkNote { return checkNote }
        guard let summary = DailyChecks.addonSummary else { return lastCheckLabel }
        return summary + " · " + lastCheckLabel
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                summary

                SettingsSection(title: "الإضافات") {
                    NavigationLink {
                        AddonsSettings()
                    } label: {
                        SettingsRow(
                            icon: "puzzlepiece.extension.fill",
                            title: "مدير الإضافات",
                            detail: "ثبّت المجموعة الجاهزة، أضف رابط manifest، أو أزل إضافة",
                            value: "\(addons.count) مثبتة"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        SourcesControlSettings()
                    } label: {
                        SettingsRow(
                            icon: "slider.horizontal.3",
                            title: "المصادر عند التشغيل",
                            detail: "إطفاء إضافة أو تشغيلها، الروابط المخفية، وشكل القائمة",
                            value: "تخصيص"
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)

                SettingsSection(title: "مستودعات Nuvio") {
                    NavigationLink {
                        NuvioSettings()
                    } label: {
                        SettingsRow(
                            icon: "bolt.horizontal.circle.fill",
                            title: "المستودعات والمزوّدون",
                            detail: "سكربتات المصادر: مزوّد يعمل وآخر متوقف، بمستودعه",
                            value: "\(repos.count) مستودع"
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)

                SettingsSection(title: "الخدمات والمفاتيح") {
                    NavigationLink {
                        TmdbSettings()
                    } label: {
                        SettingsRow(
                            icon: "star.bubble.fill",
                            title: "TMDB",
                            detail: "عنوان ووصف عربي وتقييم حقيقي — بمفتاح مجاني",
                            value: tmdbState
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        SharingSettings()
                    } label: {
                        SettingsRow(
                            icon: "square.and.arrow.up.on.square.fill",
                            title: "تصدير واستيراد",
                            detail: "روابط إضافاتك ومستودعاتك: نسخ، مشاركة، أو لصقها في جهاز ثانٍ",
                            value: nil
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)

                SettingsSection(title: "التحديث والفحص") {
                    HStack(spacing: 14) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .frame(width: 34, height: 34)
                            .background(
                                CinemaTheme.accent.opacity(0.14),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        VStack(alignment: .leading, spacing: 2) {
                            Text("التحديث التلقائي")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("صفوف الرئيسية تُقرأ من جديد عند كل زيارة")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        Spacer(minLength: 8)
                        Toggle("", isOn: $autoRefresh)
                            .labelsHidden()
                            .tint(CinemaTheme.accent)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
                    )

                    Button {
                        Haptics.tap()
                        Task { await runCheck() }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(CinemaTheme.accent)
                                .frame(width: 34, height: 34)
                                .background(
                                    CinemaTheme.accent.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                            VStack(alignment: .leading, spacing: 2) {
                                Text("افحص الإضافات الآن")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(checkDetail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(
                                        checkNote == nil ? CinemaTheme.muted : CinemaTheme.accent
                                    )
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 8)
                            if checking {
                                ProgressView().tint(CinemaTheme.accent)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(checking || addons.isEmpty)

                    NavigationLink {
                        SourceHealthScreen()
                    } label: {
                        SettingsRow(
                            icon: "waveform.path.ecg",
                            title: "حالة المصادر",
                            detail: "زمن استجابة كل إضافة وفشلها المتتالي، وعدد الروابط ذات السجل",
                            value: nil
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        WatchStatsScreen()
                    } label: {
                        SettingsRow(
                            icon: "chart.bar.xaxis",
                            title: "إحصاءات المشاهدة",
                            detail: "الساعات والأفلام والمسلسلات وأكثر ما أخذ وقتك، على هذا الجهاز",
                            value: nil
                        )
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 14) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .frame(width: 34, height: 34)
                            .background(
                                Color.white.opacity(0.06),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                        Text("آخر تحديث للكتالوج")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer(minLength: 8)
                        Text(CinemaxPrefs.lastRefreshLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 20)

                Spacer(minLength: 140)
            }
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("المصادر")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    /// The counts, read together, so the screen says what the app really has
    /// before the viewer opens any of the four screens behind it.
    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("كل ما يغذّي الكتالوج")
                .font(.system(size: 11, weight: .semibold))
                .tracking(2)
                .foregroundStyle(CinemaTheme.muted)
            Text("المصادر والإضافات")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(.white)
            HStack(spacing: 8) {
                hubPill(
                    ArabicCount.text(
                        addons.count,
                        one: "إضافة",
                        two: "إضافتان",
                        few: "إضافات",
                        many: "إضافة"
                    ),
                    icon: "puzzlepiece.extension.fill"
                )
                hubPill(
                    ArabicCount.text(
                        repos.count,
                        one: "مستودع",
                        two: "مستودعان",
                        few: "مستودعات",
                        many: "مستودعًا"
                    ),
                    icon: "bolt.horizontal.circle.fill"
                )
                hubPill("\(enabledProviders)/\(providerCount) مزوّد", icon: "bolt.fill")
            }
            Text(
                loading
                    ? "يُقرأ عدد الإضافات من المحرك…"
                    : "الأعداد من المحرك نفسه الذي يفتح الفيلم، لا من قائمة محفوظة هنا."
            )
            .font(.system(size: 11))
            .foregroundStyle(CinemaTheme.muted)
            .lineSpacing(3)
        }
        .padding(.horizontal, 20)
    }

    private func hubPill(_ text: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(CinemaTheme.muted)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.07), in: Capsule())
    }

    private func load() async {
        addons = await CinemaAPI.shared.installedAddons()
        repos = await CinemaAPI.shared.nuvioRepositories()
        loading = false
    }

    private func runCheck() async {
        checking = true
        checkNote = nil
        let results = await CinemaAPI.shared.checkAddons()
        let alive = results.filter(\.ok).count
        checkNote = results.isEmpty
            ? (addons.isEmpty ? "لا إضافة مثبتة لفحصها" : "تعذر إتمام الفحص")
            : "الفحص: \(alive) تعمل من \(results.count)"
        // The counters and the date move together now, so the summary line and
        // the freshness line come from the very same check.
        DailyChecks.record(results)
        checking = false
        Haptics.select()
    }
}

struct SettingsView: View {
    @AppStorage("cinemax.design") private var design = "cinematic"
    @AppStorage("cinemax.accent") private var accent = "raif"
    @AppStorage("cinemax.oled") private var oled = false
    @AppStorage("cinemax.autoplayNext") private var autoplayNext = true
    @AppStorage("cinemax.subtitleLang") private var subtitleLang = "ar"
    @State private var query = ""

    /// Every screen the hub can reach, with the words a viewer might search for.
    private struct Destination: Identifiable {
        let id: String
        let title: String
        let detail: String
        let icon: String
        let keywords: String
        var value: String? = nil
    }

    private var destinations: [Destination] {
        [
            Destination(id: "health", title: "حالة المصادر", detail: "زمن استجابة كل إضافة وفشلها المتتالي", icon: "waveform.path.ecg", keywords: "حالة صحة مصادر فشل سرعة health source stats"),
            Destination(id: "hub", title: "المصادر والإضافات", detail: "كل ما يغذّي الكتالوج في مكان واحد", icon: "antenna.radiowaves.left.and.right", keywords: "مصادر اضافات مستودعات مزودون مفاتيح فحص تصدير hub sources addons nuvio tmdb"),
            Destination(id: "appearance", title: "المظهر واللغة", detail: "لون، أنماط جاهزة، زوايا، اهتزاز", icon: "paintpalette.fill", keywords: "لون مظهر نمط زوايا اهتزاز oled accent theme"),
            Destination(id: "layout", title: "التخطيط", detail: "تصميم الرئيسية، الهيرو، الصفوف", icon: "rectangle.3.group.fill", keywords: "تخطيط رئيسية صفوف هيرو بوستر home layout"),
            Destination(id: "addons", title: "الإضافات", detail: "تثبيت، فحص، تحديث، ترتيب، إعدادات كل إضافة", icon: "puzzlepiece.extension.fill", keywords: "اضافات ستريميو addons stremio manifest"),
            Destination(id: "sources", title: "المصادر", detail: "تشغيل إضافة أو إطفاؤها، المخفي، العرض", icon: "slider.horizontal.3", keywords: "مصادر اطفاء تشغيل اخفاء طي عرض sources hide off"),
            Destination(id: "siri", title: "Siri والاختصارات", detail: "العبارات التي تنفّذها بصوتك", icon: "waveform", keywords: "siri سيري اختصارات shortcuts صوت"),
            Destination(id: "nuvio", title: "مزوّدو Nuvio", detail: "مستودعات، مزوّدون، بروكسي وكوكي", icon: "bolt.horizontal.circle.fill", keywords: "نيفيو مزود مستودع بروكسي كوكي nuvio provider repo"),
            Destination(id: "tmdb", title: "TMDB", detail: "مفتاح الكتالوج العربي", icon: "star.bubble.fill", keywords: "tmdb مفتاح كتالوج"),
            Destination(id: "sharing", title: "تصدير ومشاركة", detail: "روابط، ملف JSON، استيراد", icon: "square.and.arrow.up.on.square.fill", keywords: "تصدير استيراد مشاركة json نسخة روابط share"),
            Destination(id: "playback", title: "التشغيل", detail: "المشغّل، التقديم، المصادر", icon: "play.rectangle.fill", keywords: "تشغيل مشغل تقديم مصدر جودة player"),
            Destination(id: "subtitles", title: "الترجمة", detail: "اللغة، الحجم، الاختيار التلقائي", icon: "captions.bubble.fill", keywords: "ترجمة لغة حجم subtitle"),
            Destination(id: "streaming", title: "البث والمشغّل", detail: "فك ترميز، كاش، تدوير", icon: "antenna.radiowaves.left.and.right", keywords: "بث كاش ترميز تدوير streaming cache hwdec"),
            Destination(id: "library", title: "المكتبة والبحث", detail: "ترتيب افتراضي ونوع البحث", icon: "books.vertical.fill", keywords: "مكتبة بحث ترتيب library search"),
            Destination(id: "stats", title: "الإحصاءات", detail: "ما في مكتبتك وحجم التنزيلات", icon: "chart.bar.fill", keywords: "احصائيات stats"),
            Destination(id: "data", title: "البيانات", detail: "مسح، نسخة احتياطية، قفل التطبيق", icon: "externaldrive.fill", keywords: "بيانات نسخ احتياطي مسح قفل data backup lock"),
            Destination(id: "about", title: "عن التطبيق", detail: "الإصدار، التشخيص، شاشة البداية", icon: "info.circle.fill", keywords: "حول اصدار about version"),
            Destination(id: "selftest", title: "الفحص الذاتي", detail: "قراءة HLS، سباق المرايا، تطبيع البحث، الملفات", icon: "checkmark.shield.fill", keywords: "فحص اختبار تشخيص selftest test diagnose hls race")
        ]
    }

    private var matches: [Destination] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        return destinations.filter {
            $0.title.searchContains(text)
                || $0.detail.searchContains(text)
                || $0.keywords.searchContains(text)
        }
    }

    @ViewBuilder
    private func destinationView(_ id: String) -> some View {
        switch id {
        case "hub": SourcesHubScreen()
        case "health": SourceHealthScreen()
        case "appearance": AppearanceSettings()
        case "layout": LayoutSettings()
        case "addons": AddonsSettings()
        case "sources": SourcesControlSettings()
        case "siri": SiriSettings()
        case "nuvio": NuvioSettings()
        case "tmdb": TmdbSettings()
        case "sharing": SharingSettings()
        case "playback": PlaybackSettings()
        case "subtitles": SubtitleSettings()
        case "streaming": StreamingSettings()
        case "library": LibrarySettings()
        case "stats": StatsSettings()
        case "data": DataSettings()
        case "about": AboutSettings()
        case "selftest": SelfTestView()
        default: EmptyView()
        }
    }

    private var subtitleName: String {
        switch subtitleLang {
        case "ar": return "العربية"
        case "en": return "English"
        default: return "إيقاف"
        }
    }

    private var designName: String {
        switch design {
        case "hype": return "واجهة Hype"
        case "wall": return "جدار بوسترات"
        case "panorama": return "بانورامي"
        default: return "سينمائي"
        }
    }

    private var accentName: String {
        AccentPalette.entries.first { $0.id == accent }?.name ?? "Raif"
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Brand.name.uppercased())
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(3)
                            .foregroundStyle(CinemaTheme.muted)
                        Text("الإعدادات")
                            .font(.system(size: 34, weight: .heavy))
                            .foregroundStyle(.white)
                        Text("الإصدار \(CinemaAPI.shared.versionLabel)")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                        TextField("ابحث في الإعدادات", text: $query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .autocorrectionDisabled()
                        if !query.isEmpty {
                            Button {
                                query = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 12))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(CinemaTheme.surface, in: Capsule())
                    .padding(.horizontal, 20)

                    if !query.isEmpty {
                        SettingsSection(title: matches.isEmpty ? "لا نتائج" : "نتائج البحث (\(matches.count))") {
                            if matches.isEmpty {
                                Text("جرّب كلمة أخرى: مشغّل، ترجمة، إضافات، مظهر، نسخ احتياطي…")
                                    .font(.system(size: 12))
                                    .foregroundStyle(CinemaTheme.muted)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(14)
                                    .background(
                                        CinemaTheme.surface,
                                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    )
                            } else {
                                ForEach(matches) { destination in
                                    NavigationLink {
                                        destinationView(destination.id)
                                    } label: {
                                        SettingsRow(
                                            icon: destination.icon,
                                            title: destination.title,
                                            detail: destination.detail,
                                            value: destination.value
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    SettingsSection(title: "المظهر") {
                        NavigationLink {
                            AppearanceSettings()
                        } label: {
                            SettingsRow(
                                icon: "paintpalette.fill",
                                title: "المظهر واللغة",
                                detail: "لون الواجهة، أسود AMOLED، تقليل الحركة",
                                value: accentName
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            LayoutSettings()
                        } label: {
                            SettingsRow(
                                icon: "rectangle.3.group.fill",
                                title: "التخطيط",
                                detail: "شكل الصفحة الرئيسية: هيرو أو شبكة أو بانوراما",
                                value: designName
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)

                    SettingsSection(title: "المصادر") {
                        NavigationLink {
                            SourcesHubScreen()
                        } label: {
                            SettingsRow(
                                icon: "antenna.radiowaves.left.and.right",
                                title: "المصادر والإضافات",
                                detail: "إضافات Stremio، مستودعات Nuvio، مفتاح TMDB، الفحص، والتصدير — في مكان واحد"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)

                    SettingsSection(title: "التشغيل") {
                        NavigationLink {
                            PlaybackSettings()
                        } label: {
                            SettingsRow(
                                icon: "play.rectangle.fill",
                                title: "التشغيل",
                                detail: "المشغّل، الحلقة التالية تلقائيًا",
                                value: autoplayNext ? "تلقائي" : "يدوي"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            SubtitleSettings()
                        } label: {
                            SettingsRow(
                                icon: "captions.bubble.fill",
                                title: "الترجمة",
                                detail: "اللغة المفضلة، حجم الخط، والاختيار التلقائي",
                                value: subtitleName
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            StreamingSettings()
                        } label: {
                            SettingsRow(
                                icon: "antenna.radiowaves.left.and.right",
                                title: "البث والمشغل",
                                detail: "فك الترميز العتادي، بروفايل الأداء، وحجم كاش البث"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            SiriSettings()
                        } label: {
                            SettingsRow(
                                icon: "waveform",
                                title: "Siri والاختصارات",
                                detail: "قل «أكمل آخر حلقة» أو «فاجئني» فيعمل التطبيق"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)

                    SettingsSection(title: "مكتبتي") {
                        NavigationLink {
                            LibrarySettings()
                        } label: {
                            SettingsRow(
                                icon: "books.vertical.fill",
                                title: "المكتبة والبحث",
                                detail: "الترتيب الافتراضي ونوع البحث المحفوظ"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            StatsSettings()
                        } label: {
                            SettingsRow(
                                icon: "chart.bar.fill",
                                title: "الإحصاءات",
                                detail: "المحفوظة، مواضع التوقف، وحجم ما نُزّل على الجهاز",
                                value: "\(LibraryModel.shared.favorites.count + LibraryModel.shared.progress.count)"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)

                    SettingsSection(title: "المشاركة") {
                        NavigationLink {
                            SharingSettings()
                        } label: {
                            SettingsRow(
                                icon: "square.and.arrow.up.on.square.fill",
                                title: "تصدير ومشاركة",
                                detail: "روابط Stremio ومستودعات Nuvio: نسخ، مشاركة، واستيراد"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)

                    SettingsSection(title: "النظام") {
                        NavigationLink {
                            SelfTestView()
                        } label: {
                            SettingsRow(
                                icon: "checkmark.shield.fill",
                                title: "الفحص الذاتي",
                                detail: "يجرّب قراءة HLS وسباق المرايا وتطبيع البحث داخل التطبيق"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            DataSettings()
                        } label: {
                            SettingsRow(
                                icon: "externaldrive.fill",
                                title: "البيانات",
                                detail: "مسح سجل المشاهدة والمفضلة وكاش الكتالوج"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            AboutSettings()
                        } label: {
                            SettingsRow(
                                icon: "info.circle.fill",
                                title: "عن التطبيق",
                                detail: "ما يدعمه المحرك، والإصدار الحالي",
                                value: CinemaAPI.shared.versionLabel
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 20)

                    Spacer(minLength: 140)
                }
                .padding(.bottom, 20)
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
        }
    }
}

// MARK: - Settings sub-screens

struct AppearanceSettings: View {
    @AppStorage("cinemax.accent") private var accent = "raif"
    @AppStorage("cinemax.oled") private var oled = false
    @AppStorage("cinemax.reduceMotion") private var reduceMotion = false
    @AppStorage("cinemax.haptics") private var haptics = true
    @AppStorage("cinemax.corner") private var corner = "soft"
    @AppStorage("cinemax.hapticsLevel") private var hapticsLevel = "light"

    private struct ThemePreset: Identifiable {
        let id: String
        let title: String
        let detail: String
        let accentID: String
        let oled: Bool
        let cornerValue: String
        let hapticLevel: String
    }

    private let presets: [ThemePreset] = [
        ThemePreset(
            id: "cinema",
            title: "ليل السينما",
            detail: "ذهبي دافئ، أسود عميق، زوايا ناعمة",
            accentID: "raif",
            oled: true,
            cornerValue: "soft",
            hapticLevel: "light"
        ),
        ThemePreset(
            id: "neon",
            title: "نيون",
            detail: "وردي صارخ، أسود خالص، زوايا دائرية",
            accentID: "pink",
            oled: true,
            cornerValue: "round",
            hapticLevel: "medium"
        ),
        ThemePreset(
            id: "gold",
            title: "كلاسيكي ذهبي",
            detail: "كهرماني، خلفية ناعمة، زوايا حادة",
            accentID: "amber",
            oled: false,
            cornerValue: "sharp",
            hapticLevel: "heavy"
        ),
        ThemePreset(
            id: "calm",
            title: "هادئ",
            detail: "أزرق محيطي، أسود عميق، بلا حركة",
            accentID: "ocean",
            oled: true,
            cornerValue: "soft",
            hapticLevel: "light"
        )
    ]

    private let corners: [(id: String, title: String)] = [
        ("sharp", "حادة"), ("soft", "ناعمة"), ("round", "دائرية")
    ]

    private let hapticLevels: [(id: String, title: String)] = [
        ("light", "خفيف"), ("medium", "متوسط"), ("heavy", "قوي")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("أنماط جاهزة بنقرة")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 150), spacing: 10)],
                        spacing: 10
                    ) {
                        ForEach(presets) { preset in
                            Button {
                                Haptics.select()
                                apply(preset)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(AccentPalette.color(preset.accentID))
                                            .frame(width: 12, height: 12)
                                        Capsule()
                                            .fill(preset.oled ? Color.black : Color(white: 0.12))
                                            .frame(width: 20, height: 12)
                                            .overlay(Capsule().strokeBorder(CinemaTheme.hairline, lineWidth: 1))
                                        Spacer()
                                        if accent == preset.accentID {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 12))
                                                .foregroundStyle(CinemaTheme.accent)
                                        }
                                    }
                                    Text(preset.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text(preset.detail)
                                        .font(.system(size: 10))
                                        .foregroundStyle(CinemaTheme.muted)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    CinemaTheme.surface,
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Text("لون الواجهة")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 12)], spacing: 16) {
                    ForEach(AccentPalette.entries, id: \.id) { entry in
                        Button {
                            Haptics.select()
                            accent = entry.id
                        } label: {
                            VStack(spacing: 7) {
                                ZStack {
                                    Circle()
                                        .fill(AccentPalette.color(entry.id))
                                        .frame(width: 44, height: 44)
                                    if accent == entry.id {
                                        Circle()
                                            .strokeBorder(Color.white, lineWidth: 2)
                                            .frame(width: 54, height: 54)
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundStyle(.black)
                                    }
                                }
                                .frame(height: 56)
                                Text(entry.name)
                                    .font(.system(size: 10))
                                    .foregroundStyle(accent == entry.id ? .white : CinemaTheme.muted)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(spacing: 12) {
                    Toggle(isOn: $oled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("أسود AMOLED")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white)
                            Text("خلفية سوداء خالصة بدل الأسود الناعم")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }
                    .tint(CinemaTheme.accent)

                    Toggle(isOn: $reduceMotion) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("تقليل الحركة")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white)
                            Text("يوقف الحركات التلقائية وانتقالات البطاقات")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }
                    .tint(CinemaTheme.accent)

                    Toggle(isOn: $haptics) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("الاهتزاز عند اللمس")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white)
                            Text("رد فعل لمسي خفيف على الأزرار والبطاقات")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }
                    .tint(CinemaTheme.accent)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("شكل زوايا البوسترات")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                        HStack(spacing: 8) {
                            ForEach(corners, id: \.id) { entry in
                                Button {
                                    Haptics.select()
                                    withAnimation(.easeInOut(duration: 0.2)) { corner = entry.id }
                                } label: {
                                    Text(entry.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(corner == entry.id ? .black : .white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background {
                                            Capsule().fill(
                                                corner == entry.id
                                                    ? CinemaTheme.accent
                                                    : Color.white.opacity(0.08)
                                            )
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("قوة الاهتزاز")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                        HStack(spacing: 8) {
                            ForEach(hapticLevels, id: \.id) { entry in
                                Button {
                                    hapticsLevel = entry.id
                                    Haptics.tap()
                                } label: {
                                    Text(entry.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(hapticsLevel == entry.id ? .black : .white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background {
                                            Capsule().fill(
                                                hapticsLevel == entry.id
                                                    ? CinemaTheme.accent
                                                    : Color.white.opacity(0.08)
                                            )
                                        }
                                }
                                .buttonStyle(.plain)
                                .disabled(!haptics)
                                .opacity(haptics ? 1 : 0.4)
                            }
                        }
                    }
                }
                .padding(16)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("المظهر واللغة")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// One tap sets a whole look: colour, canvas, corners and touch feel.
    private func apply(_ preset: ThemePreset) {
        accent = preset.accentID
        oled = preset.oled
        corner = preset.cornerValue
        hapticsLevel = preset.hapticLevel
        reduceMotion = preset.id == "calm"
        Haptics.tap()
    }
}

struct LayoutSettings: View {
    @AppStorage("cinemax.design") private var design = "hype"
    @AppStorage("cinemax.heroAuto") private var heroAuto = true
    @AppStorage("cinemax.showContinue") private var showContinue = true
    @AppStorage("cinemax.showHero") private var showHero = true
    @AppStorage("cinemax.autoRefresh") private var autoRefresh = true
    @AppStorage("cinemax.maxShelves") private var maxShelves = 28
    @State private var posterWidth = Int(CinemaxPrefs.posterMinWidth)

    private let shelfLimits: [(value: Int, title: String)] = [
        (14, "14 صفًا"), (28, "28 صفًا"), (42, "42 صفًا")
    ]

    private let options: [(id: String, title: String, detail: String)] = [
        ("hype", "واجهة Hype", "شعار مرجاني وبحث كبسولة، هيرو واحد ولوحة صفوف، وخمسة تبويبات"),
        ("cinematic", "سينمائي زجاجي", "هيرو بعرض الشاشة ووهج بلون البوستر وصفوف بوسترات"),
        ("wall", "جدار بوسترات", "بحث أولًا وشبكات كثيفة وعدّادات، بلا هيرو"),
        ("panorama", "بانورامي", "خلفية واحدة غامرة ثم بطاقات عريضة 16:9")
    ]

    private let densities: [(width: Int, title: String)] = [
        (128, "كبيرة"), (112, "متوسطة"), (96, "صغيرة")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 10) {
                    ForEach(options, id: \.id) { option in
                        Button {
                            Haptics.select()
                            withAnimation(.easeInOut(duration: 0.2)) { design = option.id }
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(option.title)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text(option.detail)
                                        .font(.system(size: 11))
                                        .foregroundStyle(CinemaTheme.muted)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                                Image(systemName: design == option.id ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 20))
                                    .foregroundStyle(design == option.id ? CinemaTheme.accent : CinemaTheme.muted)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                design == option.id ? CinemaTheme.accent.opacity(0.14) : CinemaTheme.surface,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(
                                        design == option.id ? CinemaTheme.accent.opacity(0.6) : CinemaTheme.hairline,
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("حجم البوسترات في الشبكات")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(densities, id: \.width) { entry in
                            Button {
                                Haptics.select()
                                posterWidth = entry.width
                                CinemaxPrefs.setPosterWidth(entry.width)
                            } label: {
                                Text(entry.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(posterWidth == entry.width ? .black : .white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 9)
                                    .background {
                                        Capsule().fill(
                                            posterWidth == entry.width ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                Toggle(isOn: $heroAuto) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("الهيرو يتقدم تلقائيًا")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("ينتقل الغلاف الكبير إلى العنوان التالي كل ثماني ثوانٍ")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)
                .padding(.top, 4)

                Toggle(isOn: $showContinue) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("صف «أكمل المشاهدة»")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("يظهر أعلى الرئيسية حين يكون لك موضع توقف محفوظ")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $showHero) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("الغلاف الكبير (الهيرو)")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("إيقافه يجعل الرئيسية صفوفًا فقط، بلا غلاف في الأعلى")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $autoRefresh) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("تحديث الكتالوجات عند كل زيارة")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("إيقافه يجعل الكتالوج يبقى دقيقة كاملة قبل إعادة الجلب، لتوفير البيانات")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                VStack(alignment: .leading, spacing: 8) {
                    Text("عدد الصفوف في الرئيسية")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(shelfLimits, id: \.value) { entry in
                            Button {
                                Haptics.select()
                                maxShelves = entry.value
                                HomeModel.shared.resetCache()
                            } label: {
                                Text(entry.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(maxShelves == entry.value ? .black : .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill(
                                            maxShelves == entry.value ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("عدد أكبر يعني صفوفًا أكثر من إضافاتك، وجلبًا أطول قليلًا في أول تحميل.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(3)
                }

                if !HomeModel.shared.hiddenShelves.isEmpty {
                    HStack(spacing: 8) {
                        Text("\(HomeModel.shared.hiddenShelves.count) صفًا مخفيًا في الرئيسية")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                        Spacer()
                        Button("إظهار الكل") {
                            Haptics.select()
                            HomeModel.shared.unhideAll()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                        .buttonStyle(.plain)
                    }
                }
                }
                .padding(16)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("التخطيط")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SubtitleSettings: View {
    @AppStorage("cinemax.subtitleLang") private var language = "ar"
    @AppStorage("cinemax.subtitleSize") private var size = "medium"
    @AppStorage("cinemax.subtitleAuto") private var autoSelect = true
    @AppStorage("cinemax.subColor") private var color = SubtitlePalette.fallback

    private let languages: [(id: String, title: String)] = [
        ("ar", "العربية"), ("en", "English"), ("off", "إيقاف")
    ]
    private let sizes: [(id: String, title: String)] = [
        ("small", "صغير"), ("medium", "متوسط"), ("large", "كبير")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("اللغة المفضلة")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(languages, id: \.id) { entry in
                            Button {
                                Haptics.select()
                                language = entry.id
                            } label: {
                                Text(entry.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(language == entry.id ? .black : .white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 9)
                                    .background {
                                        Capsule().fill(
                                            language == entry.id ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("حجم خط الترجمة")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(sizes, id: \.id) { entry in
                            Button {
                                Haptics.select()
                                size = entry.id
                            } label: {
                                Text(entry.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(size == entry.id ? .black : .white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 9)
                                    .background {
                                        Capsule().fill(
                                            size == entry.id ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("لون الترجمة")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 10) {
                        ForEach(SubtitlePalette.entries, id: \.0) { entry in
                            Button {
                                Haptics.select()
                                color = entry.0
                            } label: {
                                Circle()
                                    .fill(SubtitlePalette.color(entry.0))
                                    .frame(width: 26, height: 26)
                                    .overlay {
                                        Circle().strokeBorder(
                                            color == entry.0
                                                ? CinemaTheme.accent
                                                : Color.white.opacity(0.22),
                                            lineWidth: color == entry.0 ? 2.5 : 1
                                        )
                                    }
                                    .padding(3)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(entry.1)
                        }
                        Spacer(minLength: 0)
                    }
                }

                // A dark frame that shows exactly how big the subtitle will be.
                VStack {
                    Spacer(minLength: 0)
                    Text("هكذا ستظهر الترجمة على الشاشة")
                        .font(.system(size: previewSize, weight: .semibold))
                        .foregroundStyle(SubtitlePalette.color(color))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .shadow(color: .black.opacity(0.9), radius: 3, y: 1)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 116)
                .background(Color.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
                )

                Toggle(isOn: $autoSelect) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("اختيار الترجمة تلقائيًا")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("عند تشغيل ملف فيه ترجمة باللغة المفضلة تُختار وحدها")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Text("الملفات التي لا تحتوي ترجمة مدمجة: افتح لوحة التشغيل ← «ترجمة من رابط» والصق رابط ملف .srt أو .vtt، ويجلبه المشغّل مباشرة.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)
            }
            .padding(16)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("الترجمة")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The point size the player uses for each of the three steps.
    private var previewSize: CGFloat {
        switch size {
        case "small": return 13
        case "large": return 21
        default: return 17
        }
    }
}

// MARK: - Self test

/// Runs the parts that decide whether a source plays — the HLS reader, the
/// racing probe, the expiry reader, the search folding and the file writer —
/// and shows every answer with the time it took, so a slow or wrong result is
/// visible on the screen instead of guessed at.
struct SelfTestView: View {
    private struct Outcome: Identifiable {
        let id: String
        let title: String
        var running = false
        var passed: Bool?
        var note = ""
        var milliseconds = 0
    }

    @State private var outcomes: [Outcome] = []
    @State private var running = false

    /// Apple's own test stream: a master playlist that always answers and needs
    /// no key, so the reader is checked against real bytes.
    private let sample = "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8"

    private var summary: String {
        let done = outcomes.filter { $0.passed != nil }
        guard !done.isEmpty else { return "الفحص الذاتي" }
        let passed = done.filter { $0.passed == true }.count
        return "\(passed) من \(done.count) ناجح"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(summary)
                        .font(.system(size: 24, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("يفحص داخل التطبيق ما يقرّر إن كان المصدر سيعمل: تطبيع البحث، انتهاء صلاحية الروابط، قراءة HLS، سباق المرايا، وحفظ الملفات. فحصان منها يحتاجان اتصالًا.")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(4)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                Button {
                    Haptics.tap()
                    Task { @MainActor in await run() }
                } label: {
                    HStack(spacing: 8) {
                        if running {
                            ProgressView().tint(.black)
                        } else {
                            Image(systemName: "bolt.horizontal.circle.fill")
                                .font(.system(size: 13, weight: .bold))
                        }
                        Text(running ? "يُجري الفحوص…" : "تشغيل الفحوص")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(CinemaTheme.accent, in: Capsule())
                }
                .buttonStyle(CinemaPressStyle())
                .disabled(running)

                VStack(spacing: 0) {
                    ForEach(outcomes) { outcome in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: icon(outcome))
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(tint(outcome))
                                .frame(width: 22)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(outcome.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                if !outcome.note.isEmpty {
                                    Text(outcome.note)
                                        .font(.system(size: 11))
                                        .foregroundStyle(CinemaTheme.muted)
                                        .lineLimit(3)
                                        .lineSpacing(2)
                                }
                            }
                            Spacer()
                            if outcome.milliseconds > 0 {
                                Text("\(outcome.milliseconds) م.ث")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                        }
                        .padding(14)
                        if outcome.id != outcomes.last?.id {
                            Divider().overlay(CinemaTheme.hairline)
                        }
                    }
                }
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                Text("النتيجة تُسجَّل في سجل الأحداث، فما يظهر هنا يُقارن بما يحدث أثناء التشغيل.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(3)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("الفحص الذاتي")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func icon(_ outcome: Outcome) -> String {
        if outcome.running { return "hourglass" }
        guard let passed = outcome.passed else { return "circle" }
        return passed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private func tint(_ outcome: Outcome) -> Color {
        if outcome.running { return CinemaTheme.muted }
        guard let passed = outcome.passed else { return CinemaTheme.muted }
        return passed ? CinemaTheme.accent : CinemaTheme.favourite
    }

    @MainActor
    private func begin(_ id: String) -> Date {
        if let index = outcomes.firstIndex(where: { $0.id == id }) {
            outcomes[index].running = true
        }
        return Date()
    }

    /// The three newest pieces of logic, each proved on the device without a
    /// network: a link's language comes from its own words, the filters that
    /// were chosen are the ones the next title opens with, and a pinned source
    /// belongs to one title only.
    @MainActor
    private func checkLanguage() async {
        let start = begin("language")
        let arabic = StreamChoice(
            url: "https://x.test/a.mkv",
            addon: "فحص",
            title: "1080p · عربي · 2.1 GB",
            quality: "1080p"
        )
        let multi = StreamChoice(
            url: "https://x.test/c.mkv",
            addon: "فحص",
            title: "1080p · Multi · 1.4 GB",
            quality: "1080p"
        )
        let silent = StreamChoice(
            url: "https://x.test/d.mkv",
            addon: "فحص",
            title: "2017 1080p 2.1 GB",
            quality: "1080p"
        )
        guard StreamLanguage.codes(for: arabic).contains("ar") else {
            finish("language", passed: false, note: "الرابط العربي لم يُقرأ عربيًا", since: start)
            return
        }
        guard StreamLanguage.codes(for: multi).contains("multi") else {
            finish("language", passed: false, note: "«Multi» لم يُقرأ متعددًا", since: start)
            return
        }
        guard StreamLanguage.codes(for: silent).isEmpty else {
            finish("language", passed: false, note: "رابط صامت نُسب إلى لغة", since: start)
            return
        }
        finish(
            "language",
            passed: true,
            note: "عربي ومتعدد يُقرآن، والصامت يبقى بلا لغة",
            since: start
        )
    }

    @MainActor
    private func checkFilters() async {
        let start = begin("filters")
        SourceFilterMemory.store(SourceFilterMemory.selftestKey, "1080p")
        guard SourceFilterMemory.saved(SourceFilterMemory.selftestKey) == "1080p" else {
            SourceFilterMemory.store(SourceFilterMemory.selftestKey, nil)
            finish("filters", passed: false, note: "الفلتر المحفوظ لم يُقرأ", since: start)
            return
        }
        // «الكل» is stored as an empty string, so the next title opens with no
        // filter instead of the one that was chosen before it.
        SourceFilterMemory.store(SourceFilterMemory.selftestKey, nil)
        guard SourceFilterMemory.saved(SourceFilterMemory.selftestKey) == nil else {
            finish("filters", passed: false, note: "«الكل» عاد فلترًا", since: start)
            return
        }
        UserDefaults.standard.removeObject(forKey: SourceFilterMemory.selftestKey)
        finish("filters", passed: true, note: "حُفظ و«الكل» يمسحه", since: start)
    }

    @MainActor
    private func checkPin() async {
        let start = begin("pin")
        let first = "cinemax-selftest-1"
        let second = "cinemax-selftest-2"
        let url = "https://x.test/pinned.mkv"
        SourcePin.store(url, for: first)
        guard SourcePin.pinned(first) == url else {
            SourcePin.store(nil, for: first)
            finish("pin", passed: false, note: "التثبيت لم يُقرأ", since: start)
            return
        }
        guard SourcePin.pinned(second) == nil else {
            SourcePin.store(nil, for: first)
            finish("pin", passed: false, note: "التثبيت انتقل إلى عنوان آخر", since: start)
            return
        }
        SourcePin.store(nil, for: first)
        guard SourcePin.pinned(first) == nil else {
            finish("pin", passed: false, note: "الإلغاء لم يمسح التثبيت", since: start)
            return
        }
        finish("pin", passed: true, note: "ثُبّت لعنوان واحد وأُلغي وحده", since: start)
    }

    @MainActor
    private func finish(_ id: String, passed: Bool, note: String, since start: Date) {
        guard let index = outcomes.firstIndex(where: { $0.id == id }) else { return }
        outcomes[index].running = false
        outcomes[index].passed = passed
        outcomes[index].note = note
        outcomes[index].milliseconds = Int(Date().timeIntervalSince(start) * 1000)
    }

    @MainActor
    private func run() async {
        guard !running else { return }
        running = true
        outcomes = [
            Outcome(id: "fold", title: "تطبيع البحث العربي"),
            Outcome(id: "expiry", title: "قراءة انتهاء صلاحية الرابط"),
            Outcome(id: "hls", title: "قراءة قائمة HLS"),
            Outcome(id: "race", title: "سباق المرايا"),
            Outcome(id: "files", title: "الكتابة في مجلد التنزيلات"),
            Outcome(id: "display", title: "الدوران ومقاس الشاشة"),
            Outcome(id: "aspect", title: "نسبة الصورة والتكبير"),
            Outcome(id: "search", title: "البحث في كل المصادر"),
            Outcome(id: "storage", title: "حفظ واسترجاع الإعدادات"),
            Outcome(id: "language", title: "لغة الرابط من عنوانه"),
            Outcome(id: "filters", title: "حفظ الفلاتر بين العناوين"),
            Outcome(id: "pin", title: "تثبيت مصدر لكل عنوان")
        ]
        await checkFold()
        await checkExpiry()
        await checkHLS()
        await checkRace()
        await checkFiles()
        await checkDisplay()
        await checkAspect()
        await checkSearch()
        await checkStorage()
        await checkLanguage()
        await checkFilters()
        await checkPin()
        running = false
        EventLog.shared.add("selftest", summary)
    }

    @MainActor
    private func checkFold() async {
        let start = begin("fold")
        let arabic = SearchIndex.normalize("أَلْف لَيْلَة")
        guard arabic == SearchIndex.normalize("الف ليله") else {
            finish("fold", passed: false, note: "لم يتطابق: \(arabic)", since: start)
            return
        }
        guard SearchIndex.normalize("The Matrix") == "the matrix" else {
            finish("fold", passed: false, note: "اللاتيني لم يُطوى كما يجب", since: start)
            return
        }
        finish("fold", passed: true, note: "«أَلْف لَيْلَة» ← «\(arabic)»", since: start)
    }

    @MainActor
    private func checkExpiry() async {
        let start = begin("expiry")
        let near = Int(Date().addingTimeInterval(120).timeIntervalSince1970)
        let far = Int(Date().addingTimeInterval(600).timeIntervalSince1970 * 1000)
        guard StreamExpiry.isExpiring("https://x.test/film.m3u8?expires=\(near)") else {
            finish("expiry", passed: false, note: "الرابط القريب لم يُقرأ منتهيًا", since: start)
            return
        }
        guard !StreamExpiry.isExpiring("https://x.test/film.m3u8?exp=\(far)", within: 300) else {
            finish("expiry", passed: false, note: "الرابط البعيد اعتُبر منتهيًا", since: start)
            return
        }
        guard StreamExpiry.date(in: "https://x.test/film.m3u8") == nil else {
            finish("expiry", passed: false, note: "رابط بلا وقت أعطى تاريخًا", since: start)
            return
        }
        finish("expiry", passed: true, note: "ثوانٍ وميلي ثانية، وبلا وقت لا شيء", since: start)
    }

    @MainActor
    private func checkHLS() async {
        let start = begin("hls")
        let resolved = await HLSParser.shared.bestStream(
            for: sample,
            headers: [:],
            preferredQuality: nil
        )
        guard let resolved else {
            finish("hls", passed: false, note: "لم تُقرأ القائمة — قد يكون الاتصال مقطوعًا", since: start)
            return
        }
        finish("hls", passed: true, note: "اختير \(resolved.label) من القائمة الرئيسية", since: start)
    }

    @MainActor
    private func checkRace() async {
        let start = begin("race")
        let dead = StreamChoice(
            url: "https://cinemax-selftest.invalid/none.mp4",
            addon: "فحص",
            title: "رابط ميت",
            quality: nil
        )
        let alive = StreamChoice(url: sample, addon: "فحص", title: "رابط حيّ", quality: nil)
        guard let winner = await StreamRacer.shared.firstPlayable([dead, alive]) else {
            finish("race", passed: false, note: "لم يجب أي رابط — قد يكون الاتصال مقطوعًا", since: start)
            return
        }
        guard winner.url == alive.url else {
            finish("race", passed: false, note: "فاز الرابط الميت على الحيّ", since: start)
            return
        }
        finish("race", passed: true, note: "فاز الحيّ وتم إلغاء الباقي", since: start)
    }

    @MainActor
    private func checkFiles() async {
        let start = begin("files")
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let probe = folder.appendingPathComponent("cinemax-selftest.txt")
        do {
            try "ok".write(to: probe, atomically: true, encoding: .utf8)
            let back = try String(contentsOf: probe, encoding: .utf8)
            try FileManager.default.removeItem(at: probe)
            guard back == "ok" else {
                finish("files", passed: false, note: "القراءة رجعت فارغة", since: start)
                return
            }
            finish("files", passed: true, note: "كتب وقرأ وحذف في مجلد المستندات", since: start)
        } catch {
            finish("files", passed: false, note: error.localizedDescription, since: start)
        }
    }

    @MainActor
    private func checkDisplay() async {
        let start = begin("display")
        let declared = Bundle.main.object(
            forInfoDictionaryKey: "UISupportedInterfaceOrientations"
        ) as? [String] ?? []
        guard declared.contains("UIInterfaceOrientationLandscapeRight") else {
            finish("display", passed: false, note: "الملف لا يعلن الوضع الأفقي", since: start)
            return
        }
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState != .background }
        let root = scene?.keyWindow?.rootViewController?.supportedInterfaceOrientations
        let mask = OrientationManager.shared.mask
        guard root == mask else {
            finish(
                "display",
                passed: false,
                note: "الجذر لا يتبع إعداد الدوران (\(root?.rawValue ?? 0) ≠ \(mask.rawValue))",
                since: start
            )
            return
        }
        let size = CinemaWindow.size
        let scale = CinemaWindow.scale
        finish(
            "display",
            passed: true,
            note: "\(Int(size.width))×\(Int(size.height)) · \(Int(scale))x · الوضع الأفقي متاح",
            since: start
        )
    }

    /// Counts how many sources answered, from inside the check's own closures.
    private final class Counter {
        var value = 0
    }

    /// The picture's own numbers: a ratio left from an older build is what
    /// stretches the film, so it is found and cleared here rather than guessed
    /// at on the screen.
    @MainActor
    private func checkAspect() async {
        let start = begin("aspect")
        let defaults = UserDefaults.standard
        let allowed = ["", "auto", "fit", "fill", "16:9", "4:3", "2.35:1"]
        let aspect = defaults.string(forKey: "cinemax.aspect") ?? ""
        let zoom = (defaults.object(forKey: "cinemax.zoom") as? Double) ?? 0
        guard allowed.contains(aspect) else {
            // An unknown ratio is cleared instead of being carried into the next
            // film, where it would show as a stretched picture.
            defaults.set("", forKey: "cinemax.aspect")
            finish(
                "aspect",
                passed: false,
                note: "نسبة غير معروفة «\(aspect)» — أُعيدت إلى ملاءمة",
                since: start
            )
            return
        }
        guard zoom >= -0.5, zoom <= 0.5 else {
            defaults.set(0, forKey: "cinemax.zoom")
            finish("aspect", passed: false, note: "تكبير خارج الحد \(zoom) — أُعيد إلى 0", since: start)
            return
        }
        finish(
            "aspect",
            passed: true,
            note: aspect.isEmpty ? "ملاءمة بلا قص ولا تكبير" : "النسبة «\(aspect)» والتكبير \(zoom)",
            since: start
        )
    }

    /// The live search, run the way the screen runs it: every source answers
    /// on its own, and the count says which of them answered at all.
    @MainActor
    private func checkSearch() async {
        let start = begin("search")
        let counter = Counter()
        let token = "selftest-\(UUID().uuidString)"
        let found = await CinemaAPI.shared.searchStreaming("matrix", token: token) { _ in
            Task { @MainActor in counter.value += 1 }
        }
        // The sources behind the check are stopped too, so a slow addon does not
        // keep working after the answer was already read.
        CinemaAPI.shared.cancelSearch(token)
        guard !found.isEmpty else {
            finish(
                "search",
                passed: false,
                note: "لم تُرجع إضافة نتيجة — الاتصال أو المصادر",
                since: start
            )
            return
        }
        finish(
            "search",
            passed: true,
            note: "\(found.count) نتيجة · \(max(counter.value, 1)) مصدرًا أجاب",
            since: start
        )
    }

    @MainActor
    private func checkStorage() async {
        let start = begin("storage")
        let key = "cinemax.selftest"
        let value = UUID().uuidString
        UserDefaults.standard.set(value, forKey: key)
        let back = UserDefaults.standard.string(forKey: key)
        UserDefaults.standard.removeObject(forKey: key)
        guard back == value else {
            finish("storage", passed: false, note: "القيمة لم ترجع كما كُتبت", since: start)
            return
        }
        finish("storage", passed: true, note: "كتب وقرأ ثم مسح المفتاح", since: start)
    }
}

struct PlaybackSettings: View {
    @AppStorage("cinemax.autoplayNext") private var autoplayNext = true
    @AppStorage("cinemax.skipIntro") private var skipIntro = true
    @AppStorage("cinemax.autoSkipIntro") private var autoSkipIntro = false
    @AppStorage("cinemax.autoSkipCredits") private var autoSkipCredits = false
    @AppStorage("cinemax.seekSeconds") private var seekSeconds = 10
    @AppStorage("cinemax.autoHideControls") private var autoHideControls = true
    @AppStorage("cinemax.autoResume") private var autoResume = true
    @AppStorage("cinemax.speedFirst") private var speedFirst = false
    @AppStorage("cinemax.prefQuality") private var prefQuality = "auto"
    @AppStorage("cinemax.playerEngine") private var playerEngine = "auto"
    @AppStorage("cinemax.defaultSpeed") private var defaultSpeed = 1.0

    private let engines: [(id: String, title: String)] = [
        ("auto", "تلقائي"), ("mpv", "libmpv"), ("system", "مشغل النظام"), ("external", "تطبيق خارجي")
    ]

    private let speeds: [Double] = [0.75, 1, 1.25, 1.5]
    private let steps: [Int] = [5, 10, 15, 30]
    private let qualities: [(id: String, title: String)] = [
        ("auto", "تلقائي"), ("4K", "4K"), ("1080p", "1080p"), ("720p", "720p")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                groupHeader("التشغيل التلقائي", "play.circle")
                Toggle(isOn: $autoplayNext) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("تشغيل الحلقة التالية تلقائيًا")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("ينتقل المشغّل إلى الحلقة التالية حين تنتهي الحالية")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $skipIntro) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("زر تخطي المقدمة")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("يظهر في أول دقيقة ونصف من الأفلام والمسلسلات الطويلة")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $autoSkipIntro) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("تخطي المقدمة تلقائيًا")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("من TheIntroDB: ينتقل بعد المقدمة الحقيقية لهذا الملف وحده")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $autoSkipCredits) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("تخطي النهاية تلقائيًا")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("ينتقل إلى الحلقة التالية عند بداية شارة النهاية، من TheIntroDB")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                VStack(alignment: .leading, spacing: 8) {
                    groupHeader("المشغّل", "rectangle.on.rectangle")
                    Text("المشغّل المستخدم عند فتح أي مصدر")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(engines, id: \.id) { entry in
                            Button {
                                Haptics.select()
                                playerEngine = entry.id
                            } label: {
                                Text(entry.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(playerEngine == entry.id ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill(
                                            playerEngine == entry.id
                                                ? CinemaTheme.accent
                                                : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text(engineDetail)
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(3)
                }

                VStack(alignment: .leading, spacing: 8) {
                    groupHeader("المصادر", "square.stack.3d.up")
                    Text("الجودة المفضلة")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(qualities, id: \.id) { entry in
                            Button {
                                Haptics.select()
                                prefQuality = entry.id
                            } label: {
                                Text(entry.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(prefQuality == entry.id ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill(
                                            prefQuality == entry.id ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("المصادر الأخرى تبقى ظاهرة؛ الجودة المختارة تُقدَّم في أعلى القائمة فقط.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(3)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("ترتيب المصادر")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        orderChip("الجودة أولًا", value: false)
                        orderChip("السرعة أولًا", value: true)
                    }
                    Text("السرعة تُقاس من كل مصدر عند فتح الصفحة، وتُحفظ لتُظهر الأسرع أولًا حين تختاره.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(3)
                }

                VStack(alignment: .leading, spacing: 8) {
                    groupHeader("التحكم", "slider.horizontal.3")
                    Text("مقدار التقديم والتأخير")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(steps, id: \.self) { step in
                            Button {
                                Haptics.select()
                                seekSeconds = step
                            } label: {
                                Text("\(step) ث")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(seekSeconds == step ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill(
                                            seekSeconds == step ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Toggle(isOn: $autoHideControls) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("إخفاء أدوات المشغّل تلقائيًا")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("تختفي الأزرار بعد ثوانٍ من التشغيل، وتعود بنقرة على الصورة")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $autoResume) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("متابعة من موضع التوقف")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("يفتح المشغّل من حيث توقفت؛ إيقافه يبدأ كل عنوان من أوله")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                VStack(alignment: .leading, spacing: 8) {
                    groupHeader("السرعة", "gauge.with.dots.needle.50percent")
                    Text("سرعة التشغيل الافتراضية")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(speeds, id: \.self) { value in
                            Button {
                                Haptics.select()
                                defaultSpeed = value
                            } label: {
                                Text(value == 1 ? "عادي" : String(format: "%g×", value))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(abs(defaultSpeed - value) < 0.01 ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill(
                                            abs(defaultSpeed - value) < 0.01
                                                ? CinemaTheme.accent
                                                : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("المشغّل")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("libmpv — MKV، AVI، HEVC، ترجمة وصوت مدمج، سرعة تشغيل")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    Spacer()
                    Text("MPV")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .padding(16)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("التشغيل")
        .navigationBarTitleDisplayMode(.inline)
    }
    /// A section header: the symbol says what the group decides, and the words
    /// say it once, so a page of switches reads as groups instead of a list.
    private func groupHeader(_ title: String, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CinemaTheme.accent)
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
    }

    /// What the chosen engine brings, so the trade-off is not a mystery.
    private var engineDetail: String {
        switch playerEngine {
        case "auto":
            return "تلقائي: يفتح روابط HLS وMP4 في مشغل النظام لتعمل الصورة داخل الصورة وAirPlay، ويُبقي libmpv للملفات الثقيلة (MKV وHEVC وAV1) بكل خيارات اللوحة."
        case "system":
            return "AVPlayer من النظام: يشغّل HLS وMP4 بسلاسة، ويدعم الصورة داخل الصورة وAirPlay. الصيغ الغريبة (MKV/AV1) قد ترفضها."
        case "external":
            return "يفتح الرابط في مشغّل آخر مثبت على الجهاز عبر ورقة المشاركة (VLC أو Infuse أو أي مشغّل)."
        default:
            return "libmpv: يفتح كل الصيغ تقريبًا (MKV وHEVC وAV1) مع كل خيارات اللوحة، لكن الصورة داخل الصورة غير متاحة."
        }
    }

    private func orderChip(_ title: String, value: Bool) -> some View {        Button {
            Haptics.select()
            speedFirst = value
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(speedFirst == value ? .black : .white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background {
                    Capsule().fill(speedFirst == value ? CinemaTheme.accent : Color.white.opacity(0.08))
                }
        }
        .buttonStyle(.plain)
    }
}

/// The knobs that decide how the player draws and buffers a stream. A black
/// picture is usually one of these two switches, so both are in the viewer's hands.
struct StreamingSettings: View {
    @AppStorage("cinemax.hwdec") private var hardwareDecoding = true
    @AppStorage("cinemax.mpvFast") private var fastProfile = false
    @AppStorage("cinemax.cacheMB") private var cacheMB = 256
    @AppStorage("cinemax.allowRotation") private var allowRotation = true
    @AppStorage("cinemax.subCp1256") private var arabicSubtitleEncoding = false

    private let caches: [Int] = [128, 256, 512]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Toggle(isOn: $hardwareDecoding) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("فك الترميز العتادي (VideoToolbox)")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("أوقفه إذا بقيت صيغة معينة على شاشة سوداء؛ الفك البرمجي أبطأ لكنه يعمل مع كل شيء")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $fastProfile) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("بروفايل الأداء السريع")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("يخفف المعالجة لتشغيل 4K بسلاسة على الأجهزة الأضعف، بجودة رسم أقل قليلًا")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $allowRotation) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("تدوير الشاشة في المشغّل")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("يسمح للمشغّل بالدوران إلى الأفقي وحده؛ بقية التطبيق يبقى رأسيًا")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                Toggle(isOn: $arabicSubtitleEncoding) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ترميز عربي لملفات الترجمة (Windows-1256)")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Text("فعّله إذا ظهرت الترجمة العربية رموزًا غريبة بدل الحروف")
                            .font(.system(size: 11))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                }
                .tint(CinemaTheme.accent)

                VStack(alignment: .leading, spacing: 8) {
                    Text("حجم كاش البث")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(caches, id: \.self) { size in
                            Button {
                                Haptics.select()
                                cacheMB = size
                            } label: {
                                Text("\(size) MB")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(cacheMB == size ? .black : .white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background {
                                        Capsule().fill(
                                            cacheMB == size ? CinemaTheme.accent : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("كاش أكبر يمتص تقطع المصدر البطيء، ويستهلك ذاكرة أكثر. الافتراضي 256 MB.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(3)
                }

                Text("كل ما هنا يسري على التشغيل التالي. إذا ظهرت شاشة سوداء: جرّب «مصدر آخر» أولًا، ثم أوقف فك الترميز العتادي، ثم فعّل بروفايل الأداء.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)
            }
            .padding(16)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("البث والمشغل")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AboutSettings: View {
    @AppStorage("cinemax.onboarded") private var onboarded = true
    @ObservedObject private var log = EventLog.shared
    @State private var copied = false
    @State private var addonsCount = 0
    @State private var reposCount = 0

    private var diagnostics: String {
        let device = UIDevice.current
        let hardware = (UserDefaults.standard.object(forKey: "cinemax.hwdec") as? Bool) ?? true
        let storedCache = UserDefaults.standard.integer(forKey: "cinemax.cacheMB")
        let cache = storedCache == 0 ? 256 : storedCache
        return [
            "CINEMAX \(CinemaAPI.shared.versionLabel)",
            "iOS \(device.systemVersion)",
            device.model,
            "المشغّل: \(CinemaxPrefs.playerEngine)",
            "فك الترميز العتادي: " + (hardware ? "مفعّل" : "متوقف"),
            "كاش البث: \(cache) MB"
        ].joined(separator: "\n")
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text("CINEMAX \(CinemaAPI.shared.versionLabel)")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                Text("واجهة SwiftUI فوق محرك واحد: إضافات Stremio، مشغّل libmpv للـMKV مع الترجمة المدمجة، مصادِر متوازية مرتّبة بالجودة والسرعة، متابعة مشاهدة محلية، وكتالوج TMDB عربي اختياري.")
                    .font(.system(size: 13))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(5)
                Text("التطبيق لا يستضيف أي وسائط؛ يعرض ما تجلبه إضافاتك.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)

                Divider().overlay(CinemaTheme.hairline)

                Text("البيانات الوصفية والصور من TMDB، وتُستخدم وفق شروط استخدامهم. المصادر من إضافات Stremio التي تضيفها بنفسك.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)

                Divider().overlay(CinemaTheme.hairline)

                HStack {
                    Text("المشغّل")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                    Spacer()
                    Text("libmpv · MKV/AVI/HEVC")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                HStack {
                    Text("الواجهة")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                    Spacer()
                    Text("SwiftUI")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }
                HStack {
                    Text("المصادر")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                    Spacer()
                    Text("\(addonsCount) إضافة · \(reposCount) مستودع")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                }

                Divider().overlay(CinemaTheme.hairline)

                VStack(alignment: .leading, spacing: 6) {
                    Text("ما الجديد في هذا الإصدار")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                    ForEach([
                        "مشغّل libmpv مع إصلاح الشاشة السوداء (MoltenVK) واستعادة الصورة بعد الخلفية",
                        "مصادر من كل إضافة Stremio ومن مزوّدي Nuvio مع بيان ما لم يستجب",
                        "لوحة مشغّل: مصدر آخر، ترجمة من رابط، سطوع، سرعة، مؤقت نوم، وقائمة حلقات",
                        "إعدادات البث: فك ترميز عتادي أو برمجي، بروفايل أداء، وحجم كاش",
                        "ثلاثة تصاميم للرئيسية، إخفاء الصفوف، وترتيب المكتبة والبحث",
                        "إدارة الإضافات مع نقل الأولوية وفتح إعدادات كل إضافة داخل التطبيق",
                        "تنزيل متوازٍ بإشعار، إحصاءات محلية، ونسخة احتياطية كاملة"
                    ], id: \.self) { line in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•").foregroundStyle(CinemaTheme.accent)
                            Text(line)
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                Link(destination: URL(string: "https://www.themoviedb.org/")!) {
                    Text("themoviedb.org")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                }

                Divider().overlay(CinemaTheme.hairline)

                Button {
                    Haptics.tap()
                    UIPasteboard.general.string = diagnostics
                    withAnimation(.easeInOut(duration: 0.2)) { copied = true }
                    Task {
                        try? await Task.sleep(nanoseconds: 1_600_000_000)
                        withAnimation(.easeInOut(duration: 0.2)) { copied = false }
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("نسخ معلومات التشغيل")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(copied ? "نُسخت إلى الحافظة" : "الإصدار والنظام والمشغّل وإعداداته")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                    }
                }
                .buttonStyle(.plain)

                Divider().overlay(CinemaTheme.hairline)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("سجل الأحداث")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Text("\(log.entries.count)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    Text("آخر ما فعله التطبيق: جلب المصادر وزمنها، التنزيلات ومحاولاتها، والأخطاء. يُرسل مع أي بلاغ.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(3)
                    HStack(spacing: 10) {
                        Button {
                            Haptics.tap()
                            UIPasteboard.general.string = log.text.isEmpty ? "لا أحداث بعد" : log.text
                            withAnimation(.easeInOut(duration: 0.2)) { copied = true }
                            Task {
                                try? await Task.sleep(nanoseconds: 1_600_000_000)
                                withAnimation(.easeInOut(duration: 0.2)) { copied = false }
                            }
                        } label: {
                            Text("نسخ السجل")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(CinemaTheme.accent, in: Capsule())
                        }
                        .buttonStyle(CinemaPressStyle())

                        Button {
                            Haptics.tap()
                            log.clear()
                        } label: {
                            Text("مسح")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(CinemaTheme.favourite)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                }

                Divider().overlay(CinemaTheme.hairline)

                Button {
                    Haptics.select()
                    onboarded = false
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("أظهر شاشة البداية مجددًا")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Text(onboarded
                                 ? "ستظهر عند فتح التطبيق في المرة القادمة"
                                 : "ستظهر عند فتح التطبيق")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("عن التطبيق")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            addonsCount = await CinemaAPI.shared.installedAddons().count
            reposCount = await CinemaAPI.shared.nuvioRepositories().count
        }
    }
}

/// A web page the app shows in place, for an addon's own settings screen.
struct SafariTarget: Identifiable {
    let id = UUID()
    let url: URL
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredControlTintColor = UIColor(CinemaTheme.accent)
        controller.dismissButtonStyle = .close
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// Stremio addons serve their settings at /configure beside their manifest.
func addonConfigureURL(_ manifest: String) -> URL? {
    guard var components = URLComponents(string: manifest) else { return nil }
    var path = components.path
    if path.hasSuffix("/") { path.removeLast() }
    if path.hasSuffix("manifest.json") {
        path = String(path.dropLast("manifest.json".count))
    }
    components.path = path + "configure"
    components.query = nil
    components.fragment = nil
    return components.url
}

struct AddonsSettings: View {
    @State private var addons: [InstalledAddonRow] = []
    @State private var suggested: [SuggestedAddonRow] = []
    @State private var addonURL = ""
    @State private var query = ""
    @State private var busy = false
    @State private var message: String?
    @State private var installing: String?
    @State private var order = "az"
    @State private var checks: [String: AddonCheckRow] = [:]
    @State private var checking = false
    @State private var updating: String?
    @State private var configTarget: SafariTarget?
    @State private var showInstalled = true
    @State private var showSuggested = true
    @State private var installedQuery = ""
    @State private var profiles: [AddonProfile] = []
    @State private var filter = "all"
    @State private var preview: AddonPreview?
    @State private var previewURL = ""
    @State private var previewing = false
    @State private var showCatalogs = false
    @State private var browsing: AddonBrowseTarget?

    private let orders: [(id: String, title: String)] = [
        ("az", "أ–ي"), ("za", "ي–أ"), ("fastest", "الأسرع"), ("recent", "الأحدث")
    ]

    private let filters: [(id: String, title: String)] = [
        ("all", "الكل"), ("stream", "مصادر"), ("catalog", "كتالوجات"),
        ("subtitles", "ترجمة"), ("meta", "تفاصيل")
    ]

    /// Filtered and ordered the way the viewer asked, from the profiles the bridge
    /// reports, so a capability filter is answered by each manifest itself.
    private var visibleInstalled: [InstalledAddonRow] {
        let text = installedQuery.trimmingCharacters(in: .whitespaces)
        var list = addons
        if !text.isEmpty {
            list = list.filter { $0.name.searchContains(text) }
        }
        if filter != "all" {
            let matching = Set(profiles.filter { profile in
                profile.resources.contains(filter)
                    || (filter == "catalog" && !profile.catalogs.isEmpty)
            }.map(\.url))
            list = list.filter { matching.contains($0.url) }
        }
        switch order {
        case "za":
            return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedDescending }
        case "fastest":
            return list.sorted { (checks[$0.url]?.ms ?? .max) < (checks[$1.url]?.ms ?? .max) }
        case "recent":
            let dates = Dictionary(profiles.map { ($0.url, $0.installedAt) }, uniquingKeysWith: { first, _ in first })
            return list.sorted { (dates[$0.url] ?? 0) > (dates[$1.url] ?? 0) }
        default:
            return list.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    /// The addon the manager knows most about: a profile, or a bare row until the
    /// profiles arrive.
    private func profile(for addon: InstalledAddonRow) -> AddonProfile {
        profiles.first { $0.url == addon.url || $0.id == addon.id }
            ?? AddonProfile(
                id: addon.id,
                name: addon.name,
                url: addon.url,
                version: addon.version,
                about: "",
                installedAt: 0,
                resources: [],
                types: [],
                catalogs: [],
                configurable: false
            )
    }

    private var visibleSuggested: [SuggestedAddonRow] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return suggested }
        return suggested.filter { $0.name.searchContains(text) }
    }

    private var missing: Int {
        suggested.filter { source in addons.allSatisfy { $0.url != source.url } }.count
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                summary

                freeSet

                HStack(spacing: 8) {
                    Button {
                        Task { await runCheck() }
                    } label: {
                        HStack(spacing: 6) {
                            if checking { ProgressView().tint(.white) }
                            Text(checking ? "جارٍ الفحص…" : "فحص الإضافات")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.white.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(CinemaPressStyle())
                    .disabled(checking || addons.isEmpty)

                    Button {
                        Task { await updateAll() }
                    } label: {
                        Text(updateAllLabel)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(CinemaPressStyle())
                    .disabled(checking || updating != nil || addons.isEmpty)
                }

                healthLine

                Button {
                    Task { await installAll() }
                } label: {
                    HStack(spacing: 8) {
                        if busy { ProgressView().tint(.black) }
                        Text(busy ? "جارٍ التثبيت…" : "ثبّت الناقص (\(missing))")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.black)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(CinemaTheme.accent, in: Capsule())
                }
                .buttonStyle(CinemaPressStyle())
                .disabled(busy || missing == 0)

                HStack(spacing: 8) {
                    TextField("رابط manifest https://…", text: $addonURL)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(CinemaTheme.surface, in: Capsule())
                    Button(busy ? "…" : "إضافة") {
                        Task { await install(addonURL) }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Color.white.opacity(0.12), in: Capsule())
                    .disabled(busy || addonURL.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                HStack(spacing: 16) {
                    Button {
                        Task { await preparePreview() }
                    } label: {
                        HStack(spacing: 5) {
                            if previewing { ProgressView().tint(CinemaTheme.accent) }
                            Text(previewing ? "جارٍ القراءة…" : "معاينة قبل التثبيت")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(CinemaTheme.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(previewing || addonURL.trimmingCharacters(in: .whitespaces).isEmpty)

                    Button {
                        Haptics.tap()
                        let pasted = UIPasteboard.general.string ?? ""
                        if let range = pasted.range(of: "http") {
                            addonURL = String(pasted[range.lowerBound...])
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            message = "لُصق الرابط من الحافظة"
                        } else {
                            message = "لا رابط في الحافظة"
                        }
                    } label: {
                        Label("لصق", systemImage: "doc.on.clipboard")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }

                if let message {
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(message.contains("تعذّر") ? CinemaTheme.favourite : CinemaTheme.accent)
                }

                installedSection
                catalogSection
                suggestedSection
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("الإضافات")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $configTarget) { target in
            SafariView(url: target.url)
                .ignoresSafeArea()
                .onDisappear {
                    // The addon may have rewritten its manifest, so start over.
                    HomeModel.shared.resetCache()
                    Task { await load() }
                }
        }
        .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
            if let preview { previewSheet(preview) }
        }
        .sheet(item: $browsing) { target in
            AddonCatalogBrowser(shelf: target.shelf, type: target.type)
        }
    }

    private var summary: some View {
        HStack(spacing: 12) {
            counter("\(addons.count)", "مثبّتة")
            counter("\(suggested.count)", "جاهزة")
            counter("\(missing)", "ناقصة")
        }
    }

    private func counter(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(CinemaTheme.accent)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(CinemaTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var installedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    Haptics.select()
                    withAnimation(.easeInOut(duration: 0.2)) { showInstalled.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showInstalled ? "chevron.up" : "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                        Text("المثبّتة (\(addons.count))")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(CinemaTheme.muted)
                }
                .buttonStyle(.plain)
                Spacer()
                if showInstalled {
                    Menu {
                        ForEach(orders, id: \.id) { entry in
                            Button {
                                Haptics.select()
                                order = entry.id
                            } label: {
                                Label(
                                    entry.title,
                                    systemImage: order == entry.id ? "checkmark" : "arrow.up.arrow.down"
                                )
                            }
                        }
                    } label: {
                        Label(
                            orders.first { $0.id == order }?.title ?? "ترتيب",
                            systemImage: "arrow.up.arrow.down"
                        )
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                    }
                }
            }
            if !showInstalled {
                EmptyView()
            } else if addons.isEmpty {
                Text("لا إضافة مثبتة بعد.")
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                    TextField("ابحث بين المثبّتة", text: $installedQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Text("\(visibleInstalled.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(CinemaTheme.surface, in: Capsule())

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(filters, id: \.id) { entry in
                            Button {
                                Haptics.select()
                                filter = entry.id
                            } label: {
                                Text(entry.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(filter == entry.id ? .black : .white)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background {
                                        Capsule().fill(
                                            filter == entry.id
                                                ? CinemaTheme.accent
                                                : Color.white.opacity(0.08)
                                        )
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(spacing: 0) {
                    ForEach(Array(visibleInstalled.enumerated()), id: \.element.id) { index, addon in
                        NavigationLink {
                            AddonDetailView(profile: profile(for: addon), onChange: {
                                Task { await load() }
                            })
                        } label: {
                            HStack(spacing: 10) {
                                avatar(addon.name)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(addon.name)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    HStack(spacing: 6) {
                                        if let check = checks[addon.url] {
                                            Circle()
                                                .fill(check.ok ? CinemaTheme.accent : CinemaTheme.favourite)
                                                .frame(width: 6, height: 6)
                                            Text(check.ok ? "\(check.ms) مللي" : "لا يستجيب")
                                                .font(.system(size: 10))
                                                .foregroundStyle(CinemaTheme.muted)
                                        }
                                        Text(profile(for: addon).capabilitySummary)
                                            .font(.system(size: 10))
                                            .foregroundStyle(CinemaTheme.muted)
                                            .lineLimit(1)
                                    }
                                    if checks[addon.url]?.hasUpdate == true {
                                        Text("إصدار أحدث متاح")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(CinemaTheme.accent)
                                    }
                                }
                                Spacer(minLength: 8)
                                if updating == addon.url {
                                    ProgressView().tint(CinemaTheme.accent)
                                }
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                UIPasteboard.general.string = addon.url
                                message = "نُسخ رابط \(addon.name)"
                            } label: {
                                Label("نسخ الرابط", systemImage: "doc.on.doc")
                            }
                            ShareLink(item: addon.url) {
                                Label("مشاركة الرابط", systemImage: "square.and.arrow.up")
                            }
                            Button {
                                Task { await move(addon, -1) }
                            } label: {
                                Label("نقل للأعلى", systemImage: "arrow.up")
                            }
                            Button {
                                Task { await move(addon, 1) }
                            } label: {
                                Label("نقل للأسفل", systemImage: "arrow.down")
                            }
                            Button(role: .destructive) {
                                remove(addon)
                            } label: {
                                Label("حذف الإضافة", systemImage: "trash")
                            }
                        }
                        if index < visibleInstalled.count - 1 {
                            Divider().overlay(CinemaTheme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    /// Promotes or demotes an addon; its catalogues then come earlier or later.
    private func move(_ addon: InstalledAddonRow, _ delta: Int) async {
        Haptics.select()
        let updated = await CinemaAPI.shared.moveAddon(url: addon.url, delta: delta)
        if !updated.isEmpty { addons = updated }
        HomeModel.shared.resetCache()
    }

    private var suggestedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.select()
                withAnimation(.easeInOut(duration: 0.2)) { showSuggested.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showSuggested ? "chevron.up" : "chevron.left")
                        .font(.system(size: 11, weight: .bold))
                    Text("المصادر الجاهزة (\(suggested.count))")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(CinemaTheme.muted)
            }
            .buttonStyle(.plain)

            if showSuggested {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
                TextField("ابحث بين المصادر", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(CinemaTheme.surface, in: Capsule())

            VStack(spacing: 0) {
                ForEach(Array(visibleSuggested.enumerated()), id: \.element.id) { index, source in
                    let installed = addons.contains { $0.url == source.url }
                    HStack(spacing: 10) {
                        Text(source.name)
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer()
                        if installing == source.url {
                            ProgressView().tint(CinemaTheme.accent)
                        } else if installed {
                            Text("مثبّت")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CinemaTheme.accent)
                        } else {
                            HStack(spacing: 10) {
                                Button {
                                    Haptics.tap()
                                    Task { await previewSuggested(source) }
                                } label: {
                                    Image(systemName: "eye")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.muted)
                                }
                                .buttonStyle(.plain)
                                Button("تثبيت") {
                                    Task { await install(source.url) }
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(CinemaTheme.accent)
                                .disabled(busy)
                            }
                        }
                    }
                    .padding(.vertical, 9)
                    if index < visibleSuggested.count - 1 {
                        Divider().overlay(CinemaTheme.hairline)
                    }
                }
            }
            .padding(.horizontal, 14)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    private var updateAllLabel: String {
        let count = checks.values.filter { $0.hasUpdate }.count
        return count > 0 ? "حدّث الكل (\(count))" : "حدّث الكل"
    }

    /// What of the free set is already installed, and whether the set is being
    /// installed right now so a second tap does not start it again.
    @State private var curatedInstalled: Set<String> = []
    @State private var curatedBusy = false

    /// The free set: the addons and repositories that play over plain http or
    /// peer-to-peer, with what is already installed marked on each row.
    private var freeSet: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("المجموعة المجانية")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Text("\(curatedInstalled.count)/\(CuratedSources.all.count)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.08), in: Capsule())
                Spacer()
                Button {
                    Haptics.tap()
                    Task { await installFreeSet() }
                } label: {
                    Text(curatedBusy ? "…" : "ثبّت الناقص")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                }
                .buttonStyle(.plain)
                .disabled(curatedBusy)
            }
            Text("إضافات ومستودعات مجانية تبثّ عبر HTTP أو P2P بلا ديبرد ولا بروكسي. تحققتُ من كل رابط قبل إدراجه، وحُذف ما صار ميتًا (WebStreamr مثلًا يُعلن نفسه متوقفًا).")
                .font(.system(size: 11))
                .foregroundStyle(CinemaTheme.muted)
                .lineSpacing(3)
            ForEach(CuratedSources.all) { source in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: curatedInstalled.contains(source.id)
                          ? "checkmark.circle.fill"
                          : "arrow.down.circle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(curatedInstalled.contains(source.id)
                                         ? CinemaTheme.accent
                                         : CinemaTheme.muted)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(source.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                        Text(source.note)
                            .font(.system(size: 10))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    Spacer()
                    if source.isRepository {
                        Text("مستودع")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.white.opacity(0.08), in: Capsule())
                    }
                }
            }
        }
        .padding(16)
        .background(
            CinemaTheme.surface,
            in: RoundedRectangle(cornerRadius: CinemaTheme.cardRadius, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: CinemaTheme.cardRadius, style: .continuous)
                .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 20)
        .task { curatedInstalled = await CuratedSources.installedIDs() }
    }

    private func installFreeSet() async {
        guard !curatedBusy else { return }
        curatedBusy = true
        let added = await CuratedSources.installMissing()
        addons = await CinemaAPI.shared.installedAddons()
        curatedInstalled = await CuratedSources.installedIDs()
        curatedBusy = false
        message = added > 0 ? "أُضيف \(added) من المجموعة المجانية" : "كل المجموعة مثبتة بالفعل"
    }

    private func runCheck() async {
        checking = true
        message = nil
        let results = await CinemaAPI.shared.checkAddons()
        // Two addons can point at the same address, and the dictionary that
        // insists on unique keys traps the app on the second one: a duplicate
        // link was a crash on the check button.
        checks = Dictionary(results.map { ($0.url, $0) }, uniquingKeysWith: { first, _ in first })
        let alive = results.filter { $0.ok }.count
        message = results.isEmpty
            ? (addons.isEmpty ? "لا إضافة مثبتة لفحصها" : "تعذر إتمام الفحص")
            : "الفحص: \(alive) تعمل من \(results.count)"
        DailyChecks.record(results)
        checking = false
    }

    private func updateAll() async {
        checking = true
        message = nil
        let count = await CinemaAPI.shared.updateAllAddons()
        HomeModel.shared.resetCache()
        await load()
        checking = false
        message = count > 0 ? "تم تحديث \(count) إضافة" : "كل الإضافات محدثة"
        await runCheck()
    }

    private func load() async {
        async let installedTask = CinemaAPI.shared.installedAddons()
        async let availableTask = CinemaAPI.shared.suggestedAddons()
        let installed = await installedTask
        let available = await availableTask
        addons = installed
        suggested = available.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        profiles = await CinemaAPI.shared.addonProfiles()
    }

    private func install(_ url: String) async {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        busy = true
        installing = trimmed
        message = nil
        do {
            let name = try await CinemaAPI.shared.installAddon(trimmed)
            if trimmed == addonURL.trimmingCharacters(in: .whitespacesAndNewlines) { addonURL = "" }
            message = "تم تثبيت \(name)"
            HomeModel.shared.resetCache()
            await load()
        } catch {
            message = error.localizedDescription
        }
        installing = nil
        busy = false
    }

    private func installAll() async {
        busy = true
        message = nil
        let json = await CinemaAPI.shared.installAllSuggested()
        let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
        let added = (object?["added"] as? NSNumber)?.intValue ?? 0
        let failed = (object?["failed"] as? NSNumber)?.intValue ?? 0
        message = failed > 0 ? "تم تثبيت \(added) وتعذّر \(failed)" : "تم تثبيت \(added) مصدرًا"
        HomeModel.shared.resetCache()
        await load()
        busy = false
    }

    // MARK: - Addon manager helpers

    private var fastestCheck: AddonCheckRow? {
        checks.values.filter { $0.ok }.min { $0.ms < $1.ms }
    }

    private var deadCount: Int {
        checks.values.filter { !$0.ok }.count
    }

    private var healthText: String {
        guard let fastest = fastestCheck else { return "لا إضافة تستجيب الآن" }
        return "أسرع: \(fastest.name) — \(fastest.ms) مللي"
    }

    @ViewBuilder
    private var healthLine: some View {
        if !checks.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: deadCount > 0 ? "exclamationmark.triangle.fill" : "bolt.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(deadCount > 0 ? CinemaTheme.favourite : CinemaTheme.accent)
                Text(healthText)
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if deadCount > 0 {
                    Text("\(deadCount) لا تستجيب")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CinemaTheme.favourite)
                }
            }
        }
    }

    /// Reads the manifest of the pasted link before anything is installed.
    private func preparePreview() async {
        let trimmed = addonURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        previewing = true
        message = nil
        do {
            let result = try await CinemaAPI.shared.previewAddon(trimmed)
            previewURL = trimmed
            preview = result
        } catch {
            message = error.localizedDescription
        }
        previewing = false
    }

    private func previewSheet(_ result: AddonPreview) -> some View {
        let capabilities = result.resources.compactMap(capabilityName)
        let types = result.types.map(typeName)
        return NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        avatar(result.name, size: 48)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(result.name)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(.white)
                            Text("الإصدار \(result.version)")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        Spacer()
                    }

                    if !result.about.isEmpty {
                        Text(result.about)
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !capabilities.isEmpty || !types.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(capabilities, id: \.self) { pill($0) }
                                ForEach(types, id: \.self) { pill($0) }
                            }
                        }
                    }

                    VStack(spacing: 0) {
                        infoRow("الكتالوجات", "\(result.catalogs)")
                        Divider().overlay(CinemaTheme.hairline)
                        infoRow("الأنواع", result.types.isEmpty ? "—" : result.types.joined(separator: " · "))
                        Divider().overlay(CinemaTheme.hairline)
                        infoRow(
                            "القدرات",
                            result.resources.isEmpty ? "—" : result.resources.joined(separator: " · ")
                        )
                        Divider().overlay(CinemaTheme.hairline)
                        infoRow("صفحة إعدادات", result.configurable ? "نعم" : "لا")
                    }
                    .padding(.horizontal, 14)
                    .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    Button {
                        Haptics.tap()
                        let target = previewURL
                        preview = nil
                        Task { await install(target) }
                    } label: {
                        Text(result.installed ? "إعادة التثبيت والتحديث" : "تثبيت الآن")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(CinemaTheme.accent, in: Capsule())
                    }
                    .buttonStyle(CinemaPressStyle())

                    Text("لن يُثبَّت شيء قبل أن تضغط الزر أعلاه.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                }
                .padding(20)
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .navigationTitle("معاينة الإضافة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("إغلاق") { preview = nil }
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    /// The Arabic name of a protocol resource, when the app knows it.
    private func capabilityName(_ resource: String) -> String? {
        switch resource {
        case "catalog": return "كتالوجات"
        case "stream": return "مصادر"
        case "subtitles": return "ترجمة"
        case "meta": return "تفاصيل"
        default: return nil
        }
    }

    private func typeName(_ type: String) -> String {
        switch type {
        case "movie": return "أفلام"
        case "series": return "مسلسلات"
        case "channel": return "قنوات"
        case "tv": return "بث مباشر"
        default: return type
        }
    }

    private func avatar(_ name: String, size: CGFloat = 34) -> some View {
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.42, weight: .heavy))
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(
                CinemaTheme.accent.opacity(0.9),
                in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
            )
    }

    private func pill(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(CinemaTheme.accent)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(CinemaTheme.muted)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 10)
    }

    /// Every catalogue the installed addons bring, reachable from one place.
    private var catalogProfiles: [AddonProfile] {
        profiles.filter { !$0.catalogs.isEmpty }
    }

    private var catalogCount: Int {
        catalogProfiles.reduce(0) { $0 + $1.catalogs.count }
    }

    @ViewBuilder
    private var catalogSection: some View {
        if !catalogProfiles.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Haptics.select()
                    withAnimation(.easeInOut(duration: 0.2)) { showCatalogs.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showCatalogs ? "chevron.up" : "chevron.left")
                            .font(.system(size: 11, weight: .bold))
                        Text("كتالوجات الإضافات (\(catalogCount))")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(CinemaTheme.muted)
                }
                .buttonStyle(.plain)

                if showCatalogs {
                    ForEach(catalogProfiles) { profile in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                avatar(profile.name, size: 24)
                                Text(profile.name)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Text("\(profile.catalogs.count)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(profile.catalogs, id: \.key) { catalog in
                                        Button {
                                            Haptics.tap()
                                            browsing = AddonBrowseTarget(
                                                shelf: Shelf(
                                                    id: profile.id + ":" + catalog.id,
                                                    title: catalog.name,
                                                    items: []
                                                ),
                                                type: catalog.type
                                            )
                                        } label: {
                                            catalogChip(catalog)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                        .padding(12)
                        .background(
                            CinemaTheme.surface,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                    }
                }
            }
        }
    }

    private func catalogChip(_ catalog: AddonCatalogInfo) -> some View {
        HStack(spacing: 5) {
            Image(systemName: typeIcon(catalog.type))
                .font(.system(size: 9, weight: .semibold))
            Text(catalog.name)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(CinemaTheme.accent)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(CinemaTheme.accent.opacity(0.12), in: Capsule())
    }

    private func typeIcon(_ type: String) -> String {
        switch type {
        case "series": return "tv.fill"
        case "channel", "tv": return "dot.radiowaves.left.and.right"
        default: return "film.fill"
        }
    }

    /// Reads a shipped source's manifest before it is installed.
    private func previewSuggested(_ source: SuggestedAddonRow) async {
        previewing = true
        message = nil
        do {
            previewURL = source.url
            preview = try await CinemaAPI.shared.previewAddon(source.url)
        } catch {
            message = error.localizedDescription
        }
        previewing = false
    }

    private func remove(_ addon: InstalledAddonRow) {
        Haptics.tap()
        CinemaAPI.shared.removeAddon(addon.url)
        addons.removeAll { $0.url == addon.url }
        profiles.removeAll { $0.url == addon.url }
        checks[addon.url] = nil
        message = "أُزيلت \(addon.name)"
        HomeModel.shared.resetCache()
    }
}

/// A catalogue of an addon, wrapped so it can be presented on its own.
struct AddonBrowseTarget: Identifiable {
    let shelf: Shelf
    let type: String
    var id: String { shelf.id }
}

/// A catalogue opened from an addon's own page, with its details pushed on top.
private struct AddonCatalogBrowser: View {
    let shelf: Shelf
    let type: String

    @State private var item: CinemaItem?

    var body: some View {
        ShelfGridScreen(shelf: shelf, catalogType: type, onOpen: { item = $0 })
            .fullScreenCover(item: $item) { chosen in
                DetailView(item: chosen, onFavorite: {})
            }
    }
}

/// Everything one addon brings: what it answers, its catalogues and its
/// actions, instead of a single crowded row in the addon manager.
struct AddonDetailView: View {
    let profile: AddonProfile
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var latency: Int64?
    @State private var alive = true
    @State private var checking = false
    @State private var updating = false
    @State private var removing = false
    @State private var message: String?
    @State private var configTarget: SafariTarget?
    @State private var browsing: AddonBrowseTarget?

    private var configureURL: URL? { addonConfigureURL(profile.url) }

    /// The capabilities with their Arabic names, one of each.
    private var capabilities: [String] {
        var seen = Set<String>()
        return profile.resources.compactMap { resource -> String? in
            let title: String
            switch resource {
            case "catalog": title = "كتالوجات"
            case "stream": title = "مصادر"
            case "subtitles": title = "ترجمة"
            case "meta": title = "تفاصيل"
            default: title = resource
            }
            guard !title.isEmpty, seen.insert(title).inserted else { return nil }
            return title
        }
    }

    private var types: [String] {
        var seen = Set<String>()
        return profile.types.map(typeName).filter { seen.insert($0).inserted }
    }

    private var statusText: String {
        if checking { return "جارٍ الفحص…" }
        guard let latency else { return "لم يُفحص بعد" }
        return alive ? "يستجيب في \(latency) مللي" : "لا يستجيب الآن"
    }

    private var installedLabel: String {
        let date = Date(timeIntervalSince1970: Double(profile.installedAt) / 1000)
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                header
                capabilitiesRow

                if !profile.about.isEmpty {
                    Text(profile.about)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }

                facts
                catalogs
                actions

                if let message {
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.accent)
                        .lineSpacing(3)
                }

                Text("ترتيب الإضافة يحدد أي كتالوج يظهر أولًا في الرئيسية، وأي مصدر يُجرَّب قبل غيره.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle(profile.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { await check() }
        .sheet(item: $configTarget) { target in
            SafariView(url: target.url)
                .ignoresSafeArea()
                .onDisappear {
                    HomeModel.shared.resetCache()
                    onChange()
                    Task { await check() }
                }
        }
        .sheet(item: $browsing) { target in
            AddonCatalogBrowser(shelf: target.shelf, type: target.type)
        }
        .confirmationDialog(
            "حذف \(profile.name)؟",
            isPresented: $removing,
            titleVisibility: .visible
        ) {
            Button("حذف الإضافة", role: .destructive) {
                CinemaAPI.shared.removeAddon(profile.url)
                HomeModel.shared.resetCache()
                onChange()
                dismiss()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("ستختفي كتالوجاتها ومصادرها من التطبيق.")
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text(String(profile.name.prefix(1)).uppercased())
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(.black)
                .frame(width: 52, height: 52)
                .background(CinemaTheme.accent, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.name)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text("الإصدار \(profile.version)")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                    Circle()
                        .fill(alive ? CinemaTheme.accent : CinemaTheme.favourite)
                        .frame(width: 5, height: 5)
                    Text(statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                }
            }
            Spacer(minLength: 8)
            Button {
                Haptics.tap()
                Task { await check() }
            } label: {
                if checking {
                    ProgressView()
                        .tint(CinemaTheme.accent)
                        .frame(width: 34, height: 34)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                        .frame(width: 34, height: 34)
                        .background(CinemaTheme.elevated, in: Circle())
                }
            }
            .buttonStyle(.plain)
            .disabled(checking)
        }
    }

    @ViewBuilder
    private var capabilitiesRow: some View {
        if !capabilities.isEmpty || !types.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(capabilities, id: \.self) { name in
                        pill(name, filled: true)
                    }
                    ForEach(types, id: \.self) { name in
                        pill(name, filled: false)
                    }
                }
            }
        }
    }

    private var facts: some View {
        VStack(spacing: 0) {
            fact("الحالة", statusText)
            Divider().overlay(CinemaTheme.hairline)
            fact("الأنواع", types.isEmpty ? "—" : types.joined(separator: " · "))
            Divider().overlay(CinemaTheme.hairline)
            fact("القدرات", capabilities.isEmpty ? "—" : capabilities.joined(separator: " · "))
            Divider().overlay(CinemaTheme.hairline)
            fact("الكتالوجات", "\(profile.catalogs.count)")
            Divider().overlay(CinemaTheme.hairline)
            fact("صفحة إعدادات", configureURL == nil ? "لا" : "نعم")
            if profile.installedAt > 0 {
                Divider().overlay(CinemaTheme.hairline)
                fact("أُضيفت في", installedLabel)
            }
            Divider().overlay(CinemaTheme.hairline)
            Button {
                Haptics.tap()
                UIPasteboard.general.string = profile.url
                message = "نُسخ الرابط"
            } label: {
                HStack(spacing: 10) {
                    Text("الرابط")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                    Spacer(minLength: 12)
                    Text(profile.url)
                        .font(.system(size: 10))
                        .foregroundStyle(CinemaTheme.accent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private var catalogs: some View {
        if !profile.catalogs.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("كتالوجاتها (\(profile.catalogs.count))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)

                VStack(spacing: 0) {
                    ForEach(Array(profile.catalogs.enumerated()), id: \.element.key) { index, catalog in
                        Button {
                            Haptics.tap()
                            browsing = AddonBrowseTarget(
                                shelf: Shelf(
                                    id: profile.id + ":" + catalog.id,
                                    title: catalog.name,
                                    items: []
                                ),
                                type: catalog.type
                            )
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: catalogIcon(catalog.type))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                    .frame(width: 28, height: 28)
                                    .background(CinemaTheme.elevated, in: Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(catalog.name)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(catalogDetail(catalog))
                                        .font(.system(size: 10))
                                        .foregroundStyle(CinemaTheme.muted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if index < profile.catalogs.count - 1 {
                            Divider().overlay(CinemaTheme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            if let configureURL {
                actionButton("صفحة إعدادات الإضافة", icon: "gearshape.fill") {
                    configTarget = SafariTarget(url: configureURL)
                }
            }
            actionButton(
                updating ? "جارٍ التحديث…" : "تحديث الإضافة",
                icon: "arrow.triangle.2.circlepath"
            ) {
                Task { await update() }
            }
            actionButton("نسخ الرابط", icon: "doc.on.doc") {
                UIPasteboard.general.string = profile.url
                message = "نُسخ الرابط"
            }
            ShareLink(item: profile.url) {
                HStack(spacing: 10) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                        .frame(width: 24)
                    Text("مشاركة الرابط")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            actionButton("حذف الإضافة", icon: "trash", tint: CinemaTheme.favourite) {
                removing = true
            }
        }
    }

    private func actionButton(
        _ title: String,
        icon: String,
        tint: Color = .white,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(updating)
    }

    private func fact(_ title: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(CinemaTheme.muted)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
    }

    private func pill(_ title: String, filled: Bool) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(filled ? CinemaTheme.accent : .white.opacity(0.85))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background {
                Capsule().fill(filled ? CinemaTheme.accent.opacity(0.14) : Color.white.opacity(0.08))
            }
    }

    private func catalogIcon(_ type: String) -> String {
        switch type {
        case "series": return "tv.fill"
        case "channel", "tv": return "dot.radiowaves.left.and.right"
        default: return "film.fill"
        }
    }

    private func catalogDetail(_ catalog: AddonCatalogInfo) -> String {
        let genres = catalog.genres?.count ?? 0
        let kind = typeName(catalog.type)
        return genres > 0 ? "\(kind) · \(genres) نوعًا" : kind
    }

    private func typeName(_ type: String) -> String {
        switch type {
        case "movie": return "أفلام"
        case "series": return "مسلسلات"
        case "channel": return "قنوات"
        case "tv": return "بث مباشر"
        default: return type
        }
    }

    /// Re-reads the manifest: this is both the health check and the version check.
    private func check() async {
        checking = true
        let started = Date()
        do {
            let result = try await CinemaAPI.shared.previewAddon(profile.url)
            latency = Int64(Date().timeIntervalSince(started) * 1000)
            alive = true
            if result.version != profile.version {
                message = "الإصدار المتاح الآن \(result.version)"
            }
        } catch {
            latency = nil
            alive = false
            message = error.localizedDescription
        }
        checking = false
    }

    private func update() async {
        updating = true
        message = nil
        do {
            let summary = try await CinemaAPI.shared.updateAddon(profile.url)
            let parts = summary.split(separator: "|")
            message = parts.count == 2 ? "حُدّثت إلى \(parts[1])" : "تم التحديث"
            HomeModel.shared.resetCache()
            onChange()
            await check()
        } catch {
            message = error.localizedDescription
        }
        updating = false
    }
}

/// The control panel for the sources list: which addons may answer, what the viewer
/// hid, and how the list itself is shown.
struct SourcesControlSettings: View {
    @State private var addons: [InstalledAddonRow] = []
    @State private var offAddons: Set<String> = SourcePrefs.offAddons
    @State private var hiddenCount = SourcePrefs.hidden.count
    @State private var foldedCount = SourcePrefs.folded.count
    @State private var health: [SourceHealthRow] = []
    @AppStorage("cinemax.sourcesCompact") private var compact = false
    @AppStorage("cinemax.speedFirst") private var speedFirst = false
    @AppStorage("cinemax.prefetchNext") private var prefetchNext = true
    @AppStorage("cinemax.raceSources2") private var raceSources = false
    @AppStorage("cinemax.prefQuality") private var prefQuality = "auto"

    private let qualities: [(id: String, title: String)] = [
        ("auto", "تلقائي"), ("4K", "4K"), ("1080p", "1080p"), ("720p", "720p")
    ]

    private var onCount: Int {
        addons.filter { !offAddons.contains($0.name) }.count
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    tile("\(onCount)", "تعمل", tint: CinemaTheme.accent)
                    tile("\(offAddons.count)", "متوقفة", tint: CinemaTheme.favourite)
                    tile("\(hiddenCount)", "روابط مخفية", tint: CinemaTheme.muted)
                }

                Text("الإضافة المتوقفة لا تُسأل أصلًا، فلا تستهلك وقتًا في جلب المصادر. الروابط المخفية تُستبعد من القائمة فقط.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)

                addonSection
                healthSection
                displaySection
                manageSection
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("المصادر")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            addons = await CinemaAPI.shared.installedAddons()
            offAddons = SourcePrefs.offAddons
            hiddenCount = SourcePrefs.hidden.count
            foldedCount = SourcePrefs.folded.count
            health = await CinemaAPI.shared.sourceHealth()
        }
    }

    private func tile(_ value: String, _ title: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(tint)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(CinemaTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private var addonSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("الإضافات والمزوّدون")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CinemaTheme.muted)

            if addons.isEmpty {
                Text("لا إضافة مثبتة بعد.")
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(addons.enumerated()), id: \.element.id) { index, addon in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(addon.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("الإصدار \(addon.version)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { !offAddons.contains(addon.name) },
                                set: { on in setAddon(addon.name, on: on) }
                            ))
                            .labelsHidden()
                            .tint(CinemaTheme.accent)
                        }
                        .padding(.vertical, 9)
                        if index < addons.count - 1 {
                            Divider().overlay(CinemaTheme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    /// What the app has measured: how fast each source answers, and which ones are
    /// resting after failing three times in a row.
    @ViewBuilder
    private var healthSection: some View {
        if !health.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("سرعة الاستجابة المقاسة")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)

                VStack(spacing: 0) {
                    ForEach(Array(health.enumerated()), id: \.element.id) { index, row in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text(row.failures > 0 ? "\(row.failures) فشل متتالٍ" : "تستجيب بانتظام")
                                    .font(.system(size: 10))
                                    .foregroundStyle(
                                        row.failures > 0 ? CinemaTheme.favourite : CinemaTheme.muted
                                    )
                            }
                            Spacer(minLength: 8)
                            if row.skipped {
                                Text("يُتجاوز الآن")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.favourite)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(CinemaTheme.favourite.opacity(0.14), in: Capsule())
                            }
                            Text(row.ms > 0 ? String(format: "%.1f ث", Double(row.ms) / 1000) : "—")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(CinemaTheme.accent)
                        }
                        .padding(.vertical, 9)
                        if index < health.count - 1 {
                            Divider().overlay(CinemaTheme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Text("إضافة تفشل ثلاث مرات متتالية تُتجاوز عشر دقائق ثم تُجرَّب من جديد، وأول إجابة تعيدها فورًا.")
                    .font(.system(size: 10))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(3)

                Button {
                    Haptics.tap()
                    CinemaAPI.shared.resetSourceHealth()
                    health = []
                } label: {
                    actionLabel(
                        "مسح القياسات وإعادة المحاولة للجميع",
                        icon: "arrow.counterclockwise",
                        tint: .white
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var displaySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("طريقة العرض والترتيب")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CinemaTheme.muted)

            Toggle(isOn: $compact) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("عرض مضغوط للمصادر")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("صفوف أقصر بلا وسوم إضافية، لرؤية روابط أكثر في الشاشة")
                        .font(.system(size: 10))
                        .foregroundStyle(CinemaTheme.muted)
                }
            }
            .tint(CinemaTheme.accent)

            Toggle(isOn: $speedFirst) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("السرعة قبل الجودة")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("يُقاس الرابط بتحميل جزء صغير، والأسرع يظهر أولًا")
                        .font(.system(size: 10))
                        .foregroundStyle(CinemaTheme.muted)
                }
            }
            .tint(CinemaTheme.accent)

            Toggle(isOn: $prefetchNext) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("جلب مسبق للحلقة التالية")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("يجهّز روابط الحلقة التالية أثناء المشاهدة لتفتح فورًا")
                        .font(.system(size: 10))
                        .foregroundStyle(CinemaTheme.muted)
                }
            }
            .tint(CinemaTheme.accent)

            Toggle(isOn: $raceSources) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("سباق الروابط قبل التشغيل")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("يجرّب أول ثلاثة روابط بطلب صغير ويشغّل أول واحد يستجيب فعلًا")
                        .font(.system(size: 10))
                        .foregroundStyle(CinemaTheme.muted)
                }
            }
            .tint(CinemaTheme.accent)

            VStack(alignment: .leading, spacing: 8) {
                Text("الجودة المفضلة")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted)
                HStack(spacing: 8) {
                    ForEach(qualities, id: \.id) { entry in
                        Button {
                            Haptics.select()
                            prefQuality = entry.id
                        } label: {
                            Text(entry.title)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(prefQuality == entry.id ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background {
                                    Capsule().fill(
                                        prefQuality == entry.id
                                            ? CinemaTheme.accent
                                            : Color.white.opacity(0.08)
                                    )
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var manageSection: some View {
        VStack(spacing: 10) {
            Button {
                Haptics.tap()
                offAddons = []
                SourcePrefs.resetAddons()
            } label: {
                actionLabel(
                    "تشغيل كل الإضافات",
                    icon: "power",
                    tint: offAddons.isEmpty ? CinemaTheme.muted : .white
                )
            }
            .buttonStyle(.plain)
            .disabled(offAddons.isEmpty)

            Button {
                Haptics.tap()
                hiddenCount = 0
                SourcePrefs.resetHiding()
            } label: {
                actionLabel(
                    "إظهار كل الروابط المخفية (\(hiddenCount))",
                    icon: "eye",
                    tint: hiddenCount == 0 ? CinemaTheme.muted : .white
                )
            }
            .buttonStyle(.plain)
            .disabled(hiddenCount == 0)

            Button {
                Haptics.tap()
                foldedCount = 0
                for quality in ["4K", "1080p", "720p", "480p", "أخرى"] {
                    SourcePrefs.fold("quality:" + quality, false)
                }
            } label: {
                actionLabel(
                    "فتح كل المجموعات المطويّة",
                    icon: "chevron.down",
                    tint: CinemaTheme.muted
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func actionLabel(_ title: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }

    private func setAddon(_ name: String, on: Bool) {
        Haptics.select()
        if on {
            offAddons.remove(name)
        } else {
            offAddons.insert(name)
        }
        SourcePrefs.setAddon(name, on: on)
    }
}

/// What Siri and the Shortcuts app can do with CINEMAX, with the exact phrases a
/// viewer can say and a way to reach the Shortcuts app to build their own.
struct SiriSettings: View {
    private let commands: [(phrase: String, detail: String, icon: String)] = [
        (
            "أكمل آخر حلقة في CINEMAX",
            "يفتح آخر عنوان كنت تشاهده عند موضع التوقف",
            "play.circle.fill"
        ),
        (
            "فاجئني في CINEMAX",
            "يفتح عنوانًا لم تبدأه بعد من صفوفك",
            "dice.fill"
        ),
        (
            "ابحث في CINEMAX",
            "ينقلك مباشرة إلى شاشة البحث",
            "magnifyingglass"
        )
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                Text("يعمل CINEMAX مع Siri والاختصارات دون أي إعداد. قل العبارة، أو افتح تطبيق الاختصارات وأضف الإجراء بنفسك.")
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)

                VStack(spacing: 0) {
                    ForEach(Array(commands.enumerated()), id: \.element.phrase) { index, command in
                        HStack(spacing: 12) {
                            Image(systemName: command.icon)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(CinemaTheme.accent)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("«\(command.phrase)»")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(command.detail)
                                    .font(.system(size: 10))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            Spacer(minLength: 6)
                        }
                        .padding(.vertical, 11)
                        if index < commands.count - 1 {
                            Divider().overlay(CinemaTheme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Button {
                    Haptics.tap()
                    if let url = URL(string: "shortcuts://") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "square.stack.3d.up.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("افتح تطبيق الاختصارات")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("ابنِ اختصارًا يجمع الإجراء مع خطوات أخرى")
                                .font(.system(size: 10))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.forward")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
                    .background(
                        CinemaTheme.surface,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                }
                .buttonStyle(.plain)

                Text("العبارات تعمل بالعربية والإنجليزية، ويجب أن تحتوي اسم التطبيق. أول استخدام قد يطلب إذن Siri مرة واحدة.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("Siri والاختصارات")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Defaults for the library and the search screen, so both open the way the
/// viewer left them instead of resetting on every launch.
struct LibrarySettings: View {
    @AppStorage("cinemax.librarySort") private var sort = "recent"
    @AppStorage("cinemax.searchKind") private var searchKind = "all"
    @AppStorage("cinemax.posterWidth") private var posterWidth = 112

    private let sorts: [(id: String, title: String)] = [
        ("recent", "الأحدث"), ("az", "أبجدي"), ("rating", "التقييم"), ("remaining", "المتبقي")
    ]
    private let kinds: [(id: String, title: String)] = [
        ("all", "الكل"), ("movie", "أفلام"), ("series", "مسلسلات"), ("channel", "قنوات")
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("ترتيب المكتبة الافتراضي")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(sorts, id: \.id) { entry in
                            chip(entry.title, active: sort == entry.id) { sort = entry.id }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("نوع البحث الافتراضي")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(kinds, id: \.id) { entry in
                            chip(entry.title, active: searchKind == entry.id) { searchKind = entry.id }
                        }
                    }
                }

                Text("هذه القيم تُحفظ وتُستخدم عند فتح المكتبة أو البحث في المرة القادمة.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)
            }
            .padding(16)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("المكتبة والبحث")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? .black : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background {
                    Capsule().fill(active ? CinemaTheme.accent : Color.white.opacity(0.08))
                }
        }
        .buttonStyle(.plain)
    }
}

/// A local, account-free look at what the viewer has built up: what is saved,
/// where they stopped, and what the downloads take on the device.
struct StatsSettings: View {
    @ObservedObject private var library = LibraryModel.shared
    @ObservedObject private var downloads = DownloadManager.shared
    @State private var watchedEpisodes = 0
    @State private var addonCount = 0
    /// The card the viewer asked for, and whether one is being drawn now.
    @State private var card: ShareImage?
    @State private var buildingCard = false

    private var finished: [DownloadJob] { downloads.jobs.filter { $0.state == "done" } }

    private var averageProgress: Int {
        guard !library.progress.isEmpty else { return 0 }
        let total = library.progress.reduce(0.0) { $0 + $1.fraction }
        return Int((total / Double(library.progress.count)) * 100)
    }

    private var remainingMinutes: Int {
        library.progress.reduce(0) { $0 + $1.remainingMinutes }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    tile("\(library.favorites.count)", "محفوظة", icon: "heart.fill")
                    tile("\(library.progress.count)", "قيد المشاهدة", icon: "play.circle.fill")
                    tile("\(finished.count)", "تنزيل مكتمل", icon: "arrow.down.circle.fill")
                }

                Button {
                    Haptics.tap()
                    buildCard()
                } label: {
                    Label(
                        buildingCard ? "يُجهّز البطاقة…" : "بطاقة إحصاءاتي",
                        systemImage: "photo.on.rectangle"
                    )
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(CinemaTheme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(buildingCard)

                if !library.progress.isEmpty {
                    chartCard(
                        title: "أكثر ما بقي لك مشاهدة",
                        subtitle: "أعلى ستة عناوين بالدقائق المتبقية"
                    ) {
                        Chart(Array(library.progress.prefix(6))) { entry in
                            BarMark(
                                x: .value("الدقائق", max(1, entry.remainingMinutes)),
                                y: .value("العنوان", shortName(entry.item.name))
                            )
                            .foregroundStyle(CinemaTheme.accent.gradient)
                            .cornerRadius(4)
                        }
                        .chartXAxis(.hidden)
                        .chartYAxis {
                            AxisMarks(position: .trailing) { _ in
                                AxisValueLabel()
                                    .font(.system(size: 9))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                        }
                        .frame(height: 190)
                    }
                }

                if !library.favorites.isEmpty {
                    chartCard(title: "ما حفظته", subtitle: "أفلام مقابل مسلسلات") {
                        Chart {
                            BarMark(
                                x: .value("النوع", "أفلام"),
                                y: .value("العدد", savedMovies)
                            )
                            .foregroundStyle(CinemaTheme.accent)
                            .cornerRadius(6)
                            BarMark(
                                x: .value("النوع", "مسلسلات"),
                                y: .value("العدد", savedSeries)
                            )
                            .foregroundStyle(CinemaTheme.favourite)
                            .cornerRadius(6)
                        }
                        .chartYAxis(.hidden)
                        .frame(height: 140)
                    }
                }

                VStack(spacing: 0) {
                    row("متوسط ما شوهد", "\(averageProgress)٪")
                    Divider().overlay(CinemaTheme.hairline)
                    row("ساعات المشاهدة المسجلة", watchedHours)
                    Divider().overlay(CinemaTheme.hairline)
                    row("وقت متبقٍ في القائمة", remainingLabel)
                    Divider().overlay(CinemaTheme.hairline)
                    row("تنزيلات جارية", "\(downloads.jobs.filter { $0.state == "running" }.count)")
                    Divider().overlay(CinemaTheme.hairline)
                    row("حلقات معلّمة كمشاهدة", "\(watchedEpisodes)")
                    Divider().overlay(CinemaTheme.hairline)
                    row("إضافات مثبتة", "\(addonCount)")
                    Divider().overlay(CinemaTheme.hairline)
                    row("قوائمي", "\(ListsStore.shared.lists.count)")
                    Divider().overlay(CinemaTheme.hairline)
                    row("عناوين في القوائم", "\(ListsStore.shared.totalTitles)")
                    Divider().overlay(CinemaTheme.hairline)
                    row("ملفات التنزيل على الجهاز", storageSize)
                    Divider().overlay(CinemaTheme.hairline)
                    row("آخر تحديث للكتالوج", CinemaxPrefs.lastRefreshLabel)
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Text("كل هذه الأرقام محلية على جهازك، ولا تُرسل إلى أي خدمة.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("الإحصاءات")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $card) { entry in
            ShareSheet(items: [entry.image])
        }
        .task {
            await library.load()
            let extra = await CinemaAPI.shared.extraCounts()
            watchedEpisodes = extra.watched
            addonCount = extra.addons
        }
    }

    /// Everything the app has clocked, added up: an honest number, not a guess.
    private var watchedHours: String {
        let millis = library.progress.reduce(Int64(0)) { $0 + $1.positionMillis }
        guard millis > 0 else { return "٠" }
        let hours = Double(millis) / 3_600_000
        if hours < 1 {
            return "\(Int(Double(millis) / 60_000)) دقيقة"
        }
        return String(format: "%.1f ساعة", hours)
    }

    private var savedMovies: Int {
        library.favorites.filter { $0.type == "movie" }.count
    }

    private var savedSeries: Int {
        library.favorites.filter { $0.type == "series" }.count
    }

    /// Draws the numbers as a card and hands it to the share sheet, so what the
    /// app recorded travels as a picture instead of a paragraph.
    private func buildCard() {
        guard !buildingCard else { return }
        buildingCard = true
        Task { @MainActor in
            let millis = library.progress.reduce(Int64(0)) { $0 + $1.positionMillis }
            let hours = Double(millis) / 3_600_000
            let hoursLabel: String
            if millis <= 0 {
                hoursLabel = "٠"
            } else if hours < 1 {
                hoursLabel = "\(max(1, Int(Double(millis) / 60_000)))د"
            } else {
                hoursLabel = String(format: "%.1f", hours)
            }
            let completed = library.progress.filter { $0.fraction >= 0.9 }.count
            let image = CinemaCards.stats(
                hours: hoursLabel,
                finished: completed,
                saved: library.favorites.count,
                lists: ListsStore.shared.lists.count,
                downloaded: downloadedShortLabel
            )
            buildingCard = false
            guard let image else { return }
            card = ShareImage(image: image)
            EventLog.shared.add("card", "بطاقة إحصاءاتي")
        }
    }

    /// The downloads' size in the units a viewer reads, for the card's column.
    private var downloadedShortLabel: String {
        let bytes = finished.reduce(Int64(0)) { $0 + $1.total }
        guard bytes > 0 else { return "—" }
        let gigabytes = Double(bytes) / 1_073_741_824
        if gigabytes >= 1 { return String(format: "%.1f GB", gigabytes) }
        return String(format: "%.0f MB", Double(bytes) / 1_048_576)
    }

    /// A title long enough to break a bar chart is shortened at a word boundary.
    private func shortName(_ name: String) -> String {
        guard name.count > 18 else { return name }
        return String(name.prefix(17)) + "…"
    }

    private func chartCard<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Text(subtitle)
                .font(.system(size: 10))
                .foregroundStyle(CinemaTheme.muted)
            content()
        }
        .padding(14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var remainingLabel: String {
        let minutes = remainingMinutes
        if minutes < 60 { return "\(minutes) د" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours) س" : "\(hours) س \(rest) د"
    }

    private var storageSize: String {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("CINEMAX", isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey]
        )) ?? []
        let total = files.reduce(Int64(0)) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return sum + Int64(size)
        }
        return String(format: "%.0f MB", Double(total) / 1_048_576)
    }

    private func tile(_ value: String, _ title: String, icon: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(CinemaTheme.accent)
            Text(value)
                .font(.system(size: 22, weight: .heavy))
                .foregroundStyle(.white)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(CinemaTheme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(.white)
            Spacer(minLength: 10)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CinemaTheme.accent)
        }
        .padding(.vertical, 12)
    }
}

/// A file handed to the system share sheet.
struct ShareFile: Identifiable {
    let id = UUID()
    let url: URL
}

// MARK: - Cards

/// A picture handed to the share sheet, kept identifiable so a screen can show
/// the sheet for the picture it just drew.
struct ShareImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// A title drawn as a card worth sending: its own poster behind the name, the
/// year and the rating, in a colour pulled from that poster.
struct CinemaTitleCard: View {
    let name: String
    let meta: String
    let badge: String
    let poster: UIImage?
    let tint: Color

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black
            if let poster {
                Image(uiImage: poster)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 1080, height: 1350)
                    .clipped()
            }
            LinearGradient(
                colors: [.black.opacity(0), .black.opacity(0.5), .black.opacity(0.97)],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Text(Brand.name.uppercased())
                        .font(.system(size: 24, weight: .heavy))
                        .tracking(6)
                        .foregroundStyle(.white.opacity(0.85))
                    Capsule()
                        .fill(tint)
                        .frame(width: 52, height: 5)
                    Spacer()
                }
                Spacer()
                if !badge.isEmpty {
                    Text(badge)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                Text(name)
                    .font(.system(size: 76, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.4)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !meta.isEmpty {
                    Text(meta)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(tint)
                }
            }
            .padding(76)
            .frame(width: 1080, height: 1350, alignment: .bottomLeading)
        }
        .frame(width: 1080, height: 1350)
        .clipped()
    }
}

/// A list drawn as a card: its first posters laid as a wall under its name.
struct CinemaListCard: View {
    let name: String
    let count: Int
    let posters: [UIImage]
    let tint: Color

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black
            // A plain grid, not a lazy one: a lazy stack draws nothing inside a
            // picture that is rendered off screen.
            VStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(0..<3, id: \.self) { column in
                            let index = row * 3 + column
                            ZStack {
                                Rectangle().fill(Color.white.opacity(0.06))
                                if posters.indices.contains(index) {
                                    Image(uiImage: posters[index])
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                }
                            }
                            .frame(width: 353, height: 250)
                            .clipped()
                        }
                    }
                }
            }
            .frame(width: 1080)
            .opacity(0.55)
            .blur(radius: 5)
            LinearGradient(
                colors: [.black.opacity(0.2), .black.opacity(0.9), .black],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 14) {
                Text(Brand.name.uppercased())
                    .font(.system(size: 24, weight: .heavy))
                    .tracking(6)
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text(name)
                    .font(.system(size: 72, weight: .heavy))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.4)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(count) عنوانًا · قائمة من CINEMAX")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .padding(76)
            .frame(width: 1080, height: 1350, alignment: .bottomLeading)
        }
        .frame(width: 1080, height: 1350)
        .clipped()
    }
}

/// The viewer's own numbers drawn as a card, so what the app recorded can be sent
/// to someone as a picture instead of described in a message.
struct CinemaStatsCard: View {
    let hours: String
    let finished: Int
    let saved: Int
    let lists: Int
    let downloaded: String
    let tint: Color

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black
            RadialGradient(
                colors: [tint.opacity(0.5), .black],
                center: .topTrailing,
                startRadius: 30,
                endRadius: 950
            )
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    Text(Brand.name.uppercased())
                        .font(.system(size: 24, weight: .heavy))
                        .tracking(6)
                        .foregroundStyle(.white.opacity(0.85))
                    Capsule()
                        .fill(tint)
                        .frame(width: 52, height: 5)
                    Spacer()
                }
                Spacer()
                Text("ساعات المشاهدة")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Text(hours)
                    .font(.system(size: 136, weight: .heavy))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                HStack(alignment: .top, spacing: 46) {
                    stat("\(finished)", "مكتمل")
                    stat("\(saved)", "محفوظ")
                    stat("\(lists)", "قوائم")
                    stat(downloaded, "على الجهاز")
                }
                .padding(.top, 10)
            }
            .padding(76)
            .frame(width: 1080, height: 1350, alignment: .bottomLeading)
        }
        .frame(width: 1080, height: 1350)
        .clipped()
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 44, weight: .bold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
        }
    }
}

/// The system player's own panel: the sleep timer, the speed and the card that
/// libmpv's panel carries, where Apple's controls only cover play and captions.
struct SystemOptionsSheet: View {
    let title: String
    let speed: Double
    let sleepMinutes: Int?
    let sleepRemaining: Int
    let canShareCard: Bool

    let onSpeed: (Double) -> Void
    let onSleep: (Int?) -> Void
    let onCard: () -> Void
    let onClose: () -> Void

    private let speeds: [Double] = [0.75, 1, 1.25, 1.5]
    private let timers: [Int] = [15, 30, 45, 60]

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("خيارات مشغل النظام")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    CircleButton(system: "xmark") { onClose() }
                }
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineLimit(1)

                label("سرعة التشغيل")
                HStack(spacing: 8) {
                    ForEach(speeds, id: \.self) { value in
                        Button {
                            onSpeed(value)
                        } label: {
                            Text(value == 1 ? "عادي" : String(format: "%g×", value))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(abs(speed - value) < 0.01 ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background {
                                    Capsule().fill(
                                        abs(speed - value) < 0.01
                                            ? CinemaTheme.accent
                                            : Color.white.opacity(0.1)
                                    )
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 6) {
                    label("مؤقت النوم")
                    Spacer()
                    if sleepMinutes != nil {
                        Text("يتبقى \(sleepRemaining / 60):\(String(format: "%02d", sleepRemaining % 60))")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .monospacedDigit()
                    }
                }
                HStack(spacing: 8) {
                    timerChip(nil, "بلا")
                    ForEach(timers, id: \.self) { minutes in
                        timerChip(minutes, "\(minutes) د")
                    }
                }

                if canShareCard {
                    Button(action: onCard) {
                        Label("بطاقة العنوان", systemImage: "photo.on.rectangle")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(CinemaTheme.accent.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Text("الصورة داخل الصورة وAirPlay من أدوات النظام: زر في المشغّل، أو من مركز التحكم.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(3)
            }
            .padding(18)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 18)
        }
        .preferredColorScheme(.dark)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(CinemaTheme.muted)
    }

    private func timerChip(_ minutes: Int?, _ text: String) -> some View {
        Button {
            onSleep(minutes)
        } label: {
            Text(text)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(sleepMinutes == minutes ? .black : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background {
                    Capsule().fill(
                        sleepMinutes == minutes ? CinemaTheme.accent : Color.white.opacity(0.1)
                    )
                }
        }
        .buttonStyle(.plain)
    }
}

/// Draws both cards: the poster and its colours are loaded first, so the card
/// never renders as an empty grey rectangle.
enum CinemaCards {
    @MainActor
    static func title(_ item: CinemaItem, badge: String? = nil) async -> UIImage? {
        let posterURL = item.posterURL ?? item.backdropURL
        var poster: UIImage?
        var tint = CinemaTheme.accent
        if let posterURL {
            poster = await CinemaImageStore.shared.image(for: posterURL)
            let colours = await PaletteSampler.colors(for: posterURL)
            if let first = colours.first { tint = first }
        }
        let meta = [item.releaseInfo, item.rating.map { "★ \($0)" }]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: "   ")
        let card = CinemaTitleCard(
            name: item.name,
            meta: meta,
            badge: badge ?? (item.type == "series" ? "مسلسل" : "فيلم"),
            poster: poster,
            tint: tint
        )
        return render(card)
    }

    @MainActor
    static func list(_ list: CinemaList) async -> UIImage? {
        var posters: [UIImage] = []
        var tint = CinemaTheme.accent
        var coloured = false
        for entry in list.items.prefix(9) {
            guard let url = entry.posterURL ?? entry.backdropURL else { continue }
            if !coloured {
                let colours = await PaletteSampler.colors(for: url)
                if let first = colours.first {
                    tint = first
                    coloured = true
                }
            }
            if let image = await CinemaImageStore.shared.image(for: url) {
                posters.append(image)
            }
        }
        let card = CinemaListCard(
            name: list.name,
            count: list.items.count,
            posters: posters,
            tint: tint
        )
        return render(card)
    }

    @MainActor
    static func stats(
        hours: String,
        finished: Int,
        saved: Int,
        lists: Int,
        downloaded: String
    ) -> UIImage? {
        let card = CinemaStatsCard(
            hours: hours,
            finished: finished,
            saved: saved,
            lists: lists,
            downloaded: downloaded,
            tint: CinemaTheme.accent
        )
        return render(card)
    }

    @MainActor
    private static func render(_ card: some View) -> UIImage? {
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1
        renderer.proposedSize = ProposedViewSize(width: 1080, height: 1350)
        return renderer.uiImage
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Library data: what is stored and a way to empty it.
struct DataSettings: View {
    @State private var progress = 0
    @State private var favorites = 0
    @State private var message: String?
    @AppStorage("cinemax.notifications") private var notifications = true
    @AppStorage("cinemax.appLock") private var appLock = false
    @State private var confirming: String?
    @State private var shareFile: ShareFile?
    @State private var importing = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    box("\(favorites)", "في المفضلة")
                    box("\(progress)", "قيد المشاهدة")
                }

                VStack(spacing: 0) {
                    action("مسح سجل المشاهدة", "لا يمس المفضلة", destructive: true) {
                        confirming = "progress"
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("مسح المفضلة", "يزيل العناوين المحفوظة فقط", destructive: true) {
                        confirming = "favorites"
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("مسح ما اكتمل", "يزيل من قيد المشاهدة ما وصل نهايته", destructive: false) {
                        let done = LibraryModel.shared.progress.filter { $0.fraction >= 0.95 }
                        for entry in done {
                            _ = await CinemaAPI.shared.removeProgress(
                                itemId: entry.item.id,
                                videoLabel: entry.episodeLabel
                            )
                        }
                        await LibraryModel.shared.load()
                        HomeModel.shared.resetCache()
                        message = done.isEmpty ? "لا شيء مكتمل" : "حُذف \(done.count) عنوانًا مكتملًا"
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("إعادة تحميل الكتالوج", "يمسح الكاش ويجلب الصفوف من جديد", destructive: false) {
                        HomeModel.shared.resetCache()
                        message = "جارٍ إعادة التحميل"
                    }
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(spacing: 0) {
                    Toggle(isOn: $appLock) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("قفل التطبيق")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white)
                            Text("يُطلب قفل الجهاز أو Face ID عند كل فتح — لحماية مكتبتك ممن يفتح الهاتف")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }
                    .tint(CinemaTheme.accent)
                    .padding(.vertical, 12)

                    Divider().overlay(CinemaTheme.hairline)

                    Toggle(isOn: $notifications) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("تنبيهات الحلقات")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.white)
                            Text("تذكير بالحلقات الجديدة من عناوينك")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }
                    .tint(CinemaTheme.accent)
                    // Asking here, the moment it is turned on, is the only place
                    // the prompt makes sense: without it the switch said «on»
                    // while iOS dropped every alert in silence.
                    .onChange(of: notifications) { _, value in
                        guard value else { return }
                        UNUserNotificationCenter.current().requestAuthorization(
                            options: [.alert, .sound, .badge]
                        ) { _, _ in }
                    }
                    .padding(.vertical, 12)

                    Divider().overlay(CinemaTheme.hairline)

                    Button {
                        Haptics.tap()
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("إعدادات الإشعارات في iOS")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.white)
                                Text("السماح بالإشعارات من إعدادات النظام")
                                    .font(.system(size: 11))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right.square")
                                .font(.system(size: 13))
                                .foregroundStyle(CinemaTheme.accent)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Divider().overlay(CinemaTheme.hairline)

                    HStack {
                        Text("حجم البيانات المحلية")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        Text(storageSize)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .padding(.vertical, 12)
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Button {
                    Haptics.tap()
                    CinemaxPrefs.resetAll()
                    message = "أُعيدت إعدادات المظهر والتشغيل إلى الافتراضي"
                } label: {
                    Text("إعادة كل الإعدادات للافتراضي")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CinemaTheme.favourite)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(CinemaTheme.favourite.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.tap()
                    UIPasteboard.general.string = CinemaxPrefs.exportSettings()
                    message = "نُسخت إعداداتك إلى الحافظة"
                } label: {
                    Text("نسخ إعداداتي")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(.plain)

                VStack(spacing: 0) {
                    action("نسخ نسخة احتياطية", "المفضلة وسجل المشاهدة والحلقات والإضافات", destructive: false) {
                        let text = await CinemaAPI.shared.exportBackup()
                        UIPasteboard.general.string = text
                        message = "نُسخت النسخة الاحتياطية إلى الحافظة"
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("استعادة من الحافظة", "تلصق نسخة سابقة وتعيدها كما هي", destructive: true) {
                        let raw = UIPasteboard.general.string ?? ""
                        do {
                            let summary = try await CinemaAPI.shared.importBackup(raw)
                            message = "استُعيدت: \(summary)"
                            let counts = await CinemaAPI.shared.libraryCounts()
                            progress = counts.progress
                            favorites = counts.favorites
                            HomeModel.shared.resetCache()
                            LibraryModel.shared.favorites = []
                            await LibraryModel.shared.load()
                        } catch {
                            message = error.localizedDescription
                        }
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("تصدير ملف نسخة", "ملف JSON يمكن حفظه في الملفات أو إرساله", destructive: false) {
                        await exportFile()
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("استيراد من ملف", "اختر ملف نسخة محفوظة على جهازك", destructive: false) {
                        importing = true
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("حذف كل التنزيلات", downloadsLabel, destructive: true) {
                        for job in DownloadManager.shared.jobs {
                            DownloadManager.shared.remove(job)
                        }
                        message = "حُذفت كل التنزيلات"
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("إفراغ كاش الصور", "يحرّر الذاكرة التي تحتفظ بالبوسترات", destructive: false) {
                        CinemaImageStore.shared.clear()
                        URLCache.shared.removeAllCachedResponses()
                        message = "أُفرغ كاش الصور والطلبات"
                    }
                    Divider().overlay(CinemaTheme.hairline)
                    action("تفريغ ذاكرة المصادر", "يمسح قوائم الروابط المحفوظة لمدة دقيقة", destructive: false) {
                        CinemaAPI.cacheLock.withLock { CinemaAPI.streamCache.removeAll() }
                        message = "أُفرغت ذاكرة المصادر"
                    }
                }
                .padding(.horizontal, 14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if let message {
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("البيانات")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            confirming == "progress" ? "مسح سجل المشاهدة؟" : "مسح المفضلة؟",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible
        ) {
            Button("مسح", role: .destructive) {
                let target = confirming
                confirming = nil
                Task { await confirm(target) }
            }
            Button("إلغاء", role: .cancel) { confirming = nil }
        } message: {
            Text("لا يمكن التراجع عن هذه الخطوة.")
        }
        .task {
            let counts = await CinemaAPI.shared.libraryCounts()
            progress = counts.progress
            favorites = counts.favorites
        }
        .sheet(item: $shareFile) { file in
            ShareSheet(items: [file.url])
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            importFile(result)
        }
    }

    /// Writes the backup to a file so it can be saved in Files or sent anywhere.
    private func exportFile() async {
        let text = await CinemaAPI.shared.exportBackup()
        let name = "CINEMAX-backup-\(Int(Date().timeIntervalSince1970)).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            shareFile = ShareFile(url: url)
            message = "جاهز للمشاركة أو الحفظ في الملفات"
        } catch {
            message = "تعذّر إنشاء ملف النسخة"
        }
    }

    private func importFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure:
            message = "تعذّر فتح الملف"
        case .success(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                message = "الملف غير مقروء"
                return
            }
            Task {
                do {
                    let summary = try await CinemaAPI.shared.importBackup(text)
                    message = "استُعيدت: \(summary)"
                    let counts = await CinemaAPI.shared.libraryCounts()
                    progress = counts.progress
                    favorites = counts.favorites
                    HomeModel.shared.resetCache()
                    await LibraryModel.shared.load()
                } catch {
                    message = error.localizedDescription
                }
            }
        }
    }

    private func confirm(_ target: String?) async {
        guard let target else { return }
        if target == "progress" {
            let counts = await CinemaAPI.shared.clearProgress()
            progress = counts.progress
            favorites = counts.favorites
            HomeModel.shared.resetCache()
            message = "تم مسح سجل المشاهدة"
        } else {
            let counts = await CinemaAPI.shared.clearFavorites()
            progress = counts.progress
            favorites = counts.favorites
            LibraryModel.shared.favorites = []
            HomeModel.shared.favorites = []
            message = "تم مسح المفضلة"
        }
    }

    private var downloadsLabel: String {
        let jobs = DownloadManager.shared.jobs
        guard !jobs.isEmpty else { return "لا توجد تنزيلات" }
        let total = jobs.reduce(Int64(0)) { $0 + $1.total }
        return String(format: "%d ملفًا · %.0f MB", jobs.count, Double(total) / 1_048_576)
    }

    private var storageSize: String {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        let mb = Double(size) / 1_048_576
        return mb < 1 ? "أقل من 1 MB" : String(format: "%.1f MB", mb)
    }

    private func box(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 24, weight: .heavy))
                .foregroundStyle(CinemaTheme.accent)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(CinemaTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func action(
        _ title: String,
        _ subtitle: String,
        destructive: Bool,
        run: @escaping () async -> Void
    ) -> some View {
        Button {
            Haptics.tap()
            Task { await run() }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(destructive ? CinemaTheme.favourite : .white)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.muted)
                }
                Spacer()
                Image(systemName: "chevron.left")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CinemaTheme.muted.opacity(0.6))
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Nuvio provider repositories, the second half of the source engine: paste a
/// repository URL, then switch individual providers on or off.
struct NuvioSettings: View {
    @State private var repos: [NuvioRepositoryRow] = []
    @State private var input = ""
    @State private var busy = false
    @State private var loading = true
    @State private var message: String?
    @AppStorage("cinemax.nuvio.proxy") private var proxy = ""
    @AppStorage("cinemax.nuvio.proxyHosts") private var proxyHosts = "showbox,febbox,pstream"
    @AppStorage("cinemax.nuvio.showboxCookie") private var showboxCookie = ""
    @State private var expanded: Set<String> = []
    @State private var providerQuery = ""

    /// Narrows the providers of every repository by name.
    private func filteredProviders(_ repo: NuvioRepositoryRow) -> [NuvioProviderRow] {
        let text = providerQuery.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return repo.providers }
        return repo.providers.filter { $0.name.searchContains(text) }
    }

    private let sample = "https://raw.githubusercontent.com/tapframe/nuvio-providers/refs/heads/main"

    /// Adds the two free provider repositories the app offers, and skips whatever
    /// is already installed so a second tap changes nothing.
    private func installFreeRepositories() async {
        guard !busy else { return }
        busy = true
        var added = 0
        let known = Set(repos.map(\.url))
        for source in CuratedSources.repositories where !known.contains(source.url) {
            if (try? await CinemaAPI.shared.addNuvioRepository(source.url)) != nil {
                added += 1
            }
        }
        repos = await CinemaAPI.shared.nuvioRepositories()
        busy = false
        message = added > 0
            ? "أُضيف \(added) مستودعًا مجانيًا"
            : "المستودعان مثبتان بالفعل"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("أضف مستودع مزوّدين")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 8) {
                        TextField("https://…", text: $input)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                            .keyboardType(.URL)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button(busy ? "…" : "أضف") {
                            Task { await add() }
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                        .disabled(busy || input.trimmingCharacters(in: .whitespaces).isEmpty)
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(CinemaTheme.elevated.opacity(0.7), in: Capsule())

                    Button("استخدم مستودع tapframe الجاهز") {
                        Haptics.select()
                        input = sample
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CinemaTheme.accent)
                    .buttonStyle(.plain)

                    Button("أضف المستودعين المجانيين") {
                        Haptics.select()
                        Task { await installFreeRepositories() }
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(CinemaTheme.accent)
                    .buttonStyle(.plain)

                    if let message {
                        Text(message)
                            .font(.system(size: 11))
                            .foregroundStyle(message.contains("تعذّر") ? CinemaTheme.favourite : CinemaTheme.accent)
                    }
                }
                .padding(14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 10) {
                    Text("بروكسي وكوكي المزوّدين")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)

                    TextField("https://proxy.example.workers.dev/?destination=", text: $proxy)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(CinemaTheme.elevated.opacity(0.7), in: Capsule())

                    TextField("النطاقات التي يمرّ بها البروكسي", text: $proxyHosts)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(CinemaTheme.elevated.opacity(0.7), in: Capsule())

                    SecureField("كوكي FebBox (ui) — اختياري", text: $showboxCookie)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(CinemaTheme.elevated.opacity(0.7), in: Capsule())

                    Text("بعض مزوّدي ShowBox لا يعملون إلا عبر بروكسي ينتهي بـ?destination=، وبعضهم يحتاج كوكي حسابك ليعطي جودة 4K وحصة أكبر. القيم تُحفظ على جهازك وتُضاف لطلبات السكربتات فقط.")
                        .font(.system(size: 10))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(3)
                }
                .padding(14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if loading {
                    ProgressView().tint(CinemaTheme.accent).padding(.vertical, 20)
                } else if repos.isEmpty {
                    Text("لا مستودع بعد. التطبيق يقرأ سكربتات المزوّدين من مستودع Nuvio ويشغّلها في صندوق معزول بلا وصول للملفات أو الشبكة إلا عبر https.")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(4)
                } else {
                    if !repos.isEmpty {
                        HStack {
                            Button(expanded.count == repos.count ? "طيّ الكل" : "توسيع الكل") {
                                Haptics.select()
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    expanded = expanded.count == repos.count
                                        ? []
                                        : Set(repos.map(\.url))
                                }
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .buttonStyle(.plain)
                            Spacer()
                        }
                    }
                    if !repos.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                            TextField("ابحث بين المزوّدين", text: $providerQuery)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .foregroundStyle(.white)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(CinemaTheme.surface, in: Capsule())
                    }
                    ForEach(repos) { repo in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Button {
                                    Haptics.select()
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        if expanded.contains(repo.url) {
                                            expanded.remove(repo.url)
                                        } else {
                                            expanded.insert(repo.url)
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: expanded.contains(repo.url) ? "chevron.up" : "chevron.left")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(CinemaTheme.muted)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(repo.name)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(.white)
                                            Text(
                                                "\(repo.enabledCount) من \(repo.providers.count) مفعّل" +
                                                (repo.version.isEmpty ? "" : " · \(repo.version)")
                                            )
                                            .font(.system(size: 10))
                                            .foregroundStyle(CinemaTheme.muted)
                                            Text(RepositoryHistory.label(repo.url))
                                                .font(.system(size: 9))
                                                .foregroundStyle(CinemaTheme.muted.opacity(0.8))
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                Spacer()
                                ShareLink(item: repo.url) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.accent)
                                        .frame(width: 32, height: 32)
                                        .background(CinemaTheme.elevated, in: Circle())
                                }
                                Button {
                                    Haptics.tap()
                                    Task { await remove(repo) }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.favourite)
                                        .frame(width: 32, height: 32)
                                        .background(CinemaTheme.elevated, in: Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            if expanded.contains(repo.url) {
                                ForEach(filteredProviders(repo)) { provider in
                                    Toggle(isOn: Binding(
                                        get: { provider.enabled },
                                        set: { value in Task { await toggle(provider, value) } }
                                    )) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(provider.name)
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundStyle(.white)
                                            HStack(spacing: 6) {
                                                Text(provider.types.joined(separator: " · "))
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(CinemaTheme.muted)
                                                if provider.disabledOnIos == true {
                                                    Text("لا يدعم iOS")
                                                        .font(.system(size: 9, weight: .semibold))
                                                        .foregroundStyle(CinemaTheme.favourite)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(CinemaTheme.favourite.opacity(0.14), in: Capsule())
                                                }
                                                if provider.hasSettings == true {
                                                    Text("إعدادات داخلية")
                                                        .font(.system(size: 9, weight: .semibold))
                                                        .foregroundStyle(CinemaTheme.accent)
                                                        .padding(.horizontal, 6)
                                                        .padding(.vertical, 2)
                                                        .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
                                                }
                                            }
                                        }
                                    }
                                    .tint(CinemaTheme.accent)
                                }
                            } else if !repo.providers.isEmpty {
                                Text("مطويّ — اضغط اسم المستودع لعرض مزوّديه")
                                    .font(.system(size: 10))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                        }
                        .padding(14)
                        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }

                Text("مزوّدو Nuvio يحتاجون مفتاح TMDB، وكل مزوّد مفعّل يزيد عدد المصادر عند فتح أي عنوان.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("مزوّدو Nuvio")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func load() async {
        repos = await CinemaAPI.shared.nuvioRepositories()
        loading = false
    }

    private func add() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        busy = true
        message = nil
        do {
            repos = try await CinemaAPI.shared.addNuvioRepository(text)
            input = ""
            message = "أُضيف المستودع وفُعّلت مزوّداته"
        } catch {
            message = "تعذّر: \(error.localizedDescription)"
        }
        busy = false
    }

    private func remove(_ repo: NuvioRepositoryRow) async {
        repos = await CinemaAPI.shared.removeNuvioRepository(repo.url)
        message = "أُزيل \(repo.name)"
    }

    private func toggle(_ provider: NuvioProviderRow, _ enabled: Bool) async {
        Haptics.select()
        repos = await CinemaAPI.shared.setNuvioProvider(provider.key, enabled: enabled)
    }
}

/// The portable form of a setup: the Stremio manifests and the Nuvio
/// repositories, in one JSON file that can be shared or kept.
struct SourcesExport: Codable {
    let version: Int
    let exportedAt: String
    let stremio: [String]
    let nuvio: [String]
}

/// Moving a setup between devices: the Stremio manifests and the Nuvio
/// repositories as plain links, to copy, share or paste back in.
struct SharingSettings: View {
    @State private var addons: [InstalledAddonRow] = []
    @State private var repos: [NuvioRepositoryRow] = []
    @State private var importText = ""
    @State private var working = false
    @State private var message: String?
    @State private var loading = true
    @State private var shareFile: ShareFile?
    @State private var importingFile = false

    private var stremioLinks: String {
        addons.map(\.url).joined(separator: "\n")
    }

    private var nuvioLinks: String {
        repos.map(\.url).joined(separator: "\n")
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                section(
                    title: "روابط Stremio (\(addons.count))",
                    detail: "كل رابط manifest لإضافة مثبتة، سطر لكل إضافة",
                    links: stremioLinks,
                    rows: addons.map { (name: $0.name, url: $0.url) }
                )

                section(
                    title: "مستودعات Nuvio (\(repos.count))",
                    detail: "روابط المستودعات المضافة، سطر لكل مستودع",
                    links: nuvioLinks,
                    rows: repos.map { (name: $0.name, url: $0.url) }
                )

                VStack(alignment: .leading, spacing: 10) {
                    Text("ملف JSON")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    HStack(spacing: 10) {
                        Button {
                            Task { await exportJSON() }
                        } label: {
                            Label("تصدير ملف", systemImage: "square.and.arrow.up")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(CinemaTheme.accent, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(working)

                        Button {
                            Haptics.tap()
                            importingFile = true
                        } label: {
                            Label("استيراد ملف", systemImage: "square.and.arrow.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(CinemaTheme.elevated, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(working)
                        Spacer()
                    }
                    Text("ملف واحد يحمل كل روابط الإضافات ومستودعات Nuvio — للنقل بين الأجهزة أو المشاركة أو الحفظ.")
                        .font(.system(size: 10))
                        .foregroundStyle(CinemaTheme.muted)
                        .lineSpacing(3)
                }
                .padding(14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 8) {
                    Text("استيراد روابط Stremio")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                    TextField("الصق رابطًا أو أكثر، كل رابط في سطر", text: $importText, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .lineLimit(3...6)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(12)
                        .background(CinemaTheme.elevated.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button {
                        Task { await importAddons() }
                    } label: {
                        Text(working ? "جارٍ التثبيت…" : "ثبّت الروابط")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(CinemaTheme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(working || importText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let message {
                        Text(message)
                            .font(.system(size: 11))
                            .foregroundStyle(message.contains("تعذّر") ? CinemaTheme.favourite : CinemaTheme.accent)
                    }
                }
                .padding(14)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Text("المشاركة تفتح ورقة iOS، ومنها النسخ أو الإرسال أو الحفظ في الملفات. من يملك الروابط يستطيع تثبيت نفس الإضافات في Stremio أو إضافتها هنا.")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(4)
            }
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("تصدير ومشاركة")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .sheet(item: $shareFile) { file in
            ShareSheet(items: [file.url])
        }
        .fileImporter(isPresented: $importingFile, allowedContentTypes: [.json]) { result in
            importJSON(result)
        }
    }

    /// Writes both lists into one JSON file and offers it to the share sheet.
    private func exportJSON() async {
        addons = await CinemaAPI.shared.installedAddons()
        repos = await CinemaAPI.shared.nuvioRepositories()
        let payload = SourcesExport(
            version: 1,
            exportedAt: ISO8601DateFormatter().string(from: Date()),
            stremio: addons.map(\.url),
            nuvio: repos.map(\.url)
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload) else {
            message = "تعذّر تكوين الملف"
            return
        }
        let name = "CINEMAX-sources-\(Int(Date().timeIntervalSince1970)).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            shareFile = ShareFile(url: url)
            message = "ملف المصادر جاهز للمشاركة أو الحفظ"
        } catch {
            message = "تعذّر إنشاء الملف"
        }
    }

    /// Accepts the app's own file, a plain array of links, or pasted text.
    private func importJSON(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            message = "تعذّر فتح الملف"
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            message = "الملف غير مقروء"
            return
        }
        var addonLinks: [String] = []
        var repoSources: [String] = []
        if let decoded = try? JSONDecoder().decode(SourcesExport.self, from: data) {
            addonLinks = decoded.stremio
            repoSources = decoded.nuvio
        } else if let simple = try? JSONDecoder().decode([String].self, from: data) {
            addonLinks = simple
        } else if let text = String(data: data, encoding: .utf8) {
            addonLinks = text
                .split(whereSeparator: { $0 == "\n" || $0 == "," || $0 == " " })
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { $0.hasPrefix("http") }
        }
        guard !addonLinks.isEmpty || !repoSources.isEmpty else {
            message = "لا روابط في الملف"
            return
        }
        Task { await apply(addons: addonLinks, repositories: repoSources) }
    }

    private func apply(addons links: [String], repositories: [String]) async {
        working = true
        var installed = 0
        var failed = 0
        var addedRepos = 0
        for link in Set(links) {
            do {
                _ = try await CinemaAPI.shared.installAddon(link)
                installed += 1
            } catch {
                failed += 1
            }
        }
        for repo in Set(repositories) {
            do {
                _ = try await CinemaAPI.shared.addNuvioRepository(repo)
                addedRepos += 1
            } catch {
                failed += 1
            }
        }
        HomeModel.shared.resetCache()
        self.addons = await CinemaAPI.shared.installedAddons()
        self.repos = await CinemaAPI.shared.nuvioRepositories()
        working = false
        var summary = "ثُبّت \(installed) إضافة و\(addedRepos) مستودعًا"
        if failed > 0 { summary += " · تعذّر \(failed)" }
        message = summary
    }

    private func section(
        title: String,
        detail: String,
        links: String,
        rows: [(name: String, url: String)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CinemaTheme.muted)
            Text(detail)
                .font(.system(size: 10))
                .foregroundStyle(CinemaTheme.muted.opacity(0.8))

            HStack(spacing: 10) {
                Button {
                    Haptics.tap()
                    UIPasteboard.general.string = links
                    message = "نُسخت \(rows.count) روابط"
                } label: {
                    Label("نسخ الكل", systemImage: "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(CinemaTheme.elevated, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(rows.isEmpty)

                if !links.isEmpty {
                    ShareLink(item: links) {
                        Label("مشاركة الكل", systemImage: "square.and.arrow.up")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
                    }
                }
                Spacer()
            }

            if rows.isEmpty {
                Text("لا شيء بعد.")
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text(row.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    Haptics.tap()
                                    UIPasteboard.general.string = row.url
                                    message = "نُسخ رابط \(row.name)"
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.muted)
                                        .frame(width: 30, height: 30)
                                        .background(CinemaTheme.elevated, in: Circle())
                                }
                                .buttonStyle(.plain)
                                ShareLink(item: row.url) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.accent)
                                        .frame(width: 30, height: 30)
                                        .background(CinemaTheme.accent.opacity(0.14), in: Circle())
                                }
                            }
                            Text(row.url)
                                .font(.system(size: 10))
                                .foregroundStyle(CinemaTheme.muted)
                                .lineLimit(2)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 9)
                        if index < rows.count - 1 {
                            Divider().overlay(CinemaTheme.hairline)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private func load() async {
        addons = await CinemaAPI.shared.installedAddons()
        repos = await CinemaAPI.shared.nuvioRepositories()
        loading = false
    }

    private func importAddons() async {
        let links = importText
            .split(whereSeparator: { $0 == "\n" || $0 == " " || $0 == "," })
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("http") }
        guard !links.isEmpty else {
            message = "لا روابط صالحة في النص"
            return
        }
        working = true
        var installed = 0
        var failed = 0
        for link in Set(links) {
            do {
                _ = try await CinemaAPI.shared.installAddon(link)
                installed += 1
            } catch {
                failed += 1
            }
        }
        HomeModel.shared.resetCache()
        addons = await CinemaAPI.shared.installedAddons()
        importText = ""
        working = false
        message = failed == 0 ? "ثُبّت \(installed) إضافة" : "ثُبّت \(installed) وتعذّر \(failed)"
    }
}

struct TmdbSettings: View {
    @State private var key = ""
    @State private var saved = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Text("TMDB هو الكتالوج المجاني الوحيد الذي يعطي عنوانًا ووصفًا عربيًا وتقييمًا حقيقيًا. بعد حفظ المفتاح تظهر أربعة صفوف فوق صفوف إضافاتك: الأكثر تداولًا، أفلام شائعة، مسلسلات شائعة، وأعلى تقييمًا.")
                    .font(.system(size: 13))
                    .foregroundStyle(CinemaTheme.muted)
                    .lineSpacing(5)

                HStack(spacing: 8) {
                    TextField("مفتاح TMDB", text: $key)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(CinemaTheme.elevated, in: Capsule())
                    Button("حفظ") {
                        CinemaAPI.shared.saveTmdbKey(key.trimmingCharacters(in: .whitespacesAndNewlines))
                        HomeModel.shared.resetCache()
                        saved = true
                        Haptics.tap()
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(CinemaTheme.accent, in: Capsule())
                }

                if saved {
                    Text("تم الحفظ — حدّث الرئيسية بالسحب لرؤية الصفوف.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.accent)
                }

                Link(destination: URL(string: "https://www.themoviedb.org/settings/api")!) {
                    Text("كيف أحصل على مفتاح مجاني؟")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(20)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle("TMDB")
        .navigationBarTitleDisplayMode(.inline)
        .task { key = CinemaAPI.shared.tmdbKey }
    }
}


// MARK: - Preferences shared by the screens

/// The small preferences the interface keeps in UserDefaults, so the settings
/// screens and the views that use them agree without extra plumbing.
enum CinemaxPrefs {
    private static let posterWidthKey = "cinemax.posterWidth"
    private static let historyKey = "cinemax.search.history"
    private static let lastRefreshKey = "cinemax.lastRefresh"

    /// The width of a poster in grids, driven by the library density setting.
    static var posterMinWidth: CGFloat {
        let stored = UserDefaults.standard.integer(forKey: posterWidthKey)
        return stored == 0 ? 112 : CGFloat(stored)
    }

    static func setPosterWidth(_ value: Int) {
        UserDefaults.standard.set(value, forKey: posterWidthKey)
    }

    static var defaultSpeed: Double {
        let stored = UserDefaults.standard.double(forKey: "cinemax.defaultSpeed")
        return stored == 0 ? 1 : stored
    }

    static var notifications: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.notifications") as? Bool) ?? true
    }

    /// How far the player's skip buttons jump, picked in settings.
    static var seekSeconds: Int {
        let stored = UserDefaults.standard.integer(forKey: "cinemax.seekSeconds")
        return stored == 0 ? 10 : stored
    }

    /// Hides the player's controls a few seconds after the picture is tapped awake.
    static var autoHideControls: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.autoHideControls") as? Bool) ?? true
    }

    /// Continues a title where it stopped; turning it off always starts at zero.
    static var autoResume: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.autoResume") as? Bool) ?? true
    }

    /// Lets the home hero slide onward by itself.
    static var heroAutoRotate: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.heroAuto") as? Bool) ?? true
    }

    /// Puts the fastest source on top instead of the highest quality.
    static var speedFirst: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.speedFirst") as? Bool) ?? false
    }

    /// The quality tier the viewer wants first: "auto", "4K", "1080p" or "720p".
    static var preferredQuality: String {
        UserDefaults.standard.string(forKey: "cinemax.prefQuality") ?? "auto"
    }

    /// True when an adaptive link's rendition is picked before playback opens.
    /// Off by default: that pick is a network request of several seconds before
    /// any picture, and both players adapt a master playlist by themselves.
    static var hlsRendition: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.hlsRendition") as? Bool) ?? false
    }

    /// The engine a link opens with. The default is automatic: the system player
    /// takes what it reads natively (HLS, MP4), which gives the picture its own
    /// correct shape in both orientations and brings Picture in Picture, and a
    /// container only libmpv understands (MKV, HEVC, AV1) stays with libmpv.
    static var playerEngine: String {
        UserDefaults.standard.string(forKey: "cinemax.playerEngine") ?? "auto"
    }

    /// The engine one link should open with. An adaptive or progressive stream is
    /// what the system player reads natively, and that is what brings Picture in
    /// Picture and AirPlay; a container only libmpv understands stays with it.
    static func engine(for urlString: String) -> String {
        let chosen = playerEngine
        guard chosen == "auto" else { return chosen }
        return systemReadable(urlString) ? "system" : "mpv"
    }

    /// True when the system player reads this link natively: an adaptive HLS
    /// playlist, or an MP4/MOV file. It is the same test the automatic engine
    /// uses, shown on its own so the player can offer Picture in Picture.
    static func systemReadable(_ urlString: String) -> Bool {
        let lowered = urlString.lowercased()
        if lowered.contains(".m3u8") || lowered.contains("format=m3u8") { return true }
        let path = lowered.split(separator: "?").first.map(String.init) ?? lowered
        for suffix in [".mp4", ".m4v", ".mov"] where path.hasSuffix(suffix) { return true }
        return false
    }

    /// How many transfers may run at once; the rest wait their turn.
    static var downloadLimit: Int {
        let stored = UserDefaults.standard.integer(forKey: "cinemax.downloadLimit")
        return stored == 0 ? 2 : max(1, min(4, stored))
    }

    static func setDownloadLimit(_ value: Int) {
        UserDefaults.standard.set(max(1, min(4, value)), forKey: "cinemax.downloadLimit")
    }

    /// Lets the player turn the window to landscape while it is open.
    static var allowRotation: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.allowRotation") as? Bool) ?? true
    }

    /// The system's reduce-motion switch, mirrored in the app's own settings.
    /// The system switch wins on its own: a viewer who turned motion off there
    /// must not have to find the app's row as well, and until now the app kept
    /// animating over a setting it never read.
    static var reduceMotion: Bool {
        UIAccessibility.isReduceMotionEnabled
            || ((UserDefaults.standard.object(forKey: "cinemax.reduceMotion") as? Bool) ?? false)
    }

    /// Refetches the catalogues on every visit instead of once a minute.
    static var autoRefresh: Bool {
        (UserDefaults.standard.object(forKey: "cinemax.autoRefresh") as? Bool) ?? true
    }

    static var searchHistory: [String] {
        UserDefaults.standard.stringArray(forKey: historyKey) ?? []
    }

    static func rememberSearch(_ query: String) {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { return }
        var items = searchHistory.filter { $0.caseInsensitiveCompare(text) != .orderedSame }
        items.insert(text, at: 0)
        UserDefaults.standard.set(Array(items.prefix(10)), forKey: historyKey)
    }

    static func clearSearchHistory() {
        UserDefaults.standard.removeObject(forKey: historyKey)
    }

    /// Drops one remembered search, from the chip's own menu.
    static func removeSearch(_ query: String) {
        let items = searchHistory.filter { $0.caseInsensitiveCompare(query) != .orderedSame }
        UserDefaults.standard.set(items, forKey: historyKey)
    }

    static var lastRefresh: Date? {
        UserDefaults.standard.object(forKey: lastRefreshKey) as? Date
    }

    static func markRefreshed() {
        UserDefaults.standard.set(Date(), forKey: lastRefreshKey)
    }

    static var lastRefreshLabel: String {
        guard let date = lastRefresh else { return "لم يُحدَّث بعد" }
        let minutes = Int(Date().timeIntervalSince(date) / 60)
        if minutes < 1 { return "حُدّث الآن" }
        if minutes < 60 { return "حُدّث قبل \(minutes) د" }
        let hours = minutes / 60
        return hours < 24 ? "حُدّث قبل \(hours) س" : "حُدّث أمس"
    }

    /// A readable snapshot of the interface preferences, for the copy action.
    @MainActor
    static func exportSettings() -> String {
        let defaults = UserDefaults.standard
        let keys = [
            "cinemax.accent", "cinemax.oled", "cinemax.reduceMotion", "cinemax.haptics",
            "cinemax.autoplayNext", "cinemax.design", "cinemax.defaultSpeed",
            "cinemax.notifications", "cinemax.seekSeconds", "cinemax.autoHideControls",
            "cinemax.autoResume", "cinemax.heroAuto", "cinemax.skipIntro",
            "cinemax.prefQuality", "cinemax.playerEngine", "cinemax.hwdec",
            "cinemax.mpvFast", "cinemax.cacheMB", "cinemax.allowRotation",
            "cinemax.subCp1256", "cinemax.librarySort", "cinemax.searchKind",
            "cinemax.showContinue", "cinemax.maxShelves",
            posterWidthKey
        ]
        let lines = keys.map { key in
            "\(key) = \(defaults.object(forKey: key).map { "\($0)" } ?? "—")"
        }
        return (["CINEMAX \(CinemaAPI.shared.versionLabel)"] + lines).joined(separator: "\n")
    }

    static func resetAll() {
        // Every key the interface owns is cleared by its prefix: the hand-written
        // list kept leaving the newest settings behind — the subtitle colour, the
        // per-title speed, the pinned sources and the filter each title keeps.
        // The two keys that are not settings stay: the films on the device and
        // the marker that the free set was already cleaned.
        let keep: Set<String> = ["cinemax.downloads.v1", "cinemax.free.v1"]
        for key in UserDefaults.standard.dictionaryRepresentation().keys
        where key.hasPrefix("cinemax.") && !keep.contains(key) {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}


/// A whole shelf as a grid, opened from the "المزيد" action on a row. When the
/// addon accepts `skip` and `genre`, the grid keeps walking the rest of the
/// catalogue instead of stopping at the first page.
struct ShelfGridScreen: View {
    let shelf: Shelf
    /// A catalogue opened from an addon's own page knows its type up front.
    var catalogType: String? = nil
    let onOpen: (CinemaItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var items: [CinemaItem] = []
    @State private var genres: [String] = []
    @State private var genre: String?
    /// The year the viewer picked, or nothing for every year on screen.
    @State private var year: Int?
    /// The order the grid is read in, kept between launches.
    @AppStorage("cinemax.shelfSort") private var sort = "new"
    @State private var loadingMore = false
    @State private var exhausted = false
    /// The skip the next page is asked at, counted the way the addon counts it.
    @State private var nextSkip = 0
    /// Why the last page failed, shown with a retry instead of ending the list.
    @State private var pageError: String?
    /// Whether the page that failed was a fresh start, so the retry repeats it.
    @State private var pageErrorFromStart = false
    @State private var listItem: CinemaItem?

    private var addonId: String {
        String(shelf.id.split(separator: ":", maxSplits: 1).first ?? "")
    }

    private var catalogId: String {
        let parts = shelf.id.split(separator: ":", maxSplits: 1)
        return parts.count > 1 ? String(parts[1]) : shelf.id
    }

    private var type: String {
        catalogType ?? shelf.items.first?.type ?? "movie"
    }

    private var visible: [CinemaItem] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return items.filter { item in
            (text.isEmpty || item.name.searchContains(text))
                && (activeYear == nil || Self.year(of: item) == activeYear)
        }
    }

    /// The years the rows on screen state, newest first. A row with no date on it
    /// is left out rather than guessed at.
    private var years: [Int] {
        Set(items.compactMap(Self.year(of:))).sorted(by: >).prefix(8).map { $0 }
    }

    /// The year in force. A year no row states any more — the genre changed, or a
    /// refresh brought a different page — is dropped instead of emptying the grid.
    private var activeYear: Int? {
        guard let year, years.contains(year) else { return nil }
        return year
    }

    /// The year one catalogue row states: "2019", "2019–2021" and "2019-05-01"
    /// all answer 2019, and a row that states nothing answers nothing.
    private static func year(of item: CinemaItem) -> Int? {
        guard let info = item.releaseInfo, let value = Int(info.prefix(4)) else { return nil }
        return (1900...2100).contains(value) ? value : nil
    }

    private let sorts: [(id: String, title: String)] = [
        ("new", "الأحدث"), ("rating", "الأعلى تقييمًا"), ("az", "أبجدي")
    ]

    /// What the viewer asked to see first, from the rows on screen.
    private var sorted: [CinemaItem] {
        switch sort {
        case "rating":
            return visible.sorted { ratingValue($0) > ratingValue($1) }
        case "az":
            return visible.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        default:
            return visible.sorted { (Self.year(of: $0) ?? 0) > (Self.year(of: $1) ?? 0) }
        }
    }

    private func ratingValue(_ item: CinemaItem) -> Double {
        Double(item.rating?.replacingOccurrences(of: ",", with: ".") ?? "") ?? 0
    }

    private func sortChip(_ title: String, _ id: String) -> some View {
        Button {
            Haptics.select()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { sort = id }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(sort == id ? .black : .white)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background {
                    Capsule().fill(sort == id ? CinemaTheme.accent : Color.white.opacity(0.08))
                }
        }
        .buttonStyle(.plain)
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: CinemaxPrefs.posterMinWidth), spacing: 12)]
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                        TextField("ابحث داخل هذه القائمة", text: $query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                        Text("\(visible.count)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(CinemaTheme.surface, in: Capsule())
                    .padding(.horizontal, 20)

                    if !genres.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                genreChip("الكل", nil)
                                ForEach(genres, id: \.self) { value in
                                    genreChip(value, value)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }

                    // The years the rows on screen carry, so a shelf is browsed by
                    // year from what already arrived instead of asking for a page.
                    if !years.isEmpty {
                        yearRow
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(sorts, id: \.id) { option in
                                sortChip(option.title, option.id)
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                        ForEach(sorted) { item in
                            PosterCard(
                                item: item,
                                width: CinemaxPrefs.posterMinWidth,
                                saved: HomeModel.shared.favorites.contains(item.id),
                                onOpen: { onOpen(item) }
                            )
                            .contextMenu {
                                Button {
                                    Haptics.tap()
                                    listItem = item
                                } label: {
                                    Label("أضف إلى قائمة", systemImage: "text.badge.plus")
                                }
                                Button {
                                    Haptics.tap()
                                    HomeModel.shared.toggle(item)
                                } label: {
                                    Label(
                                        HomeModel.shared.favorites.contains(item.id)
                                            ? "إزالة من المحفوظة"
                                            : "أضف إلى المحفوظة",
                                        systemImage: "heart"
                                    )
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)

                    if let message = pageError, !loadingMore {
                        VStack(spacing: 10) {
                            Text(message)
                                .font(.system(size: 12))
                                .foregroundStyle(CinemaTheme.muted)
                                .multilineTextAlignment(.center)
                            Button {
                                Haptics.select()
                                Task { await loadPage(reset: pageErrorFromStart) }
                            } label: {
                                Text("أعد المحاولة")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(CinemaTheme.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 20)
                    }

                    if !exhausted {
                        Button {
                            Haptics.select()
                            Task { await loadPage(reset: false) }
                        } label: {
                            HStack(spacing: 8) {
                                if loadingMore {
                                    ProgressView().tint(CinemaTheme.accent)
                                }
                                Text(loadingMore ? "جارٍ التحميل…" : "تحميل المزيد")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(CinemaTheme.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(loadingMore)
                        .padding(.horizontal, 20)
                        .padding(.top, 5)
                    }

                    Spacer(minLength: 40)
                }
                .padding(.top, 10)
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .navigationTitle(shelf.title)
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await loadPage(reset: true) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("تم") { dismiss() }
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .task {
                items = shelf.items
                await loadPage(reset: true)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $listItem) { ListsPickerSheet(item: $0) }
    }

    /// The years the rows on screen carry, so a shelf can be browsed by year the
    /// way it is browsed by genre, from what already arrived rather than asking
    /// the addon for another page.
    private var yearRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                yearChip("كل السنوات", nil)
                ForEach(years, id: \.self) { value in
                    yearChip(String(value), value)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func yearChip(_ title: String, _ value: Int?) -> some View {
        Button {
            Haptics.select()
            year = value
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(activeYear == value ? .black : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background {
                    Capsule().fill(activeYear == value ? CinemaTheme.accent : Color.white.opacity(0.08))
                }
        }
        .buttonStyle(.plain)
    }

    private func genreChip(_ title: String, _ value: String?) -> some View {
        Button {
            Haptics.select()
            genre = value
            Task { await loadPage(reset: true) }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(genre == value ? .black : .white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background {
                    Capsule().fill(genre == value ? CinemaTheme.accent : Color.white.opacity(0.08))
                }
        }
        .buttonStyle(.plain)
    }

    private func loadPage(reset: Bool) async {
        if !reset && (loadingMore || exhausted) { return }
        loadingMore = true
        if reset { pageError = nil }
        do {
            let page = try await CinemaAPI.shared.catalogPage(
                addonId: addonId,
                catalogId: catalogId,
                type: type,
                skip: reset ? 0 : nextSkip,
                genre: genre
            )
            pageError = nil
            // The genres are declared by the addon, not by the page, so they are read
            // once: a later page must not empty the chips under the viewer's finger.
            if reset { genres = page.genres ?? [] }
            if reset {
                // A genre the viewer picked must show only what that genre has; the
                // unfiltered shelf is the fallback for the plain first page only.
                items = page.items.isEmpty && genre == nil ? shelf.items : page.items
                exhausted = !page.hasMore
            } else {
                let known = Set(items.map(\.id))
                let added = page.items.filter { !known.contains($0.id) }
                items.append(contentsOf: added)
                // An addon that ignores `skip` repeats the page it just gave; asking
                // again would walk the same rows forever.
                exhausted = !page.hasMore || added.isEmpty
            }
            // The addon counts its offset by everything it returned, so this stays
            // right even when the page held rows already on screen.
            nextSkip = page.nextSkip ?? (reset ? page.items.count : nextSkip + page.items.count)
        } catch {
            // A page that failed is not the end of the catalogue: say what happened
            // and let the viewer ask again, the same way they asked the first time.
            pageError = error.localizedDescription
            pageErrorFromStart = reset
        }
        loadingMore = false
    }
}


// MARK: - Genre

/// Everything the installed catalogues carry in one genre. A genre pill on a
/// title's page used to be a label with nothing behind it; it now opens this,
/// and each catalogue that declares the genre is asked for its first page in
/// parallel, so the grid is the whole set and not one addon's slice of it.
struct CinemaGenreScreen: View {
    let genre: String
    let type: String

    @Environment(\.dismiss) private var dismiss
    @State private var items: [CinemaItem] = []
    @State private var loading = true
    @State private var failure: String?
    /// The catalogues answering this genre, each with the `skip` its next page is
    /// asked at, so the grid walks past the first sixty titles of every source.
    @State private var picks: [(addon: String, catalog: String, skip: Int)] = []
    @State private var loadingMore = false
    /// True once every catalogue has handed back its last page.
    @State private var exhausted = false
    @State private var query = ""
    @State private var detailItem: CinemaItem?
    /// The order the grid is read in, kept between openings.
    @AppStorage("cinemax.genreSort") private var sort = "new"

    private let sorts: [(id: String, title: String)] = [
        ("new", "الأحدث"), ("rating", "الأعلى تقييمًا"), ("az", "أبجدي")
    ]

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: CinemaxPrefs.posterMinWidth), spacing: 12)]
    }

    private var title: String {
        type == "series" ? "مسلسلات \(genre)" : "أفلام \(genre)"
    }

    private var visible: [CinemaItem] {
        let text = query.trimmingCharacters(in: .whitespaces)
        let matched = text.isEmpty ? items : items.filter { $0.name.searchContains(text) }
        switch sort {
        case "rating":
            return matched.sorted { ratingValue($0) > ratingValue($1) }
        case "az":
            return matched.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        default:
            return matched.sorted { ($0.releaseInfo ?? "") > ($1.releaseInfo ?? "") }
        }
    }

    private func ratingValue(_ item: CinemaItem) -> Double {
        Double(item.rating?.replacingOccurrences(of: ",", with: ".") ?? "") ?? 0
    }

    /// Keeps or drops a title from the poster's own long press.
    private func toggleSaved(_ item: CinemaItem) {
        Haptics.tap()
        _ = CinemaAPI.shared.toggleFavorite(item)
        Task {
            await HomeModel.shared.load()
            // The saved list is a screen of its own; it would show the old set
            // until the app was relaunched.
            await LibraryModel.shared.load()
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(.white)
                        if !items.isEmpty {
                            Text("\(items.count) عنوانًا من كل كتالوج يقدّم هذا النوع")
                                .font(.system(size: 12))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                        TextField("ابحث في هذا النوع", text: $query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14))
                            .foregroundStyle(.white)
                            .autocorrectionDisabled()
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(CinemaTheme.elevated.opacity(0.8), in: Capsule())
                    .overlay(Capsule().strokeBorder(CinemaTheme.hairline, lineWidth: 1))
                    .padding(.horizontal, 20)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(sorts, id: \.id) { option in
                                Button {
                                    Haptics.select()
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                        sort = option.id
                                    }
                                } label: {
                                    Text(option.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(sort == option.id ? .black : .white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background {
                                            Capsule().fill(
                                                sort == option.id
                                                    ? CinemaTheme.accent
                                                    : Color.white.opacity(0.08)
                                            )
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    if loading && items.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().tint(CinemaTheme.accent)
                            Text("جارٍ الجلب من الكتالوجات…")
                                .font(.system(size: 12))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    }

                    if let failure, !loading {
                        VStack(spacing: 10) {
                            Text(failure)
                                .font(.system(size: 13))
                                .foregroundStyle(CinemaTheme.muted)
                                .multilineTextAlignment(.center)
                            Button {
                                Haptics.select()
                                Task { await load() }
                            } label: {
                                Text("أعد المحاولة")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(CinemaTheme.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 30)
                        .padding(.top, 40)
                    }

                    if !visible.isEmpty {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                            ForEach(visible) { entry in
                                PosterCard(
                                    item: entry,
                                    width: CinemaxPrefs.posterMinWidth,
                                    saved: HomeModel.shared.favorites.contains(entry.id),
                                    onLongClick: { toggleSaved(entry) },
                                    onOpen: { detailItem = entry }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    // A genre holds far more than the first page of each source,
                    // so the grid keeps walking the catalogues while they answer.
                    if !items.isEmpty {
                        if exhausted {
                            Text("هذا كل ما تقدّمه كتالوجاتك في هذا النوع")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.tertiary)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 6)
                        } else {
                            Button {
                                Haptics.tap()
                                Task { await readMore() }
                            } label: {
                                HStack(spacing: 8) {
                                    if loadingMore {
                                        ProgressView()
                                            .tint(.black)
                                            .scaleEffect(0.8)
                                    }
                                    Text(loadingMore ? "جارٍ الجلب…" : "مزيد من العناوين")
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .foregroundStyle(.black)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 11)
                                .background(CinemaTheme.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(loadingMore)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 6)
                        }
                    }

                    Spacer(minLength: 40)
                }
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await load() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("تم") { dismiss() }
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .task {
                if items.isEmpty { await load() }
            }
            .fullScreenCover(item: $detailItem) { entry in
                DetailView(item: entry)
            }
        }
        .preferredColorScheme(.dark)
    }

    /// Every installed catalogue that declares this genre, asked at once. One
    /// catalogue per addon answers, so a source offering five movie catalogues
    /// does not put five copies of a title on the grid.
    private func load() async {
        loading = true
        failure = nil
        exhausted = false
        let wanted = genre
        let kind = type
        let profiles = await CinemaAPI.shared.addonProfiles()
        var found: [(addon: String, catalog: String, skip: Int)] = []
        for profile in profiles {
            let match = profile.catalogs.first { catalog in
                catalog.type == kind
                    && (catalog.genres ?? []).contains {
                        $0.searchContains(wanted) || wanted.searchContains($0)
                    }
            }
            if let match {
                found.append((addon: profile.id, catalog: match.id, skip: 0))
            }
        }
        picks = found
        guard !picks.isEmpty else {
            failure = "لا كتالوج منزَّل يقدّم نوع «\(wanted)». ثبّت إضافة كتالوج من الإعدادات."
            loading = false
            return
        }
        items = []
        await readMore()
        if items.isEmpty {
            failure = "لا عناوين لهذا النوع الآن. جرّب بعد قليل أو أعد المحاولة."
        }
        loading = false
    }

    /// Reads the next page of every catalogue that still has one, so a genre is
    /// not limited to the first page each source happens to answer with.
    private func readMore() async {
        guard !picks.isEmpty else { return }
        loadingMore = true
        let wanted = genre
        let kind = type
        let asked = picks
        var answers: [(index: Int, page: CatalogPagePayload?)] = []
        await withTaskGroup(of: (Int, CatalogPagePayload?).self) { group in
            for (index, pick) in asked.enumerated() {
                let skip = pick.skip
                group.addTask {
                    let page = try? await CinemaAPI.shared.catalogPage(
                        addonId: pick.addon,
                        catalogId: pick.catalog,
                        type: kind,
                        skip: skip,
                        genre: wanted
                    )
                    return (index, page)
                }
            }
            for await answer in group {
                answers.append(answer)
            }
        }
        var seen = Set(items.map(\.id))
        var grown = items
        var stillMore = false
        for answer in answers.sorted(by: { $0.index < $1.index }) {
            guard let page = answer.page else { continue }
            // A page with nothing on it advances nothing, so it must not promise
            // another one: before this, one empty answer kept «مزيد» forever.
            guard !page.items.isEmpty else { continue }
            if page.hasMore { stillMore = true }
            if answer.index < picks.count {
                picks[answer.index].skip = page.nextSkip ?? (asked[answer.index].skip + page.items.count)
            }
            for item in page.items where seen.insert(item.id).inserted {
                grown.append(item)
            }
        }
        items = grown
        exhausted = !stillMore
        loadingMore = false
    }
}

// MARK: - Person

/// A person's page, opened from a name in a title's cast list: the films and
/// series TMDB credits them with. An addon carries only the name, so the page is
/// found by that name, and a name TMDB knows nothing under says so plainly
/// instead of opening an empty grid.
struct CinemaPersonScreen: View {
    let name: String

    @Environment(\.dismiss) private var dismiss
    @State private var items: [CinemaItem] = []
    /// The name TMDB spells, which is what the page is titled with once known.
    @State private var title: String
    @State private var loading = true
    @State private var failure: String?
    @State private var detailItem: CinemaItem?

    init(name: String) {
        self.name = name
        _title = State(initialValue: name)
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: CinemaxPrefs.posterMinWidth), spacing: 12)]
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(.white)
                        if !items.isEmpty {
                            Text("\(items.count) عملًا")
                                .font(.system(size: 12))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)

                    if loading && items.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().tint(CinemaTheme.accent)
                            Text("جارٍ التحميل…")
                                .font(.system(size: 12))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    }

                    if let failure, !loading {
                        VStack(spacing: 10) {
                            Text(failure)
                                .font(.system(size: 13))
                                .foregroundStyle(CinemaTheme.muted)
                                .multilineTextAlignment(.center)
                            Button {
                                Haptics.select()
                                Task { await load() }
                            } label: {
                                Text("أعد المحاولة")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(CinemaTheme.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 30)
                        .padding(.top, 40)
                    }

                    if !items.isEmpty {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                            ForEach(items) { entry in
                                PosterCard(
                                    item: entry,
                                    width: CinemaxPrefs.posterMinWidth,
                                    saved: HomeModel.shared.favorites.contains(entry.id),
                                    onOpen: { detailItem = entry }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    Spacer(minLength: 40)
                }
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await load() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("تم") { dismiss() }
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .task {
                if items.isEmpty { await load() }
            }
            .fullScreenCover(item: $detailItem) { entry in
                DetailView(item: entry)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func load() async {
        loading = true
        failure = nil
        do {
            let shelves = try await CinemaAPI.shared.person(named: name)
            items = shelves.flatMap(\.items)
            if let spelled = shelves.first?.title, !spelled.isEmpty { title = spelled }
            if items.isEmpty { failure = "لا أعمال لهذا الاسم في TMDB" }
        } catch let error {
            failure = error.localizedDescription
        }
        loading = false
    }
}

// MARK: - Profiles

/// One viewer on this device: a name and a symbol, nothing else.
struct CinemaProfile: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    /// The SF Symbol drawn on the profile's key.
    var symbol: String
}

/// The people watching on this device. Each one keeps their own favorites,
/// resume points, watched episodes, lists and search history; add-ons, source
/// health and downloaded files stay with the device, because they are not one
/// person's viewing.
@MainActor
final class ProfilesStore: ObservableObject {
    static let shared = ProfilesStore()

    @Published private(set) var profiles: [CinemaProfile] = []
    @Published private(set) var currentID: String = "main"

    private let listKey = "cinemax.profiles.v1"
    private let currentKey = "cinemax.profiles.current"

    private init() {
        if let data = UserDefaults.standard.data(forKey: listKey),
           let decoded = try? JSONDecoder().decode([CinemaProfile].self, from: data),
           !decoded.isEmpty {
            profiles = decoded
        } else {
            // The viewer who already used the app keeps the plain keys, so
            // nothing saved so far is lost when profiles arrive.
            profiles = [CinemaProfile(id: "main", name: "الأول", symbol: "person.fill")]
            persist()
        }
        let stored = UserDefaults.standard.string(forKey: currentKey) ?? "main"
        currentID = profiles.contains { $0.id == stored } ? stored : profiles[0].id
        CinemaAPI.shared.setProfile(currentID)
    }

    /// Appended to the Swift-side keys; empty for the first profile.
    var suffix: String { currentID == "main" ? "" : ".p" + currentID }

    var current: CinemaProfile {
        profiles.first { $0.id == currentID } ?? profiles[0]
    }

    /// Switches profile and re-reads everything that belongs to one.
    func select(_ id: String) {
        guard profiles.contains(where: { $0.id == id }), id != currentID else { return }
        currentID = id
        UserDefaults.standard.set(id, forKey: currentKey)
        CinemaAPI.shared.setProfile(id)
        ListsStore.shared.reload()
        Task { await HomeModel.shared.load(force: true) }
    }

    /// A new profile, with the name the viewer typed. Answers it so the screen
    /// can switch to what it just made.
    @discardableResult
    func add(named raw: String, symbol: String = "person.fill") -> CinemaProfile? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, profiles.count < 6 else { return nil }
        let made = CinemaProfile(id: UUID().uuidString.lowercased(), name: name, symbol: symbol)
        profiles.append(made)
        persist()
        return made
    }

    func rename(_ id: String, to raw: String) {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[index].name = name
        persist()
    }

    /// Forgets the profile's name and its place in the list. Its saved data stays
    /// on the device, and comes back if a profile is made with the same id.
    func remove(_ id: String) {
        guard id != "main", profiles.count > 1, let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles.remove(at: index)
        persist()
        if currentID == id {
            currentID = profiles[0].id
            UserDefaults.standard.set(currentID, forKey: currentKey)
            CinemaAPI.shared.setProfile(currentID)
            ListsStore.shared.reload()
            Task { await HomeModel.shared.load(force: true) }
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(profiles) {
            UserDefaults.standard.set(data, forKey: listKey)
        }
    }
}

/// The profile picker: who is watching, and a way to add, rename or drop a name.
struct CinemaProfilesScreen: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = ProfilesStore.shared
    @State private var adding = false
    @State private var newName = ""
    /// The profile being renamed, if any.
    @State private var renaming: CinemaProfile?
    @State private var renameText = ""

    private let columns = [GridItem(.adaptive(minimum: 108), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("من يشاهد؟")
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(.white)
                        Text("لكل ملف مفضلته وسجل مشاهدته وقوائمه. الإضافات والتنزيلات تبقى للجهاز.")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 6)

                    LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                        ForEach(store.profiles) { profile in
                            profileKey(profile)
                        }
                        addKey
                    }

                    Text("الحذف يزيل الاسم من القائمة فقط؛ ما شاهده الملف يبقى في الجهاز.")
                        .font(.system(size: 11))
                        .foregroundStyle(CinemaTheme.tertiary)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("تم") { dismiss() }
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .alert("ملف جديد", isPresented: $adding) {
                TextField("الاسم", text: $newName)
                Button("إضافة") {
                    if let made = store.add(named: newName) {
                        store.select(made.id)
                    }
                    newName = ""
                }
                Button("إلغاء", role: .cancel) { newName = "" }
            } message: {
                Text("اسم يظهر في شاشة الملفات، حتى ستة ملفات.")
            }
            .alert("إعادة تسمية", isPresented: Binding(
                get: { renaming != nil },
                set: { if !$0 { renaming = nil } }
            )) {
                TextField("الاسم", text: $renameText)
                Button("حفظ") {
                    if let profile = renaming { store.rename(profile.id, to: renameText) }
                    renaming = nil
                }
                Button("إلغاء", role: .cancel) { renaming = nil }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func profileKey(_ profile: CinemaProfile) -> some View {
        let chosen = profile.id == store.currentID
        return Button {
            Haptics.tap()
            store.select(profile.id)
            dismiss()
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(chosen ? CinemaTheme.accent.opacity(0.22) : CinemaTheme.elevated)
                        .frame(width: 72, height: 72)
                    Image(systemName: profile.symbol)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(chosen ? CinemaTheme.accent : .white.opacity(0.85))
                    if chosen {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(CinemaTheme.accent)
                            .offset(x: 26, y: -26)
                    }
                }
                .overlay(Circle().strokeBorder(chosen ? CinemaTheme.accent.opacity(0.6) : CinemaTheme.hairline, lineWidth: 1))

                Text(profile.name)
                    .font(.system(size: 13, weight: chosen ? .bold : .medium))
                    .foregroundStyle(chosen ? .white : .white.opacity(0.85))
                    .lineLimit(1)
            }
        }
        .buttonStyle(CinemaPressStyle())
        .contextMenu {
            Button {
                renameText = profile.name
                renaming = profile
            } label: {
                Label("إعادة تسمية", systemImage: "pencil")
            }
            if profile.id != "main" {
                Button(role: .destructive) {
                    Haptics.tap()
                    store.remove(profile.id)
                } label: {
                    Label("حذف الملف", systemImage: "trash")
                }
            }
        }
        .accessibilityLabel(profile.name + (chosen ? "، الملف الحالي" : ""))
    }

    private var addKey: some View {
        Button {
            Haptics.tap()
            adding = true
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(CinemaTheme.elevated)
                        .frame(width: 72, height: 72)
                    Image(systemName: "plus")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(CinemaTheme.accent)
                }
                .overlay(Circle().strokeBorder(CinemaTheme.hairline, lineWidth: 1))

                Text("ملف جديد")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .buttonStyle(CinemaPressStyle())
        .accessibilityLabel("إضافة ملف")
    }
}

// MARK: - My lists

/// A list the viewer keeps: films for Friday, episodes to finish, anything.
struct CinemaList: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var createdAt: Double
    var items: [CinemaItem]

    var posterURLs: [URL] { items.compactMap(\.posterURL) }
}

/// The viewer's own lists, kept on the device: no account, no server.
@MainActor
final class ListsStore: ObservableObject {
    static let shared = ListsStore()

    @Published private(set) var lists: [CinemaList] = []

    /// Lists belong to the profile in force; the first profile keeps the plain key.
    private var key: String { "cinemax.lists.v1" + ProfilesStore.shared.suffix }

    private init() {
        reload()
    }

    /// Re-reads the lists of the profile now in force, after a switch.
    func reload() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([CinemaList].self, from: data) else {
            lists = []
            return
        }
        lists = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(lists) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func list(_ id: String) -> CinemaList? {
        lists.first { $0.id == id }
    }

    /// Titles across every list, each counted once.
    var totalTitles: Int {
        Set(lists.flatMap { $0.items.map(\.id) }).count
    }

    /// The lists already holding a title, so a picker can show its ticks.
    func listIDs(holding itemId: String) -> Set<String> {
        Set(lists.filter { list in list.items.contains { $0.id == itemId } }.map(\.id))
    }

    @discardableResult
    func create(named name: String) -> CinemaList {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = CinemaList(
            id: UUID().uuidString,
            name: trimmed.isEmpty ? "قائمة جديدة" : trimmed,
            createdAt: Date().timeIntervalSince1970,
            items: []
        )
        lists.insert(created, at: 0)
        save()
        return created
    }

    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[index].name = trimmed
        save()
    }

    func delete(_ id: String) {
        lists.removeAll { $0.id == id }
        save()
    }

    /// Adds the title unless the list already holds it.
    func add(_ item: CinemaItem, to id: String) {
        guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
        guard !lists[index].items.contains(where: { $0.id == item.id }) else { return }
        lists[index].items.insert(item, at: 0)
        save()
    }

    func remove(_ item: CinemaItem, from id: String) {
        guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[index].items.removeAll { $0.id == item.id }
        save()
    }

    func toggle(_ item: CinemaItem, in id: String) {
        if listIDs(holding: item.id).contains(id) {
            remove(item, from: id)
        } else {
            add(item, to: id)
        }
    }

    /// One list as plain text, ready to be sent to someone.
    func shareText(_ list: CinemaList) -> String {
        let titles = list.items.map { "• \($0.name)" }.joined(separator: "\n")
        return "\(list.name)\n\(titles)\n\nمن CINEMAX"
    }
}

/// The viewer's lists, as a segment of the library.
struct ListsView: View {
    @Binding var query: String
    @ObservedObject private var store = ListsStore.shared

    @State private var creating = false
    @State private var newName = ""
    @State private var renaming: CinemaList?
    @State private var renameText = ""
    @State private var deleting: CinemaList?
    /// The list's card, drawn when the viewer asks for it, and whether one is
    /// being drawn right now so a second tap does not start again.
    @State private var card: ShareImage?
    @State private var buildingCard = false

    private var visible: [CinemaList] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return store.lists }
        return store.lists.filter { list in
            list.name.searchContains(text)
                || list.items.contains { $0.name.searchContains(text) }
        }
    }

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("\(store.lists.count) قائمة · \(store.totalTitles) عنوانًا")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
                Spacer()
                Button {
                    Haptics.tap()
                    newName = ""
                    creating = true
                } label: {
                    Label("قائمة جديدة", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(CinemaTheme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)

            if store.lists.isEmpty {
                notice(
                    "لا قوائم بعد",
                    "اجمع ما تريد مشاهدته لاحقًا: أفلام الجمعة، أو مسلسلات لم تبدأها. أضف أي عنوان من صفحته."
                )
            } else if visible.isEmpty {
                notice("لا قوائم بهذا البحث", "جرّب كلمة أخرى أو امسح البحث.")
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                    ForEach(visible) { list in
                        NavigationLink {
                            ListDetailView(listId: list.id)
                        } label: {
                            listCard(list)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                renaming = list
                                renameText = list.name
                            } label: {
                                Label("إعادة التسمية", systemImage: "pencil")
                            }
                            ShareLink(item: store.shareText(list)) {
                                Label("مشاركة القائمة", systemImage: "square.and.arrow.up")
                            }
                            Button {
                                Haptics.tap()
                                buildCard(list)
                            } label: {
                                Label(
                                    buildingCard ? "يُجهّز البطاقة…" : "بطاقة القائمة",
                                    systemImage: "photo.on.rectangle"
                                )
                            }
                            Button(role: .destructive) {
                                deleting = list
                            } label: {
                                Label("حذف القائمة", systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }

            Spacer(minLength: 40)
        }
        .padding(.top, 6)
        .sheet(item: $card) { entry in
            ShareSheet(items: [entry.image])
        }
        .alert("قائمة جديدة", isPresented: $creating) {
            TextField("اسم القائمة", text: $newName)
            Button("إنشاء") {
                Haptics.select()
                store.create(named: newName)
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("تظهر القائمة في مكتبتك، وتضيف إليها أي عنوان من صفحته.")
        }
        .alert(
            "إعادة التسمية",
            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
        ) {
            TextField("اسم القائمة", text: $renameText)
            Button("حفظ") {
                if let list = renaming { store.rename(list.id, to: renameText) }
                renaming = nil
            }
            Button("إلغاء", role: .cancel) { renaming = nil }
        }
        .alert(
            "حذف القائمة؟",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
        ) {
            Button("حذف", role: .destructive) {
                if let list = deleting { store.delete(list.id) }
                deleting = nil
            }
            Button("إلغاء", role: .cancel) { deleting = nil }
        } message: {
            Text(deleting?.name ?? "")
        }
    }

    /// Draws the list's posters as one card, then hands the picture to the share
    /// sheet so the list travels as a picture rather than as a page of text.
    private func buildCard(_ list: CinemaList) {
        guard !buildingCard, !list.items.isEmpty else { return }
        buildingCard = true
        Task { @MainActor in
            let image = await CinemaCards.list(list)
            buildingCard = false
            guard let image else { return }
            card = ShareImage(image: image)
            EventLog.shared.add("card", "بطاقة قائمة \(list.name)")
        }
    }

    private func listCard(_ list: CinemaList) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                CinemaTheme.elevated
                if list.items.isEmpty {
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(CinemaTheme.muted)
                } else {
                    HStack(spacing: 3) {
                        ForEach(Array(list.items.prefix(3).enumerated()), id: \.element.id) { index, entry in
                            RemoteImage(url: entry.posterURL)
                                .frame(width: 50, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .rotationEffect(.degrees(Double(index - 1) * 5))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            Text(list.name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(list.items.isEmpty ? "فارغة" : "\(list.items.count) عنوانًا")
                .font(.system(size: 10))
                .foregroundStyle(CinemaTheme.muted)
        }
        .padding(10)
        .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func notice(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(CinemaTheme.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 24)
    }
}

/// One list: its titles, how to drop one, and how to open it.
struct ListDetailView: View {
    let listId: String

    @ObservedObject private var store = ListsStore.shared
    @State private var detailItem: CinemaItem?
    @State private var query = ""

    private var list: CinemaList? { store.list(listId) }

    private var items: [CinemaItem] {
        guard let list else { return [] }
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return list.items }
        return list.items.filter { $0.name.searchContains(text) }
    }

    private let columns = [GridItem(.adaptive(minimum: 112), spacing: 12)]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(CinemaTheme.muted)
                    TextField("ابحث في القائمة", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                    Text("\(items.count)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(CinemaTheme.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(CinemaTheme.surface, in: Capsule())
                .padding(.horizontal, 20)

                if items.isEmpty {
                    Text(
                        list?.items.isEmpty == true
                            ? "أضف عنوانًا من صفحة أي فيلم أو مسلسل: زر القوائم في الأعلى."
                            : "لا نتائج في هذه القائمة."
                    )
                    .font(.system(size: 12))
                    .foregroundStyle(CinemaTheme.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .padding(.horizontal, 24)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                        ForEach(items) { entry in
                            PosterCard(
                                item: entry,
                                width: 112,
                                saved: HomeModel.shared.favorites.contains(entry.id),
                                onOpen: { detailItem = entry }
                            )
                            .contextMenu {
                                Button(role: .destructive) {
                                    Haptics.tap()
                                    store.remove(entry, from: listId)
                                } label: {
                                    Label("إزالة من القائمة", systemImage: "minus.circle")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }

                Spacer(minLength: 40)
            }
            .padding(.top, 8)
        }
        .background(CinemaTheme.canvas.ignoresSafeArea())
        .navigationTitle(list?.name ?? "قائمة")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let list {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: store.shareText(list)) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(CinemaTheme.accent)
                    }
                }
            }
        }
        .fullScreenCover(item: $detailItem) { entry in
            DetailView(item: entry)
        }
    }
}

/// Puts a title into one of the viewer's lists, or into a new one.
struct ListsPickerSheet: View {
    let item: CinemaItem

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = ListsStore.shared
    @State private var creating = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        RemoteImage(url: item.posterURL)
                            .frame(width: 42, height: 62)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                            Text("اختر قائمة أو أنشئ واحدة")
                                .font(.system(size: 11))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        Spacer()
                    }

                    if store.lists.isEmpty {
                        Text("لا قوائم بعد. أنشئ واحدة وسيُضاف إليها هذا العنوان مباشرة.")
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                            .lineSpacing(4)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(store.lists.enumerated()), id: \.element.id) { index, list in
                                Button {
                                    Haptics.tap()
                                    store.toggle(item, in: list.id)
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(
                                            systemName: store.listIDs(holding: item.id).contains(list.id)
                                                ? "checkmark.circle.fill"
                                                : "circle"
                                        )
                                        .font(.system(size: 16))
                                        .foregroundStyle(
                                            store.listIDs(holding: item.id).contains(list.id)
                                                ? CinemaTheme.accent
                                                : CinemaTheme.muted
                                        )
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(list.name)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(.white)
                                                .lineLimit(1)
                                            Text("\(list.items.count) عنوانًا")
                                                .font(.system(size: 10))
                                                .foregroundStyle(CinemaTheme.muted)
                                        }
                                        Spacer()
                                    }
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if index < store.lists.count - 1 {
                                    Divider().overlay(CinemaTheme.hairline)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .background(
                            CinemaTheme.surface,
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                        )
                    }

                    Button {
                        Haptics.tap()
                        newName = ""
                        creating = true
                    } label: {
                        Label("قائمة جديدة", systemImage: "plus")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(CinemaTheme.accent.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(20)
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .navigationTitle("قوائمي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("تم") { dismiss() }
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .alert("قائمة جديدة", isPresented: $creating) {
                TextField("اسم القائمة", text: $newName)
                Button("إنشاء") {
                    Haptics.select()
                    let created = store.create(named: newName)
                    store.add(item, to: created.id)
                }
                Button("إلغاء", role: .cancel) {}
            } message: {
                Text("سيُضاف \(item.name) إليها.")
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Downloads

struct DownloadJob: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    let url: String
    /// Referer and User-Agent the host demands before it serves the file.
    var headers: [String: String]?
    var received: Int64
    var total: Int64
    /// running · done · failed · cancelled
    var state: String
    var filePath: String?
    /// The subtitle saved beside the film, when one came with it. A missing key
    /// in an entry stored by an older build simply reads as none.
    var subtitlePath: String? = nil
    /// Where the subtitle is fetched from while the film downloads, kept with
    /// the job so a transfer picked up after a relaunch still brings it.
    var subtitleUrl: String? = nil

    var progress: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(received) / Double(total))
    }

    var sizeLabel: String {
        guard total > 0 else { return "—" }
        let mb = Double(total) / 1_048_576
        return String(format: "%.0f MB", mb)
    }
}

// MARK: - Background transfers

/// A stable name for a value: a link names the same folder and the same task on
/// every launch, unlike Swift's own hash which changes from run to run.
enum CinemaHash {
    static func stable(_ value: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}

/// Runs a download's parts on a background URLSession, which iOS carries on in a
/// process of its own: a film keeps downloading after the viewer closes the app,
/// and every part it finished is already on disk when they come back. Four ranges
/// still travel at once, so a host that caps one connection stays fast, and a
/// transfer iOS kept alive is adopted instead of being asked for twice.
final class BackgroundTransfers: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    static let shared = BackgroundTransfers()
    static let identifier = "com.cinemax.transfers"
    /// The fixed number of ranges a file is cut into, kept here so a transfer
    /// picked up after a relaunch plans the very same parts.
    static let parts = 4

    private struct Plan {
        let jobKey: String
        let index: Int
        let expected: Int64
        let directory: URL
        var written: Int64
    }

    private struct Wing {
        var total: Int64
        var baseline: Int64
        var open: Int
        var failure: Error?
        var waiter: CheckedContinuation<Void, Error>?
        var report: ((Int64) -> Void)?
    }

    private let lock = NSLock()
    private var plans: [Int: Plan] = [:]
    private var wings: [String: Wing] = [:]
    /// The tasks travelling for each job, so a pause stops exactly those.
    private var travelling: [String: [Int]] = [:]
    private var resumeHandler: (() -> Void)?
    private var backgroundSession: URLSession?

    /// The session is built once and kept: iOS hands its events to whatever
    /// object is its delegate when the app wakes up for a finished transfer.
    private func session() -> URLSession {
        lock.lock()
        if let backgroundSession {
            lock.unlock()
            return backgroundSession
        }
        lock.unlock()
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        // Waking the app for a finished transfer is what makes a download end on
        // disk even when CINEMAX was closed halfway through it.
        configuration.sessionSendsLaunchEvents = true
        // Not discretionary: a transfer the viewer asked for starts now, not when
        // the system decides the phone is idle enough for it.
        configuration.isDiscretionary = false
        configuration.httpMaximumConnectionsPerHost = Self.parts + 2
        configuration.waitsForConnectivity = true
        let created = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        lock.lock()
        backgroundSession = created
        lock.unlock()
        return created
    }

    /// Keeps the completion handler iOS hands the app when it wakes it for a
    /// transfer, and makes sure the session exists to deliver the events to it.
    func hold(_ handler: @escaping () -> Void) {
        lock.lock()
        resumeHandler = handler
        lock.unlock()
        _ = session()
    }

    /// The transfers iOS still has for these jobs, by their stable key.
    func liveKeys() async -> Set<String> {
        let tasks = await session().allTasks
        var keys = Set<String>()
        for task in tasks {
            if let key = Self.key(from: task.taskDescription) { keys.insert(key) }
        }
        return keys
    }

    /// Reads the job key out of a task's own description, which is what survives
    /// a relaunch while the task itself travels on.
    static func key(from description: String?) -> String? {
        guard let description else { return nil }
        let pieces = description.split(separator: "|")
        guard pieces.count == 3 else { return nil }
        return String(pieces[0])
    }

    private func tag(_ jobKey: String, _ index: Int) -> String {
        "\(jobKey)|\(index)|\(Self.parts)"
    }

    private func bounds(_ index: Int, total: Int64) -> (from: Int64, to: Int64) {
        let chunk = max(1, total / Int64(Self.parts))
        let from = Int64(index) * chunk
        let to = index == Self.parts - 1 ? total - 1 : from + chunk - 1
        return (from, to)
    }

    /// Starts the ranges that are missing and waits until every one of them has
    /// landed in the job's folder. Cancelling the waiting task stops the
    /// transfers while keeping the parts that already landed.
    func begin(
        jobKey: String,
        url: URL,
        headers: [String: String],
        directory: URL,
        total: Int64,
        missing: [Int],
        alreadyLanded: Int64,
        report: @escaping (Int64) -> Void
    ) async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let queue = session()

        // Whatever iOS kept for this job is registered before anything else is
        // planned, so a part already travelling is never requested a second time.
        let live = await queue.allTasks
        var adopted: [Int: URLSessionTask] = [:]
        for task in live {
            guard let description = task.taskDescription,
                  Self.key(from: description) == jobKey else { continue }
            let pieces = description.split(separator: "|")
            guard pieces.count == 3, let index = Int(pieces[1]) else { continue }
            adopted[index] = task
        }

        // The whole registration is one locked step, so an event that arrives in
        // the middle never sees a half-planned job, and no lock is taken inside
        // an asynchronous context.
        lock.withLock {
            wings[jobKey] = Wing(
                total: total,
                baseline: alreadyLanded,
                open: 0,
                failure: nil,
                waiter: nil,
                report: report
            )
            travelling[jobKey] = []
            for (index, task) in adopted {
                let (from, to) = bounds(index, total: total)
                plans[task.taskIdentifier] = Plan(
                    jobKey: jobKey,
                    index: index,
                    expected: to - from + 1,
                    directory: directory,
                    written: 0
                )
                wings[jobKey]?.open += 1
                travelling[jobKey]?.append(task.taskIdentifier)
            }
        }

        for index in missing where adopted[index] == nil {
            let (from, to) = bounds(index, total: total)
            var request = URLRequest(url: url)
            request.setValue("bytes=\(from)-\(to)", forHTTPHeaderField: "Range")
            for (name, value) in headers {
                request.setValue(value, forHTTPHeaderField: name)
            }
            let task = queue.downloadTask(with: request)
            task.taskDescription = tag(jobKey, index)
            let stillOpen = lock.withLock {
                plans[task.taskIdentifier] = Plan(
                    jobKey: jobKey,
                    index: index,
                    expected: to - from + 1,
                    directory: directory,
                    written: 0
                )
                wings[jobKey]?.open += 1
                travelling[jobKey]?.append(task.taskIdentifier)
                return wings[jobKey]?.open ?? 0
            }
            if stillOpen > 0 { task.resume() }
        }

        let left = lock.withLock { wings[jobKey]?.open ?? 0 }

        if left > 0 {
            // A part whose events never arrive — which happens when iOS finishes
            // a transfer in the instant before it is registered here — would
            // leave the job waiting forever. The wait is therefore capped: a
            // transfer that has not finished within four minutes is stopped, and
            // the caller's next attempt plans only the parts really missing.
            let stallGuard = Task {
                try? await Task.sleep(nanoseconds: 240_000_000_000)
                guard !Task.isCancelled else { return }
                self.cancel(jobKey: jobKey)
            }
            defer { stallGuard.cancel() }
            do {
                try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                        let pending = lock.withLock { () -> (waits: Bool, failure: Error?) in
                            if let wing = wings[jobKey], wing.open > 0 {
                                wings[jobKey]?.waiter = continuation
                                return (true, nil)
                            }
                            return (false, wings[jobKey]?.failure)
                        }
                        if pending.waits { return }
                        if let failure = pending.failure {
                            continuation.resume(throwing: failure)
                        } else {
                            continuation.resume()
                        }
                    }
                } onCancel: {
                    self.cancel(jobKey: jobKey)
                }
            } catch {
                lock.withLock {
                    wings[jobKey] = nil
                    travelling[jobKey] = nil
                }
                throw error
            }
        }

        let failure = lock.withLock { () -> Error? in
            let failure = wings[jobKey]?.failure
            wings[jobKey] = nil
            travelling[jobKey] = nil
            return failure
        }
        if let failure { throw failure }
    }

    /// Stops this job's transfers, keeping whatever parts already landed so the
    /// transfer continues from them the next time it is started.
    func cancel(jobKey: String) {
        let queue = session()
        lock.lock()
        let identifiers = travelling[jobKey] ?? []
        travelling[jobKey] = nil
        for identifier in identifiers { plans[identifier] = nil }
        let waiter = wings[jobKey]?.waiter
        wings[jobKey] = nil
        lock.unlock()
        queue.getTasksWithCompletionHandler { tasks, _, _ in
            for task in tasks where identifiers.contains(task.taskIdentifier) {
                task.cancel()
            }
        }
        waiter?.resume(throwing: CancellationError())
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        lock.lock()
        guard var plan = plans[downloadTask.taskIdentifier] else {
            lock.unlock()
            return
        }
        plan.written = totalBytesWritten
        plans[downloadTask.taskIdentifier] = plan
        var landed: Int64 = 0
        for (_, entry) in plans where entry.jobKey == plan.jobKey {
            landed += entry.written
        }
        guard let wing = wings[plan.jobKey] else {
            lock.unlock()
            return
        }
        let value = min(wing.total, wing.baseline + landed)
        let report = wing.report
        lock.unlock()
        report?(value)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        lock.lock()
        guard let plan = plans[downloadTask.taskIdentifier] else {
            lock.unlock()
            return
        }
        lock.unlock()
        let target = plan.directory.appendingPathComponent("part-\(plan.index)")
        do {
            try FileManager.default.createDirectory(
                at: plan.directory,
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: target.path) {
                try FileManager.default.removeItem(at: target)
            }
            // The system's temporary file is gone the moment this returns, so the
            // part is moved before anything else happens.
            try FileManager.default.moveItem(at: location, to: target)
        } catch {
            note(plan.jobKey, error: error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        guard let plan = plans.removeValue(forKey: task.taskIdentifier) else {
            lock.unlock()
            return
        }
        travelling[plan.jobKey]?.removeAll { $0 == task.taskIdentifier }
        if let error, let wing = wings[plan.jobKey] {
            wings[plan.jobKey]?.failure = wing.failure ?? error
        }
        if let wing = wings[plan.jobKey] {
            wings[plan.jobKey]?.open = max(0, wing.open - 1)
        }
        var waiter: CheckedContinuation<Void, Error>?
        var failure: Error?
        if let wing = wings[plan.jobKey], wing.open == 0 {
            waiter = wing.waiter
            failure = wing.failure
            wings[plan.jobKey]?.waiter = nil
        }
        lock.unlock()
        if let waiter {
            if let failure {
                waiter.resume(throwing: failure)
            } else {
                waiter.resume()
            }
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        lock.lock()
        let handler = resumeHandler
        resumeHandler = nil
        lock.unlock()
        handler?()
    }

    private func note(_ jobKey: String, error: Error) {
        lock.lock()
        if let wing = wings[jobKey] {
            wings[jobKey]?.failure = wing.failure ?? error
        }
        lock.unlock()
    }
}

/// Downloads a link to the device over several parallel range requests, which is
/// the fastest free way to pull a file: most servers cap a single connection, so
/// four ranges together finish far sooner than one stream. The transfers run on
/// the background session, so closing the app no longer stops them.
@MainActor
final class DownloadManager: ObservableObject {
    static let shared = DownloadManager()

    @Published private(set) var jobs: [DownloadJob] = []
    /// Why the last download was refused, so the downloads screen says it out
    /// loud instead of a tap that looks like it did nothing.
    @Published private(set) var refusal: String?
    /// Bytes per second for the transfers that are moving.
    @Published private(set) var speeds: [String: Int64] = [:]
    /// The speed over the whole transfer. The remaining time leans on it when a
    /// single sample lands with no bytes in it, which used to blank the line.
    @Published private(set) var averages: [String: Int64] = [:]

    private var lastSample: [String: (date: Date, bytes: Int64)] = [:]
    /// Where the average starts: the bytes already on disk when this run began.
    private var firstSample: [String: (date: Date, bytes: Int64)] = [:]
    private var runners: [String: Task<Void, Never>] = [:]
    /// How many times a stopped transfer is tried again before it is marked failed.
    private let maxRetries = 2
    private let storageKey = "cinemax.downloads.v1"

    private init() {
        let interrupted = load()
        reattach(interrupted)
    }

    /// Picks back up what iOS kept downloading while the app was closed: a job
    /// iOS is still fetching carries on from the parts it has, and one whose
    /// parts all landed is joined and finished as soon as the app opens.
    private func reattach(_ candidates: [String]) {
        guard !candidates.isEmpty else { return }
        Task { @MainActor in
            let live = await BackgroundTransfers.shared.liveKeys()
            var changed = false
            for id in candidates {
                guard let job = jobs.first(where: { $0.id == id }) else { continue }
                if live.contains(CinemaHash.stable(id)) {
                    update(id) { $0.state = "running" }
                    launch(job)
                    EventLog.shared.add("download", "استئناف \(job.title) بعد إغلاق التطبيق")
                    changed = true
                } else if partsComplete(job) {
                    update(id) { $0.state = "running" }
                    launch(job)
                    changed = true
                }
            }
            if changed { save() }
            // A transfer that was waiting its turn when the app closed starts
            // here, as soon as the room the limit leaves is known: without this
            // a queued file waited for a tap on resume that nobody makes.
            pump()
        }
    }

    /// True when every part of the file already landed, so only joining is left.
    private func partsComplete(_ job: DownloadJob) -> Bool {
        guard job.total > 1_048_576 else { return false }
        let directory = partsDirectory(for: job.id)
        let parts = BackgroundTransfers.parts
        let chunk = max(1, job.total / Int64(parts))
        for index in 0..<parts {
            let from = Int64(index) * chunk
            let to = index == parts - 1 ? job.total - 1 : from + chunk - 1
            let part = directory.appendingPathComponent("part-\(index)")
            let size = (try? part.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            if Int64(size) != to - from + 1 { return false }
        }
        return true
    }

    func isRunning(_ url: String) -> Bool {
        jobs.contains { $0.id == url && $0.state == "running" }
    }

    private var activeCount: Int {
        jobs.filter { $0.state == "running" || $0.state == "retrying" }.count
    }

    /// Starts whatever waited its turn, up to the limit the viewer picked, so a
    /// queue of episodes finishes two by two instead of fighting for the link.
    func pump() {
        var active = activeCount
        for job in jobs where job.state == "queued" {
            guard active < CinemaxPrefs.downloadLimit else { break }
            update(job.id) { entry in entry.state = "running" }
            guard let fresh = jobs.first(where: { $0.id == job.id }) else { continue }
            launch(fresh)
            active += 1
        }
        save()
    }

    func start(
        title: String,
        urlString: String,
        headers: [String: String] = [:],
        subtitleUrl: String? = nil
    ) {
        // Only a file over http or https can be downloaded. A magnet or a page
        // passes `URL(string:)` and then fails in URLSession with "unsupported
        // URL" after three retries, which is what the download log showed.
        guard let parsed = URL(string: urlString),
              let scheme = parsed.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else {
            refusal = "هذا الرابط لا يُنزَّل: التنزيل يحتاج ملفًا مباشرًا (http أو https)"
            EventLog.shared.add("download", "رابط غير قابل للتنزيل: \(title)")
            Haptics.tap()
            return
        }
        if jobs.contains(where: { $0.id == urlString && $0.state == "running" }) { return }
        // A download that cannot fit is refused before it begins, instead of
        // filling the device and stopping every other transfer with it.
        if let free = Self.freeSpaceBytes(), free < 1_200_000_000 {
            let freeGB = Double(free) / 1_073_741_824
            refusal = String(format: "المساحة الحرة %.1f GB — احذف تنزيلًا ثم أعد المحاولة", freeGB)
            EventLog.shared.add("download", "مساحة غير كافية لـ \(title)")
            Haptics.tap()
            return
        }
        refusal = nil
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        let job = DownloadJob(
            id: urlString,
            title: title,
            url: urlString,
            headers: headers.isEmpty ? nil : headers,
            received: 0,
            total: 0,
            state: "running",
            filePath: nil,
            subtitleUrl: subtitleUrl
        )
        // A fresh download of the same link replaces the old entry instead of
        // leaving a second row for one file, and the file it wrote is removed so
        // two copies never sit on the device.
        for existing in jobs where existing.id == urlString {
            BackgroundTransfers.shared.cancel(jobKey: CinemaHash.stable(existing.id))
            runners[existing.id]?.cancel()
            runners[existing.id] = nil
            if let path = existing.filePath {
                try? FileManager.default.removeItem(atPath: path)
            }
            // The subtitle of the old copy goes with it, so a second download
            // of the same link never leaves two subtitle files behind.
            if let subtitle = existing.subtitlePath {
                try? FileManager.default.removeItem(atPath: subtitle)
            }
        }
        jobs.removeAll { $0.id == urlString }
        jobs.insert(job, at: 0)
        save()
        // A transfer waits its turn when the limit is already busy, instead of
        // splitting the connection the running ones need. The new job is not
        // counted against itself.
        let others = jobs.filter {
            $0.id != job.id && ($0.state == "running" || $0.state == "retrying")
        }.count
        if others >= CinemaxPrefs.downloadLimit {
            update(job.id) { entry in entry.state = "queued" }
            save()
            EventLog.shared.add("download", "في الانتظار \(title)")
            return
        }
        launch(job)
        save()
    }

    /// Stops the transfer but keeps the parts that already landed, so it can go on.
    func pause(_ job: DownloadJob) {
        runners[job.id]?.cancel()
        runners[job.id] = nil
        speeds[job.id] = nil
        averages[job.id] = nil
        firstSample[job.id] = nil
        // The background session is told directly too: a transfer iOS is running
        // for this job must not keep pulling bytes the viewer stopped.
        BackgroundTransfers.shared.cancel(jobKey: CinemaHash.stable(job.id))
        update(job.id) { entry in
            if entry.state == "running" || entry.state == "retrying" { entry.state = "paused" }
        }
        save()
        pump()
    }

    /// Picks a paused or failed transfer up from the parts already on disk, and
    /// queues it behind the ones already moving.
    func resume(_ job: DownloadJob) {
        guard jobs.contains(where: { $0.id == job.id }), runners[job.id] == nil else { return }
        update(job.id) { entry in
            entry.state = "queued"
        }
        save()
        pump()
    }

    func isPaused(_ url: String) -> Bool {
        jobs.contains { $0.id == url && $0.state == "paused" }
    }

    private func launch(_ job: DownloadJob) {
        let id = job.id
        let title = job.title
        let urlString = job.url
        let headers = job.headers ?? [:]
        let subtitle = job.subtitleUrl
        runners[id] = Task { [weak self] in
            await self?.run(
                id: id,
                title: title,
                urlString: urlString,
                headers: headers,
                subtitleUrl: subtitle
            )
        }
    }

    func cancel(_ job: DownloadJob) {
        runners[job.id]?.cancel()
        runners[job.id] = nil
        speeds[job.id] = nil
        averages[job.id] = nil
        firstSample[job.id] = nil
        BackgroundTransfers.shared.cancel(jobKey: CinemaHash.stable(job.id))
        update(job.id) { entry in
            entry.state = "cancelled"
        }
        save()
        pump()
    }

    func remove(_ job: DownloadJob) {
        runners[job.id]?.cancel()
        runners[job.id] = nil
        speeds[job.id] = nil
        averages[job.id] = nil
        firstSample[job.id] = nil
        BackgroundTransfers.shared.cancel(jobKey: CinemaHash.stable(job.id))
        if let path = job.filePath {
            try? FileManager.default.removeItem(atPath: path)
        }
        // The subtitle was saved beside the film: removing the film must not
        // leave its text behind on the device.
        if let subtitle = job.subtitlePath {
            try? FileManager.default.removeItem(atPath: subtitle)
        }
        try? FileManager.default.removeItem(at: partsDirectory(for: job.id))
        jobs.removeAll { $0.id == job.id }
        save()
        pump()
    }

    /// A folder per transfer, named from a stable hash so a paused download finds
    /// its parts again after the app is closed and opened.
    private func partsDirectory(for id: String) -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let root = caches.appendingPathComponent("CINEMAX-parts", isDirectory: true)
        return root.appendingPathComponent(CinemaHash.stable(id), isDirectory: true)
    }

    /// Measures how fast the transfer moves, for the speed and the remaining time.
    private func sample(_ id: String) {
        guard let job = jobs.first(where: { $0.id == id }), job.state == "running" else { return }
        let now = Date()
        guard let previous = lastSample[id] else {
            lastSample[id] = (now, job.received)
            return
        }
        let seconds = now.timeIntervalSince(previous.date)
        guard seconds > 0.3 else { return }
        let instant = max(0, Double(job.received - previous.bytes) / seconds)
        // A little smoothing keeps the number readable instead of jumping.
        let smoothed = speeds[id].map { Int64(Double($0) * 0.6 + instant * 0.4) } ?? Int64(instant)
        speeds[id] = max(0, smoothed)
        // The average is measured from where this run started, so it says how
        // long the rest of the file still needs even while the link is quiet.
        if let first = firstSample[id] {
            let elapsed = now.timeIntervalSince(first.date)
            if elapsed > 1 {
                let overall = Double(max(0, job.received - first.bytes)) / elapsed
                if overall > 0 { averages[id] = Int64(overall) }
            }
        } else {
            firstSample[id] = (now, job.received)
        }
        lastSample[id] = (now, job.received)
    }

    /// What the device can still take, in bytes, or nil when it cannot say.
    private static func freeSpaceBytes() -> Int64? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    private var folder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("CINEMAX", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // A downloaded film is not a document the viewer wrote: keeping it out
        // of the iCloud backup stops a season of episodes from filling the
        // account, and it is what the store guidelines ask of a media app.
        var target = dir
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
        return dir
    }

    private func run(
        id: String,
        title: String,
        urlString: String,
        headers: [String: String],
        subtitleUrl: String?
    ) async {
        guard let url = URL(string: urlString) else { return }
        lastSample[id] = (Date(), jobs.first { $0.id == id }?.received ?? 0)
        let sampler = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { break }
                self?.sample(id)
            }
        }
        let safeName = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let ext = url.pathExtension.isEmpty ? "mp4" : url.pathExtension
        let destination = folder.appendingPathComponent("\(safeName).\(ext)")

        var attempt = 0
        var finished = false
        EventLog.shared.add("download", "بدأ \(title)")
        while !finished {
            do {
                let total = try await contentLength(url, headers: headers)
                update(id) { entry in entry.total = total }
                if total > 1_048_576 {
                    try await downloadInParts(
                        url: url,
                        total: total,
                        destination: destination,
                        id: id,
                        headers: headers
                    )
                } else {
                    try await downloadWhole(
                        url: url,
                        destination: destination,
                        id: id,
                        headers: headers
                    )
                }
                update(id) { entry in
                    entry.state = "done"
                    entry.received = entry.total
                    entry.filePath = destination.path
                }
                // The subtitle is fetched here, beside the film, named after it:
                // a downloaded episode plays with its Arabic text without the
                // network, and without the viewer finding it again.
                if let subtitleUrl, !subtitleUrl.isEmpty,
                   let saved = await saveSubtitle(subtitleUrl, beside: destination) {
                    update(id) { entry in entry.subtitlePath = saved }
                    EventLog.shared.add("download", "نُزّلت ترجمة \(title)")
                }
                EventLog.shared.add("download", "اكتمل \(title)")
                finished = true
            } catch is CancellationError {
                pauseState(id)
                finished = true
            } catch {
                // URLSession reports a cancelled transfer as its own error rather than
                // as a CancellationError, so a pause is recognised here too.
                if Task.isCancelled {
                    pauseState(id)
                    finished = true
                } else {
                    attempt += 1
                    if attempt > maxRetries {
                        update(id) { entry in entry.state = "failed" }
                        EventLog.shared.add(
                            "download",
                            "فشل \(title) بعد \(attempt) محاولة: \(error.localizedDescription)"
                        )
                        finished = true
                    } else {
                        // A dropped connection is the usual reason a transfer stops, so
                        // it is tried again with a short wait before it is given up on.
                        update(id) { entry in entry.state = "retrying" }
                        speeds[id] = nil
                        lastSample[id] = nil
                        save()
                        EventLog.shared.add("download", "إعادة محاولة \(attempt) لـ \(title)")
                        let seconds = attempt == 1 ? 2 : 6
                        try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                        if Task.isCancelled {
                            pauseState(id)
                            finished = true
                        } else {
                            update(id) { entry in entry.state = "running" }
                            save()
                        }
                    }
                }
            }
        }
        speeds[id] = nil
        averages[id] = nil
        lastSample[id] = nil
        firstSample[id] = nil
        save()
        if jobs.first(where: { $0.id == id })?.state == "done" {
            notify(title: title)
        }
        sampler.cancel()
        pump()
    }

    /// Saves a subtitle beside the film with the film's own name, so the pair
    /// travels together and the player finds the text on its own.
    private func saveSubtitle(_ link: String, beside film: URL) async -> String? {
        guard let url = URL(string: link) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode < 400,
              !data.isEmpty else { return nil }
        let ext = url.pathExtension.isEmpty ? "srt" : url.pathExtension
        let target = film.deletingPathExtension().appendingPathExtension(ext)
        do {
            try data.write(to: target, options: .atomic)
            return target.path
        } catch {
            return nil
        }
    }

    /// Moves a waiting transfer to the front of the queue: the episode the viewer
    /// wants next should not wait behind four other files, and a stopped one is
    /// put back in line by the same tap.
    func bump(_ job: DownloadJob) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        var entry = jobs.remove(at: index)
        if entry.state == "paused" || entry.state == "failed" || entry.state == "cancelled" {
            entry.state = "queued"
        }
        jobs.insert(entry, at: 0)
        save()
        EventLog.shared.add("download", "قُدّم في الانتظار \(entry.title)")
        pump()
    }

    /// Marks the transfer as paused rather than failed, keeping its parts on disk.
    private func pauseState(_ id: String) {
        update(id) { entry in
            if entry.state == "running" || entry.state == "retrying" {
                entry.state = "paused"
            }
        }
        save()
    }

    /// Tells the viewer when a file landed, without leaving the app in front.
    private func notify(title: String) {
        guard CinemaxPrefs.notifications else { return }
        let content = UNMutableNotificationContent()
        content.title = "اكتمل التنزيل"
        content.body = title
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in }
    }

    private func contentLength(_ url: URL, headers: [String: String]) async throws -> Int64 {
        var head = URLRequest(url: url)
        head.httpMethod = "HEAD"
        head.timeoutInterval = 20
        for (name, value) in headers {
            head.setValue(value, forHTTPHeaderField: name)
        }
        if let (_, answer) = try? await URLSession.shared.data(for: head),
           let http = answer as? HTTPURLResponse,
           http.statusCode < 400,
           http.expectedContentLength > 0 {
            return http.expectedContentLength
        }
        // A host that refuses HEAD still states the size of the file in its answer
        // to a single byte, so the download does not stop on the method.
        var ranged = URLRequest(url: url)
        ranged.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        ranged.timeoutInterval = 20
        for (name, value) in headers {
            ranged.setValue(value, forHTTPHeaderField: name)
        }
        let (_, response) = try await URLSession.shared.data(for: ranged)
        guard let http = response as? HTTPURLResponse, http.statusCode < 400 else {
            throw CinemaError(message: "تعذر قراءة حجم الملف")
        }
        if let header = http.value(forHTTPHeaderField: "Content-Range"),
           let raw = header.split(separator: "/").last,
           let total = Int64(raw.trimmingCharacters(in: .whitespaces)), total > 0 {
            return total
        }
        return max(0, http.expectedContentLength)
    }

    /// Cuts the file into four ranges that travel on the background session, so
    /// closing the app no longer stops the transfer. The parts live in the job's
    /// own folder, so a paused or failed transfer continues from what already
    /// landed instead of starting the whole file again.
    private func downloadInParts(
        url: URL,
        total: Int64,
        destination: URL,
        id: String,
        headers: [String: String]
    ) async throws {
        let parts = BackgroundTransfers.parts
        let directory = partsDirectory(for: id)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        func partURL(_ index: Int) -> URL { directory.appendingPathComponent("part-\(index)") }

        func bounds(_ index: Int) -> (from: Int64, to: Int64) {
            let chunk = max(1, total / Int64(parts))
            let from = Int64(index) * chunk
            let to = index == parts - 1 ? total - 1 : from + chunk - 1
            return (from, to)
        }

        func expected(_ index: Int) -> Int64 {
            let (from, to) = bounds(index)
            return to - from + 1
        }

        func onDisk(_ index: Int) -> Int64 {
            let values = try? partURL(index).resourceValues(forKeys: [.fileSizeKey])
            return Int64(values?.fileSize ?? 0)
        }

        // Whatever a previous run left behind counts before anything is requested.
        var present: Int64 = 0
        var missing: [Int] = []
        for index in 0..<parts {
            if onDisk(index) == expected(index) {
                present += expected(index)
            } else {
                missing.append(index)
            }
        }
        if present > 0 {
            update(id) { entry in entry.received = min(entry.total, present) }
        }

        if !missing.isEmpty {
            try await BackgroundTransfers.shared.begin(
                jobKey: CinemaHash.stable(id),
                url: url,
                headers: headers,
                directory: directory,
                total: total,
                missing: missing,
                alreadyLanded: present,
                report: { [weak self] value in
                    Task { @MainActor in
                        self?.update(id) { entry in entry.received = min(entry.total, value) }
                    }
                }
            )
        }

        // One part at a time into the final file, in chunks, keeps memory flat even
        // for a file far larger than the app's budget.
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let handle = try FileHandle(forWritingTo: destination)
        for index in 0..<parts {
            let source = partURL(index)
            guard FileManager.default.fileExists(atPath: source.path) else {
                throw CinemaError(message: "جزء من الملف مفقود، أعد التنزيل")
            }
            let reader = try FileHandle(forReadingFrom: source)
            while true {
                let data = reader.readData(ofLength: 1_048_576)
                if data.isEmpty { break }
                try handle.write(contentsOf: data)
            }
            try reader.close()
            try FileManager.default.removeItem(at: source)
        }
        try handle.close()
        try? FileManager.default.removeItem(at: directory)
    }

    private func downloadWhole(
        url: URL,
        destination: URL,
        id: String,
        headers: [String: String]
    ) async throws {
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let (tmp, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode < 400 else {
            throw CinemaError(message: "تعذر تنزيل الملف")
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: tmp, to: destination)
        update(id) { entry in
            entry.received = entry.total
        }
    }

    private func update(_ id: String, change: (inout DownloadJob) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        var job = jobs[index]
        change(&job)
        jobs[index] = job
    }

    private func save() {
        if let data = try? JSONEncoder().encode(jobs) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    /// Restores the transfers, and answers the ids that were still moving when the
    /// app went away, so the ones iOS kept alive are picked back up instead of
    /// waiting for the viewer to find the resume button.
    @discardableResult
    private func load() -> [String] {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let stored = try? JSONDecoder().decode([DownloadJob].self, from: data) else {
            return []
        }
        let moving = stored.filter { $0.state == "running" || $0.state == "retrying" }
        // Anything that was moving waits as paused until the background session
        // says whether iOS is still fetching it or the parts are all on disk.
        jobs = stored.map { job in
            var copy = job
            if copy.state == "running" || copy.state == "retrying" { copy.state = "paused" }
            return copy
        }
        return moving.map(\.id)
    }
}

/// The downloads tab inside the library.
struct DownloadsView: View {
    @ObservedObject private var manager = DownloadManager.shared
    @State private var playing: CinemaItem?
    @State private var filter = "all"
    @State private var sort = "newest"
    @State private var limit = CinemaxPrefs.downloadLimit

    private var jobs: [DownloadJob] {
        let filtered: [DownloadJob]
        switch filter {
        case "running":
            filtered = manager.jobs.filter { $0.state == "running" || $0.state == "retrying" }
        case "queued": filtered = manager.jobs.filter { $0.state == "queued" }
        case "paused": filtered = manager.jobs.filter { $0.state == "paused" || $0.state == "cancelled" }
        case "done": filtered = manager.jobs.filter { $0.state == "done" }
        default: filtered = manager.jobs
        }
        switch sort {
        case "size": return filtered.sorted { $0.total > $1.total }
        case "name": return filtered.sorted { $0.title.localizedCompare($1.title) == .orderedAscending }
        default: return filtered
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if manager.jobs.isEmpty {
                VStack(spacing: 8) {
                    Text("لا تنزيلات بعد")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("من صفحة أي عمل، اضغط مطوّلًا على المصدر واختر «تنزيل» ليُحفظ على الجهاز.")
                        .font(.system(size: 13))
                        .foregroundStyle(CinemaTheme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 50)
                .padding(.horizontal, 30)
            } else {
                HStack(spacing: 8) {
                    ForEach(
                        [("all", "الكل"), ("running", "الجارية"), ("queued", "في الانتظار"), ("paused", "المتوقفة"), ("done", "المكتملة")],
                        id: \.0
                    ) { entry in
                        Button {
                            Haptics.select()
                            withAnimation(.easeInOut(duration: 0.15)) { filter = entry.0 }
                        } label: {
                            Text(entry.1)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(filter == entry.0 ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background {
                                    Capsule().fill(
                                        filter == entry.0 ? CinemaTheme.accent : Color.white.opacity(0.08)
                                    )
                                }
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                HStack {
                    Text(ArabicCount.text(
                        manager.jobs.count,
                        one: "ملف",
                        two: "ملفان",
                        few: "ملفات",
                        many: "ملفًا"
                    ))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text(totalLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(CinemaTheme.muted)
                    Menu {
                        ForEach([1, 2, 3, 4], id: \.self) { value in
                            Button {
                                Haptics.select()
                                limit = value
                                CinemaxPrefs.setDownloadLimit(value)
                                manager.pump()
                            } label: {
                                Text(value == 1 ? "تنزيل واحد معًا" : "\(value) تنزيلات معًا")
                            }
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "gauge.with.dots.needle.33percent")
                                .font(.system(size: 11, weight: .semibold))
                            Text("\(limit)")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(CinemaTheme.muted)
                    }
                    .accessibilityLabel("عدد التنزيلات معًا")
                    Menu {
                        Button("الأحدث") { sort = "newest" }
                        Button("الأكبر حجمًا") { sort = "size" }
                        Button("الاسم") { sort = "name" }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.accent)
                    }
                    .accessibilityLabel("ترتيب التنزيلات")
                    Menu {
                        Button {
                            Haptics.select()
                            for job in manager.jobs where job.state == "running" {
                                manager.pause(job)
                            }
                        } label: {
                            Label("إيقاف الكل", systemImage: "pause.circle")
                        }
                        Button {
                            Haptics.select()
                            for job in manager.jobs
                            where job.state == "paused" || job.state == "failed" || job.state == "cancelled" {
                                manager.resume(job)
                            }
                        } label: {
                            Label("استكمال الكل", systemImage: "play.circle")
                        }
                        Button {
                            Haptics.select()
                            for job in manager.jobs where job.state == "done" {
                                manager.remove(job)
                            }
                        } label: {
                            Label("مسح المكتملة", systemImage: "checkmark.circle")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    Button {
                        Haptics.tap()
                        for job in manager.jobs { manager.remove(job) }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(CinemaTheme.favourite)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("حذف كل التنزيلات")
                }
                .padding(.bottom, 2)

                if let refusal = manager.refusal, !refusal.isEmpty {
                    // The tap that started nothing says why, instead of looking
                    // like the button is broken.
                    Text(refusal)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(CinemaTheme.favourite)
                        .lineLimit(2)
                }

                ForEach(jobs) { job in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(job.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                // Where it comes from and what it is, so a row
                                // of several files says which is which.
                                Text(sourceLabel(job))
                                    .font(.system(size: 10))
                                    .foregroundStyle(CinemaTheme.muted)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(statusLabel(job))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(job.state == "failed" ? CinemaTheme.favourite : CinemaTheme.accent)
                        }
                        ProgressView(value: job.progress)
                            .tint(CinemaTheme.accent)
                        HStack(spacing: 12) {
                            Text(progressText(job))
                                .font(.system(size: 10))
                                .foregroundStyle(CinemaTheme.muted)
                            if job.state == "running" {
                                Text(speedText(job))
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                Text(etaText(job))
                                    .font(.system(size: 10))
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            Spacer()
                            if job.state == "running" {
                                Button("إيقاف مؤقت") {
                                    Haptics.tap()
                                    manager.pause(job)
                                }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                            }
                            if job.state == "paused" || job.state == "failed" || job.state == "cancelled" {
                                Button("استئناف") {
                                    Haptics.tap()
                                    manager.resume(job)
                                }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(CinemaTheme.accent)
                            }
                            // A waiting file can be pulled to the front of the
                            // queue: the episode the viewer wants next should
                            // not sit behind the four others already moving.
                            if job.state == "queued"
                                || job.state == "paused"
                                || job.state == "failed"
                                || job.state == "cancelled" {
                                Button {
                                    Haptics.select()
                                    manager.bump(job)
                                } label: {
                                    Image(systemName: "arrow.up.to.line")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.muted)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("قدّم في الانتظار")
                            }
                            if job.state == "done", let path = job.filePath {
                                if FileManager.default.fileExists(atPath: path) {
                                    Button("تشغيل") {
                                        Haptics.tap()
                                        // A local file is handed to mpv as a file URL, not
                                        // as a bare path, so a name with spaces still opens.
                                        playing = CinemaItem(
                                            id: URL(fileURLWithPath: path).absoluteString,
                                            type: "movie",
                                            name: job.title,
                                            poster: nil,
                                            background: nil,
                                            releaseInfo: nil,
                                            rating: nil,
                                            overview: nil
                                        )
                                    }
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(CinemaTheme.accent)
                                } else {
                                    Text("الملف مفقود")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(CinemaTheme.favourite)
                                }
                            }
                            Button {
                                manager.remove(job)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 12))
                                    .foregroundStyle(CinemaTheme.favourite)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("حذف هذا التنزيل")
                        }
                    }
                    .padding(14)
                    .background(CinemaTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .padding(.horizontal, 20)
        .fullScreenCover(item: $playing) { item in
            // A downloaded MP4 plays in the system player, where Picture in
            // Picture and the correct shape work without a network; anything
            // else stays with libmpv, which is the engine that reads it. The
            // title travels with it so the place it stopped is written down and
            // the next open resumes there instead of starting again.
            // A film that came with its subtitle opens in libmpv, which reads
            // the text saved beside it; Picture in Picture is the price of the
            // text, and both work without a network.
            if CinemaxPrefs.systemReadable(item.id),
               PlayerScreen.siblingSubtitle(for: item.id) == nil {
                SystemPlayerScreen(title: item.name, url: item.id, item: item, type: "movie")
            } else {
                PlayerScreen(title: item.name, url: item.id, item: item, type: "movie")
            }
        }
    }

    private var totalLabel: String {
        let jobs = manager.jobs
        let total = jobs.reduce(Int64(0)) { $0 + $1.total }
        let running = jobs.filter { $0.state == "running" }.count
        let waiting = jobs.filter { $0.state == "queued" }.count
        let size = String(format: "%.0f MB", Double(total) / 1_048_576)
        if running > 0 && waiting > 0 { return "\(size) · \(running) جارٍ · \(waiting) منتظر" }
        if waiting > 0 { return "\(size) · \(waiting) منتظر" }
        return running > 0 ? "\(size) · \(running) جارٍ" : size
    }

    /// The host and the file's own format, so a row of several files says
    /// which is which.
    private func sourceLabel(_ job: DownloadJob) -> String {
        guard let url = URL(string: job.url) else { return job.sizeLabel }
        let host = url.host ?? ""
        let format = url.pathExtension.uppercased()
        var parts = [host, format].filter { !$0.isEmpty }
        // A file that came with its own subtitle says so, so the viewer knows
        // the text opens offline with it.
        if job.subtitlePath != nil { parts.append("مع ترجمة") }
        return parts.isEmpty ? job.sizeLabel : parts.joined(separator: " · ")
    }

    private func statusLabel(_ job: DownloadJob) -> String {
        switch job.state {
        case "done": return "مكتمل"
        case "failed": return "فشل"
        case "paused": return "متوقف"
        case "retrying": return "إعادة المحاولة…"
        case "queued": return "في الانتظار"
        case "cancelled": return "ملغى"
        default: return "\(Int(job.progress * 100))٪"
        }
    }

    /// How much of the file already landed, in the units a viewer reads.
    private func progressText(_ job: DownloadJob) -> String {
        // A finished file states the room it really takes, which is the number
        // the viewer needs before deleting something to free space.
        if job.state == "done", let path = job.filePath,
           let attributes = try? FileManager.default.attributesOfItem(atPath: path),
           let size = (attributes[.size] as? NSNumber)?.int64Value, size > 0 {
            return String(format: "%.0f MB على الجهاز", Double(size) / 1_048_576)
        }
        guard job.total > 0 else { return job.sizeLabel }
        let done = Double(job.received) / 1_048_576
        let total = Double(job.total) / 1_048_576
        return String(format: "%.0f من %.0f MB", done, total)
    }

    private func speedText(_ job: DownloadJob) -> String {
        guard let speed = manager.speeds[job.id], speed > 0 else { return "" }
        let megabytes = Double(speed) / 1_048_576
        if megabytes >= 1 { return String(format: "%.1f MB/ث", megabytes) }
        return String(format: "%.0f KB/ث", Double(speed) / 1024)
    }

    private func etaText(_ job: DownloadJob) -> String {
        // The live speed is the better number, but one quiet sample used to take
        // the whole line away; the transfer's own average stands in for it.
        var speed = manager.speeds[job.id] ?? 0
        if speed <= 0 { speed = manager.averages[job.id] ?? 0 }
        guard speed > 0, job.total > job.received else { return "" }
        let seconds = Int(Double(job.total - job.received) / Double(speed))
        if seconds < 60 { return "بقي \(seconds) ثانية" }
        let minutes = seconds / 60
        if minutes < 60 { return "بقي \(minutes) دقيقة" }
        return "بقي \(minutes / 60) ساعة و\(minutes % 60) دقيقة"
    }
}



// MARK: - Surface effects
//
// The effects the web UI libraries are known for, written here in SwiftUI with
// nothing beyond what the app already ships: the light that travels along a
// border, the short rule under a heading, the pointer spotlight, the slow aurora
// field and the shimmer sweep. None of them adds a dependency or changes a
// layout — each one is an overlay on a view that already exists — and each reads
// `CinemaxPrefs.reduceMotion`, which keeps the colour and drops the movement.

/// A light that travels around a rounded border, drawn as the border itself.
/// Drop it in an `overlay` of anything with a corner radius.
struct BorderBeam: View {
    var cornerRadius: CGFloat = 16
    var lineWidth: CGFloat = 1.2
    var duration: Double = 4.5

    var body: some View {
        if CinemaxPrefs.reduceMotion {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(CinemaTheme.accent.opacity(0.22), lineWidth: lineWidth)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let turn = (context.date.timeIntervalSinceReferenceDate / duration)
                    .truncatingRemainder(dividingBy: 1)
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.05), lineWidth: lineWidth)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                AngularGradient(
                                    gradient: Gradient(colors: [.clear, CinemaTheme.accent, .clear]),
                                    center: .center,
                                    angle: .degrees(turn * 360)
                                ),
                                lineWidth: lineWidth
                            )
                    }
            }
            .allowsHitTesting(false)
        }
    }
}

/// A short rule under a heading with the same light running through it, so a
/// shelf's title carries the accent instead of an extra block of colour.
struct BeamRule: View {
    var width: CGFloat = 34
    var height: CGFloat = 2.5
    var duration: Double = 5

    var body: some View {
        Capsule(style: .continuous)
            .fill(CinemaTheme.accent.opacity(0.20))
            .frame(width: width, height: height)
            .overlay {
                if !CinemaxPrefs.reduceMotion {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        let turn = (context.date.timeIntervalSinceReferenceDate / duration)
                            .truncatingRemainder(dividingBy: 1)
                        GeometryReader { proxy in
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [.clear, Color.white.opacity(0.9), .clear],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: proxy.size.width * 0.45)
                                .offset(x: -proxy.size.width * 0.45 + proxy.size.width * 1.45 * turn)
                        }
                    }
                    .clipShape(Capsule(style: .continuous))
                }
            }
            .allowsHitTesting(false)
    }
}

/// A soft light that follows the finger over a card. It fades back to the middle
/// when the touch ends, so a shelf of posters stays still until it is touched.
struct SpotlightSurface<Content: View>: View {
    var cornerRadius: CGFloat = CinemaTheme.posterRadius
    var intensity: Double = 0.30
    @ViewBuilder var content: Content

    @State private var point: CGPoint?

    var body: some View {
        content
            .overlay {
                GeometryReader { proxy in
                    let size = CGSize(
                        width: max(proxy.size.width, 1),
                        height: max(proxy.size.height, 1)
                    )
                    let location = point ?? CGPoint(x: size.width / 2, y: -size.height * 0.3)
                    RadialGradient(
                        colors: [CinemaTheme.accent.opacity(intensity), .clear],
                        center: UnitPoint(
                            x: location.x / size.width,
                            y: location.y / size.height
                        ),
                        startRadius: 0,
                        endRadius: max(size.width, size.height) * 0.8
                    )
                    .blendMode(.plusLighter)
                }
                .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in point = value.location }
                    .onEnded { _ in
                        withAnimation(.easeOut(duration: 0.35)) { point = nil }
                    }
            )
    }
}

/// Two or three coloured fields drifting behind a screen, slower and wider than
/// `AmbientGlow`, which stays the header's own light.
struct AuroraField: View {
    var colors: [Color] = [CinemaTheme.accent, Color.blue, Color.purple]

    private var palette: [Color] {
        colors.isEmpty ? [CinemaTheme.accent] : colors
    }

    var body: some View {
        GeometryReader { proxy in
            if CinemaxPrefs.reduceMotion {
                field(in: proxy.size, at: nil)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
                    field(in: proxy.size, at: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func field(in size: CGSize, at seconds: Double?) -> some View {
        ZStack {
            ForEach(Array(palette.enumerated()), id: \.offset) { index, color in
                Circle()
                    .fill(color.opacity(0.26))
                    .frame(width: max(size.width, size.height) * 0.7)
                    .blur(radius: 120)
                    .offset(offset(index: index, in: size, at: phase(for: index, at: seconds)))
            }
        }
    }

    private func phase(for index: Int, at seconds: Double?) -> Double {
        guard let seconds else { return Double(index) * 0.8 }
        return seconds * (0.10 + Double(index) * 0.05) + Double(index) * 2.1
    }

    private func offset(index: Int, in size: CGSize, at phase: Double) -> CGSize {
        guard !CinemaxPrefs.reduceMotion else {
            return CGSize(
                width: size.width * (index == 0 ? -0.22 : 0.24),
                height: size.height * (index == 0 ? -0.20 : 0.05)
            )
        }
        return CGSize(
            width: cos(phase) * size.width * 0.26,
            height: sin(phase) * size.height * 0.20
        )
    }
}

/// A band of light crossing a view, for a skeleton that is still loading.
struct ShimmerSweep: View {
    var duration: Double = 1.8
    var bandWidth: CGFloat = 0.35
    var brightness: Double = 0.16

    var body: some View {
        if CinemaxPrefs.reduceMotion {
            Color.clear
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let turn = (context.date.timeIntervalSinceReferenceDate / duration)
                    .truncatingRemainder(dividingBy: 1)
                GeometryReader { proxy in
                    let band = proxy.size.width * bandWidth
                    LinearGradient(
                        colors: [.clear, Color.white.opacity(brightness), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: band)
                    .offset(x: -band + (proxy.size.width + band * 2) * turn)
                }
            }
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
        }
    }
}


// MARK: - Arabic search

/**
 Arabic search the way a viewer types it.

 «أ» و«إ» و«آ» و«ا» حرف واحد عند القارئ، وكذلك «ى» و«ي»، و«ة» و«ه»، و«ؤ» و«و»،
 و«ئ» و«ي». التشكيل والتطويل لا يُكتبان في البحث أبدًا. لذلك تُطوى حروف النصين
 قبل المقارنة، فيجد «الحفره» عنوان «الحفرة»، و«اسطوره» عنوان «أسطورة»، وهو ما لم
 يفعله `localizedStandardContains` لأنه يقارن الحروف كما هي.
 */
enum CinemaSearchText {
    /// Marks and letters that no viewer distinguishes in a search box.
    private static let folds: [Unicode.Scalar: Unicode.Scalar] = [
        "\u{0623}": "\u{0627}", // أ → ا
        "\u{0625}": "\u{0627}", // إ → ا
        "\u{0622}": "\u{0627}", // آ → ا
        "\u{0671}": "\u{0627}", // ٱ → ا
        "\u{0649}": "\u{064A}", // ى → ي
        "\u{0626}": "\u{064A}", // ئ → ي
        "\u{0629}": "\u{0647}", // ة → ه
        "\u{0624}": "\u{0648}"  // ؤ → و
    ]

    /// One key for one word: folded letters, no diacritics, no tatweel, lowercase.
    static func key(_ raw: String) -> String {
        var out = String.UnicodeScalarView()
        let source = raw.folding(
            options: [.caseInsensitive, .widthInsensitive],
            locale: Locale(identifier: "ar")
        )
        for scalar in source.unicodeScalars {
            // Harakat, tanween, shadda, sukun and the superscript alef: typed by
            // no one, and present in half the titles a provider returns.
            if (0x064B...0x0652).contains(scalar.value) || scalar.value == 0x0670 { continue }
            if scalar.value == 0x0640 { continue } // tatweel
            out.append(folds[scalar] ?? scalar)
        }
        return String(out).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Every word of the query appears in the text, in any order.
    static func matches(_ text: String, _ query: String) -> Bool {
        let words = key(query).split(separator: " ").map(String.init).filter { !$0.isEmpty }
        guard !words.isEmpty else { return true }
        let haystack = key(text)
        return words.allSatisfy { haystack.contains($0) }
    }
}

extension String {
    /// `localizedStandardContains`, with the Arabic folds applied to both sides.
    func searchContains(_ text: String) -> Bool {
        CinemaSearchText.matches(self, text)
    }
}

// MARK: - Genres hub

/// Browsing by genre instead of by source: every genre any installed catalogue
/// declares for films or for series, how many catalogues carry it, and the grid
/// of its titles behind it. A catalogue that declares no genres is left out
/// rather than guessed at, and the page says so when that leaves nothing.
struct CinemaGenresScreen: View {
    @Environment(\.dismiss) private var dismiss
    @State private var type = "movie"
    @State private var query = ""
    @State private var picks: [GenrePick] = []
    @State private var catalogCount = 0
    @State private var loading = true
    @State private var failure: String?
    @State private var opened: GenreTarget?

    /// One genre, and how many of the installed catalogues answer for it.
    struct GenrePick: Identifiable {
        let name: String
        let sources: Int
        var id: String { name }
    }

    /// One genre opened for one type; the two make the identity a sheet needs.
    struct GenreTarget: Identifiable {
        let name: String
        let kind: String
        var id: String { name + ":" + kind }
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: 150), spacing: 12)]
    }

    private var visible: [GenrePick] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return picks }
        return picks.filter { $0.name.searchContains(text) }
    }

    private var title: String { type == "series" ? "أنواع المسلسلات" : "أنواع الأفلام" }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.system(size: 26, weight: .heavy))
                            .foregroundStyle(.white)
                        Text(summary)
                            .font(.system(size: 12))
                            .foregroundStyle(CinemaTheme.muted)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)

                    Picker("النوع", selection: $type) {
                        Text("أفلام").tag("movie")
                        Text("مسلسلات").tag("series")
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .onChange(of: type) { _, _ in
                        Haptics.select()
                        Task { await load() }
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(CinemaTheme.muted)
                        TextField("ابحث عن نوع", text: $query)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14))
                            .foregroundStyle(.white)
                            .autocorrectionDisabled()
                        if !query.isEmpty {
                            Button { query = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(CinemaTheme.muted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(CinemaTheme.elevated.opacity(0.8), in: Capsule())
                    .overlay(Capsule().strokeBorder(CinemaTheme.hairline, lineWidth: 1))
                    .padding(.horizontal, 20)

                    if loading && picks.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().tint(CinemaTheme.accent)
                            Text("جارٍ قراءة أنواع كتالوجاتك…")
                                .font(.system(size: 12))
                                .foregroundStyle(CinemaTheme.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    }

                    if let failure, !loading {
                        VStack(spacing: 10) {
                            Text(failure)
                                .font(.system(size: 13))
                                .foregroundStyle(CinemaTheme.muted)
                                .multilineTextAlignment(.center)
                            Button {
                                Haptics.select()
                                Task { await load() }
                            } label: {
                                Text("أعد المحاولة")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(CinemaTheme.accent, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 30)
                        .padding(.top, 40)
                    }

                    if !visible.isEmpty {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                            ForEach(visible) { pick in
                                genreCard(pick)
                            }
                        }
                        .padding(.horizontal, 20)
                    }

                    Spacer(minLength: 40)
                }
            }
            .background(CinemaTheme.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await load() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("تم") { dismiss() }
                        .foregroundStyle(CinemaTheme.accent)
                }
            }
            .task {
                if picks.isEmpty { await load() }
            }
            .fullScreenCover(item: $opened) { target in
                CinemaGenreScreen(genre: target.name, type: target.kind)
            }
        }
        .preferredColorScheme(.dark)
    }

    /// One genre as a card: its name, and how many catalogues answer for it, so
    /// a genre only one source carries reads differently from a shared one.
    private func genreCard(_ pick: GenrePick) -> some View {
        Button {
            Haptics.tap()
            opened = GenreTarget(name: pick.name, kind: type)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(pick.name)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CinemaTheme.accent)
                }
                Text(pick.sources == 1 ? "مصدر واحد" : "\(pick.sources) مصادر")
                    .font(.system(size: 11))
                    .foregroundStyle(CinemaTheme.muted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                CinemaTheme.surface,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(CinemaTheme.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(CinemaPressStyle())
        .accessibilityLabel("\(pick.name)، \(pick.sources) مصدرًا")
    }

    private var summary: String {
        guard !picks.isEmpty else { return "تُقرأ من كتالوجاتك المنزّلة" }
        return "\(picks.count) نوعًا في \(catalogCount) كتالوجًا"
    }

    /// The genres are read from the manifests themselves: a catalogue that
    /// declares `genre` options is the only thing that can answer for one, so a
    /// genre no catalogue declares is not offered here at all.
    private func load() async {
        loading = true
        failure = nil
        let kind = type
        let profiles = await CinemaAPI.shared.addonProfiles()
        var catalogs = 0
        var counts: [String: Set<String>] = [:]
        for profile in profiles {
            for catalog in profile.catalogs where catalog.type == kind {
                let genres = (catalog.genres ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                guard !genres.isEmpty else { continue }
                catalogs += 1
                for genre in genres {
                    counts[genre, default: []].insert(profile.id)
                }
            }
        }
        picks = counts
            .map { GenrePick(name: $0.key, sources: $0.value.count) }
            .sorted { left, right in
                left.sources == right.sources
                    ? left.name.localizedStandardCompare(right.name) == .orderedAscending
                    : left.sources > right.sources
            }
        catalogCount = catalogs
        if picks.isEmpty {
            failure = "لا كتالوج منزَّل يعلن أنواعًا لهذا القسم. ثبّت إضافة كتالوج من الإعدادات."
        }
        loading = false
    }
}

