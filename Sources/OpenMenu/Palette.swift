import ServiceManagement
import SwiftUI

let ink = Color(nsColor: .labelColor)
let accent = Color(nsColor: .controlAccentColor)
extension Entry {
  var tint: Color { kind == .prompt ? .indigo : .teal }
  var folder: String { category.isEmpty ? L("未分类") : category }
  var summary: String {
    if let url { return url.host ?? content }
    return String(content.prefix(120)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }
}

struct IconButton: View {
  let icon: String
  let hint: String
  var active = false
  let action: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: action) {
      Image(systemName: icon).font(.system(size: 14, weight: .medium))
        .foregroundStyle(active ? accent : hover ? ink : .secondary)
        .frame(width: 28, height: 28)
        .background(ink.opacity(hover ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }.buttonStyle(.plain).onHover { hover = $0 }.help(hint).accessibilityLabel(hint)
  }
}

struct Palette: View {
  @ObservedObject var model: Model
  @FocusState private var searching: Bool
  @State private var login = SMAppService.mainApp.status == .enabled
  @State private var deletion: Entry?
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    Group {
      if let draft = model.draft {
        Editor(model: model, start: draft).id(draft.id)
      } else if model.managing {
        Categories(model: model)
      } else {
        VStack(spacing: 0) {
          header
          Divider()
          if model.library.entries.isEmpty {
            empty
          } else {
            HStack(spacing: 0) {
              VStack(spacing: 0) {
                filters
                if model.results.isEmpty {
                  Spacer()
                  Text(L("没有找到匹配项")).foregroundStyle(.secondary)
                  Button(L("清除搜索和筛选")) { model.reset() }.buttonStyle(.link)
                    .padding(.top, 6)
                  Spacer()
                } else {
                  rows
                }
              }.frame(width: 300)
              Divider()
              detail.frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                  Color(nsColor: .textBackgroundColor).opacity(scheme == .dark ? 0.48 : 0.9))
            }
          }
          Divider()
          footer
        }
        .onAppear { searching = true }
        .onChange(of: model.focus) { searching = true }
      }
    }
    .environment(\.locale, Locale(identifier: model.language.resolved.rawValue))
    .foregroundStyle(.primary)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.regularMaterial)
    .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(
        .white.opacity(0.22), lineWidth: 1)
    )
    .alert(
      "OpenMenu",
      isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })
    ) {
      Button(L("好")) { model.problem = nil }
    } message: {
      Text(model.problem ?? "")
    }
    .alert(
      L("删除这条收藏？"),
      isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
      presenting: deletion
    ) { entry in
      Button(L("取消"), role: .cancel) {}
      Button(L("删除"), role: .destructive) { model.change { $0.remove(entry.id) } }
    } message: {
      Text($0.title)
    }
  }

  var header: some View {
    HStack(spacing: 12) {
      Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(
        .secondary)
      TextField(L("搜索标题、分类、提示词正文或网址"), text: $model.query)
        .textFieldStyle(.plain).font(.system(size: 16)).focused($searching)
        .onSubmit { if let item = model.current { model.use(item) } }
      if !model.query.isEmpty {
        IconButton(icon: "xmark.circle.fill", hint: L("清除搜索")) {
          model.query = ""
          searching = true
        }
      }
      Menu {
        Button {
          model.new(.prompt)
        } label: {
          Label(L("新建提示词"), systemImage: Kind.prompt.symbol)
        }.keyboardShortcut("n")
        Button {
          model.new(.link)
        } label: {
          Label(L("收藏链接"), systemImage: "link")
        }.keyboardShortcut("l")
      } label: {
        Image(systemName: "plus").font(.system(size: 15, weight: .medium)).frame(
          width: 28, height: 28)
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(L("添加收藏"))
      Menu {
        Button(L("管理分类…")) { model.managing = true }
        Menu {
          Picker(L("语言"), selection: $model.language) {
            ForEach(Language.allCases, id: \.self) { language in
              Text(language.name).tag(language)
            }
          }.pickerStyle(.inline)
        } label: {
          Label(
            model.language.resolved == .english ? "Language" : L("语言") + " / Language",
            systemImage: "globe")
        }
        Toggle(
          L("登录时打开"),
          isOn: Binding(
            get: { login },
            set: { enabled in
              do {
                if enabled {
                  try SMAppService.mainApp.register()
                } else {
                  try SMAppService.mainApp.unregister()
                }
                login = SMAppService.mainApp.status == .enabled
                if enabled && !login { SMAppService.openSystemSettingsLoginItems() }
              } catch { model.problem = error.localizedDescription }
            }))
        Divider()
        Button(L("退出 OpenMenu")) { NSApp.terminate(nil) }.keyboardShortcut("q")
      } label: {
        Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).frame(
          width: 28, height: 28)
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(L("更多"))
    }.padding(.horizontal, 19).frame(height: 58)
  }

  var filters: some View {
    HStack(spacing: 4) {
      ForEach([nil, Kind.prompt, Kind.link], id: \.self) { kind in
        let active = model.scope.kind == kind
        Button {
          model.scope.kind = kind
          searching = true
        } label: {
          Text(kind?.label ?? L("全部")).lineLimit(1).minimumScaleFactor(0.88).font(
            .system(size: 12, weight: active ? .semibold : .regular)
          )
          .padding(.horizontal, 7).frame(height: 25)
          .foregroundStyle(active ? ink : .secondary)
          .background(ink.opacity(active ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 7))
        }.buttonStyle(.plain)
      }
      Spacer(minLength: 4)
      Menu {
        Picker(L("分类"), selection: $model.scope.category) {
          Text(L("全部分类")).tag(nil as String?)
          Text(L("未分类")).tag(Optional(""))
          ForEach(model.library.categories, id: \.self) { name in Text(name).tag(Optional(name)) }
        }.pickerStyle(.inline)
        Divider()
        Button(L("管理分类…")) { model.managing = true }
      } label: {
        HStack(spacing: 4) {
          Image(systemName: "folder")
          Text(model.scope.category.map { $0.isEmpty ? L("未分类") : $0 } ?? L("分类")).lineLimit(1)
          Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
        }.font(.system(size: 12)).foregroundStyle(model.scope.category == nil ? .secondary : accent)
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(
        maxWidth: 98, alignment: .trailing)
    }.padding(.horizontal, 14).frame(height: 48)
  }

  var rows: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(spacing: 2) {
          ForEach(model.results) { item in
            Row(item: item, selected: model.selected == item.id) { model.selected = item.id }
              .id(item.id)
              .contextMenu {
                Button(item.kind == .prompt ? L("复制提示词") : L("打开链接")) { model.use(item) }
                if item.kind == .link { Button(L("复制网址")) { model.use(item, copy: true) } }
                Button(item.pinned ? L("取消置顶") : L("置顶")) { pin(item) }
                Button(L("编辑…")) { model.draft = item }
                Divider()
                Button(L("删除…"), role: .destructive) { deletion = item }
              }
          }
        }.padding(.horizontal, 9).padding(.bottom, 10)
      }
      .onChange(of: model.selected) { if let id = model.selected { proxy.scrollTo(id) } }
      .onChange(of: model.results.first?.id) { if let id = model.selected { proxy.scrollTo(id) } }
      .onAppear { if let id = model.selected { proxy.scrollTo(id) } }
    }
  }

  func pin(_ item: Entry) {
    var entry = item
    entry.pinned.toggle()
    model.change { $0.save(entry) }
  }

  @ViewBuilder var detail: some View {
    if let item = model.current {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 4) {
          Label(item.folder, systemImage: "folder").font(.system(size: 12)).foregroundStyle(
            .secondary
          ).lineLimit(1)
          Spacer()
          IconButton(
            icon: item.pinned ? "pin.fill" : "pin", hint: item.pinned ? L("取消置顶") : L("置顶"),
            active: item.pinned
          ) { pin(item) }
          IconButton(icon: "square.and.pencil", hint: L("编辑  ⌘E")) { model.draft = item }
          IconButton(icon: "trash", hint: L("删除")) { deletion = item }
        }.padding(.top, 13)
        Text(item.title).font(.system(size: 21, weight: .semibold)).lineLimit(2).padding(.top, 12)
          .padding(.bottom, 13)
        PreviewText(content: item.content, query: model.query)
        HStack {
          Text(
            item.kind == .prompt
              ? item.content.count == 1 ? L("1 字符") : String(format: L("%d 字符"), item.content.count)
              : item.url?.host ?? ""
          )
          .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
          Spacer()
          if item.kind == .link {
            IconButton(icon: "doc.on.doc", hint: L("复制网址  ⌘C")) { model.use(item, copy: true) }
          }
          Button {
            model.use(item)
          } label: {
            HStack(spacing: 8) {
              Text(item.kind == .prompt ? L("复制提示词") : L("打开链接"))
              Image(systemName: "return").font(.system(size: 11, weight: .medium))
            }.padding(.horizontal, 5)
          }.buttonStyle(.borderedProminent).controlSize(.large)
        }.padding(.vertical, 15)
      }.padding(.horizontal, 23)
    } else {
      Image(systemName: "text.magnifyingglass").font(.system(size: 32)).foregroundStyle(.tertiary)
    }
  }

  var empty: some View {
    VStack(spacing: 14) {
      Image(nsImage: Artwork.icon).resizable().interpolation(.high)
        .frame(width: 84, height: 84)
        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
        .accessibilityHidden(true)
      Text(L("收藏常用提示词和链接")).font(.system(size: 21, weight: .semibold))
      Text(L("按 ⌘N 写下第一条提示词，或按 ⌘L 收藏网址。")).foregroundStyle(.secondary)
      HStack(spacing: 10) {
        Button {
          model.new(.prompt)
        } label: {
          Label(L("新建提示词"), systemImage: Kind.prompt.symbol)
        }.buttonStyle(.borderedProminent)
        Button {
          model.new(.link)
        } label: {
          Label(L("收藏链接"), systemImage: "link")
        }
      }.controlSize(.large).padding(.top, 7)
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  var footer: some View {
    HStack(spacing: 16) {
      if model.shortcutActive { Text(L("⌃⌥空格  唤起")) }
      Spacer()
      if !model.results.isEmpty {
        Text(model.results.count == 1 ? L("1 条") : String(format: L("%d 条"), model.results.count))
          .monospacedDigit()
        Text(L("↑ ↓  选择"))
        Text(L("⌘C  复制"))
      }
      Text(L("esc  关闭"))
    }.font(.system(size: 11.5)).foregroundStyle(.secondary).padding(.horizontal, 19).frame(
      height: 36)
  }
}

struct Row: View {
  let item: Entry
  let selected: Bool
  let choose: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: choose) {
      HStack(spacing: 11) {
        Image(systemName: item.kind.symbol).font(.system(size: 16, weight: .medium))
          .foregroundStyle(item.tint).frame(width: 21)
        VStack(alignment: .leading, spacing: 4) {
          Text(item.title).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
          Text(item.summary).font(.system(size: 12)).lineLimit(1).foregroundStyle(.secondary)
        }
        Spacer(minLength: 0)
        if item.pinned {
          Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(.secondary)
        }
      }.padding(.horizontal, 12).frame(height: 56)
        .background(
          selected ? accent.opacity(0.15) : ink.opacity(hover ? 0.045 : 0),
          in: RoundedRectangle(cornerRadius: 10)
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).onHover { hover = $0 }
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
