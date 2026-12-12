<img src="Sources/OpenMenu/R2.png" alt="OpenMenu" width="88">

# OpenMenu

Mac 菜单栏里的个人提示词和链接收藏夹。点击菜单栏的流彩书签，直接从分组列表中复制提示词或打开链接。用 ⌃⌥空格 打开搜索和管理面板。下图使用示例数据，首次安装不会添加示例收藏。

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

| 快捷键 | 操作 |
| --- | --- |
| ⌃⌥空格 | 显示或收起搜索与管理面板 |
| ⌘N / ⌘L | 新建提示词 / 收藏 HTTP(S) 链接 |
| ⌘S | 保存，可留空标题，直接输入分类名即可建分类 |
| ↑ ↓ / 回车 | 选择 / 复制原文或打开链接 |
| ⌘C | 复制所选文字，未选择文字时复制整条提示词或网址 |
| ⌘E / ⌘F | 编辑 / 聚焦搜索 |
| Esc | 清空关键词，再按关闭 |

多个关键词用空格隔开，允许分别命中标题、分类、正文或网址。标题和分类可用拼音、首字母检索，多音字以系统转写为准。标题优先，同分时置顶优先。移除分类会把内容移到未分类。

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
```

调试自测使用独立内存库和独立剪贴板。单独的 benchmark 测试仅计索引查询。chineseWorkflow 另测 10,000 条模拟中文提示词的文件读取与建索引、连续检索、复制和保存，详见[性能记录](docs/performance.md)。索引对 500 条以上的库用 UTF-8 相邻字节对筛选候选，再按全部词逐一核实。

发版先更新 Info.plist 和测试，推送提交及对应版本标签。用 `scripts/stage-tap.sh <homebrew-tap 检出目录>` 生成包含归档校验值的 Formula，检查差异后推送至 [cleanwk/homebrew-tap](https://github.com/cleanwk/homebrew-tap)。验证 `brew test cleanwk/tap/openmenu`。

## 图标候选

[十个轮廓](docs/icons/candidates.png) · [三款的八种配色](docs/icons/colors.png) · [书签多色渐变](docs/icons/spectrum.png)

运行 `swift scripts/candidates.swift` 即可用原生 Core Graphics 从路径重新生成所有 1024 像素单图和预览。预览不打包进安装的应用。
