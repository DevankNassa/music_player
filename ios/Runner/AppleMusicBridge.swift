import Flutter
import MusicKit
import UIKit

/// Apple Music for the Dart side (lib/services/apple_services.dart):
/// permission, the user's library songs and playlists, and playback through
/// ApplicationMusicPlayer. MusicKit's library requests need iOS 16, so on
/// iOS 15 everything reports Apple Music as unsupported.
final class AppleMusicBridge: NSObject, FlutterPlugin, FlutterStreamHandler {
  private var events: FlutterEventSink?
  private var timer: Timer?

  /// The ids last given to `play`, so events can say which one is playing.
  private var queueIds: [String] = []
  /// The index last reported, kept when the playing entry can't be placed.
  private var lastIndex = 0
  private var wasPlaying = false
  private var endedSent = false

  /// Songs from the last `songs` call, by id, so `play` doesn't refetch them.
  private var known: [String: Any] = [:]

  static func register(with registrar: FlutterPluginRegistrar) {
    let bridge = AppleMusicBridge()
    let channel = FlutterMethodChannel(
      name: "insta_playlist/apple_music", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(bridge, channel: channel)
    FlutterEventChannel(
      name: "insta_playlist/apple_music/events", binaryMessenger: registrar.messenger()
    ).setStreamHandler(bridge)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "openSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      return result(nil)
    case "openSubscribe":
      if let url = URL(string: "https://music.apple.com/subscribe") {
        UIApplication.shared.open(url)
      }
      return result(nil)
    default:
      break
    }
    guard #available(iOS 16.0, *) else { return result(nil) }
    Task { @MainActor in
      do {
        result(try await self.run(call.method, args))
      } catch {
        result(FlutterError(code: "apple_music", message: error.localizedDescription, details: nil))
      }
    }
  }

  @available(iOS 16.0, *)
  @MainActor
  private func run(_ method: String, _ args: [String: Any]) async throws -> Any? {
    let player = ApplicationMusicPlayer.shared
    switch method {
    case "authorization":
      return Self.name(MusicAuthorization.currentStatus)
    case "requestAuthorization":
      return Self.name(await MusicAuthorization.request())
    case "canPlayCatalog":
      return try await MusicSubscription.current.canPlayCatalogContent
    case "playlists":
      return try await libraryPlaylists().map { ["id": $0.id.rawValue, "name": $0.name] }
    case "songs":
      return try await songs(
        library: args["library"] as? Bool ?? true,
        playlistIds: Set(args["playlists"] as? [String] ?? []))
    case "play":
      let ids = args["ids"] as? [String] ?? []
      let index = args["index"] as? Int ?? 0
      try await play(ids: ids, index: index)
      return nil
    case "pause":
      player.pause()
    case "resume":
      try await player.play()
      wasPlaying = true
      startTimer()
    case "stop":
      player.stop()
      queueIds = []
      stopTimer()
    case "next":
      try await player.skipToNextEntry()
    case "previous":
      try await player.skipToPreviousEntry()
    case "seek":
      player.playbackTime = Double(args["ms"] as? Int ?? 0) / 1000
    default:
      throw FlutterMethodNotImplementedError()
    }
    sendEvent()
    return nil
  }

  @available(iOS 16.0, *)
  private static func name(_ status: MusicAuthorization.Status) -> String {
    switch status {
    case .authorized: return "authorized"
    case .denied: return "denied"
    case .restricted: return "restricted"
    case .notDetermined: return "notDetermined"
    @unknown default: return "denied"
    }
  }

  @available(iOS 16.0, *)
  private func libraryPlaylists() async throws -> [Playlist] {
    var request = MusicLibraryRequest<Playlist>()
    request.limit = 100
    var batch = try await request.response().items
    var all = Array(batch)
    while batch.hasNextBatch, all.count < 1000, let next = try await batch.nextBatch() {
      all += next
      batch = next
    }
    return all
  }

