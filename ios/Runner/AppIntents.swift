import AppIntents
import Flutter
import UIKit

/// Siri, Shortcuts and the Action button. The intents hand the request to
/// Dart (lib/state/siri_controller.dart) over the "insta_playlist/siri"
/// channel and say back what Dart answers. Dart sends the tag and saved-mix
/// names it knows, kept in UserDefaults so Siri can list them even before
/// the app runs.
final class SiriBridge: NSObject, FlutterPlugin {
  static let shared = SiriBridge()
  static let tagsKey = "siriTags"
  static let mixesKey = "siriMixes"

  private var channel: FlutterMethodChannel?
  /// Dart has set its handler and can take requests.
  private var ready = false

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "insta_playlist/siri", binaryMessenger: registrar.messenger())
    shared.channel = channel
    shared.ready = false
    registrar.addMethodCallDelegate(shared, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "ready":
      ready = true
      result(nil)
    case "update":
      let args = call.arguments as? [String: Any] ?? [:]
      let defaults = UserDefaults.standard
      defaults.set(args["tags"] as? [String] ?? [], forKey: Self.tagsKey)
      defaults.set(args["mixes"] as? [[String: String]] ?? [], forKey: Self.mixesKey)
      if #available(iOS 17.0, *) {
        InstantPlaylistShortcuts.updateAppShortcutParameters()
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Sends [method] to Dart, waiting up to ten seconds for the app to start,
  /// and returns what Siri should say.
  func send(_ method: String, _ args: [String: Any] = [:]) async -> String {
    for _ in 0..<100 {
      if await MainActor.run(body: { self.ready && self.channel != nil }) { break }
      try? await Task.sleep(nanoseconds: 100_000_000)
    }
    return await withCheckedContinuation { continuation in
      DispatchQueue.main.async {
        guard self.ready, let channel = self.channel else {
          continuation.resume(returning: "Open Instant Playlist and try again.")
          return
        }
        channel.invokeMethod(method, arguments: args) { reply in
          continuation.resume(returning: reply as? String ?? "Something went wrong in Instant Playlist.")
        }
      }
    }
  }

  static var tags: [String] {
    UserDefaults.standard.stringArray(forKey: tagsKey) ?? []
  }

  static var mixes: [(id: String, name: String)] {
    (UserDefaults.standard.array(forKey: mixesKey) as? [[String: String]] ?? []).compactMap {
      guard let id = $0["id"], let name = $0["name"] else { return nil }
      return (id, name)
    }
  }
}

private func matches(_ name: String, _ query: String) -> Bool {
  name.localizedCaseInsensitiveContains(query.trimmingCharacters(in: .whitespaces))
}

// MARK: Entities

@available(iOS 17.0, *)
struct MixEntity: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Saved mix"
  static var defaultQuery = MixQuery()

  var id: String
  var name: String

  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

@available(iOS 17.0, *)
struct MixQuery: EntityStringQuery {
  private var all: [MixEntity] { SiriBridge.mixes.map { MixEntity(id: $0.id, name: $0.name) } }

  func entities(for identifiers: [String]) async throws -> [MixEntity] {
    all.filter { identifiers.contains($0.id) }
  }

  func entities(matching string: String) async throws -> [MixEntity] {
    all.filter { matches($0.name, string) }
  }

  func suggestedEntities() async throws -> [MixEntity] { all }
}

@available(iOS 17.0, *)
struct TagEntity: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "Tag"
  static var defaultQuery = TagQuery()

  /// The tag itself.
  var id: String

  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(id)") }
}

@available(iOS 17.0, *)
struct TagQuery: EntityStringQuery {
  private var all: [TagEntity] { SiriBridge.tags.map { TagEntity(id: $0) } }

  func entities(for identifiers: [String]) async throws -> [TagEntity] {
    identifiers.map { TagEntity(id: $0) }
  }

  func entities(matching string: String) async throws -> [TagEntity] {
    all.filter { matches($0.id, string) }
  }

  func suggestedEntities() async throws -> [TagEntity] { all }
}

// MARK: Intents

@available(iOS 17.0, *)
struct PlayMixIntent: AppIntent {
  static var title: LocalizedStringResource = "Play a mix"
  static var description = IntentDescription("Plays one of your saved mixes, shuffled.")
  // Flutter runs in the app, so playback starts it.
  static var openAppWhenRun = true

  @Parameter(title: "Mix")
  var mix: MixEntity

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let reply = await SiriBridge.shared.send("playMix", ["mixId": mix.id])
    return .result(dialog: "\(reply)")
  }
}

@available(iOS 17.0, *)
struct PlayTagsIntent: AppIntent {
  static var title: LocalizedStringResource = "Play songs by tag"
  static var description = IntentDescription(
    "Plays songs with a tag, optionally leaving out songs with others.")
  static var openAppWhenRun = true

  @Parameter(title: "Tag")
  var tag: TagEntity

  @Parameter(title: "Also needs", default: [])
  var also: [TagEntity]

  @Parameter(title: "Never play", default: [])
  var never: [TagEntity]

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let reply = await SiriBridge.shared.send(
      "playMix",
      [
        "only": [tag.id] + also.map(\.id),
        "never": never.map(\.id),
      ])
    return .result(dialog: "\(reply)")
  }
}

@available(iOS 17.0, *)
struct ShuffleLibraryIntent: AppIntent {
  static var title: LocalizedStringResource = "Shuffle my library"
  static var description = IntentDescription("Plays every song in a random order.")
  static var openAppWhenRun = true

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let reply = await SiriBridge.shared.send("shuffle")
    return .result(dialog: "\(reply)")
  }
}

@available(iOS 17.0, *)
struct TagSongIntent: AppIntent {
  static var title: LocalizedStringResource = "Tag this song"
  static var description = IntentDescription("Adds a tag to the song that's playing.")
  // The app is already running while it plays music.
  static var openAppWhenRun = false

  @Parameter(title: "Tag")
  var tag: TagEntity

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let reply = await SiriBridge.shared.send("tag", ["tag": tag.id])
    return .result(dialog: "\(reply)")
  }
}

@available(iOS 17.0, *)
struct InstantPlaylistShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: PlayMixIntent(),
      phrases: [
        "Play \(\.$mix) in \(.applicationName)",
        "Play my \(\.$mix) mix in \(.applicationName)",
        "Play a mix in \(.applicationName)",
      ],
      shortTitle: "Play a mix",
      systemImageName: "slider.vertical.3")
    AppShortcut(
      intent: PlayTagsIntent(),
      phrases: [
        "Play \(\.$tag) songs in \(.applicationName)",
        "Play \(\.$tag) in \(.applicationName)",
      ],
      shortTitle: "Play by tag",
      systemImageName: "tag")
    AppShortcut(
      intent: TagSongIntent(),
      phrases: [
        "Tag this song in \(.applicationName)",
        "Tag this song as \(\.$tag) in \(.applicationName)",
      ],
      shortTitle: "Tag this song",
      systemImageName: "tag.circle")
    AppShortcut(
      intent: ShuffleLibraryIntent(),
      phrases: [
        "Shuffle \(.applicationName)",
        "Shuffle my library in \(.applicationName)",
      ],
      shortTitle: "Shuffle library",
      systemImageName: "shuffle")
  }
}
