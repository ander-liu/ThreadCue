**Pick up where you left off.** ThreadCue follows your active Codex thread and shows the goal, latest request, and progress in a floating macOS card.

- See what changed while you were away. Pin the card or let it collapse into a compact status bar.
- Follow local threads and grant read-only SSH access one host at a time.
- Use local excerpts by default. Optional summaries send selected text to Codex through your local CLI and count toward your usage.

### Download

- **ThreadCue-0.3.0-macOS-arm64.zip** contains the app for Apple silicon Macs running macOS 14 or later. The interface and generated summaries are in Simplified Chinese. Unzip the archive, move ThreadCue to Applications, and open it alongside the Codex desktop app.
- **ThreadCue-0.3.0-source.zip** contains the source, build scripts, bilingual guides, artwork, and MIT license.
- **SHA256SUMS** lists checksums for both archives.

The app is ad hoc signed and has not been notarized by Apple. If macOS blocks it, you can [build from source](https://github.com/ander-liu/ThreadCue/blob/v0.3.0/README.md#quick-start).

### 中文说明

适用于搭载 Apple 芯片、运行 macOS 14 或更新版本的 Mac。下载 **macOS-arm64** 压缩包，解压后将应用移入「应用程序」文件夹，与 Codex 桌面端一起使用。应用使用临时签名，未经 Apple 公证。若系统阻止运行，可按[中文指南](https://github.com/ander-liu/ThreadCue/blob/v0.3.0/README_zh.md#快速开始)从源码构建。

默认仅显示摘录和状态。在线摘要需要单独开启，会向 Codex 提交选中的会话片段并消耗额度。SSH 读取与远程摘要分别授权。
