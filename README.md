<img src="Sources/OpenMenu/R2.png" alt="OpenMenu" width="88">

# OpenMenu

Mac 菜单栏里的个人提示词和链接收藏夹。点击菜单栏的流彩书签，直接从分组列表中复制提示词或打开链接。需要搜索时，可以使用 Raycast 或 Alfred，也可以点菜单里的「搜索与管理…」。OpenMenu 不注册全局快捷键。下图使用示例数据，首次安装不会添加示例收藏。

<img src="docs/menu.png" alt="分组下拉菜单" width="220">

<details><summary>搜索与管理面板</summary>

![中文界面](docs/preview.png)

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

菜单栏下拉列表按置顶、自建分类、未分类提示词、未分类链接的顺序展示。每条只出现一次。悬停可查看摘要，点击提示词复制完整原文，点击链接打开网页，按住 Option 点击链接可复制网址。长分组可以展开「更多」。首次使用直接点击「新建提示词」或「收藏链接」，已有收藏时从底部的「更多」添加。

点击「搜索与管理…」可打开双栏面板。面板里的「… → 语言 / Language」可以随时切换简体中文、繁體中文、English 和日本語，默认跟随系统。切换只影响界面，提示词、分类和网址保持原文。

新建时可以留空标题，OpenMenu 会取首行文字或网址域名。输入一个新的分类名即可建分类。

多个关键词用空格隔开，允许分别命中标题、分类、正文或网址。标题和分类可用拼音、首字母检索，多音字以系统转写为准。标题优先，同分时置顶优先。移除分类会把内容移到未分类。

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
