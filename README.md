<img src="Sources/OpenMenu/R2.png" alt="OpenMenu" width="88">

# OpenMenu

Mac 菜单栏里的个人提示词和链接收藏夹。点击菜单栏的流彩书签，直接从分组列表中复制提示词或打开链接。需要搜索时，可以使用 Raycast 或 Alfred，也可以在「管理菜单…」里点放大镜。OpenMenu 不注册全局快捷键。下图使用示例数据，首次安装不会添加示例收藏。

<img src="docs/menu.png" alt="分组下拉菜单" width="220">

<details><summary>管理菜单和编辑提示词</summary>

<img src="docs/preview.png" width="460" alt="菜单管理窗口">

<img src="docs/editor.png" width="420" alt="编辑提示词">

</details>

## 安装与更新

支持搭载 Apple 芯片、运行 macOS 15 或更新版本的 Mac。请安装完整的 Xcode 16 或更新版本。Homebrew 从公开的 GitHub 标签下载并校验 SHA-256，在本机编译和签名。无需 GitHub 账号或公证安装包。

```sh
brew tap cleanwk/tap
brew install --formula cleanwk/tap/openmenu
openmenu
```

可选，将应用显示在个人应用目录中。

```sh
mkdir -p ~/Applications
ln -s "$(brew --prefix cleanwk/tap/openmenu)/OpenMenu.app" ~/Applications/OpenMenu.app
```

退出应用后用 `brew update && brew upgrade --formula cleanwk/tap/openmenu` 更新，再运行 `openmenu`。

## 使用

点菜单栏的书签，直接选择提示词复制原文，选择链接打开网页。悬停可查看摘要，按住 Option 点击链接可以复制网址。置顶项只在顶部出现一次。长分组会把后面的条目放进「更多」。

从菜单底部的「…」选择「管理菜单…」，打开独立的 Mac 窗口。空收藏时可直接添加。点右上角的「＋」新建提示词、链接或分组。标题留空时自动采用正文首行或网站域名。也可以把浏览器里的网址拖进窗口。

- 点分组进入，双击条目查看和编辑。右键可复制、置顶、移动或删除。
- 在列表里拖动分组或同一分组中的条目调整顺序。编辑分组时可选「分区」直接展开，或选「子菜单」悬停展开。移除分组会把内容移到未分类。
- 点放大镜搜索，支持标题、分类、正文、网址、拼音和首字母。多个词以空格隔开，回车复制或打开结果。
- 菜单里的「语言 / Language」支持简体中文、繁體中文、English 和日本語，默认跟随系统。

## 命令行与 Agent

从 1.4 起，同一个 Homebrew 包安装 `openmenu` 和 `om`。前者打开菜单栏应用，后者在终端或 Agent 中直接操作本机收藏。无需 MCP、账号、API 密钥或常驻服务。自行构建时也可直接调用 `dist/OpenMenu.app/Contents/MacOS/om`。

```sh
om --help
om list
om search '润色 写作'
om list --category '写作' --full
om get "$id"
om add prompt --title '审稿' --category '写作' < prompt.txt
om add link 'https://developer.apple.com' --category '开发'
om edit "$id" --category '阅读' --pin
```

成功时输出 JSON。用 `om list` 或 `om search` 返回的条目 UUID 替换 `$id`。默认不输出正文和网址，标题本身可能来自正文首行或域名。`om get` 和 `--full` 会返回原文。传空分类名 `--category ''` 表示未分类。只有使用时才把所需的内容交给受信任的 Agent。OpenMenu 不会自动调用任何模型。

### 批量整理

让 Agent 从 `om list` 拿到当前 `revision` 和条目 ID，按需要读取正文，把计划写到 `plan.json`。示例中的版本和 UUID 要换成真实值。

```json
{
  "revision": "CURRENT_REVISION",
  "changes": [
    {"id": "ITEM_UUID", "title": "审稿", "category": "写作", "pinned": true}
  ]
}
```

```sh
om organize < plan.json
om organize --apply < plan.json
```

第一条只返回变更前后对照。第二条一次性写入，保留原有正文和网址，未提供的字段保持不变。未知或重复的 ID、未支持的字段会使整批失败。收藏库已变化时退出码为 75，重新读取后再生成计划。出错时 JSON 写入标准错误。没有批量删除操作。


## Raycast 和 Alfred

下面两个集成由 OpenMenu 项目维护，使用各自的官方扩展接口，通过 [GitHub Releases](https://github.com/cleanwk/openMenu/releases/latest) 分发。需要通过 Homebrew 安装 OpenMenu 1.3 或更新版本。无需让菜单栏应用一直运行。

- **Alfred**（需要 Powerpack）下载并打开 [OpenMenu.alfredworkflow](https://github.com/cleanwk/openMenu/releases/latest/download/OpenMenu.alfredworkflow)。输入 `om` 加空格即可浏览置顶和最近收藏，输入 `om 润色` 即可搜索。选中提示词复制原文，选中链接打开网页。Alfred 的复制、大字预览和通用操作可使用完整正文或网址。列表底部可直接新建和管理。
- **Raycast** 下载并解压 [OpenMenu-Raycast.zip](https://github.com/cleanwk/openMenu/releases/latest/download/OpenMenu-Raycast.zip)。按[官方指南](https://developers.raycast.com/basics/getting-started)准备 Node.js 和 npm。在解压后的 `openmenu` 目录运行 `npm ci`，登录 Raycast 后用 **Import Extension** 选择这个目录。运行 **Search OpenMenu**，可按分类筛选、预览原文，从操作面板直接粘贴提示词、复制网址或返回 OpenMenu 编辑。

两个入口读取同一个本地文件，沿用 OpenMenu 的排序、拼音搜索和语言设置。每次最多显示 80 条匹配，继续输入即可缩小范围。启动器会收到匹配项的完整内容。使用时请留意启动器自己的历史记录和剪贴板设置。

## 数据

本地明文文件位于 `~/Library/Application Support/OpenMenu/library.json`，以用户读写权限保存。每次修改前备份上一版到同目录的 `previous.json`。需要恢复时先退出，另存现有文件后用备份替换。损坏的收藏库不会被自动覆盖。没有同步、遥测、后台剪贴板监听或网页预取。复制会写入系统剪贴板。打开链接会交给系统浏览器。

## 开发

```sh
swift test -c release
OPENMENU_BENCH=1 swift test -c release --no-parallel
swift build
.build/debug/OpenMenu --smoke
.build/debug/OpenMenu --snapshots
scripts/build.sh
scripts/package-launchers.sh
```

调试自测使用独立内存库和独立剪贴板。单独的 benchmark 测试仅计索引查询。chineseWorkflow 另测 10,000 条模拟中文提示词的文件读取与建索引、连续检索、复制和保存，详见[性能记录](docs/performance.md)。索引对 500 条以上的库用 UTF-8 相邻字节对筛选候选，再按全部词逐一核实。

发版先更新 Info.plist 和测试，推送提交及对应版本标签。用 `scripts/stage-tap.sh <homebrew-tap 检出目录>` 生成包含归档校验值的 Formula，检查差异后推送至 [cleanwk/homebrew-tap](https://github.com/cleanwk/homebrew-tap)。验证 `brew test cleanwk/tap/openmenu`。

## 图标候选

[十个轮廓](docs/icons/candidates.png) · [三款的八种配色](docs/icons/colors.png) · [书签多色渐变](docs/icons/spectrum.png)

运行 `swift scripts/candidates.swift` 即可用原生 Core Graphics 从路径重新生成所有 1024 像素单图和预览。预览不打包进安装的应用。