  @available(iOS 16.0, *)
  private func songs(library: Bool, playlistIds: Set<String>) async throws -> [[String: Any?]] {
    var out: [Song] = []
    var seen = Set<String>()
    func add(_ song: Song) {
      if seen.insert(song.id.rawValue).inserted { out.append(song) }
    }
    if library {
      var request = MusicLibraryRequest<Song>()
      request.limit = 500
      var batch = try await request.response().items
      batch.forEach(add)
      while batch.hasNextBatch, out.count < 20000, let next = try await batch.nextBatch() {
        next.forEach(add)
        batch = next
      }
    }
    if !playlistIds.isEmpty {
      for playlist in try await libraryPlaylists() where playlistIds.contains(playlist.id.rawValue) {
        let detailed = try await playlist.with([.tracks])
        for track in detailed.tracks ?? [] {
          if case .song(let song) = track { add(song) }
        }
      }
    }
    known = Dictionary(out.map { ($0.id.rawValue, $0 as Any) }, uniquingKeysWith: { a, _ in a })
    let calendar = Calendar(identifier: .gregorian)
    return out.map { song -> [String: Any?] in
      // What the Tag tab suggests tags from: Apple Music songs can't be
      // listened to, so their genres, year and rating stand in.
      var m: [String: Any?] = [
        "id": song.id.rawValue, "title": song.title, "artist": song.artistName, "isrc": song.isrc,
        "album": song.albumTitle,
        "genres": song.genreNames.filter { $0 != "Music" },
        "explicit": song.contentRating == .explicit,
        // Whether Apple has lyrics for it: a song with lyrics is never
        // suggested as instrumental.
        "lyrics": song.hasLyrics,
      ]
      if let date = song.releaseDate { m["year"] = calendar.component(.year, from: date) }
      return m
    }
  }

  @available(iOS 16.0, *)
  @MainActor
  private func play(ids: [String], index: Int) async throws {
    var songs = ids.compactMap { known[$0] as? Song }
    if songs.count != ids.count {
      // Not seen since launch: look them up in the library.
      var request = MusicLibraryRequest<Song>()
      request.filter(matching: \.id, memberOf: ids.map { MusicItemID($0) })
      let found = try await request.response().items
      for song in found { known[song.id.rawValue] = song }
      songs = ids.compactMap { known[$0] as? Song }
    }
    guard !songs.isEmpty else {
      throw NSError(
        domain: "AppleMusic", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Those songs aren't in your Apple Music library"])
    }
    queueIds = songs.map { $0.id.rawValue }
    lastIndex = 0
    let start = songs[min(max(index, 0), songs.count - 1)]
    let player = ApplicationMusicPlayer.shared
    player.queue = ApplicationMusicPlayer.Queue(for: songs, startingAt: start)
    try await player.play()
    wasPlaying = true
    endedSent = false
    startTimer()
  }

  // MARK: Events

  func onListen(withArguments _: Any?, eventSink: @escaping FlutterEventSink) -> FlutterError? {
    events = eventSink
    return nil
  }

  func onCancel(withArguments _: Any?) -> FlutterError? {
    events = nil
    return nil
  }

  private func startTimer() {
    guard timer == nil else { return }
    timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
      self?.sendEvent()
    }
  }

  private func stopTimer() {
    timer?.invalidate()
    timer = nil
  }

  /// Where the playing entry is in the ids given to `play`. The player
  /// often swaps a library song for its catalogue version once it plays,
  /// so its id no longer matches; the entry's place in the queue (built
  /// from those ids, in order) still does.
  @available(iOS 16.0, *)
  private static func index(
    of entry: ApplicationMusicPlayer.Queue.Entry?, song: Song?,
    in queue: ApplicationMusicPlayer.Queue, ids: [String]
  ) -> Int? {
    if let song, let i = ids.firstIndex(of: song.id.rawValue) { return i }
    guard let entry, let i = queue.entries.firstIndex(where: { $0.id == entry.id }) else {
      return nil
    }
    let position = queue.entries.distance(from: queue.entries.startIndex, to: i)
    return position < ids.count ? position : nil
  }

  private func sendEvent() {
    guard #available(iOS 16.0, *), !queueIds.isEmpty else { return }
    let player = ApplicationMusicPlayer.shared
    let entry = player.queue.currentEntry
    var current: Song?
    if case .song(let song)? = entry?.item { current = song }
    let index = Self.index(of: entry, song: current, in: player.queue, ids: queueIds) ?? lastIndex
    lastIndex = index
    let playing = player.state.playbackStatus == .playing
    let position = player.playbackTime
    let duration = current?.duration ?? 0
    // The queue ran out: the player stops, or pauses at the end of the
    // last song.
    var ended = false
    if wasPlaying && !playing && !endedSent && index == queueIds.count - 1 {
      ended = player.state.playbackStatus == .stopped || (duration > 0 && position >= duration - 1.5)
    }
    if ended {
      endedSent = true
      stopTimer()
    }
    wasPlaying = playing
    events?([
      "index": index,
      "playing": playing,
      "position": Int(position * 1000),
      "duration": Int(duration * 1000),
      "ended": ended,
    ])
  }
}

private struct FlutterMethodNotImplementedError: Error {}
