import CryptoKit
import Foundation

/// One atomic compare-and-swap for both the panel and the command line.
/// The lock lives beside the JSON because each write replaces the JSON inode.
enum Store {
  enum Failure: LocalizedError {
    case conflict
    var errorDescription: String? { L("收藏已更改，请重新搜索。") }
  }
  struct Snapshot {
    let library: Library
    let revision: String
  }
  static func bytes(_ url: URL) throws -> Data? {
    do { return try Data(contentsOf: url) } catch let error as CocoaError
      where error.code == .fileReadNoSuchFile
    { return nil }
  }
  static func digest(_ data: Data?) -> String {
    guard let data else { return "empty" }
    return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }
  static func read(_ url: URL) throws -> Snapshot {
    let data = try bytes(url)
    return Snapshot(library: try data.map(Library.decode) ?? Library(), revision: digest(data))
  }
  static func commit(_ next: Library, to url: URL, expected: String) throws -> String {
    let directory = url.deletingLastPathComponent()
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let fd = open(
      directory.appending(path: ".library.lock").path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC,
      0o600)
    guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    defer { close(fd) }
    guard flock(fd, LOCK_EX) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    let current = try bytes(url)
    guard digest(current) == expected else { throw Failure.conflict }
    if current != nil { try Library.backUp(url) }
    return digest(try next.write(url))
  }
}
