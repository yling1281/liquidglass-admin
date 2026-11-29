# 页 · 本地阅读器

原生 SwiftUI，iOS 16+，完全离线。黑白两色、细线、卡片圆角，没有渐变和投影。

## 能做什么

- **导入**：TXT / Markdown / EPUB。中文 TXT 自动识别 GBK/GB18030（直接当 UTF-8 读会乱码）；EPUB 自带封面文字信息和 spine 顺序。
- **自动分章**：按「第 X 章 / Chapter N / 序章 / 楔子 / 尾声 / Markdown 标题」切；整本没有标题时按段落均分，保证目录一定有东西可点。
- **分类**：标签由你自己打，不做机器猜。标签可以当筛选用。
- **排版**：字号 14–30、行距 1.2–2.4×、段距、页边距、首行缩进两字，全部实时预览。
- **字体**：系统 / 衬线（New York）两种内置，另外可以导入 ttf / otf / ttc，导入后立刻出现在字体列表里。
- **主题**：整个 App 跟进系统深浅色，也可以强制白天 / 夜间；阅读背景另有六档（跟随主题 / 纸白 / 米白 / 浅灰 / 深灰 / 墨黑）。
- **进度**：精确到章节内的滚动比例，退出即存。

## 文件都在哪

```
Sources/App.swift               入口，主题跟随设置
Sources/Library.swift           书库、导入、进度、标签
Sources/Models.swift            Book / Chapter / ReaderSettings / 主题枚举
Sources/Chapterizer.swift       自动分章
Sources/TextDecode.swift        编码识别（UTF-8 / GB18030 / UTF-16）
Sources/Epub.swift              EPUB 解析（OPF + spine + XHTML 转文本）
Sources/Zip.swift               自写 ZIP 读取（Compression 框架做 raw DEFLATE）
Sources/FontLibrary.swift       字体注册与导入
Sources/LibraryView.swift       书架
Sources/BookDetailView.swift    书籍详情、标签、目录
Sources/ReaderView.swift        阅读页 + 正文渲染（UITextView）
Sources/ReaderSettingsView.swift 排版与外观设置
Sources/Theme.swift             颜色、细线、按钮风格
```

## 云打包

推到 GitHub 后由 `.github/workflows/reader-ipa.yml`（在仓库根目录）在 macOS runner 上编译，产出未签名 IPA 发到 Release，tag 形如 `reader-build-N`。用全能签 / Sideloadly / AltStore 自签安装。

本地有 Mac 的话：

```bash
cd reader
xcodegen generate
open PageReader.xcodeproj
```

## 已知边界

- 正文用 `UITextView` 纵向滚动，不是仿真翻页。翻页模式需要自己按字号切页，后续可以加。
- EPUB 只取文字和章节，图片、脚注链接、DRM 都不处理。
- 富文本样式（加粗、斜体）会被压平成纯文本，保持排版统一。
- 阅读进度按「章节内滚动比例」记，改字号后位置会有少量漂移。
