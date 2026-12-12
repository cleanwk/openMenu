import Foundation

enum Kind: String, Codable, CaseIterable {
  case prompt, link
  var label: String { self == .prompt ? "提示词" : "链接" }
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
    return String((content.trim.split(whereSeparator: \.isNewline).first ?? "").prefix(36))
  }

  var normalized: Entry {
    var copy = self
    copy.title = title.trim.isEmpty ? suggestedTitle : title.trim
    copy.category = category.trim
    if kind == .link { copy.content = content.trim }
    return copy
  }

  var valid: Bool { kind == .prompt ? !content.trim.isEmpty : url != nil }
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
  private(set) var entries = [Entry]()
  private(set) var categories = [String]()
  private var version = 1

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
    if new.trim.isEmpty { categories.remove(at: i) } else { categories[i] = new.trim }
    for j in entries.indices where entries[j].category == old { entries[j].category = new.trim }
  }

  static func load(_ url: URL) throws -> Library {
    let library = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    guard library.version == 1, Set(library.entries.map(\.id)).count == library.entries.count,
      Set(library.categories).count == library.categories.count,
      library.entries.allSatisfy({
        $0.valid && ($0.category.isEmpty || library.categories.contains($0.category))
      })
    else { throw CocoaError(.fileReadCorruptFile) }
    return library
  }

  func write(_ url: URL) throws {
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
    if renameFile(temporary.path, url.path) != 0 {
      throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }
  }
}
private func renameFile(_ source: String, _ destination: String) -> Int32 {
  Darwin.rename(source, destination)
}
