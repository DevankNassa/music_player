import AVFoundation
import Flutter
import MusicKit
import UIKit

#if canImport(FoundationModels)
import FoundationModels
#endif
#if canImport(MusicUnderstanding)
import MusicUnderstanding
#endif
#if canImport(ShazamKit)
import ShazamKit
#endif

/// Apple Intelligence for lib/services/apple_services.dart:
/// - "Ask for a mix" and tag picks with the on-device Foundation Model
///   (iOS 26, Apple Intelligence on);
/// - what a song sounds like with Music Understanding (iOS 27);
/// - which song a file is, with ShazamKit (iOS 17), then its genre, year,
///   rating and lyrics from the Apple Music catalogue.
/// The models only ever choose from the user's own tags and run on the
/// iPhone. Shazam gets a fingerprint of 12 seconds of the song, never the
/// audio. Built with an older SDK, each reports itself unavailable.
final class Intelligence: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "insta_playlist/intelligence", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(Intelligence(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    Task {
      do {
        let value = try await self.run(call.method, args)
        await MainActor.run { result(value) }
      } catch {
        await MainActor.run {
          result(FlutterError(code: "intelligence", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  private func run(_ method: String, _ args: [String: Any]) async throws -> Any? {
    switch method {
    case "askAvailability":
      return Self.askAvailability()
    case "askForMix":
      return try await askForMix(
        request: args["request"] as? String ?? "", tags: args["tags"] as? [String] ?? [])
    case "pickTags":
      return try await pickTags(args)
    case "canAnalyze":
      return Self.canAnalyze
    case "analyze":
      guard let path = args["path"] as? String else { return nil }
      return try await analyze(path: path)
    case "canIdentify":
      return Self.canIdentify
    case "identify":
      guard let path = args["path"] as? String else { return nil }
      return try await identify(path: path)
    default:
      return nil
    }
  }

  // MARK: Foundation Models

  private static func askAvailability() -> String {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *) {
      switch SystemLanguageModel.default.availability {
      case .available:
        return "available"
      case .unavailable(let reason):
        switch reason {
        case .deviceNotEligible: return "notEligible"
        case .appleIntelligenceNotEnabled: return "notEnabled"
        case .modelNotReady: return "notReady"
        @unknown default: return "unsupported"
        }
      }
    }
    #endif
    return "unsupported"
  }

  /// {only, any, never}, each a list of the user's tags; nil when the model
  /// can't run.
  private func askForMix(request: String, tags: [String]) async throws -> [String: [String]]? {
    #if canImport(FoundationModels)
    if #available(iOS 26.0, *), Self.askAvailability() == "available", !tags.isEmpty {
      let json = try await respond(
        instructions: """
          You turn a request for music into a mix for a music app. The user's songs are \
          tagged with their own tags, and you can only use those tags, exactly as written. \
          Put a tag in "only" if every song must have it, in "any" if songs should have at \
          least one of those, and in "never" if songs with it must be left out. Use as few \
          tags as you need, at most six in all. If no tag fits, return empty lists.
          """,
        prompt: "Request: \(request)",
        tags: tags,
        lists: [
          ("only", "Tags every song must have"),
          ("any", "Songs should have at least one of these"),
          ("never", "Leave out songs with these"),
        ])
      return [
        "only": json["only"] ?? [],
        "any": json["any"] ?? [],
        "never": json["never"] ?? [],
      ]
    }
    #endif
    return nil
  }

  private func pickTags(_ args: [String: Any]) async throws -> [String] {
    #if canImport(FoundationModels)
    let tags = args["tags"] as? [String] ?? []
    if #available(iOS 26.0, *), Self.askAvailability() == "available", !tags.isEmpty {
      var about = "Song: \(args["title"] as? String ?? "Unknown")"
      if let artist = args["artist"] as? String { about += " by \(artist)" }
      if let album = args["album"] as? String, !album.isEmpty { about += "\nAlbum: \(album)" }
      if let genres = args["genres"] as? [String], !genres.isEmpty {
        about += "\nGenre: \(genres.joined(separator: ", "))"
      }
      if let year = args["year"] as? Int { about += "\nReleased: \(year)" }
      if let f = args["features"] as? [String: Any] {
        if let bpm = f["bpm"] as? Double { about += "\nTempo: \(Int(bpm)) bpm" }
        if let energy = f["energy"] as? Double { about += "\nEnergy (0 to 1): \(energy)" }
      }
      let json = try await respond(
        instructions: """
          You suggest tags for a song in a music app, choosing only from the user's own \
          tags. Pick at most two that clearly fit what you know about the song. Never pick a \
          tag that names an artist, person or place unless the song's title or artist names \
          it too. Never pick a tag about vocals or lyrics. Most of the time the right answer \
          is none: pick none if you aren't sure.
          """,
        prompt: about,
        tags: tags,
        lists: [("tags", "Tags that fit this song")])
      return json["tags"] ?? []
    }
    #endif
    return []
  }

  #if canImport(FoundationModels)
  /// Asks the on-device model for an object of tag lists, each list only
  /// allowed to hold [tags].
  @available(iOS 26.0, *)
  private func respond(
    instructions: String, prompt: String, tags: [String], lists: [(String, String)]
  ) async throws -> [String: [String]] {
    let tag = DynamicGenerationSchema(
      name: "Tag", description: "One of the user's tags", anyOf: tags)
    let root = DynamicGenerationSchema(
      name: "Answer",
      description: "Tag lists",
      properties: lists.map { name, description in
        DynamicGenerationSchema.Property(
          name: name,
          description: description,
          schema: DynamicGenerationSchema(
            arrayOf: DynamicGenerationSchema(referenceTo: "Tag"),
            minimumElements: 0,
            maximumElements: 6))
      })
    let schema = try GenerationSchema(root: root, dependencies: [tag])
    let session = LanguageModelSession(instructions: instructions)
    let response = try await session.respond(to: prompt, schema: schema)
    let data = Data(response.content.jsonString.utf8)
    let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    let allowed = Set(tags)
    var out: [String: [String]] = [:]
    for (name, _) in lists {
      out[name] = (object[name] as? [String] ?? []).filter(allowed.contains)
    }
    return out
  }
  #endif

  // MARK: Shazam

  private static var canIdentify: Bool {
    #if canImport(ShazamKit)
    if #available(iOS 17.0, *) { return true }
    #endif
    return false
  }

  /// {matched: false}, or {matched: true, title, artist, isrc, appleMusicId,
  /// genres, explicit, and from the Apple Music catalogue when the user has
  /// connected Apple Music: album, year, lyrics}. Nil when ShazamKit isn't
  /// available. Throws when Shazam can't be reached, so it's tried again.
  private func identify(path: String) async throws -> [String: Any?]? {
    #if canImport(ShazamKit)
    if #available(iOS 17.0, *) {
      let signature = try Self.signature(path: path)
      switch await SHSession().result(from: signature) {
      case .noMatch:
        return ["matched": false]
      case .error(let error, _):
        throw error
      case .match(let match):
        guard let item = match.mediaItems.first else { return ["matched": false] }
        var m: [String: Any?] = [
          "matched": true,
          "title": item.title,
          "artist": item.artist,
          "isrc": item.isrc,
          "appleMusicId": item.appleMusicID,
          "genres": item.genres.filter { $0 != "Music" },
          "explicit": item.explicitContent,
        ]
        if let song = await Self.catalogSong(id: item.appleMusicID, isrc: item.isrc) {
          m["album"] = song.albumTitle
          if let date = song.releaseDate {
            m["year"] = Calendar(identifier: .gregorian).component(.year, from: date)
          }
          m["lyrics"] = song.hasLyrics
          if song.contentRating == .explicit { m["explicit"] = true }
          if item.genres.isEmpty { m["genres"] = song.genreNames.filter { $0 != "Music" } }
        }
        return m
      @unknown default:
        return ["matched": false]
      }
    }
    #endif
    return nil
  }

  #if canImport(ShazamKit)
  /// A Shazam fingerprint of 12 seconds from a third of the way into the
  /// file (past most intros), as mono 44.1 kHz audio.
  @available(iOS 17.0, *)
  private static func signature(path: String) throws -> SHSignature {
    let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
    let format = file.processingFormat
    let length = file.length
    let want = AVAudioFramePosition(min(Double(length), 12 * format.sampleRate))
    file.framePosition = max(0, min(length / 3, length - want))
    guard
      let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(want)),
      let target = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 44100, channels: 1, interleaved: false),
      let converter = AVAudioConverter(from: format, to: target),
      let output = AVAudioPCMBuffer(
        pcmFormat: target,
        frameCapacity: AVAudioFrameCount(Double(want) * 44100 / format.sampleRate) + 4096)
    else {
      throw NSError(
        domain: "Shazam", code: 1, userInfo: [NSLocalizedDescriptionKey: "Can't read this file"])
    }
    try file.read(into: input, frameCount: AVAudioFrameCount(want))
    var fed = false
    var error: NSError?
    _ = converter.convert(to: output, error: &error) { _, status in
      if fed {
        status.pointee = .endOfStream
        return nil
      }
      fed = true
      status.pointee = .haveData
      return input
    }
    if let error { throw error }
    let generator = SHSignatureGenerator()
    try generator.append(output, at: nil)
    return generator.signature()
  }
  #endif

  /// The Apple Music catalogue's song, by id or else ISRC. Needs Apple
  /// Music connected (MusicKit permission); nil without it.
  @available(iOS 16.0, *)
  private static func catalogSong(id: String?, isrc: String?) async -> MusicKit.Song? {
    guard MusicAuthorization.currentStatus == .authorized else { return nil }
    do {
      if let id {
        let request = MusicCatalogResourceRequest<MusicKit.Song>(
          matching: \.id, equalTo: MusicItemID(id))
        if let song = try await request.response().items.first { return song }
      }
      if let isrc {
        let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.isrc, equalTo: isrc)
        return try await request.response().items.first
      }
    } catch {}
    return nil
  }

  // MARK: Music Understanding

  private static var canAnalyze: Bool {
    #if canImport(MusicUnderstanding)
    if #available(iOS 27.0, *) { return true }
    #endif
    return false
  }

  /// {bpm, energy 0–1, vocals 0–1, loudness LUFS} for the file at [path].
  private func analyze(path: String) async throws -> [String: Double]? {
    #if canImport(MusicUnderstanding)
    if #available(iOS 27.0, *) {
      let asset = AVURLAsset(url: URL(fileURLWithPath: path))
      let length = try await asset.load(.duration).seconds
      let session = try await MusicUnderstandingSession(asset: asset)
      let result = try await session.analyze(for: [.rhythm, .loudness, .pace, .instrumentActivity])
      var out: [String: Double] = [:]
      if let bpm = result.rhythm?.beatsPerMinute { out["bpm"] = Double(bpm) }
      if let loudness = result.loudness { out["loudness"] = Double(loudness.integrated.value) }
      if let pace = result.pace, !pace.ranges.isEmpty {
        // Time-weighted average pace over the song.
        var total = 0.0
        var weighted = 0.0
        for range in pace.ranges {
          let seconds = range.range.duration.seconds
          guard seconds.isFinite, seconds > 0 else { continue }
          total += seconds
          weighted += seconds * Double(range.value)
        }
        if total > 0 { out["energy"] = min(max(weighted / total, 0), 1) }
      }
      if let activity = result.instrumentActivity, length.isFinite, length > 0 {
        let sung = (activity.ranges[.vocal] ?? []).reduce(0.0) { $0 + $1.duration.seconds }
        out["vocals"] = min(max(sung / length, 0), 1)
      }
      return out
    }
    #endif
    return nil
  }
}
