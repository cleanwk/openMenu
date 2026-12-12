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

  private struct Record {
    let entry: Entry
    let title: Field
    let category: Field
    let text: Field
    let phonetic: Field

    init(_ entry: Entry) {
      self.entry = entry
      let name = entry.title.folded
      let folder = entry.category.folded
      title = Field(name)
      category = Field(folder)
      text = Field(entry.content.folded)
      let label = name + " " + folder
      if label.unicodeScalars.contains(where: { (0x3400...0x9fff).contains($0.value) }),
        let latin = label.applyingTransform(.mandarinToLatin, reverse: false)
      {
        let words = latin.folded.split(separator: " ")
        phonetic = Field(words.joined() + " " + String(words.compactMap(\.first)))
      } else {
        phonetic = Field("")
      }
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

  mutating func update(_ entries: [Entry]) {
    var next = [UUID: Record]()
    records = entries.map { item in
      let record: Record
      if let old = cache[item.id], old.entry == item { record = old } else { record = Record(item) }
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
      matches.append((rank, record.entry))
    }
    if !words.isEmpty { matches.sort { $0.0 > $1.0 } }
    return matches.map(\.1)
  }
}
