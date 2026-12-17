# EPUB 完整实现 · 补证 19 —— PageCurlReaderView 的 SwiftUI View.body / 视图构造点定位（第 159 轮）

> 进程：draft 先落盘，随后逐节追加。工具：/tmp/txtr/ 下 python 脚本扫 full.asm 与 Mach-O 字节（禁用 r2 批量）。

## 0. 地基（前轮已证，直接引用）
- 补证17（198.7KB）：`__swift5_capture` 全解无闭包捕获 PageCurlReaderView；`0x10042a474` = UIViewRepresentable 见证表 makeCoordinator 项，同表 `0x10042a38c/0x10042a3d4/0x10042a424`。
- 补证18（25.0KB）：`__text` 写 `+0x3a8/+0x3b0` 的 178 条全是值见证拷贝（0x10042c248 / 0x10042c700 / 0x10042cfdc），`+0x3b8` 6 处 memcpy 均为复制；metadata 访问器 `0x10042d62c` 0 引用。结论：静态偏移无 (invoke,context) 构造点。
- 类型元数据 descriptor `0x1009dc408`（PageCurlReaderView），协议见证表 `0x10098f854`→`0x1009dc408`。

## 1. 待办
（1）PageCurlReaderView 类型元数据 / 字段 offset 表 / metadata accessor xref 全量追调用者。
（2）判断哪个调用者是 View.body / representable 构造点；沿 scan_dyn.py 泛型候选验证。

## 2. 分析记录
（待填）
