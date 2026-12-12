import AppKit
import Testing

@testable import OpenMenu

@MainActor @Test func groupedMenu() throws {
  _ = NSApplication.shared
  let model = Model(file: nil)
  var action: FavoritesMenu.Command?
  let favorites = FavoritesMenu(model: model, willOpen: {}) { action = $0 }
  let menu = favorites.root
  func headings() -> [String] { menu.items.filter(\.isSectionHeader).map(\.title) }
  func choose(_ title: String) throws {
    let index = try #require(menu.items.firstIndex(where: { $0.title == title }))
    menu.performActionForItem(at: index)
  }
  #expect(headings() == [Kind.prompt.label, Kind.link.label])
  try choose(L("新建提示词"))
  #expect(action == .add(.prompt))
  try choose(L("收藏链接"))
  #expect(action == .add(.link))
  model.new(.prompt)
  menu.delegate?.menuNeedsUpdate?(menu)
  #expect(menu.items.filter { $0.title == L("继续编辑") }.count == 1)
  #expect(menu.items.allSatisfy { $0.title != L("新建提示词") })
  model.draft = nil
  let prompt = Entry(title: "润色", content: "  保留格式\n\n  OK", category: "写作")
  let link = Entry(kind: .link, title: "Docs", content: "https://example.org", category: "开发")
  let pinned = Entry(title: "常用", content: "text", category: "开发", pinned: true)
  model.save(prompt)
  model.save(link)
  model.save(pinned)
  model.save(Entry(title: "其他", content: "test"))
  model.query = "nothing matches"
  model.scope.kind = .link
  menu.delegate?.menuNeedsUpdate?(menu)
  #expect(headings() == [L("置顶"), "写作", "开发", Kind.prompt.label])
  #expect(menu.items.filter { $0.title == pinned.title }.count == 1)
  try choose(prompt.title)
  #expect(action == .use(prompt, copy: false))
  try choose(link.title)
  #expect(action == .use(link, copy: false))
  let more = try #require(menu.items.last?.submenu)
  let manage = try #require(more.items.firstIndex { $0.title == L("管理菜单…") })
  more.performActionForItem(at: manage)
  #expect(action == .manage)
  model.change { $0.rename("写作", to: "工作") }
  menu.delegate?.menuNeedsUpdate?(menu)
  #expect(headings().contains("工作"))
  #expect(!headings().contains("写作"))
  model.change { $0.remove(prompt.id) }
  menu.delegate?.menuNeedsUpdate?(menu)
  #expect(!headings().contains("工作"))
}

@MainActor @Test func menuOverflowIsLazyAndLossless() throws {
  _ = NSApplication.shared
  var library = Library()
  for i in 0..<140 { library.save(Entry(title: "Prompt \(i)", content: "test", category: "Group")) }
  let model = Model(file: nil, initial: library)
  let controller = FavoritesMenu(model: model, willOpen: {}) { _ in }
  let menu = controller.root
  #expect(menu.numberOfItems < 16)
  let branch = try #require(menu.items.first(where: { $0.submenu != nil })?.submenu)
  #expect(branch.numberOfItems == 0)
  func collect(_ menu: NSMenu) -> [UUID] {
    menu.delegate?.menuNeedsUpdate?(menu)
    var ids = [UUID]()
    for row in menu.items {
      if let entry = row.representedObject as? Entry { ids.append(entry.id) }
      if let more = row.submenu { ids += collect(more) }
    }
    return ids
  }
  #expect(collect(menu) == library.entries.map(\.id))
  #expect(collect(menu) == library.entries.map(\.id))
}
