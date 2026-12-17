# TXT 阅读宿主结构 · 补证 2（第 173 轮）

## 本轮挑的两条未闭合项（原文照录）

来源：`TXT-阅读宿主结构-补证.md` §未证实 第 1、2 条（该节编号最靠前的两条）

**第 1 条原文：**
> 1. **witness 表到 Swift 协议要求名的一一映射**：`makeUIView/updateUIView/makeCoordinator` 是按「行为 + ABI（swiftself=x20、初始化调用序列）」认定，未解出 `__swift5_proto` 的 conformance descriptor → requirement 名。`0x100415d44`、`0x10007b64c`、`0x100078088` 等 8 个槽位业务名未证实。

**第 2 条原文：**
> 2. **谁构造 `TextReaderPageView` 并传入 `0x1003a16d4`**：无 direct `bl` 到 `0x1003a16d4/0x1003a1778`（只有 `__TEXT.__const` 的相对表项 `0x10098c338/0x10098c340`）；`ReaderPagedSurfaceView` / `PageCurlContentUIView` 里哪个 SwiftUI body 产出该值未闭合。

已知前提（前轮已落盘，本轮不改写）：
- `TextReaderPageView` desc `0x1009db754`，fielddesc `0x100aa8af8`，metadata `0x100b2de00`，VWT size `0x100b2ddd0/0x100b2ddd8 = 0x128`。
- witness 相对表项（`__TEXT.__const`，4-byte relative）：`0x10098c338 → 0x1003a16d4`、`0x10098c340 → 0x1003a1778`、`0x10098c348 → 0x100415d44`、`0x10098c350 → 0x1003a17c8`；另有 `0x10098c358..0x10098c380` 六个槽位 → `0x10007b64c/0x100078088/0x10007b654/0x10007b658/0x1000c63b4/0x1000c63e4`。
- 表头区：`0x10098c308 → 0x100b31a31`（协议描述）、`0x10098c30c → 0x1009db754`（TextReaderPageView 描述符）。

（后续各节随分析补齐。）
