<div align="center">
  <p><a href="README.md">English</a> · <strong>简体中文</strong></p>
  <img src="Assets/cover.png" width="100%" alt="ThreadCue — Pick up where you left off. 随时切换，思路不断。右侧是用虚构会话渲染的悬浮窗，展示会话目标、这次请求和离开后的新进展。">
  <p><strong>macOS 14+</strong>　 ·　 SwiftUI　 ·　 本地与 SSH 会话　 ·　 <a href="LICENSE">MIT</a></p>
  <p><a href="#快速开始">快速开始</a>　 ·　 <a href="#使用方式">使用方式</a>　 ·　 <a href="PRIVACY.md">隐私说明</a>　 ·　 <a href="SECURITY.md">安全反馈</a></p>
</div>

# ThreadCue

**切回一个 Codex 会话，先看离开后发生了什么。** ThreadCue 是一款独立的 macOS 菜单栏应用。它跟随当前会话，在悬浮窗里显示最初目标、这次请求，以及正在做的事或最新结论。

你可以让一个会话跑测试，去另一个会话改界面。切回来时，点一下「离开后新增 3 条进展」这样的提示就能补看中间的记录。看完后，悬浮窗会自动收成一条窄栏。

> [!NOTE]
> 默认只显示本地摘录与状态。封面展示的是启用在线摘要后的效果，内容为虚构示例。开启后，选中的会话片段会发送给 Codex 并消耗额度。请先阅读[数据边界](PRIVACY.md)。

## 快速开始

前往 [Releases](https://github.com/ander-liu/ThreadCue/releases) 查看发布版本，或按以下步骤从源码构建。

准备一台运行 macOS 14 或更新版本的 Mac，安装 Codex 桌面端、Xcode Command Line Tools 和 Python 3。升级前请退出正在运行的 ThreadCue。

```bash
git clone https://github.com/ander-liu/ThreadCue.git
cd ThreadCue
./test.sh
./build.sh
open ThreadCue.app
```

在 Codex 里打开一个已有会话，再切换到另一个。悬浮窗会跟随切换。若窗口已隐藏，点击菜单栏的 **T** 图标，选择「显示并展开 ThreadCue」。

## 使用方式

| 想做什么 | 如何操作 |
| --- | --- |
| 查看离开后的变化 | 点击新增进展提示，或从右下角打开「进展记录」。 |
| 保持窗口展开 | 点击图钉。未固定时，窗口通常会在约 13 秒后收起。 |
| 暂时查看另一个会话 | 从「同账号本地会话」选取，查看后点击「恢复跟随」。 |
| 跨应用查看进度 | 在菜单中勾选「切到其他应用时仍显示」。共享屏幕前记得隐藏窗口。 |

### 用 Codex 生成摘要

在菜单中开启「使用 Codex 生成摘要」。展开会话并停留约两秒后，ThreadCue 会用本机已登录的 Codex CLI 启动独立的临时会话。原会话不会收到新消息。生成失败时可手动重试。

CLI 需要支持临时会话、只读模式和结构化输出，详见 [Brief.swift](Sources/Brief.swift)。即使经过过滤，文本中仍可能包含人名或项目细节。进展记录也可能显示原文。

### 查看 SSH 会话

1. 在 Codex 切换到 SSH 会话，选择「允许只读连接…」。远端需要 Python 3 和兼容的 Codex 记录，本机需已配置主机别名、验证主机密钥并支持非交互式登录。
2. 如需摘要，先开启摘要总开关，再勾选「允许此主机使用 Codex 摘要」。这个授权适用于该主机上的其他会话，退出应用后失效。

## 已知限制

- 会话跟随依赖 Codex 桌面端的本地导航记录和 SQLite 数据结构。多个窗口同时打开时，最后一次导航可能与前台窗口不同。
- 仅在可识别当前本地账号和用户时列出最近的同账号会话，最多 24 个。远程连接失败时不会改读同名本地会话。
- 长会话、日志轮转和远程截断可能导致记录或计数不完整。重要结论请回到原会话核对。

## 开发与打包

| 命令 | 作用 |
| --- | --- |
| `./test.sh` | 使用合成会话、临时 SQLite 库和模拟 CLI 测试，无需连接 SSH 或调用模型。 |
| `./build.sh` | 编译应用、生成图标、检查包内资源并在本机临时签名。 |
| `./Assets/render.sh` | 用[矢量图形](Sources/Brand.swift)和[悬浮窗组件](Sources/Card.swift)重新渲染 Logo 和中英文封面。 |
| `python3 package.py` | 按清单生成源码 ZIP，包含文档和图片，不包含应用、偏好设置和 Git 历史。 |

提交问题时，请按照[安全说明](SECURITY.md)使用虚构数据。

## 许可证

本项目采用 [MIT 许可证](LICENSE)。

---

<p align="center"><img src="Assets/logo.png" width="40" alt=""><br><strong>Pick up where you left off.</strong><br>随时切换，思路不断。</p>
