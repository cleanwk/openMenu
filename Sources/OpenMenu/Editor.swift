import SwiftUI

struct PreviewText: NSViewRepresentable {
  let content: String
  let query: String

  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSTextView.scrollableTextView()
    scroll.drawsBackground = false
    let view = scroll.documentView as! NSTextView
    view.drawsBackground = false
    view.isEditable = false
    view.textContainer?.lineFragmentPadding = 0
    view.textContainer?.lineBreakMode = .byCharWrapping
    return scroll
  }
  final class Coordinator { var previous: [String] = [] }
  func makeCoordinator() -> Coordinator { Coordinator() }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    let key = [content, query]
    guard context.coordinator.previous != key, let view = scroll.documentView as? NSTextView else {
      return
    }
    context.coordinator.previous = key
    let style = NSMutableParagraphStyle()
    style.lineSpacing = 5
    let value = NSMutableAttributedString(
      string: content,
      attributes: [
        .font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor.labelColor,
        .paragraphStyle: style,
      ])
    let string = content as NSString
    var hit: Int?
    for word in SearchIndex.words(query) {
      var from = 0
      while from < string.length {
        let range = string.range(
          of: word, options: [.caseInsensitive, .widthInsensitive, .diacriticInsensitive],
          range: NSRange(location: from, length: string.length - from))
        if range.location == NSNotFound || range.length == 0 { break }
        value.addAttribute(
          .backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.38), range: range)
        hit = min(hit ?? range.location, range.location)
        from = NSMaxRange(range)
      }
    }
    view.textStorage?.setAttributedString(value)
    view.setSelectedRange(NSRange(location: 0, length: 0))
    view.scrollToBeginningOfDocument(nil)
    if let hit { view.scrollRangeToVisible(NSRange(location: hit, length: 1)) }
  }
}

struct Editor: View {
  @ObservedObject var model: Model
  let start: Entry
  @State private var entry: Entry
  @State private var discard = false
  @FocusState private var focus: Field?
  enum Field { case title, content, category }
  init(model: Model, start: Entry) {
    self.model = model
    self.start = start
    _entry = State(initialValue: start)
  }
  var editing: Bool { model.library.entries.contains { $0.id == entry.id } }
  func close() {
    if entry != start { discard = true } else { model.draft = nil }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label(
          entry.kind == .prompt
            ? (editing ? L("编辑提示词") : L("新建提示词")) : (editing ? L("编辑链接") : L("收藏链接")),
          systemImage: entry.kind.symbol
        )
        .font(.system(size: 16, weight: .semibold))
        Spacer()
        Button(L("取消"), action: close).keyboardShortcut(.cancelAction)
        Button(L("保存")) { model.save(entry) }.buttonStyle(.borderedProminent)
          .keyboardShortcut("s").disabled(!entry.valid).help(L("保存  ⌘S"))
      }.controlSize(.large)
      Divider()
      Group {
        if entry.kind == .link {
          TextField(L("粘贴完整网址，如 https://example.com"), text: $entry.content)
            .focused($focus, equals: .content)
          if !entry.content.isEmpty && entry.url == nil {
            Text(L("请输入有效的 http 或 https 网址")).foregroundStyle(.red)
          }
        }
        TextField(
          entry.suggestedTitle.isEmpty ? L("标题（可留空）") : entry.suggestedTitle, text: $entry.title
        )
        .focused($focus, equals: .title).font(.system(size: 18, weight: .medium))
        HStack {
          Image(systemName: "folder").foregroundStyle(.secondary)
          TextField(L("选择或输入新分类"), text: $entry.category).focused($focus, equals: .category)
          Menu(L("已有分类")) {
            Button(L("未分类")) { entry.category = "" }
            ForEach(model.library.categories, id: \.self) { name in
              Button(name) { entry.category = name }
            }
          }.fixedSize()
        }
      }.textFieldStyle(.roundedBorder).controlSize(.large)
      if entry.kind == .prompt {
        ZStack(alignment: .topLeading) {
          if entry.content.isEmpty {
            Text(L("粘贴或输入提示词正文…")).foregroundStyle(.tertiary).padding(.leading, 5)
          }
          TextEditor(text: $entry.content).focused($focus, equals: .content)
            .scrollContentBackground(.hidden)
            .lineSpacing(4)
        }.font(.system(size: 14)).padding(12)
          .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
          .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary))
      } else {
        Spacer()
      }
      HStack {
        Text(entry.kind == .prompt ? L("留空标题时使用正文首行") : L("留空标题时使用网站域名"))
        Spacer()
        Text(L("⌘S  保存"))
      }.font(.caption).foregroundStyle(.secondary)
    }.padding(24)
      .autocorrectionDisabled()
      .onAppear { focus = .content }
      .onExitCommand { close() }
      .alert(L("放弃未保存的修改？"), isPresented: $discard) {
        Button(L("继续编辑"), role: .cancel) {}
        Button(L("放弃"), role: .destructive) { model.draft = nil }
      }
  }
}

struct Categories: View {
  @ObservedObject var model: Model
  @State private var editing: String?
  @State private var name = ""
  @State private var remove: String?
  private func finish() {
    model.managing = false
    model.focus += 1
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(L("管理分类")).font(.title2.bold())
        Spacer()
        Button(L("完成"), action: finish).keyboardShortcut(.cancelAction)
      }
      Divider()
      if model.library.categories.isEmpty {
        Text(L("在编辑收藏时输入分类名称，即可创建分类。")).foregroundStyle(.secondary)
      }
      ScrollView {
        ForEach(model.library.categories, id: \.self) { category in
          HStack {
            Image(systemName: "folder").foregroundStyle(.secondary)
            if editing == category {
              TextField(L("分类名称"), text: $name)
              Button(L("取消")) { editing = nil }
              Button(L("保存")) { rename(category, to: name) }
                .disabled(name.trim.isEmpty || model.library.categories.contains(name.trim))
            } else {
              Text(category).lineLimit(1)
              Spacer()
              Button(L("重命名")) {
                name = category
                editing = category
              }
              IconButton(icon: "trash", hint: L("删除分类")) { remove = category }
            }
          }.frame(height: 38)
        }
      }
    }.padding(24)
      .alert(
        L("移除分类？收藏将保留在「未分类」中。"),
        isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
        presenting: remove
      ) { category in
        Button(L("取消"), role: .cancel) {}
        Button(L("移除"), role: .destructive) { rename(category, to: "") }
      }
  }
  func rename(_ old: String, to new: String) {
    if model.change({ $0.rename(old, to: new) }) {
      if model.scope.category == old { model.scope.category = new.trim }
      editing = nil
    }
  }
}
