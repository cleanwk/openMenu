import Foundation

enum CLI {
  struct Usage: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
  }
  static let help = """
    om — OpenMenu
    om list [--category NAME] [--full]
    om search QUERY [--category NAME] [--full]
    om get ID
    om add prompt [--title TITLE] [--category NAME] [--pin] < prompt.txt
    om add link URL [--title TITLE] [--category NAME] [--pin]
    om edit ID [--title TITLE] [--category NAME] [--pin | --unpin]
    om organize [--apply] < plan.json

    Output is JSON. List and search omit content unless --full is set.
    Use --category '' for uncategorized items. IDs are UUIDs.
    Organize previews a batch by default. Use the revision returned by list or search.
    {"revision":"...","changes":[{"id":"...","category":"Writing","pinned":true}]}
    Allowed fields: id, title, category, pinned. Omitted fields stay unchanged.
    """
  typealias Object = [String: Any]
  static func row(_ item: Entry, full: Bool = false) -> Object {
    var data: Object = [
      "id": item.id.uuidString, "kind": item.kind.rawValue, "title": item.title,
      "category": item.category, "pinned": item.pinned,
    ]
    if full { data["content"] = item.content }
    return data
  }
  struct Patch: Decodable {
    let id: UUID
    var title: String?
    var category: String?
    var pinned: Bool?
  }
  struct Batch: Decodable {
    let revision: String
    let changes: [Patch]
  }

  static func execute(_ arguments: [String], file: URL, input: () throws -> Data) throws -> Object {
    var args = arguments[...]
    func take() throws -> String {
      guard let value = args.popFirst() else { throw Usage("Missing argument. See om --help.") }
      return value
    }
    let command = try take()
    let snapshot = try Store.read(file)
    var library = snapshot.library
    func commit() throws -> String {
      if library == snapshot.library { return snapshot.revision }
      return try Store.commit(library, to: file, expected: snapshot.revision)
    }
    func find(_ text: String) throws -> Entry {
      guard let id = UUID(uuidString: text),
        let entry = library.entries.first(where: { $0.id == id })
      else { throw Usage("Unknown item ID.") }
      return entry
    }
    switch command {
    case "list", "search":
      let query = command == "search" ? try take() : ""
      var category: String?
      var full = false
      while let flag = args.popFirst() {
        switch flag {
        case "--category": category = try take()
        case "--full": full = true
        default: throw Usage("Unknown option. See om --help.")
        }
      }
      let items = SearchIndex.singleQuery(library.entries, query: query, category: category)
      return [
        "revision": snapshot.revision, "categories": library.categories,
        "items": items.map { row($0, full: full) },
      ]
    case "get":
      guard args.count == 1 else { throw Usage("Expected om get ID.") }
      return row(try find(take()), full: true)
    case "add", "edit":
      var entry: Entry
      if command == "add" {
        guard let kind = Kind(rawValue: try take()) else { throw Usage("Use prompt or link.") }
        entry = Entry(kind: kind)
        if kind == .link { entry.content = try take() }
      } else {
        entry = try find(take())
        if args.isEmpty { throw Usage("Provide a field to edit.") }
      }
      while let flag = args.popFirst() {
        switch flag {
        case "--title": entry.title = try take()
        case "--category": entry.category = try take()
        case "--pin": entry.pinned = true
        case "--unpin": entry.pinned = false
        default: throw Usage("Unknown option. See om --help.")
        }
      }
      if command == "add", entry.kind == .prompt {
        guard let text = String(data: try input(), encoding: .utf8) else {
          throw Usage("Expected UTF-8 on stdin.")
        }
        entry.content = text
      }
      guard entry.valid else { throw Usage("Expected a prompt or an HTTP(S) URL.") }
      if let url = entry.url,
        library.entries.contains(where: { $0.id != entry.id && $0.url == url })
      {
        throw Usage("Link already saved.")
      }
      library.save(entry)
      return ["revision": try commit(), "item": row(entry.normalized)]
    case "organize":
      guard args.isEmpty || Array(args) == ["--apply"] else {
        throw Usage("Expected om organize [--apply].")
      }
      let apply = !args.isEmpty
      let data = try input()
      guard let object = try JSONSerialization.jsonObject(with: data) as? Object,
        Set(object.keys) == ["revision", "changes"], let changes = object["changes"] as? [Object],
        changes.allSatisfy({
          Set($0.keys).isSubset(of: ["id", "title", "category", "pinned"])
            && !$0.values.contains(where: { $0 is NSNull })
        }),
        let plan = try? JSONDecoder().decode(Batch.self, from: data)
      else { throw Usage("Invalid plan. See om --help.") }
      guard plan.revision == snapshot.revision else { throw Store.Failure.conflict }
      var seen = Set<UUID>()
      var diff = [Object]()
      var updates = [Entry]()
      let originals = Dictionary(uniqueKeysWithValues: library.entries.map { ($0.id, $0) })
      for patch in plan.changes {
        guard let old = originals[patch.id], seen.insert(patch.id).inserted else {
          throw Usage("Unknown or duplicate ID.")
        }
        var item = old
        if let title = patch.title { item.title = title }
        if let category = patch.category { item.category = category }
        if let pinned = patch.pinned { item.pinned = pinned }
        item = item.normalized
        guard item != old else { continue }
        updates.append(item)
        diff.append(["before": row(old), "after": row(item)])
      }
      if apply { library.organize(updates) }
      let revision = apply ? try commit() : snapshot.revision
      return ["revision": revision, "applied": apply, "changes": diff]
    default: throw Usage("Unknown command. See om --help.")
    }
  }

  static func run(_ args: [String]) -> Int32 {
    if args.isEmpty || args == ["--help"] || args == ["help"] {
      print(help)
      return 0
    }
    do {
      let output = try execute(args, file: Library.location) {
        guard isatty(STDIN_FILENO) == 0 else {
          throw Usage("Provide input using stdin. See om --help.")
        }
        return FileHandle.standardInput.readDataToEndOfFile()
      }
      var data = try JSONSerialization.data(
        withJSONObject: output, options: [.withoutEscapingSlashes, .sortedKeys])
      data.append(10)
      FileHandle.standardOutput.write(data)
      return 0
    } catch {
      let conflict = error is Store.Failure
      let message = conflict ? "Library changed. Run om list again." : error.localizedDescription
      let output = [
        "error": message, "code": conflict ? "conflict" : error is Usage ? "usage" : "failure",
      ]
      if var data = try? JSONSerialization.data(withJSONObject: output) {
        data.append(10)
        FileHandle.standardError.write(data)
      }
      return conflict ? 75 : error is Usage ? 64 : 1
    }
  }
}
