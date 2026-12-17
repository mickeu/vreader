# PDF 与 Markdown 补证 18：PDF 杂项补证（第 164 轮）

> 轮次：164。素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，基址 0x100000000）、`/tmp/txtr/full.asm`、`cstring_addr.txt`、`fieldmd.txt`、`stubmap.json`。
> 目标（只做两件 + 一件余力）：
> 1. 解 `0x10002d448` 所在对象的**类型名**（descriptor `0x1000260c8` 的名称，走 `__swift5_types` / field descriptor 名解码），并说清 `0x10002d448` 是什么函数/访问器。
> 2. 查 `0x10097508c` 这个 stub 的导入符号身份（stub 表 → `__la_symbol_ptr` / `__got` 的 rebase 名，或 stubmap）。
> 3. 余力：`EbookPreviewView`（元数据访问器 `0x1000b7a60`）的调用者清单。
>
> 上游已定（补证 17 / 158 轮）：
> - `0x100035e34`（onMove 闭包体）→ `bl 0x100035ed4`（440 条主体）；PDF 分支里有 `blr x28` 与 `0x10002d448` 返回的两个指针（x0=fn，x1=带 +0x28 字段的对象）；非 PDF 分支有 `0x10097508c`（stub 不在补证 17 用的 stubmap 1860 条里）。
> - 已知命名：`0x1000a1a40`=EbookReaderView、`0x1000b7a60`=EbookPreviewView、`0x1001bf3b0`=Book、`0x1000b66e8`=ReadOnlyPDFView、`0x100026be8`=`ret` 空闭包。
> - 补证 17「未证实 A/B」原文：`0x10002d448` 分配 0x110 字节对象、拷 6 组 16 字节（State 快照），调 `0x100976e98`（swift_getKeyPath）/`0x10097709c`（swift_storeEnumTagMultiPayload）/`0x1009740d8`（State.init(wrappedValue:)）；`0x1001a5010` 是 index/count→Double 钳位计算。

（流式落盘：先写骨架，逐节补结论。）

## 0. 结论速览

（待填）

## 1. 方法与工具

（待填）

## 2. 0x10002d448 的类型名与身份

（待填）

## 3. stub 0x10097508c 的导入符号身份

（待填）

## 4. 余力：EbookPreviewView（0x1000b7a60）调用者清单

（待填）

## 5. 本轮闭合

（待填）

## 6. 本轮未证实及已查范围

（待填）
