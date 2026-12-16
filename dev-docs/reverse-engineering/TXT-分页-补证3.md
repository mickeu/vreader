# 静页阅读 txt-reader 1.2.10：TXT 分页补证（第 3 轮）

**状态：进行中（先落盘，随后逐项追加）。** 二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64；地址均为 vaddr（`0x100000000 + fileoff`）。仅记录指令、字节与可复核数据流；未闭合项明确写「未证实」。

## 当前待闭合
- 三签名 `layoutSignature/attributedSignature/colorSignature` 的字段偏移、读写、组成与失效分支。
- `ReaderPageRangeMemoryCache` 的 key、容量/淘汰、磁盘及 generations。
- `UIPageViewController` 初始化的 receiver class 与 transitionStyle，TXT 归属。
- 卷曲状态机字段置位/清除、prepared 容器、跨章。
- 边距/首行与 path 构建；页码/进度。

本轮先采用完整 Swift metadata + chained-fixup parser，逐项保留原始字节和指令证据。
