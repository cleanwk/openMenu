import Foundation
import SwiftUI

enum Kind: String, Codable, CaseIterable {
  case prompt, link
  var label: String { self == .prompt ? L("提示词") : L("链接") }
  var symbol: String { self == .prompt ? "text.quote" : "link" }
}

struct Entry: Codable, Identifiable, Equatable {
  var id = UUID()
  var kind: Kind = .prompt
  var title = ""
  var content = ""
  var category = ""
  var pinned = false

  var url: URL? {
    guard kind == .link, let value = URL(string: content.trim),
      ["https", "http"].contains(value.scheme?.lowercased()),
      let host = value.host, !host.isEmpty
    else { return nil }
    return value
  }

  var suggestedTitle: String {
    if kind == .link { return url?.host ?? "" }
    return String(content.drop(while: \.isWhitespace).prefix(36).prefix(while: { !$0.isNewline }))
      .trim
  }

  var normalized: Entry {
    var copy = self
    copy.title = title.trim.isEmpty ? suggestedTitle : title.trim
    copy.category = category.trim
    if kind == .link { copy.content = content.trim }
    return copy
  }

  var valid: Bool { kind == .prompt ? content.contains { !$0.isWhitespace } : url != nil }
}

extension String {
  var trim: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  var folded: String {
    folding(
      options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive],
      locale: Locale(identifier: "en_US_POSIX"))
  }
}

struct Library: Codable, Equatable {
  static var location: URL {
    URL.applicationSupportDirectory.appending(path: "OpenMenu/library.json")
  }
  private(set) var entries = [Entry]()
  private(set) var categories = [String]()
  private var version = 1
  private(set) var submenus: Set<String>?

  mutating func setGroup(_ old: String, name: String, submenu: Bool) {
    let value = name.trim
    guard !value.isEmpty, old == value || !categories.contains(value) else { return }
    if old.isEmpty { categories.append(value) } else if old != value { rename(old, to: value) }
    if submenu {
      if submenus == nil { submenus = [] }
      submenus?.insert(value)
    } else {
      submenus?.remove(value)
    }
  }
  mutating func reorderGroups(_ indices: IndexSet, to target: Int) {
    categories.move(fromOffsets: indices, toOffset: target)
  }
  mutating func reorder(_ items: [Entry], from indices: IndexSet, to target: Int) {
    let ids = Set(items.map(\.id))
    let positions = entries.indices.filter { ids.contains(entries[$0].id) }
    guard positions.count == items.count else { return }
    var sorted = items
    sorted.move(fromOffsets: indices, toOffset: target)
    for (pos, item) in zip(positions, sorted) { entries[pos] = item }
  }

  // Apply validated, metadata-only patches in a single pass over the library.
  mutating func organize(_ updates: [Entry]) {
    var folders = Set(categories)
    for row in updates where !row.category.isEmpty && folders.insert(row.category).inserted {
      categories.append(row.category)
    }
    let patches = Dictionary(uniqueKeysWithValues: updates.map { ($0.id, $0) })
    for i in entries.indices {
      if let patch = patches[entries[i].id] {
        entries[i].title = patch.title
        entries[i].category = patch.category
        entries[i].pinned = patch.pinned
      }
    }
  }

  mutating func save(_ entry: Entry) {
    let item = entry.normalized
    if !item.category.isEmpty, !categories.contains(item.category) {
      categories.append(item.category)
    }
    if let index = entries.firstIndex(where: { $0.id == item.id }) {
      entries[index] = item
    } else {
      entries.insert(item, at: 0)
    }
  }

  mutating func remove(_ id: UUID) {
    entries.removeAll { $0.id == id }
  }

  mutating func rename(_ old: String, to new: String) {
    guard let i = categories.firstIndex(of: old), !categories.contains(new.trim) else { return }
    if submenus?.remove(old) != nil, !new.trim.isEmpty { submenus?.insert(new.trim) }
    if new.trim.isEmpty { categories.remove(at: i) } else { categories[i] = new.trim }
    for j in entries.indices where entries[j].category == old { entries[j].category = new.trim }
  }

  static func load(_ url: URL) throws -> Library {
    try decode(Data(contentsOf: url))
  }

  static func decode(_ data: Data) throws -> Library {
    let library = try JSONDecoder().decode(Self.self, from: data)
    let folders = Set(library.categories)
    guard library.version == 1, Set(library.entries.map(\.id)).count == library.entries.count,
      folders.count == library.categories.count,
      library.entries.allSatisfy({
        $0.valid && ($0.category.isEmpty || folders.contains($0.category))
      })
    else { throw CocoaError(.fileReadCorruptFile) }
    return library
  }

  static func backUp(_ url: URL) throws {
    let fm = FileManager.default
    let folder = url.deletingLastPathComponent()
    let backup = folder.appending(path: "previous.json")
    let temporary = folder.appending(path: UUID().uuidString)
    // Preserve the actual on-disk bytes and let APFS clone the file when possible.
    try fm.copyItem(at: url, to: temporary)
    defer { try? fm.removeItem(at: temporary) }
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
    try replace(temporary, backup)
  }

  private static func replace(_ temporary: URL, _ target: URL) throws {
    if Darwin.rename(temporary.path, target.path) != 0 {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }

  @discardableResult func write(_ url: URL) throws -> Data {
    let fm = FileManager.default
    try fm.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    // Replace only after the complete file has been written with owner-only permissions.
    let temporary = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
    let data = try JSONEncoder().encode(self)
    guard
      fm.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600])
    else {
      throw CocoaError(.fileWriteUnknown)
    }
    defer { try? fm.removeItem(at: temporary) }
    try Self.replace(temporary, url)
    return data
  }
}
