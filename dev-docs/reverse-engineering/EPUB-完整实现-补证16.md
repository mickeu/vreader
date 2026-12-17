# EPUB 完整实现 · 补证 16 —— EPUB → ReaderProgressWriter 抵达链

（本轮进行中草稿，随结论追加更新。工作环境：/tmp/txtr/txt-reader（arm64，未加壳）；VA = 0x100000000 + fileoff；反汇编 /tmp/txtr/full.asm。）

## 0. 本轮任务与起点（承接补证 15）

补证 15 结尾的「未证实」第 1、2 条：

1. `onCommitPreparedPage` 的闭包体 → ReaderProgressWriter：未证实。已定位 invoke 点 `0x1004264b8 blr x21`（PageCurl 提交函数 `0x100425ee4` 内），closure pair 位于 Coordinator `+0x3b0/+0x3b8`（= 嵌入的 PageCurlReaderView 值 index 25 的最后 16 字节）；但闭包实体（构造点传入的函数指针）未定位。
2. EPUB → Writer 的间接边：未证实。EPUB 两段内无任何 `bl` 到 Writer 六个入口、无任何引用单例 `0x100bd8cf8`。

本轮专攻：
- (A) 从 Coordinator `+0x3b0/+0x3b8` 的 store 找闭包代码指针/上下文，追闭包体内部是否到 Writer / Book 写。
- (B) 找 EPUB 第二条进度提交路径（离开页 / 退出阅读 / 后台）——EPUB 页控制器 / Coordinator 区对 Writer 入口或 Book 写函数的 `bl`。
- (C) 若走不到 Writer，给否定证明（已查闭包 + 已扫范围）。

（以下各节分析结果陆续写入）
