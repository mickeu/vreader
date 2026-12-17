# PDF 与 Markdown 补证 20：`SwiftUI.State<Value>` 的 `_location` 假说判定 + `EbookReaderView` 70 字段字节偏移表（第 195 轮）

> 轮次：195。素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 0x100000000，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信）、`/tmp/txtr/r185_lib.py`（二分索引读 asm）、`/tmp/txtr/stubmap.json`、`/tmp/txtr/r171_fixups.pkl`、`/tmp/txtr/r185_fields.txt`。
> 上游：`PDF与Markdown-补证19.md`（§2.3 70 字段名、§2.4 第 47 号字段类型、§2.7/2.8 第 7 字争议、§5 建议）、`-补证18.md`。
> 本轮两件主攻：(1) 判定 `SwiftUI.State<Value>` 是否含 8 B 类字段 `_location`（假说 A `{_value}` vs B `{_value, _location}`）；(2) 算 `EbookReaderView` 70 个字段的字节偏移。

（流式落盘：先写骨架，逐节补结论。）

## 0. 结论速览

1. **【定案 · 假说 B 成立】`SwiftUI.State<Value>` 在本 SDK 是两成员结构 `{ _value: Value @0, _location: AnyLocation<Value> @alignUp(size(Value), 8) }`；`_location` 是一枚被无条件 `swift_release` 的 8 B 类引用。** 判决证据来自 `EbookReaderView` 值析构（外围闭包析构 `0x1000ac6b0`）：它按字段偏移槽 `[meta + 0x10 + 4i]` 逐字段销毁，其中
   - 第 19 号字段 `_showMarks`（`State<Bool>`，槽 `[x21,#0x5c]`）：`ldr x0,[x8,#0x8]; bl 0x100977030(swift_release)` ⇒ `State<Bool>` 在 **+8** 有一枚类引用（`Value=Bool` 只有 1 B ⇒ `_location` 在 alignUp(1,8)=8）；
   - 第 42 号字段 `_selectionSearchQuery`（`State<String>`，槽 `[x21,#0xb8]`）：`ldr x0,[x8,#0x8]; bl 0x100976d00(swift_bridgeObjectRelease)` + `ldr x0,[x8,#0x10]; bl 0x100977030(swift_release)` ⇒ `_value`=String 占 0..0xf，`_location` 在 **+0x10**；
   - 第 13 号字段 `_selectedCatalogID`（`State<Int?>`，槽 `[x21,#0x44]`）：`ldr x0,[x8,#0x10]; bl swift_release` ⇒ `Int?` 占 16 B，`_location` 在 +0x10。
   ⇒ 公式 `_location_off = alignUp(size(Value), 8)` 三点吻合；假说 A（`{_value}` 单成员）被直接否证。

2. **【更正 · 关键】第 47 号字段 `_searchReturnWindow` 的真实类型是 `State<ReaderSearchReturnWindow>`（不含 `?`），不是补证 19 §2.4 记的 `State<ReaderSearchReturnWindow?>`。** 依据：该字段（槽 `[x21,#0xcc]`）的销毁块只对 `+0x28` 做 bridge 释放、对 `+0x30` 做 `swift_release`（= `_location` 在 48），对应 `size(Value)=48=R`；若真是 `State<R?>` 则 `_location` 应在 56、且 `+0x28` 的 bridge 释放必须带 Optional tag 守卫——两条都不成立。`0x100a5d460` 记录末尾的 `Sg` 归属另行讨论（见 §3）。

3. **70 字段偏移表**：见 §4（按 `alignUp` 累加，给出全 70 项 + 总 size）。

## 1. 方法

- 函数边界：`r176_fstarts.json`（list of int，30460 条），`fend(a)` = 下一条起点。
- 反汇编读法：`r185_lib.asm_range(lo,hi)`；行格式 `ADDR:` + 空格 + TAB + `MNEMONIC` + TAB + `OPERANDS`。
- ARC 符号名：`stubmap.json`，本轮用到的：`0x100977030`=swift_release、`0x100977048`=swift_retain、`0x100976d00`=swift_bridgeObjectRelease、`0x100976d18`=swift_bridgeObjectRetain、`0x100976a24`=objc_release_x8、`0x100976ca0`=swift_allocObject、`0x1009740f0`=`$s7SwiftUI5StateV12wrappedValuexvs`（State.wrappedValue.setter）、`0x100976e50`=swift_getEnumCaseMultiPayload、`0x10097712c`=swift_unknownObjectRelease、`0x100973070`=`$s7SwiftUI13DismissActionVMa`、`0x100972824`=`$s10Foundation4UUIDVMa`。

## 2. 主攻一：`State<Value>` 的 `_location` 假说判定

（见 §0 第 1 条，详细取证在 §2.1–§2.4）

### 2.1 关键取证载体：`0x1000ac6b0` 是「捕获了 EbookReaderView 的闭包上下文析构」

- 函数边界 `0x1000ac6b0 .. 0x1000ad10c`（2652 B）。
- `0x1000ac6d4 bl 0x1000a1a40`（EbookReaderView 元数据访问器）→ `x21 = 元数据`，此后整段只用 `ldrsw x8,[x21,#0x10+4i]` 取字段偏移 ⇒ **x21 恒为 EbookReaderView 元数据**（本函数内 x21 只写一次，见 0x1000ac6d8；末尾 0x1000ad0f4 才从栈恢复）。
- `0x1000ac6e0 ldrb w10,[x8,#0x50]`（VWT flags 低字节=align-1）→ `0x1000ac6e4 add x9,x10,#0x20` / `0x1000ac6ec bic x22,x9,x10` = `alignUp(0x20, align)` → `0x1000ac728 add x22,x20,x22` ⇒ **被析构的 EbookReaderView 值位于 self+0x20**，其后所有字段访问都是 `add x?,x22,偏移槽值`（x22 = 值基址）。

### 2.2 逐字段销毁块（槽号 → 字段号 = (槽−0x10)/4）

（表格在 §2.3 给出全集；这里只列判决用的三条）

| 字段 | 槽 | 指令原文（`0x1000ac…`） | 判读 |
|---|---|---|---|
| #19 `_showMarks` | `[x21,#0x5c]` | `acba0 ldrsw x8,[x21,#0x5c]` / `acba4 add x8,x22,x8` / `acba8 ldr x0,[x8,#0x8]` / `acbac bl 0x100977030` | `State<Bool>`：**+8 一枚类引用被 swift_release** ⇒ 有 `_location` |
| #42 `_selectionSearchQuery` | `[x21,#0xb8]` | `acd38 ldrsw x8,[x21,#0xb8]` / `acd3c add x8,x22,x8` / `acd40 ldr x0,[x8,#0x8]` / `acd44 bl 0x100976d00` / `acd48 ldr x0,[x8,#0x10]` / `acd4c bl 0x100977030` | `State<String>`：String 的 bridge 对象在 +8（String 本体 0..0xf）→ `_location` 在 **+0x10** |
| #13 `_selectedCatalogID` | `[x21,#0x44]` | `ac894/…`: 见 §2.3 表 | `State<Int?>`：+0x10 释放 ⇒ `Int?` 占 16 B |
| #47 `_searchReturnWindow` | `[x21,#0xcc]` | `acea8 ldr x0,[x20,#0x28]; bl 0x100976d00` / `aceb0 ldr x0,[x20,#0x30]; bl 0x100977030` | `State<R>`：`R.scrollPositions` bridge@0x28，`_location`@0x30 ⇒ size(R)=48 |

（待续）

## 3. 待验证

（待填）

## 4. `EbookReaderView` 70 字段偏移表

（待填）
