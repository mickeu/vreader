# EPUB 完整实现 · 补证 18 —— `PageCurlReaderView` 的 `+0x3a8/+0x3b0`（`onCommitPreparedPage`）store 站点（构造点）

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，image base `0x100000000`，**VA = 0x100000000 + fileoff**）。
> 工具：python3 直读二进制 + `/tmp/txtr/full.asm`（101MB 文本反汇编）。**本轮未用 r2 批量命令。**
> 前序结论依赖：补证 15（`0x1004264b8 blr x21` = `onCommitPreparedPage` 调用点）、补证 16（`0x1004229a0` Coordinator 构造，整块 memcpy `0x3b8`；`0x10042a474` = `makeCoordinator()` 见证实现）、补证 17（无闭包捕获 `PageCurlReaderView`；`0x10042a474` 身份闭合）。
> 本轮专攻（窄）：在 `__text` 里找对 `PageCurlReaderView` 结构体字段 `+0x3a8`（invoke 函数指针）/`+0x3b0`（context 指针）的 **store**（含整块 `0x3b8` 的 memcpy 复制点），逐个判定是否为「视图值构造点」。

## 0. 结论先行

（草稿：正在扫描，下节回填。）

## 本轮闭合

（待补）

## 本轮未证实及已查范围

（待补）
