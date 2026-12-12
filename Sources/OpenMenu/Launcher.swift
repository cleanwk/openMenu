import AppKit

/// The URL handler is navigation-only. It cannot copy, change a favorite or open an arbitrary URL.
enum Launcher {
  enum Route: Equatable {
    case manage
    case create(Kind)
    case show(UUID)

    init?(_ url: URL) {
      guard url.scheme == "openmenu", url.query == nil, url.fragment == nil,
        url.user == nil, url.password == nil, url.port == nil
      else { return nil }
      switch (url.host, url.path) {
      case ("manage", ""): self = .manage
      case ("new", "/prompt"): self = .create(.prompt)
      case ("new", "/link"): self = .create(.link)
      case ("show", let path):
        guard path.hasPrefix("/"), let id = UUID(uuidString: String(path.dropFirst())) else {
          return nil
        }
        self = .show(id)
      default: return nil
      }
    }
  }

  struct Result {
    let matches: [Entry]
    let total: Int
    let categories: [String]
    init(_ library: Library, query: String, category: String? = nil) {
      let hits = SearchIndex.singleQuery(library.entries, query: query, category: category)
      matches = Array(hits.prefix(80))
      total = hits.count
      categories = library.categories
    }
  }

  static func raycast(_ result: Result) throws -> Data {
    let keys = [
      "搜索提示词和链接", "按分类筛选", "全部收藏", "未分类", "置顶", "提示词", "链接", "复制提示词", "复制网址", "打开链接", "粘贴提示词",
      "在 OpenMenu 中查看", "收藏链接", "新建提示词", "没有找到匹配项", "没有收藏", "请缩小搜索范围", "搜索与管理…",
    ]
    let labels = Dictionary(uniqueKeysWithValues: keys.map { ($0, L($0)) })
    return try JSONEncoder().encode(
      Payload(
        items: result.matches, total: result.total, categories: result.categories, labels: labels))
  }

  private struct Payload: Encodable {
    let items: [Entry]
    let total: Int
    let categories: [String]
    let labels: [String: String]
  }

  static func alfred(_ result: Result, query: String) throws -> Data {
    var items = [[String: Any]]()
    for row in result.matches {
      let action = row.kind == .link ? L("打开链接") : L("复制提示词")
      let folder = row.category.isEmpty ? row.kind.label : row.category
      let summary = row.kind == .link ? row.content : row.summary
      let label = (row.pinned ? "● " : "") + folder + "  ·  " + action + "  ·  " + summary
      items.append([
        "title": row.title, "subtitle": label, "arg": "use/" + row.id.uuidString,
        "icon": ["path": row.kind.rawValue + ".png"],
        "text": ["copy": row.content, "largetype": row.content],
        "action": [row.kind == .link ? "url" : "text": row.content],
      ])
    }
    if items.isEmpty && !query.trim.isEmpty {
      items.append(["title": L("没有找到匹配项"), "valid": false])
    }
    if result.total > result.matches.count {
      items.append(["title": L("请缩小搜索范围"), "subtitle": "80 / \(result.total)", "valid": false])
    }
    for (label, arg) in [("新建提示词", "new/prompt"), ("收藏链接", "new/link"), ("搜索与管理…", "manage")] {
      items.append([
        "title": L(label), "subtitle": "OpenMenu", "arg": arg, "icon": ["path": "icon.png"],
      ])
    }
    return try JSONSerialization.data(withJSONObject: ["items": items, "skipknowledge": true])
  }

  @MainActor static func run(_ args: [String]) -> Int32 {
    guard let mode = args.first else { return 64 }
    let value = args.count >= 2 ? args[1] : ""
    let file = Library.location
    do {
      if mode == "run", let url = URL(string: "openmenu://" + value), Route(url) != nil {
        let open = Process()
        open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        open.arguments = ["-a", Bundle.main.bundleURL.path, url.absoluteString]
        try open.run()
        open.waitUntilExit()
        return open.terminationStatus
      }
      let library =
        FileManager.default.fileExists(atPath: file.path) ? try Library.load(file) : Library()
      if mode == "run" {
        guard value.hasPrefix("use/"), let id = UUID(uuidString: String(value.dropFirst(4))),
          let entry = library.entries.first(where: { $0.id == id })
        else { return 66 }
        if let url = entry.url { return NSWorkspace.shared.open(url) ? 0 : 1 }
        guard entry.kind == .prompt else { return 65 }
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(entry.content, forType: .string) ? 0 : 1
      }
      guard mode == "alfred" || mode == "raycast" else { return 64 }
      let result = Result(library, query: value, category: args.count > 2 ? args[2] : nil)
      let data = try mode == "alfred" ? alfred(result, query: value) : raycast(result)
      FileHandle.standardOutput.write(data)
      return 0
    } catch {
      if mode == "alfred",
        let json = try? JSONSerialization.data(withJSONObject: [
          "items": [["title": L("无法读取收藏库"), "subtitle": L("打开 OpenMenu"), "arg": "manage"]]
        ])
      {
        FileHandle.standardOutput.write(json)
        return 0
      }
      FileHandle.standardError.write(Data((L("无法读取收藏库") + "\n").utf8))
      return 1
    }
  }
}
