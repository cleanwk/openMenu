import Foundation

struct Scope: Equatable {
  var kind: Kind?
  var category: String?
}

struct SearchIndex {
  // Fold once, then compare the normalized UTF-8 directly. A query can never
  // start in a continuation byte because both sides are valid UTF-8.
  private struct Field {
    let bytes: [UInt8]
    init(_ string: String) { bytes = Array(string.utf8) }

    func contains(_ needle: [UInt8]) -> Bool {
      guard let first = needle.first, bytes.count >= needle.count else { return false }
      return bytes.withUnsafeBytes { data in
        needle.withUnsafeBytes { pattern in
          var start = data.baseAddress!
          let end = start + (data.count - pattern.count + 1)
          while start < end, let match = memchr(start, Int32(first), end - start) {
            if memcmp(match, pattern.baseAddress!, pattern.count) == 0 { return true }
            start = UnsafeRawPointer(match) + 1
          }
          return false
        }
      }
    }
  }

  // Preserve phrase context for polyphonic characters. Reuse repeated phrases
  // across related prompts, even when their version numbers differ.
  private struct Romanizer {
    var phrases = [Substring: String]()
    static func han(_ c: Character) -> Bool {
      guard let first = c.unicodeScalars.first?.value else { return false }
      return (0x3400...0x9fff).contains(first) || (0x20000...0x323af).contains(first)
    }
    mutating func phonetic(_ value: String) -> String {
      guard value.contains(where: Self.han) else { return "" }
      var result = ""
      var offset = value.startIndex
      while offset < value.endIndex {
        let isHan = Self.han(value[offset])
        let end = value[offset...].firstIndex { Self.han($0) != isHan } ?? value.endIndex
        let part = value[offset..<end]
        if isHan {
          if phrases[part] == nil {
            phrases[part] =
              String(part).applyingTransform(.mandarinToLatin, reverse: false)?.folded
              ?? String(part)
          }
          result += " " + (phrases[part] ?? "") + " "
        } else {
          result += part
        }
        offset = end
      }
      let words = result.split(separator: " ")
      return words.joined() + " " + String(words.compactMap(\.first))
    }
  }

  private struct Record {
    let entry: Entry
    let title: Field
    let category: Field
    let text: Field
    let phonetic: Field

    init(_ entry: Entry, romanizer: inout Romanizer) {
      self.entry = entry
      let name = entry.title.folded
      let folder = entry.category.folded
      title = Field(name)
      category = Field(folder)
      text = Field(entry.content.folded)
      phonetic = Field(romanizer.phonetic(name + " " + folder))
    }

    func score(_ word: [UInt8]) -> Int? {
      if title.bytes == word { return 100 }
      if title.bytes.starts(with: word) { return 70 }
      if title.contains(word) { return 55 }
      if category.contains(word) { return 35 }
      if phonetic.contains(word) { return 20 }
      if text.contains(word) { return 10 }
      return nil
    }
  }
  private var records = [Record]()
  private var cache = [UUID: Record]()
  private var postings = [[Int32]]()

  private func pair(_ first: UInt8, _ second: UInt8) -> Int { (Int(first) << 8) | Int(second) }

  // A launcher invocation runs one query, so building reusable postings costs
  // more than scanning. Keep the same scoring and stable tie order as the UI.
  static func singleQuery(_ entries: [Entry], query: String, category: String?) -> [Entry] {
    let rows = category.map { value in entries.filter { $0.category == value } } ?? entries
    let ordered = rows.filter(\.pinned) + rows.filter { !$0.pinned }
    guard !query.trim.isEmpty else { return ordered }
    var index = SearchIndex()
    var romanizer = Romanizer()
    index.records = ordered.map { Record($0, romanizer: &romanizer) }
    return index.search(query)
  }

  mutating func update(_ entries: [Entry]) {
    var romanizer = Romanizer()
    var next = [UUID: Record]()
    next.reserveCapacity(entries.count)
    records = entries.map { item in
      let record: Record
      if let old = cache[item.id], old.entry == item {
        record = old
      } else {
        record = Record(item, romanizer: &romanizer)
      }
      next[item.id] = record
      return record
    }
    cache = next
    records = records.filter { $0.entry.pinned } + records.filter { !$0.entry.pinned }
    postings = []
    guard records.count >= 500 else { return }
    // Postings preserve pinned and recency order. Only one row ID per pair.
    postings = Array(repeating: [], count: 65536)
    var seen = Array(repeating: -1, count: 65536)
    for (i, row) in records.enumerated() {
      for field in [row.title, row.category, row.phonetic, row.text] {
        var previous: UInt8?
        for current in field.bytes {
          if let previous {
            let key = pair(previous, current)
            if seen[key] != i {
              seen[key] = i
              postings[key].append(Int32(i))
            }
          }
          previous = current
        }
      }
    }
  }

  static func words(_ query: String) -> [String] {
    query.folded.split(whereSeparator: \.isWhitespace).map(String.init)
  }

  func search(_ query: String, _ scope: Scope = Scope()) -> [Entry] {
    let words = Self.words(query).map { Array($0.utf8) }
    if words.isEmpty && scope == Scope() { return records.map(\.entry) }
    let fullTitle = words.count > 1 ? Array(query.trim.folded.utf8) : []
    var matches = [(Int, Entry)]()
    var candidates: [Int32]?
    if !postings.isEmpty {
      for word in words where word.count > 1 {
        for i in 1..<word.count {
          let list = postings[pair(word[i - 1], word[i])]
          if list.isEmpty { return [] }
          if list.count < (candidates?.count ?? records.count) { candidates = list }
        }
      }
    }
    row: for i in 0..<(candidates?.count ?? records.count) {
      let record = records[candidates.map { Int($0[i]) } ?? i]
      if let kind = scope.kind, record.entry.kind != kind { continue }
      if let category = scope.category, record.entry.category != category { continue }
      var rank = 0
      for word in words {
        guard let points = record.score(word) else { continue row }
        rank += points
      }
      if !fullTitle.isEmpty && record.title.bytes == fullTitle { rank = Int.max }
      matches.append((rank, record.entry))
    }
    if !words.isEmpty { matches.sort { $0.0 > $1.0 } }
    return matches.map(\.1)
  }
}
