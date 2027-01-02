# galc

galc 是一款黑白灰水墨风的 AI 聊天 App（Flutter，Android + iOS 共用一套代码）。

- 源码包：见 `galc/.bootstrap-url`（构建时下载解压到 `galc/app`）
- 流水线：`.github/workflows/galc.yml`
- 产物：Release 里的 `galc-apk-<N>`（Android APK，debug 签名可直接安装）与 `galc-ipa-<N>`（iOS 未签名 IPA，需自签）
- 失败日志：tag 为 `galc-apk-log-<N>` / `galc-ipa-log-<N>` 的预发布

功能：手机号验证码注册（密码 + 二次确认）、手机号 + 密码登录、验证码找回密码；助手配置（提示词/模型/温度）；多会话；无限上下文；MCP 工具（Streamable HTTP）；伴侣人设模式（模拟真人记忆：重要的事记得深、琐事淡忘成模糊印象）。


v0.2.0：新增启动动效、水墨 logo 应用图标、模型供应商管理（DeepSeek / GLM / Kimi / Claude / Gemini / OpenAI，拉取模型）、公告与更新弹窗。


v0.3.0：首页服务器状态毫秒条与 15 秒轮询、公告/更新轮询弹窗、DeepSeek 内置网页登录自动抓取 API Key。


v0.4.0：个人与 AI 头像、Markdown 文本渲染、深度思考模式（展示思考过程）、连接器页面（主动感知 / 剪贴板 / 时间 / 网页读取 / HTTP 接口 / GitHub / Notion）。

0.6.0: cloud sync & relay hosted on GALC domain (galc-ai-chat.app.workbuddy.host/galc-sync).

0.6.0 rebuild: fix static QR URL helper.
