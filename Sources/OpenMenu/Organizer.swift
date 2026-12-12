import SwiftUI

extension Entry {
  var folder: String { category.isEmpty ? L("未分类") : category }
  var summary: String {
    if let url { return url.host ?? content }
    return String(content.prefix(120)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }
}

extension View {
  @MainActor func problemAlert(_ model: Model, root: Bool = false) -> some View {
    alert(
      "OpenMenu",
      isPresented: Binding(
        get: { model.problem != nil && (!root || (model.draft == nil && !model.managing)) },
        set: { if !$0 { model.problem = nil } })
    ) {
      Button(L("好")) { model.problem = nil }
    } message: {
      Text(model.problem ?? "")
    }
  }
}

struct Organizer: View {
  @ObservedObject var model: Model
  @State private var deleting: Entry?
  @State private var removing: String?
  @FocusState private var searchFocus: Bool
  private var groups: [String] {
    model.scope.category == nil && !model.showSearch ? model.library.categories : []
  }
  var body: some View {
    let root = model.scope.category == nil && !model.showSearch
    let counts = model.counts
    let rows = root ? model.results.filter { $0.category.isEmpty } : model.results
    VStack(spacing: 0) {
      if model.showSearch {
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField(L("搜索提示词和链接"), text: $model.query)
            .textFieldStyle(.plain).focused($searchFocus)
            .onAppear { DispatchQueue.main.async { searchFocus = true } }
            .onSubmit { if let item = model.current { model.use(item) } }
          Button {
            model.query = ""
            model.showSearch = false
          } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
          }
          .buttonStyle(.plain).help(L("清除搜索"))
        }.padding(.horizontal, 16).frame(height: 40)
        Divider()
      }
      if let folder = model.scope.category {
        HStack {
          Button {
            model.scope = Scope()
            model.query = ""
          } label: {
            Label(L("返回"), systemImage: "chevron.left")
          }
          Text(folder).font(.headline).lineLimit(1)
          Spacer()
          Button(L("编辑…")) { model.groupName = folder }
        }.padding(.horizontal, 16).frame(height: 42)
        Divider()
      }
      List(selection: $model.selected) {
        ForEach(groups, id: \.self) { folder in
          Button {
            model.scope.category = folder
          } label: {
            HStack(spacing: 11) {
              Image(systemName: "folder.fill").foregroundStyle(Color.blue.gradient).frame(width: 20)
              Text(folder).lineLimit(1)
              Spacer()
              Text(String(counts[folder] ?? 0)).font(.caption.weight(.medium))
                .padding(.horizontal, 6).frame(minHeight: 17).background(.quinary, in: Capsule())
              Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(
                .secondary)
            }.frame(maxWidth: .infinity, minHeight: 34).contentShape(Rectangle())
          }.buttonStyle(.plain).listRowSeparator(.hidden)
            .dropDestination(for: URL.self) { urls, _ in
              model.addLinks(urls, category: folder)
            }
            .contextMenu {
              Button(L("打开")) { model.scope.category = folder }
              Button(L("编辑…")) { model.groupName = folder }
              Divider()
              Button(L("删除分类"), role: .destructive) { removing = folder }
            }
        }.onMove { source, target in model.change { $0.reorderGroups(source, to: target) } }
        ForEach(rows) { item in
          HStack(spacing: 11) {
            Image(systemName: item.kind.symbol).foregroundStyle(.secondary).frame(width: 20)
            Text(item.title).lineLimit(1).truncationMode(.middle)
            Spacer()
            if !root && model.scope.category == nil {
              Text(item.folder).foregroundStyle(.secondary).font(.callout).lineLimit(1)
            }
            if item.pinned {
              Image(systemName: "pin.fill").font(.caption).foregroundStyle(.secondary)
            }
          }.frame(maxWidth: .infinity, minHeight: 34).contentShape(Rectangle())
            .help(String(item.content.prefix(400))).tag(item.id)
            .listRowSeparator(.hidden)
            .contextMenu { actions(item) }
            .moveDisabled(model.showSearch)
        }.onMove { source, target in model.change { $0.reorder(rows, from: source, to: target) } }

      }.listStyle(.inset)
        .contextMenu(forSelectionType: UUID.self) { _ in
        } primaryAction: { ids in
          if let id = ids.first { model.draft = model.library.entries.first { $0.id == id } }
        }
        .overlay {
          if rows.isEmpty && groups.isEmpty {
            VStack(spacing: 7) {
              Text(model.query.isEmpty ? L("没有收藏") : L("没有找到匹配项")).font(.headline)
              if model.query.isEmpty {
                Text(L("点按右上角的 + 添加提示词、链接或分组。")).foregroundStyle(.secondary).font(.callout)
              }
            }.allowsHitTesting(false)
          }
        }
    }.dropDestination(for: URL.self) { urls, _ in
      model.addLinks(urls, category: model.scope.category ?? "")
    }.environment(\.locale, Locale(identifier: model.language.resolved.rawValue))
      .onChange(of: model.focus) { if model.showSearch { searchFocus = true } }
      .sheet(item: $model.draft) { entry in Editor(model: model, start: entry) }
      .sheet(
        isPresented: Binding(get: { model.managing }, set: { if !$0 { model.groupName = nil } })
      ) {
        GroupEditor(model, name: model.groupName ?? "")
      }
      .alert(
        L("删除这条收藏？"),
        isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
        presenting: deleting
      ) { entry in
        Button(L("取消"), role: .cancel) {}
        Button(L("删除"), role: .destructive) { model.change { $0.remove(entry.id) } }
      } message: {
        Text($0.title)
      }
      .alert(
        L("移除分类？收藏将保留在「未分类」中。"),
        isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
        presenting: removing
      ) { group in
        Button(L("取消"), role: .cancel) {}
        Button(L("移除"), role: .destructive) { model.change { $0.rename(group, to: "") } }
      }
      .problemAlert(model, root: true)
  }

  @ViewBuilder private func actions(_ item: Entry) -> some View {
    Button(item.kind == .link ? L("打开链接") : L("复制提示词")) { model.use(item) }
    if item.kind == .link { Button(L("复制网址")) { model.use(item, copy: true) } }
    Divider()
    Button(L("编辑…")) { model.draft = item }
    Button(item.pinned ? L("取消置顶") : L("置顶")) {
      var next = item
      next.pinned.toggle()
      model.change { $0.save(next) }
    }
    Menu(L("移到")) {
      ForEach([""] + model.library.categories, id: \.self) { folder in
        Button(folder.isEmpty ? L("未分类") : folder) {
          var next = item
          next.category = folder
          model.change { $0.save(next) }
        }.disabled(item.category == folder)
      }
    }
    Divider()
    Button(L("删除…"), role: .destructive) { deleting = item }
  }
}

