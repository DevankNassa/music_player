import CloudKit
import Flutter
import UIKit

/// Tags of Apple Music songs in the user's private iCloud database, for
/// lib/services/apple_services.dart. One "SongTags" record per song in the
/// custom zone "Tags": record name and `key` are the song's key
/// (`isrc:<code>` or `id:<Apple Music id>`), `tags` its tag list and
/// `modified` when they last changed. The newer change wins (done in Dart).
final class CloudTags: NSObject, FlutterPlugin {
  private static let containerId = "iCloud.com.devanknassa.instantPlaylist"
  private static let recordType = "SongTags"
  private let zoneId = CKRecordZone.ID(zoneName: "Tags", ownerName: CKCurrentUserDefaultName)
  private lazy var database = CKContainer(identifier: Self.containerId).privateCloudDatabase
  private var zoneReady = false

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "insta_playlist/cloud_tags", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(CloudTags(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "status":
      CKContainer(identifier: Self.containerId).accountStatus { status, _ in
        let name: String
        switch status {
        case .available: name = "available"
        case .noAccount: name = "noAccount"
        case .restricted: name = "restricted"
        default: name = "unknown"
        }
        DispatchQueue.main.async { result(name) }
      }
    case "fetchAll":
      ensureZone { error in
        if let error { return self.fail(result, error) }
        self.fetchAll(token: nil, into: []) { records, error in
          if let error { return self.fail(result, error) }
          DispatchQueue.main.async { result(records) }
        }
      }
    case "save":
      guard let key = args["key"] as? String else { return result(nil) }
      let tags = args["tags"] as? [String] ?? []
      let modified = Date(
        timeIntervalSince1970: Double(args["modified"] as? Int ?? 0) / 1000)
      ensureZone { error in
        if let error { return self.fail(result, error) }
        self.save(key: key, tags: tags, modified: modified) { error in
          if let error { return self.fail(result, error) }
          DispatchQueue.main.async { result(nil) }
        }
      }
    case "openSettings":
      // There's no public link to the iCloud pane; the app's own Settings
      // page is the closest.
      if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func fail(_ result: @escaping FlutterResult, _ error: Error) {
    DispatchQueue.main.async {
      result(FlutterError(code: "icloud", message: error.localizedDescription, details: nil))
    }
  }

  /// Creates the "Tags" zone the first time; saving an existing zone is a
  /// no-op.
  private func ensureZone(_ done: @escaping (Error?) -> Void) {
    if zoneReady { return done(nil) }
    let op = CKModifyRecordZonesOperation(
      recordZonesToSave: [CKRecordZone(zoneID: zoneId)], recordZoneIDsToDelete: nil)
    op.modifyRecordZonesResultBlock = { result in
      switch result {
      case .success:
        self.zoneReady = true
        done(nil)
      case .failure(let error):
        done(error)
      }
    }
    op.qualityOfService = .userInitiated
    database.add(op)
  }

  private func fetchAll(
    token: CKServerChangeToken?, into records: [[String: Any]],
    _ done: @escaping ([[String: Any]], Error?) -> Void
  ) {
    var records = records
    var nextToken: CKServerChangeToken?
    var moreComing = false
    let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
    config.previousServerChangeToken = token
    let op = CKFetchRecordZoneChangesOperation(
      recordZoneIDs: [zoneId], configurationsByRecordZoneID: [zoneId: config])
    op.recordWasChangedBlock = { _, result in
      guard case .success(let record) = result,
            let key = record["key"] as? String
      else { return }
      let modified = record["modified"] as? Date ?? record.modificationDate ?? Date(timeIntervalSince1970: 0)
      records.append([
        "key": key,
        "tags": record["tags"] as? [String] ?? [],
        "modified": Int(modified.timeIntervalSince1970 * 1000),
      ])
    }
    op.recordZoneFetchResultBlock = { _, result in
      if case .success(let info) = result {
        nextToken = info.serverChangeToken
        moreComing = info.moreComing
      }
    }
    op.fetchRecordZoneChangesResultBlock = { result in
      switch result {
      case .failure(let error):
        done(records, error)
      case .success:
        if moreComing, let nextToken {
          self.fetchAll(token: nextToken, into: records, done)
        } else {
          done(records, nil)
        }
      }
    }
    op.qualityOfService = .userInitiated
    database.add(op)
  }

  private func save(
    key: String, tags: [String], modified: Date, _ done: @escaping (Error?) -> Void
  ) {
    let record = CKRecord(
      recordType: Self.recordType, recordID: CKRecord.ID(recordName: key, zoneID: zoneId))
    record["key"] = key as CKRecordValue
    record["tags"] = tags as CKRecordValue
    record["modified"] = modified as CKRecordValue
    let op = CKModifyRecordsOperation(recordsToSave: [record], recordIDsToDelete: nil)
    // Overwrite whatever is on the server; Dart already picked the newer.
    op.savePolicy = .allKeys
    op.modifyRecordsResultBlock = { result in
      switch result {
      case .success: done(nil)
      case .failure(let error): done(error)
      }
    }
    op.qualityOfService = .userInitiated
    database.add(op)
  }
}