@MainActor final class MenuToolbar: NSObject, NSToolbarDelegate {
  private let model: Model
  private let add = NSToolbarItem.Identifier("add")
  private let search = NSToolbarItem.Identifier("search")
  init(_ model: Model) { self.model = model }
  func attach(_ window: NSWindow) {
    window.toolbar = nil
    window.title = L("菜单")
    window.toolbarStyle = .unified
    let bar = NSToolbar(identifier: "OpenMenu")
    bar.displayMode = .iconOnly
    bar.delegate = self
    window.toolbar = bar
  }
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    [.flexibleSpace, search, add]
  }
  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
    toolbarAllowedItemIdentifiers(toolbar)
  }
  func toolbar(
    _ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
    willBeInsertedIntoToolbar flag: Bool
  ) -> NSToolbarItem? {
    if id == search {
      let item = NSToolbarItem(itemIdentifier: id)
      item.label = L("搜索提示词和链接")
      item.toolTip = item.label
      item.image = NSImage(
        systemSymbolName: "magnifyingglass", accessibilityDescription: item.label)
      item.target = self
      item.action = Optional(#selector(toggleSearch))
      return item
    }
    guard id == add else { return nil }
    let item = NSMenuToolbarItem(itemIdentifier: id)
    item.label = L("添加收藏")
    item.toolTip = item.label
    item.image = NSImage(systemSymbolName: "plus", accessibilityDescription: item.label)
    item.showsIndicator = false
    let menu = NSMenu()
    for (index, key) in ["提示词…", "链接…", "分组…"].enumerated() {
      if index == 2 { menu.addItem(.separator()) }
      let row = menu.addItem(withTitle: L(key), action: #selector(create(_:)), keyEquivalent: "")
      row.tag = index
      row.target = self
    }
    item.menu = menu
    return item
  }
  @objc func toggleSearch() {
    model.query = ""
    model.showSearch.toggle()
  }
  @objc private func create(_ sender: NSMenuItem) {
    guard model.draft == nil && !model.managing else { return }
    if sender.tag == 2 {
      model.groupName = ""
    } else {
      model.new(sender.tag == 0 ? .prompt : .link)
    }
  }
}
