# TOC 目录跳转专项 · 补证30（第 423 轮 b 支）

> 承接 `TOC目录跳转专项-补证29.md` §四：**U-29-A（0xd5 B 视图值类型名）/ U-29-C（`"chapter"`/`"autoBlock"` 逐分支走法）/ U-29-B 复核（+0xd3/+0xd4 语义）**；U-29-D 按点名只列一行。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`（**注意：该文件系统性漏掉 `ret` 0xd65f03c0**，本轮所有「函数体」判定均用原始字节复核）；函数边界只用 `/tmp/txtr/r176_fstarts.json`；索引 `r171_fixups.pkl`（`fix` 35312 条 / `rev` 16744 条，**rev 的键是整数**）/ `r358_binds.json` / `r368_stubmap.json`。
> Swift 源码副本：`/tmp/rt_dl`（runtime，含 `Enum.cpp` / `Metadata.cpp`）、`/tmp/r380`（`Metadata.h` / `swift_Metadata.h` / `swift_MetadataValues.h` / `vwtlist.txt` / `vwtbits.txt`）。
> 纪律：共享目录只用 `file_write` / `file_edit`；扫描全程 `rg`；新脚本前缀 `r423b_`，全部落 `/tmp/txtr/`。

---

## 一、结论速览

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-29-A** 「0xd5 B 值（尾 +0xd0 UInt16 + +0xd2/d3/d4 Bool）」的类型名 | **闭合（类型已定位，且原描述被更正）**：那个值**不是工程内 struct，也不是「带 3 个 Bool 字段的结构体」**，而是 **SwiftUI 泛型 `_ConditionalContent<A, B>` 的三层嵌套实例**，最外层实例 `size = 0xd5`（0xd4 payload + 1 字节枚举 tag）。逐层：`L1 = _ConditionalContent<SavedMarksEmptyState, SavedMarksList<Item, SavedTextRow>>`（0xd3）、`L2 = _ConditionalContent<L1b, Group<L1t>>`（0xd4）、`L3 = _ConditionalContent<L2, Group<L1t>>`（0xd5）。**尾部三个字节 +0xd2/+0xd3/+0xd4 分别是 L1/L2/L3 三级 `_ConditionalContent.Storage` 的枚举 tag 字节**（Swift runtime 公式 `totalSize = max(payload) + numTagBytes`，tag 写在 `value + payloadSize`，`/tmp/rt_dl/Enum.cpp` L404-408 / L601-602），不是业务 Bool 字段。`+0xd0` 的 UInt16 也不是独立字段，而是 `SavedMarksEmptyState.settings`（=`ReaderSettings`，0xc2 B @+0x10）的末两个 1 字节字段 `dayTextMatchesBackground@0xc0` / `nightTextMatchesBackground@0xc1` 被 `ldrh/strh` 成对搬运。**补证29 里被当成「一致性表」的 `0x100b2c2a0` 经本轮定性为 `SavedMarksEmptyState` 的 ValueWitnessTable**（size 210=0xd2，stride 216=0xd8），其第 6/7 槽 `0x1002f8d6c`/`0x1002f8db4` 是 `getEnumTagSinglePayload` / `storeEnumTagSinglePayload`（不是协议 witness）。**同时修正 补证29 的 FOV 扫描负证据**（脚本读错了描述符字段，见 C-30-1 / §2.2） | **闭合** |
| 2 | **U-29-C** `0x1002d5934` 内 `"chapter"` / `"autoBlock"` 两常量逐分支 | **闭合**：两常量只在 `0x1002d5d5c` 一处成对进入 `_stringCompareWithSmolCheck`（`x0/x1 = "chapter"`(0x68637061746572 / 0xe700000000000000)、`x2/x3 = "autoBlock"`(0x636f6c42746f7561 / 0xe90000000000006b)、`w4 = 0` = expecting .equal），**是一次「常量 vs 常量」比较（恒 false）**——这是源级 `kind == "chapter"` 之类判断被编译器降级/折叠后的残留形态（同形代码在同一二进制里的闭包 `0x1001ae56c` 原样重现，见 §2.7）。`tbz w19,#0x0`（`0x1002d5d9c`）两条出口：**bit0=0 → 0x1002d5e44 → 返回"调用方传入的 chapterTitle，或空串时回退 block 字段 @FOV[0]"**（= `SavedTextRow.title` 的直接来源，两者都是 **String → 字段 #0 `title`**）；**bit0=1 → 落到 0x1002d5da0 → 调闭包 `0x1001ae56c`（x20 = TextBlock 拷贝缓冲），返回值取 x0/x1**（= 另一条 title 构造支：`block.FOV[0] + "Text"` / 由 `Int.description` 拼的编号串 / 原样 `block.FOV[0]`）。**`0x1002d5934` 只产 title，不产 identifier**（`SavedTextRow.openIdentifier`=字段 #9 不在本函数内，见 §四 U-30-B） | **闭合** |
| 3 | **U-29-B** 复核 补证29 §2.2(d) 两条推断（+0xd3/+0xd4 业务语义） | **闭合（但结论被更正）**：三字节全是 `_ConditionalContent.Storage` 枚举 tag，不是业务标志位。+0xd2：`0x1002f3870` 置 1（在把 `SavedMarksList` 的 {数组,闭包 fn,ctx} 三字写进 +0/+8/+0x10 之后）/ `0x1002f387c` 清 0（在把 `SavedMarksEmptyState`的{text,settings}写完之后）⇒ **0 = .trueContent(空态)，1 = .falseContent(列表)**。+0xd3：`0x1002f3384` 置 1 于 `0x1002d4594`（紧跟在把 `0x1002d5eb4` 返回的 0xd3 B L1t 值拷进 `x19+0x1c0` 之后）/ `0x1002f33ac` 清 0 于 `0x1002d4d40`（紧跟在 L1b 值之后）⇒ **L2 的 tag：1 = 走 Group<L1t> 支，0 = 走 L1b 支**。+0xd4：全镜像只有 `0x1002f3390` 的**清 0**（`0x1002d46d8` / `0x1002d4e84`，均紧跟 L2 值拷贝之后）⇒ **L3 的 tag 恒为 0 = .trueContent(L2)**——不是「空态标志」，而是「外层的 else 支从未被选中」的编译期常量 | **闭合（结论更正）** |
| 4 | **U-29-D** `SavedTextRow` 运行期 FOV | 一行：lldb 域，不做（`desc 0x1009da85c` flags `0x00010051`，ksf=0x1 → `MetadataInitialization::Singleton`，FOV 由 completion function 在运行期写；静态只拿到 `vwtlist.txt` 的 `size=0 stride=0` 占位） | — |

**本轮新增/更正的小结（便于验收）**：

- **C-30-1（重大工具错误）**：`r421c_boolscan.py` 把 `u32(desc+0x18)` 当成 FieldOffsetVectorOffset —— 实际 `desc+0x14` 才是 `NumFields`、`desc+0x18` 才是 `FieldOffsetVectorOffset`（Swift ABI：`TargetTypeContextDescriptor` 占 0x14 字节，struct 追加 `NumFields`/`FieldOffsetVectorOffset`）。所以补证29 「0 个非弹性 FOV 含 0xd2/d3/d4」的**负证据无效**。修正后（`r423b_fov.py`）命中 **4 个类型**：`EbookSettingsPanel`(FOV 含 0xd2,0xd3,0xd4，size 0x130)、`ReaderBackgroundSettings`(0xd2)、`ReaderDisplaySettings`(0xd2)、`TextReaderPageView`(0xd2)——但**它们的 size 分别是 304/232/264/296，都不是 0xd5**，所以「0xd5 B 值 = 工程内某个非泛型 struct」这一假设仍然被排除（只是理由要换成正确的扫描结果）。
- **C-30-2**：`0x100b2c2a0` 不是「协议一致性 / witness-table pattern」，是 **ValueWitnessTable**（`SavedMarksEmptyState` 的）。
- **C-30-3**：`+0xd0` 不是 UInt16 字段（是 ReaderSettings 尾部两个 Bool 被 LDRH 成对搬）。
- **C-30-4**：`+0xd2/+0xd3/+0xd4` 不是三个 Bool 字段（是三层 `_ConditionalContent` 的 tag 字节）。
- **C-30-5**：`full.asm` / 历史脚本的 dump 会漏 `ret`；本轮全部用原始字节复核过（`0x1002f338c` 等 5 处 = `c0035fd6`）。

---

## 二、证据链

### 2.1 U-29-A 第一步：`0x100b2c2a0` 定性 = `SavedMarksEmptyState` 的 ValueWitnessTable（脚本：`r423b_mem.py` / `r423b_vwt.py`）

**(a) 0x100b2c2a0 的形状（原始 8 字节槽 + `r171_fixups` 解码）**

```
0x100b2c2a0: [rebase→0x1002b868]  destroy
0x100b2c2a8: [rebase→0x1002f8984]  initializeBufferWithCopyOfBuffer
0x100b2c2b0: [rebase→0x1002f89c4]  initializeWithCopy
0x100b2c2b8: [rebase→0x1002f8aa8]  assignWithCopy
0x100b2c2c0: [rebase→0x1002f8c2c]  initializeWithTake
0x100b2c2c8: [rebase→0x1002f8c70]  assignWithTake
0x100b2c2d0: [rebase→0x1002f8d6c]  getEnumTagSinglePayload
0x100b2c2d8: [rebase→0x1002f8db4]  storeEnumTagSinglePayload
0x100b2c2e0: 000000d2 00000000            size   = 210 (0xd2)
0x100b2c2e8: 000000d8 00000000            stride = 216 (0xd8)
0x100b2c2f0: 02030007 7fffffff            flags  = 0x02030007 / numExtraInhabitants = 0x7fffffff
```
- 与 Swift ABI 的 VWT 布局逐字段吻合（`size@+0x40`、`stride@+0x48`、`flags@+0x50`、`xi@+0x54`）。独立旁证：`0x1002d59e4 ldur x8,[x0,#-0x8]`（取 metadata 的 VWT 指针）后接 `0x1002d59ec ldr x8,[x8,#0x40]` —— **`[VWT+0x40]` 就是 size**，与这里 size@+0x40 一致。
- flags `0x02030007` 解：`align = (0x07)+1 = 8`；`IsNonPOD(0x10000)`、`IsNonInline(0x20000)`、`IsAddressableForDependencies(0x2000000)`（常量定义见 `/tmp/r380/swift_MetadataValues.h` L161-310，另有 `/tmp/r380/vwtbits.txt` 的 618 条实测分布可交叉验证）。numExtra=0x7fffffff 是「非枚举/无额外居民」哨兵（`vwtlist.txt` 里所有普通 struct 都是 2147483647）。

**(b) FIXREV 反查：它是谁的 VWT**

```
rev[0x100b2c2a0] = ['0x100b2c300']         （唯一引用）
rev[0x1002f8d6c] = ['0x100b2c2d0']         （槽 6 唯一引用）
rev[0x1002f8db4] = ['0x100b2c2d8']         （槽 7 唯一引用）
rev[0x1002f8984..0x1002f8c70] 各 = ['0x100b2c2a8'..'0x100b2c2c8']（槽 1..5 各自唯一）
rev[0x1002b868] = 约 160 个 VWT 的第 0 槽（destroy 是共享桩，非特异）
```

`0x100b2c300` 处 = `[VWT ptr][kind][desc ptr]`：

```
0x100b2c300: rebase→0x100b2c2a0   ← VWT 指针（FullMetadata 的 -8 槽）
0x100b2c308: 0x0000000000000200   ← MetadataKind::Struct
0x100b2c310: rebase→0x1009da8cc   ← txt_reader.SavedMarksEmptyState 描述符
0x100b2c318: 0x0000000000000010   ← FOV（见 (c)）
```
⇒ **metadata 地址 = 0x100b2c308**（不是 0x100b2c300 —— 0x100b2c300 是 `FullMetadata` 的 VWT 槽，位于 address point −8）。

**(c) 描述符 0x1009da8cc 逐字段（修正后的偏移口径）**

```
0x1009da8cc +0x00 flags  = 0x00000051   → kind 17(Struct)，IsUnique，非泛型，ksf=0（mi=None）
0x1009da8cc +0x04 parent = +0x4 + s32   → 0x1009d7264 (txt_reader module)
0x1009da8cc +0x08 name   → 0x100988ee0  = "SavedMarksEmptyState"
0x1009da8cc +0x0c access → 0x1002f8e2c
0x1009da8cc +0x10 fields → 0x100aa7a34  （2 条 FieldRecord：text / settings）
0x1009da8cc +0x14 NumFields = 2                  ★（r421c_boolscan 误把这个当 FOV 偏移）
0x1009da8cc +0x18 FieldOffsetVectorOffset = 2    ★（单位 = 8 字节字，相对 metadata）
```
FOV 地址 = `metadata + 2*8` = `0x100b2c308 + 0x10` = **0x100b2c318**，内容 `[0x00000000, 0x00000010]` ⇒ **`text` @+0x00，`settings` @+0x10**。

字段类型：`text: String`（typeref 0x1009ea5de，标准 String）；`settings: txt_reader.ReaderSettings`（desc `0x1009d8e38`，21 字段，`vwtlist.txt` 实测 **size = 194 = 0xc2**，stride 200）。尺寸闭环：`0x10 + 0xc2 = 0xd2 = VWT size` ✓✓。这正是「0xd5 B 值尾部」里那个 `+0xd0` 的来源（见 §2.5(e)）。

**(d) 访问函数 0x1002f8e2c（原始字节，复核 full.asm 漏 ret）**

```
0x1002f8e2c: 900041a0   adrp x0, 0x100b2c000
0x1002f8e30: 910c2000   add  x0, x0, #0x308      ; x0 = 0x100b2c308 = metadata
0x1002f8e34: d2800001   mov  x1, #0
0x1002f8e38: d65f03c0   ret                      ; ← full.asm 未输出，原始字节取证
（0x1002f8e3c 是另一个 8 字节函数：52800603 mov w3,#0x30 ; 1419f79e b 0x100976cb8
  = swift_allocateGenericValueMetadata 的尾调用 thunk，与本题无关）
```
⇒ desc 的 `AccessFunctionPtr` 就是「返回 0x100b2c308」——再次证明 **metadata 地址 = 0x100b2c308**。

**(e) 槽 6/7 的语义（与 补证29 §2.2(e) 的「witness 槽」说法对账）**

`0x1002f8d6c`（0x48 B，fn 边界 0x1002f8d6c..0x1002f8db4）：
```
1002f8d6c: cbz  w1, 0x1002f8d8c          ; numEmptyCases == 0 → 返回 0
1002f8d70: tbnz w1, #0x1f, 0x1002f8d98   ; numEmptyCases 高位（哨兵）→ 走 +0xd2 支
1002f8d74: ldr  x8, [x0, #0x8]
1002f8d78: mov  w9, #-1
1002f8d7c: cmp  x8, x9
1002f8d80: csel x8, x8, x9, lo
1002f8d84: add  w0, w8, #0x1
1002f8d88: ret
1002f8d8c: mov  w8, #-1 ; add w0, w8, #1 ; (返回 0)
1002f8d98: ldrb w8, [x0, #0xd2]          ; ★ 读 +0xd2
1002f8d9c: cbz  w8, 0x1002f8d74
1002f8da0: ldr  w8, [x0]
1002f8da4: mov  w9, #0x7fffffff
1002f8da8: add  w8, w8, w9
1002f8dac: add  w0, w8, #0x1
1002f8db0: ret
```
`0x1002f8db4`（0x78 B）：
```
1002f8db4: tbnz w1, #0x1f, 0x1002f8dc4
1002f8db8: tbnz w2, #0x1f, 0x1002f8e18     ; w2 高位 → 清 +0xd2
1002f8dbc: cbnz w1, 0x1002f8e20
1002f8dc4: and  w8, w1, #0x7fffffff
1002f8dc8: str  xzr, [x0, #0xc8]
1002f8dcc: movi.16b v0, #0x0
1002f8dd0..0x1002f8dfc: stur q0,[x0,#0xb8] … stur q0,[x0,#0x8]   ; 把 payload 区清零
1002f8e00: strh wzr, [x0, #0xd0]           ; ★ +0xd0 两字节清零（ReaderSettings 尾两 Bool）
1002f8e04: str  x8, [x0]
1002f8e08: tbz  w2, #0x1f, 0x1002f8dc0
1002f8e0c: mov  w8, #0x1
1002f8e10: strb w8, [x0, #0xd2]            ; ★ 置/清 +0xd2
1002f8e18: strb wzr, [x0, #0xd2]
1002f8e20: sub  w8, w1, #0x1 ; str x8, [x0, #0x8]
```
这是 Swift 运行时 `getEnumTagSinglePayload` / `storeEnumTagSinglePayload` 的标准形态（`numEmptyCases==0 → 0`；否则看 payload 的 spare bits；再不行看 `*((char*)value + payloadSize)`）。**注意**：`+0xd0` 会被 `strh wzr` 在 store 路径里清掉，这与「`+0xd0` 是 `SavedMarksEmptyState.settings` 的末两字节」一致（store 路径先把 payload 区 0x8..0xd2 整片清零，说明它属于 payload）。

⇒ **补证29 §2.2(e)「witness 槽 0x100b2c2d0 / 0x100b2c2d8，该表所属 conformance 未定」到此结案**：那不是协议 witness 表，是 `SavedMarksEmptyState` 的 VWT 的第 6/7 槽；所谓「0xd2 尾字节」是 `_ConditionalContent` 的 tag 位置（见 §2.4）。

### 2.2 修正 FOV 扫描（C-30-1，脚本 `r423b_fov.py`）

**旧脚本的错误**（`/tmp/txtr/r421c_boolscan.py` L60-70）：
```python
if kind == 17:
    fd = d + 16 + s32(d + 16)
    fovoff = u32(d + 24)          # ← 读了 desc+0x18，那是 FieldOffsetVectorOffset；
                                  #   而 desc+0x18 的前一个字段 desc+0x14 才是 NumFields
...
off = u32(d + fovoff + 4 * i)     # ← 又用描述符相对（应当用 metadata 相对）
```
**正确口径（Swift ABI，`/tmp/r380/Metadata.h` L4006-4075 + `/tmp/r380/swift_Metadata.h` L1367-1379）**：
```
TargetContextDescriptor      : Flags(u32)@0x00  Parent(rel32)@0x04
TargetTypeContextDescriptor  : Name(rel32)@0x08  AccessFn(rel32)@0x0c  Fields(rel32)@0x10
TargetStructDescriptor       : NumFields(u32)@0x14  FieldOffsetVectorOffset(u32)@0x18
TargetEnumDescriptor         : NumPayloadCasesAndPayloadSizeOffset(u32)@0x14  NumEmptyCases(u32)@0x18
FOV 地址 = metadata_addr + FieldOffsetVectorOffset * 8   （单位是 8 字节字；metadata 即 address point）
```
**修正后实测**（`r423b_fov.py`，全量扫 `__TEXT,__swift5_types` 0x100ac5118/+0x1158 → 全量 `__DATA_CONST,__const` 0x100b1e460..0x100b4a368 找 metadata 记录）：

| 类型 | desc | metadata | VWT size | FOV | 结论 |
| --- | --- | --- | --- | --- | --- |
| `txt_reader.SavedMarksEmptyState` | 0x1009da8cc | 0x100b2c308 | 210 (0xd2) | `[0x0, 0x10]` | 2 字段 text/settings，✓ 与 VWT size 闭环 |
| `txt_reader.ReaderSettings` | 0x1009d8e38 | 0x100b26478 | 194 (0xc2) | `[0,8,0x18,0x20,0x28,0x30,0x38,0x40,0x48,0x49,0x4a,0x4b,0x50,0x60,0x64,0x68,0x90,0xb8,0xbc,0xc0,0xc1]` | 21 字段；`@0xc0 dayTextMatchesBackground`、`@0xc1 nightTextMatchesBackground` |
| `txt_reader.EbookSettingsPanel` | 0x1009d7e18 | 0x100b21be8 | 304 (0x130) | `[0, 0xd2, 0xd3, 0xd4, 0xd8, 0xf0, 0x108, 0x109, 0x110, 0x120]` | **唯一含 0xd2+0xd3+0xd4 三个字段的工程 struct**，但 size 0x130 ≠ 0xd5 |
| `txt_reader.ReaderBackgroundSettings` | 0x1009d93fc | 0x100b279d0 | 232 (0xe8) | `[0, 0xd2, 0xd8]` | size ≠ 0xd5 |
| `txt_reader.ReaderDisplaySettings` | 0x1009d95a4 | 0x100b280f8 | 264 (0x108) | `[0, 0xd2, 0xd8, 0xe8, 0xf8]` | size ≠ 0xd5 |
| `txt_reader.TextReaderPageView` | 0x1009db754 | 0x100b2ddf8 | 296 (0x128) | `[0, 0x10, 0xd2, 0xd8, 0xe8, 0xf0, 0x108, 0x110, 0x118, 0x120]` | size ≠ 0xd5 |

**第二个独立负证据**（`r423b_vwt.py`）：扫 `__DATA_CONST,__const` 全部 455 条 VWT 形状记录，**size ∈ {0xd3,0xd4,0xd5,0xd6,0xd7,0xd8} 一条都没有**；size=0xd2 只有 `0x100b2c2a0`（`SavedMarksEmptyState`）那一条。⇒ 0xd3/0xd4/0xd5 三个值**没有任何静态 VWT**，只能是运行期由 `swift_getTypeByMangledNameInContext2`（stub `0x1000260c8`）按 typeref 串现算 md、VWT 由 SwiftUI 模块（library evolution）给出的**泛型实例**。

### 2.3 U-29-A 第二步：三个 typeref 串的逐字节解码（脚本：`r423b_mangle.py`）

`bl 0x1000260c8` 的 `x1` 指向 `__TEXT,__const` 里的 `{ i32 rel32, u32 len }` 记录（`0x1000260c8` 桩体：`ldr x9,[x1]; asr x8,x9,#32; add x0,x1,w9,sxtw` ⇒ `ptr = x1 + (int32)x9`，`len = x9>>32`）。串体是**符号化 mangled 名**：`01 <rel32>` = 直接符号引用（→ ContextDescriptor），`02 <rel32>` = 间接符号引用（→ 槽 → 描述符/`Mn` 桩），`79`='y' 开泛型实参表，`47`='G' 收尾。

| typeref 字段 | 串地址 / len | 逐字节 | 解出的类型 |
| --- | --- | --- | --- |
| `0x100988d98` | `0x100a4449e` / `0x38`(56) | `02 196f0d00`(→`0x100b1b3b8` bind `_$s7SwiftUI19_ConditionalContentVMn`) `79` `41 41` `79` `01 2464f9ff`(→`0x1009da8cc` SavedMarksEmptyState) `01 d763f9ff`(→`0x1009da884` SavedMarksList) `79` `02 053f0d00`(槽`0x100b183b8`→`0x1009d91a8` Bookmark) `01 a463f9ff`(→`0x1009da85c` SavedTextRow) `47 47` ＋ `02 d17a0d00`(→`0x100b1bf90` bind `_$s7SwiftUI5GroupVMn`) `79 41 41 79 41 62 43 79` `02 143c0d00`(槽`0x100b180e0`→`0x1009d8e54` TextAnnotation) `41 45` `47 47 47 47` | **`_ConditionalContent<…, …>` + `Group<…TextAnnotation…>`**（含 `A`/`b`/`C`/`E` 泛型占位标记，见下「残留未证实」）。**按尺寸与 init 实参双重对账（§2.4）它就是 L2** |
| `0x100988da0` | `0x100a444d8` / `0x24`(36) | `02 b77a0d00`(→`0x100b1bf90` Group) `79` `02 d96e0d00`(→`0x100b1b3b8` _ConditionalContent) `79` `01 e763f9ff`(→SavedMarksEmptyState) `01 9a63f9ff`(→SavedMarksList) `79` `02 f03b0d00`(槽`0x100b180e0`→TextAnnotation) `01 6763f9ff`(→SavedTextRow) `47 47 47` | **`Group<_ConditionalContent<SavedMarksEmptyState, SavedMarksList<TextAnnotation, SavedTextRow>>>`** |
| `0x100988da8` | `0x100a444fe` / `0x1d`(29) | `02 b96e0d00`(_ConditionalContent) `79` `01 c763f9ff`(SavedMarksEmptyState) `01 7a63f9ff`(SavedMarksList) `79` `02 a83e0d00`(槽`0x100b183b8`→Bookmark) `01 4763f9ff`(SavedTextRow) `47 47` | **`_ConditionalContent<SavedMarksEmptyState, SavedMarksList<Bookmark, SavedTextRow>>`**（= L1b） |
| `0x100988db0` | `0x100a4451c` / `0x11`(17) | `01 6763f9ff`(SavedMarksList) `79` `02 953e0d00`(→Bookmark) `01 3463f9ff`(→SavedTextRow) `47` | **`SavedMarksList<Bookmark, SavedTextRow>`** |
| `0x100988db8` | `0x100a4452e` / `0x1d`(29) | 同 `da8` 形，第二实参走槽 `0x100b180e0`→TextAnnotation | **`_ConditionalContent<SavedMarksEmptyState, SavedMarksList<TextAnnotation, SavedTextRow>>`**（= L1t） |
| `0x100988dc0` | `0x100a4454c` / `0x11`(17) | `01 3763f9ff`(SavedMarksList) `79` `02 8d3b0d00`(→TextAnnotation) `01 0463f9ff`(→SavedTextRow) `47` | **`SavedMarksList<TextAnnotation, SavedTextRow>`** |
| `0x100988d90` | `0x100a5d2ec` / 9 | `53 61`=`Sa`(Swift.Array) `79` `02 f0b00b00`(槽`0x100b183e0`→`0x1009d8ecc` TextBlock) `47` | **`[TextBlock]`**（→ `State<[TextBlock]>` 的实参） |

（注：`0x100988d98` 与 `0x100988da8` 相隔 0x10 B，`da0`/`da8` 也相隔 8 B —— 取用时必须按 x1 地址区分，别串号；这是补证29 「防串号」注的延续。）

### 2.4 U-29-A 第三步：三层 `_ConditionalContent` 的构造站点 + 尺寸对账（脚本：`r408a_fn.py` 已有 dump `r421c_fn_2d43c0.txt`，本轮逐条复核）

`_ConditionalContent.init(storage:)` = stub **`0x100973628`** → `_$s7SwiftUI19_ConditionalContentVA2A4ViewRzAaDR_rlE7storageACyxq_GAC7StorageOyxq__G_tcfC`。
调用约定（Swift 泛型 struct init）：`x8`=sret，`x0`=&storage，`x1`=md(TrueContent)，`x2`=md(FalseContent)，`x3`=wt(TrueContent:View)，`x4`=wt(FalseContent:View)。

**(a) 站点清单（在 `0x1002d43c0` = `BookMarksLibraryView.body` 内；函数边界 0x1002d43c0..0x1002d502c，0xc6c B）**

| # | 调用地址 | TrueContent md 来源 | FalseContent md 来源 | sret | 产物 |
| --- | --- | --- | --- | --- | --- |
| S1 | `0x1002d4cec` | `x1 = 0x100b2c308`（**SavedMarksEmptyState 的 metadata**，硬编码 adrp/add `0x100b2c000+0x308`） | `x2 = x23 = md(0x100988db0) = SavedMarksList<Bookmark, SavedTextRow>` | `x8 = x19+0xe0` | **L1b**（size 0xd3） |
| S2 | `0x1002d4668` | `x1 = x25 = md(0x100988da8) = L1b` | `x2 = x23 = md(0x100988da0) = Group<L1t>` | `x8 = x19+0x8` | **L2**（size 0xd4） |
| S3 | `0x1002d4784` | `x1 = x25 = md(0x100988d98)` | `x2 = x23 = md(0x100988da0) = Group<L1t>` | `x8 = x19+0x2a0` | **L3**（size 0xd5）★ 就是 U-29-A 那个 0xd5 B 值 |
| S4 | `0x1002d4b20` | `x1 = x20 = md(0x100988d98)` | `x2 = x21 = md(0x100988da0)` | `x8 = x19+0x530` | **L3**（另一条支，sret 直接落 0x530） |
| S5 | `0x1002d44dc`（`bl 0x1002d5eb4`） | —（工程函数，非 SwiftUI init） | — | `x8 = x19+0x530` | **L1t**（0x1002d5eb4 内部 typeref `0x100988dc0` = SavedMarksList<TextAnnotation,SavedTextRow>，补证29 §2.1(e) 已定；返回值量到 0xd3 ⇒ 是 L1t 而非裸 SavedMarksList） |

**(b) 尺寸对账（每条都有 1 条以上的 16/8/4/2 字节搬运证据）**

Swift runtime 多 payload 枚举布局（`/tmp/rt_dl/Enum.cpp`）：
```
L392-398  payloadSize = max(payload sizes) ; alignMask = or(...)
L405      tagCounts   = getEnumTagCounts(payloadSize, numEmptyCases=0, numPayloadCases=2)
L408      totalSize   = payloadSize + tagCounts.numTagBytes
L601-602  storeMultiPayloadTag: tagBytes = (uint8_t*)value + layout.payloadSize
```
⇒ 2 个 payload case、payload 无 spare bit 时：`numTagBytes = 1`，**tag 字节固定在偏移 `payloadSize` 处**。

| 值 | payload 大小 | tag 偏移 | 总 size | 代码里的搬运证据（尾块位置 ⇒ size） |
| --- | --- | --- | --- | --- |
| `SavedMarksEmptyState` | — | — | **0xd2** | VWT `0x100b2c2a0` size=210（§2.1） |
| L1 (L1b / L1t) | 0xd2 | **+0xd2** | **0xd3** | `0x1002d4504 ldur w8,[x26,#0xcf]` + `0x1002d450c stur w8,[x9,#0xcf]`（x26=x19+0x530→x9=x19+0xe0）：16B 块覆盖 0x0..0xd0，尾 4B 在 `size-4 = 0xcf` ⇒ size=0xd3。同型：`0x1002d455c/4564`、`0x1002d48c8/48d0`、`0x1002d4a20/4a28`、`0x1002d4c24/4c2c`、`0x1002d4d08/4d10`、`0x1002d5fa4/5fac`、`0x1002d6080/6088`、`0x1002d613c/6140` |
| L2 | 0xd3 | **+0xd3** | **0xd4** | `0x1002d4680 ldr w8,[x19,#0xd8]` + `0x1002d4684 str w8,[x19,#0x520]`（x28=x19+8 ⇒ 源偏移 0xd0 = `size-4`；目的 0x450+0xd0）⇒ size=0xd4 |
| **L3** | 0xd4 | **+0xd4** | **0xd5** | `0x1002d46f4 add x8,x19,#0x450` + `0x1002d46f8 ldur x8,[x8,#0xcd]` → `0x1002d46fc stur x8,[x26,#0xcd]`（x26=x19+0x530）：16B 块 0x0..0xd0 + 尾 8B 在 `size-8 = 0xcd` ⇒ **size=0xd5**。同型：`0x1002d47ac/47b0/47b4`（src 0x2a0 → dst 0x530）、`0x1002d4a84/4a88`（src 0x450 → dst 0x2a0） |

**三重闭环**：
1. L3 的 `TrueContent` 是 `md(0x100988d98)`，`FalseContent` 是 `md(0x100988da0)`（§2.4(a) S3/S4）。
2. `md(0x100988da0)` 解出 = `Group<_ConditionalContent<SavedMarksEmptyState, SavedMarksList<TextAnnotation, SavedTextRow>>>`，其 size = L1t = 0xd3（Group 透明）。
3. `md(0x100988d98)` 的串里含 `_ConditionalContent` + SavedMarksEmptyState + SavedMarksList + Bookmark + SavedTextRow + Group + TextAnnotation（与 L2 的成分逐项相同）⇒ 只能是 S2 刚构造出来的 L2（0xd4）。
   尺寸再去核：`max(0xd4, 0xd3) + 1 = 0xd5` ✓ 与 §(b) 的 `ldur x8,[x8,#0xcd]` 实测一致。

**⇒ U-29-A 定案（类型名）**：
```
L3 = SwiftUI._ConditionalContent<
        SwiftUI._ConditionalContent<
            SwiftUI._ConditionalContent<txt_reader.SavedMarksEmptyState,
                                        txt_reader.SavedMarksList<txt_reader.Bookmark, txt_reader.SavedTextRow>>,
            SwiftUI.Group<SwiftUI._ConditionalContent<txt_reader.SavedMarksEmptyState,
                                                      txt_reader.SavedMarksList<txt_reader.TextAnnotation, txt_reader.SavedTextRow>>>
        >,
        SwiftUI.Group<SwiftUI._ConditionalContent<txt_reader.SavedMarksEmptyState,
                                                  txt_reader.SavedMarksList<txt_reader.TextAnnotation, txt_reader.SavedTextRow>>>
     >
   size = 0xd5, stride = 0xd8, tag 字节 @+0xd4
```
（L2 = 第 1 层 `_ConditionalContent<…Bookmark…, …TextAnnotation…>`，L1 = 第 3 层 `_ConditionalContent<SavedMarksEmptyState, SavedMarksList<…>>`。**注意这三个实例都没有静态 VWT/md 记录**：SwiftUI 以 library evolution 编译，泛型 md 由 `swift_getTypeByMangledNameInContext2`（`0x1000260c8`）+ 各自的元数据缓存槽（`0x100b79950`/`0x100b79958`/`0x100b79970`/`0x100b79980`/`0x100b79988`）在运行期生成 ⇒ 解释了 r421c_boolscan / r421c_typeref 系列在 `__swift5_types` 与 `__DATA_CONST` 里都找不到它的原因。）

### 2.5 U-29-B 复核：`+0xd2/+0xd3/+0xd4` 是三级枚举 tag（不是 Bool 字段）

**(a) 三个 setter 的体（原始字节复核 `ret`）**

```
fn 0x1002f3384 (0xc B): mov w8,#1 ; strb w8,[x0,#0xd3] ; ret        → L2 的 tag := 1 (.falseContent)
fn 0x1002f3390 (0x8 B): strb wzr,[x0,#0xd4] ; ret                    → L3 的 tag := 0 (.trueContent)
fn 0x1002f33ac (0x8 B): strb wzr,[x0,#0xd3] ; ret                    → L2 的 tag := 0
fn 0x1002f3870 (0xc B): mov w8,#1 ; strb w8,[x0,#0xd2] ; ret         → L1 的 tag := 1 (.falseContent)
fn 0x1002f387c (0x8 B): strb wzr,[x0,#0xd2] ; ret                    → L1 的 tag := 0 (.trueContent)
（5 个函数边界全部命中 r176_fstarts；ret 字节 0x1002f338c / 0x1002f3394 / 0x1002f33b0 /
  0x1002f3878 / 0x1002f3880 = c0035fd6，full.asm 未输出）
```
紧邻的 `0x1002f3398`(0x14 B) 与 `0x1002f385c`(0x14 B) 是 partial-apply thunk（`x1=0x1002f11fc; x2=0x1002d5418` / `x2=0x1002d618c`），与这 5 个 setter 同批排放，r176 各算一个函数。

**(b) 8 个调用点与「写 tag 之前刚写了什么」（× = `x19` 为 body 的帧基）**

| 调用点 | setter | x0 | 紧前动作 | 结论 |
| --- | --- | --- | --- | --- |
| `0x1002d4898/489c/48a0` → `0x1002d48a8` | `0x1002f3870`(+0xd2:=1) | `x19+0x530` | `str x26,[x19,#0x530]; str x8,[x19,#0x538]; str x21,[x19,#0x540]` —— 即 `SavedMarksList` 的 3 个字 `{items 数组, row.fn(0x1002f3398 partial-apply), row.ctx(swift_allocObject 的盒)}`（16 字节闭包 = `+8/+0x10`，见补证29 §2.1(a) 字段序 `items/(row.fn,row.ctx)`） | **把 L1 写成 `.falseContent(SavedMarksList<…>)`** |
| `0x1002d4bfc/4c00` → `0x1002d4c08` | `0x1002f387c`(+0xd2:=0) | `x19+0x530` | 先 `0x1002d4b64` 构造 "No bookmarks yet"；`0x1002d4b70..4be0` 把 `ReaderSettings`(0xc2 B) 从 view 存储字段拷进 0x2a0；`0x1002d4be4/4bec ldrh w?,[x8,#0xc0]` → `strh → [x19,#0x360]/[x19,#0x600]`；`0x1002d4bf4..4c00` 把 `String`(x0/x1) 写到 `0x530/0x538`，把 settings 各块写到 `0x540..` | **把 L1 写成 `.trueContent(SavedMarksEmptyState)`**（`text=String@0`，`settings=ReaderSettings@0x10`，总 0xd2） |
| `0x1002d455c..458c` → `0x1002d4594` | `0x1002f3384`(+0xd3:=1) | `x19+0x1c0` | 把 `0x1002d44dc bl 0x1002d5eb4` 返回的 0xd3 B **L1t** 值经 `0x530 → 0xe0 → 0x1c0` 两级整值搬运（每级 0xd3 B） | **把 L2 写成 `.falseContent(Group<L1t>)`**（Group 透明，payload 就是 L1t 字节） |
| `0x1002d4cf4..4d3c` → `0x1002d4d40` | `0x1002f33ac`(+0xd3:=0) | `x19+0x1c0` | 同上：`S1 0x1002d4cec` 刚构造的 L1b 经 `0xe0 → 0x1c0` 搬运（0xd3 B） | **把 L2 写成 `.trueContent(L1b)`** |
| `0x1002d466c..46d4` → `0x1002d46d8` | `0x1002f3390`(+0xd4:=0) | `x19+0x450` | `S2 0x1002d4668` 刚构造的 **L2**（sret 在 `x19+0x8`）整值搬到 `0x450`（0xd4 B） | **把 L3 写成 `.trueContent(L2)`** |
| `0x1002d4e60..4e80` → `0x1002d4e84` | `0x1002f3390`(+0xd4:=0) | `x19+0x450` | 同一支路的第二次（另一条 `_ConditionalContent` 组合前的 L3 装箱） | 同上，仍为 `.trueContent` |
| `0x1002d5f8c` → `0x1002f3870` | +0xd2:=1 | `x19+0x1b0`（在 `0x1002d5eb4` 帧内） | 补证29 §2.2(b) 已列 | `0x1002d5eb4` 内同样在构造 L1t（**`.falseContent(SavedMarksList<TextAnnotation,SavedTextRow>)`**） |
| `0x1002d6068` → `0x1002f387c` | +0xd2:=0 | `x19+0x1b0`（在 `0x1002d5eb4` 帧内） | 同上 | L1t 的 `.trueContent(SavedMarksEmptyState)` |

**(c) 观察（+0xd4 只有清 0，全镜像无置 1）** —— 这不再需要「推断」：L3 = `_ConditionalContent<L2, Group<L1t>>`，而**每次写到 L3 的只有 L2 这一支**（`.trueContent`），`.falseContent(Group<L1t>)` 分支在本镜像里从未被构造 ⇒ 编译器把 tag 直接写常量 0，不会出现 `mov w8,#1; strb w8,[x0,#0xd4]` 这样的置 1 函数。

**(d) 补证29 §2.2(d) 的口径需要改写的三处**
- 「+0xd2 = 有数据/物化完成」→ 实际是 **L1 的 case 选择位**：0=空态（SavedMarksEmptyState 载荷）、1=列表（SavedMarksList 载荷）。「空态支清 0、非空支置 1」只是它在两个分支里被写成的值恰好等于语义，但它编码的是 **enum case**，不是「有没有数据」。
- 「+0xd3 = 走的是 0x1002d5eb4 构造的那一支」→ 准确说：**L2 的 case 选择位**，1 = 选 `Group<L1t>`（0x1002d5eb4 产出的高亮/笔记支），0 = 选 `L1b`（书签支）。原推断方向正确。
- 「+0xd4 = 空态标志，默认 0」→ 实际是 **L3 的 case 选择位且恒 0**（外层 else 支从不被选中）。

**(e) `+0xd0` 的 UInt16 复核**（更正 C-30-3）

```
0x1002d4be4: ldrh w9,[x8,#0xc0]   ; x8 = x23 + [x21,#0x1c] → 该 view 存储字段里的 ReaderSettings 偏移 0xc0
0x1002d4be8: strh w9,[x19,#0x360] ; 临时区（ReaderSettings 副本，0x2a0 起，0x360 = 0x2a0+0xc0）
0x1002d4bec: ldrh w8,[x8,#0xc0]
0x1002d4bf0: strh w8,[x19,#0x600] ; 0x600 = 0x530 + 0xd0 = SavedMarksEmptyState.settings(0x10) + 0xc0
```
`ReaderSettings.FOV[19] = 0xc0 (dayTextMatchesBackground, Bool)`、`FOV[20] = 0xc1 (nightTextMatchesBackground, Bool)`（desc `0x1009d8e38` 字段表 + 修正版 FOV，§2.2）。⇒ **「+0xd0 的 UInt16」= ReaderSettings 尾部两个相邻 Bool 被 LDRH/STRH 成对搬运**，不是独立字段。

### 2.6 U-29-C：`0x1002d5934` 的 `"chapter"` / `"autoBlock"` 逐分支走法（脚本：`r408a_fn.py 0x1002d5934 0x1002d5eb4`、`r408a_fn.py 0x1002d5c80 0x1002d5eb4`）

**函数签名与寄存器（前 92 条指令）**：
```
0x1002d5954: stp  x1, x2, [x29,#-0xa8]   ; x1 = String.word0, x2 = String.word1 → 即入参 chapterTitle（2 字）
0x1002d5958: mov  x27, x0                ; x27 = 入参 offset (Int)
0x1002d595c: mov  x0, #0 ; 0x1002d5960: bl 0x1001bdce0   ; TextBlock 元数据访问器
      （0x1001bdce0 体：adrp x1,0x100b73000/add x1,x1,#0x7d0（缓存槽 0x100b77d0）；
        adrp x2,0x1009d8000/add x2,x2,#0xecc（**描述符 0x1009d8ecc = txt_reader.TextBlock**）；
        b 0x10002aad8（元数据访问器尾跳）。⇒ x24 = md(TextBlock)，x23 = [md-8] = 其 VWT）
0x1002d59d0..59e0: bl 0x1000260c8 (x1 = 0x100984ad0)     ; md(txt_reader.TextBlock) → x8=[md-8]=VWT
0x1002d59e4/59e8: ldur x8,[x0,#-0x8]; ldr x8,[x8,#0x40]  ; VWT->size → ___chkstk_darwin 动态栈（TextBlock 值缓冲）
0x1002d5a54: mov x0,#0 ; 0x1002d5a58: bl 0x1002f11fc    ; BookMarksLibraryView.Ma（补证29 §2.3(a) 已定）
0x1002d5a5c/5a60: ldrsw x8,[x0,#0x34]; add x8,x20,x8     ; 取该 view 的 FOV 槽 0x34（字段索引 9）
0x1002d5a70..5a80: bl 0x1000260c8 (x1 = 0x100988d78)     ; md(State<[TextBlock]>)
0x1002d5a90 / 0x1002d5bb8: bl 0x1009740e4                ; State.wrappedValue.getter（读两次）
0x1002d5a98 / 0x1002d5bc0: ldr x25,[x20,#0x10]           ; Array.count
```
中间的循环（`0x1002d5aa0..0x1002d5c68`）在 `[TextBlock]` 里按 offset 定位块：`0x1002d5ae4 madd x0,x8,x26,x21`（`stride = [VWT+0x48]`）、`0x1002d5af4 bl 0x100029670`（值拷贝）、`0x1002d5b3c ldr x19,[x23,#0x38]` / `0x1002d5c68 ldr x8,[x23,#0x30]`（VWT 槽 7 / 槽 6 = store/getEnumTagSinglePayload），`0x1002d5cd4 cmp w0,#0x1; b.ne 0x1002d5d24` 即 **`if let block = found { … }`** 的 nil 判定。

**核心段逐条（`0x1002d5d24..0x1002d5eac`）**

```
1002d5d24: adrp x2,0x1001bd000 ; add x2,x2,#0xce0        ; x2 = 0x1001bdce0（TextBlock 的 typeref 桩）
1002d5d2c: mov  x0, x19                                   ; x0 = 找到的块（源）
1002d5d30: ldur x21,[x29,#-0xb0]                          ; x21 = 之前 chkstk 出来的 TextBlock 值缓冲（目的）
1002d5d34: mov  x1, x21
1002d5d38: bl   0x10002962c                               ; 值拷贝 initializeWithCopy(src=x0,dst=x1,typeref=x2)
1002d5d3c: ldrsw x8,[x24,#0x28]                           ; x24 = TextBlock md；md+0x28 = FOV[4]（FOV 起点 dp+0x18）
1002d5d40: ldrb w8,[x21,x8]                               ; w8 = block 的「第 5 个存储字段」的 1 字节值
1002d5d44: cmp  w8,#0x1
1002d5d48: b.ne 0x1002d5d5c                              ; ── 分支 ①（w8==1）走下面 3 条，否则跳到 0x1002d5d5c
1002d5d4c: mov  x0,#0x6b ; movk x0,#0xe900,lsl48          ; x0 = 0xe90000000000006b = 小串 "autoBlock" 的字 1（count=9）
1002d5d54: bl   0x100976d00                               ; _swift_bridgeObjectRelease（释放一个临时 String，小串无副作用）
1002d5d58: b    0x1002d5da0                               ; ── 汇入 0x1002d5da0（走闭包）
1002d5d5c: mov  x0,#0x6863 ; movk x0,#0x7061,lsl16        ; x0 = 0x0072_6574_7061_6863 → 字节 63 68 61 70 74 65 72 00 = "chapter\0"
1002d5d60: movk x0,#0x6574,lsl32
1002d5d64: movk x0,#0x72,lsl48
1002d5d68: (同上已列)
1002d5d6c: mov  x2,#0x7561 ; movk x2,#0x6f74,lsl16        ; x2 = 0x636f_6c42_6f74_7561 → 字节 61 75 74 6f 42 6c 6f 63 = "autoBloc"
1002d5d70: movk x2,#0x6c42,lsl32
1002d5d74: movk x2,#0x636f,lsl48
1002d5d78..7c: mov x1,#0xe700000000000000                ; "chapter" 的字 1（0xE7 = 小串标记 | count 7）
1002d5d80: mov  x3,#0x6b ; movk x3,#0xe900,lsl48          ; "autoBlock" 的字 1（0xE9 | count 9）
1002d5d88: mov  w4,#0x0                                  ; expecting = .equal
1002d5d8c: bl   0x100975ea8  ; _$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF
1002d5d90: mov  x19, x0                                  ; w19 = 比较结果（Bool）
1002d5d94: mov  x0,#-0x1900000000000000 (= 0xe700000000000000)
1002d5d98: bl   0x100976d00                               ; 释放 "chapter" 小串
1002d5d9c: tbz  w19,#0x0, 0x1002d5e44                    ; ★★ 关键：结果为 false（bit0==0）→ 0x1002d5e44
1002d5da0: mov  x20, x21                                  ; ★ 汇合点：x20 = TextBlock 值缓冲（作闭包 ctx 用）
1002d5da4: bl   0x1001ae56c                               ; 调闭包（ctx 走 x20，见 §2.7）
1002d5da8: mov  x19, x0                                   ; 返回值 word0
1002d5dac: mov  x20, x1                                   ; 返回值 word1
1002d5db0: adrp x1,0x1001bd000 ; add x1,x1,#0xce0
1002d5db8: mov  x0, x21
1002d5dbc: bl   0x1000295f0                               ; destroy(TextBlock 缓冲)
1002d5dc0: b    0x1002d5e04                               ; → 释放临时 + 返回 (x19,x20)
1002d5dc4: (另一条：0x1002d5e60 cbz 跳到这) 构造 "正文" + "Main Text" + chapterTitle
1002d5dc4: mov  x8,#0x6b ; movk x8,#0xe900,lsl48          ; x8 = "autoBlock" 的字 1
1002d5dcc..d8: x0 = 0x8796e6a3ade6 → 字节 e6 ad a3 e6 96 87 = "正文"（UTF-8 6 字节）
               x1 = 0xa600000000000000                    ; "正文" 的字 1（count 6）
1002d5dd8..e4: x2 = 0x78655420_6e69614d → 字节 4d 61 69 6e 20 54 65 78 + x3=0xe900000000000074 = "Main Text"（9 字节）
1002d5de8: add  x3, x8, #0x9
1002d5df0: ldur x4,[x29,#-0xa8]                          ; chapterTitle.word0
1002d5df4: mov  x5,#0x0                                   ; chapterTitle.word1 = 0（此支进入条件即 word1==0 ⇒ 空串）
1002d5df8: bl   0x10019c810                               ; String 三参构造助手（见 §四 U-30-C）
1002d5dfc/e00: mov x19,x0 ; mov x20,x1                    ; 结果 → 返回
1002d5e04..e18: 释放临时（x25, typeref 0x100984ad0 的 destroy）
1002d5e1c: mov  x0, x19
1002d5e20: mov  x1, x20
1002d5e24..e3c: 恢复寄存器
1002d5e40: ret                                            ; ← 唯一出口，返回 String（x0/x1）
```
`0x1002d5e44` 起的两个出口（`tbz w19,#0x0` 落点 ＋ 其内部 `cbz` 的另一个落点）：
```
1002d5e44..58: destroy(临时 x25)
1002d5e5c: ldur x20,[x29,#-0xa0]        ; x20 = chapterTitle.word1
1002d5e60: cbz  x20, 0x1002d5e84        ; word1 == 0（空串）→ 0x1002d5e84
1002d5e64: mov  x0,x20 ; bl 0x100976d18 ; swift_bridgeObjectRetain(chapterTitle)
1002d5e6c..78: destroy(TextBlock 缓冲)
1002d5e7c: ldur x19,[x29,#-0xa8]        ; x19 = chapterTitle.word0
1002d5e80: b    0x1002d5e1c             ; ★ 返回 (x19,x20) = 入参 chapterTitle
1002d5e84: ldrsw x8,[x24,#0x18]         ; x8 = TextBlock.FOV[0]
1002d5e88: add  x8, x21, x8
1002d5e8c: ldp  x19,x20,[x8]            ; 取 block 的第 0 个字段（String，两个寄存器）
1002d5e90: mov  x0,x20 ; bl 0x100976d18 ; retain
1002d5e98..a4: destroy(TextBlock 缓冲)
1002d5ea8: b    0x1002d5e1c             ; ★ 返回 block.FOV[0] 那个 String
1002d5eac / 1002d5eb0: brk #0x1          ; panic 桩
```

**⇒ 逐分支结论（回答「哪条产生 title / 哪条产生 identifier」）**

| 分支 | 条件 | 返回的寄存器对 | 结果（业务） |
| --- | --- | --- | --- |
| ① `w8 == 1`（`block` 的第 5 字段 = 1） | `0x1002d5d44 cmp w8,#1` 相等 | `0x1002d5da0` → `bl 0x1001ae56c` → x0/x1 | **闭包 0x1001ae56c 产出的标题串**（见 §2.7：`block.FOV[0] + "Text"` / `"<Int 描述>"` 型编号串 / 原样 `block.FOV[0]`） |
| ② `"chapter" == "autoBlock"` 为 true | `0x1002d5d9c tbz w19,#0x0` **未跳**（bit0=1） | 同 ① | **同 ①**。但两个常量不同 ⇒ w4=0 的 `.equal` 比较**恒 false** ⇒ **此支是不可达路径**（编译器保留但运行期不命中） |
| ③ `"chapter" == "autoBlock"` 为 false（**实际必走**） | `0x1002d5d9c tbz w19,#0x0` **跳**到 `0x1002d5e44` | `0x1002d5e7c/5e80` → (x19,x20) = `[x29,#-0xa8]`,`[x29,#-0xa0]` = **入参 chapterTitle** | chapterTitle 非空（word1≠0）→ **原样返回 chapterTitle** |
| ③' 上一条的 `cbz x20` 落点 | chapterTitle 为空串（word1==0） | `0x1002d5e8c ldp x19,x20,[x8]` → **block.FOV[0]** | **回退取 block 第 0 字段（String）** |
| ④ `foundBlock == nil`（`0x1002d5cd4 b.ne` 未跳） | —— | `0x1002d5cf4 ldur x20,[x29,#-0xa0]; cbz→0x1002d5dc4` | chapterTitle 非空 → chapterTitle；空串 → `0x10019c810("正文", "Main Text", chapterTitle)` 三参构造串 |

**「title vs identifier」的口径**：`0x1002d5934` **只产出 String，且落到 `SavedTextRow` 字段 #0 `title`**（补证29 §2.3(a) 已证：`0x1002d6584 stp x10,x8,[x22]` 落到行值偏移 0）。字段表（`r412c_desc.py 0x1009da85c`，本轮复核）：
```
SavedTextRow flags=0x00010051 kind=17 ksf=0x1 (MetadataInitialization::Singleton → 运行期 FOV)
 [0] title              [1] excerpt            [2] note
 [3] createdAt          [4] primaryColor       [5] secondaryColor   [6] dividerColor
 [7] onOpen             [8] onDelete           [9] openIdentifier   [10] deleteIdentifier
```
⇒ **identifier（`openIdentifier` #9 / `deleteIdentifier` #10）不由 `0x1002d5934` 产生**：本函数只有 x0/x1 两个返回字（String），没有第三个输出，也没有写任何 identifier。所以「哪条分支产生 identifier」在本函数内**无对应分支**（两常量只影响是否走闭包产 title）；identifier 的写入点需到行构造器 `0x1002d618c`（0x1002d5eb4 → 的调用者）里找，见 §四 U-30-B。

**附：为什么会出现「两个常量互相比较」**——同一二进制里 `0x1001ae56c`（闭包）在第 `0x1001ae5b0..0x1001ae5ec` 有**逐字节同形**的 12 条指令序列（同样的 `mov x0,#0x6863…` / `mov x2,#0x7561…` / `mov x1,#-0x1900000000000000` / `mov x3,#0x6b; movk x3,#0xe900,lsl48` / `mov w4,#0` / `bl 0x100975ea8` / `mov x21,x0` / `mov x0,#-0x1900…` / `bl 0x100976d00` / `tbz w21,#0x0,…`）。两处都是「`cmp w8,#1` → 否则拿两个字符串常量做 smol 比较」⇒ 这是**源级被 inline 的同一个 `String` 判定**（很可能是 `if block.kind == "chapter"` 之类，`block.kind` 被编译器判定为与常量无关/已折叠成另一个字面量），本轮**只证到「编译器生成的是常量 vs 常量、恒 false」这一事实层**，源级究竟写了什么无法从二进制唯一还原 → 归 §四 U-30-A。

### 2.7 旁证：闭包 `0x1001ae56c`（0x1e4 B，`0x1002d5da4` 调用；`r408a_fn.py 0x1001ae56c 0x1001ae750`）

调用约定：**Swift 闭包 ctx 走 `x20`**（`0x1002d5da0 mov x20,x21` 就是这一约定），所以 `x20` = TextBlock 值缓冲。

```
1001ae580: mov x0,#0 ; bl 0x1001bdce0            ; x19 = md(TextBlock)
1001ae58c: ldrsw x8,[x0,#0x28] ; ldrb w8,[x20,x8] ; 读 FOV[4] 那个字节（与 0x1002d5934 同一判定）
1001ae594: cmp w8,#0x1
1001ae598: b.ne 0x1001ae5ac                      ; 否则 → 常量比较
1001ae59c: mov x0,#0x6b ; movk x0,#0xe900,lsl48 ; bl 0x100976d00 ; b 0x1001ae5f0   ; ★ 走 0x1001ae5f0
1001ae5ac..5d8: "chapter" vs "autoBlock" + bl 0x100975ea8
1001ae5e0: mov x21,x0
1001ae5e8: bl 0x100976d00
1001ae5ec: tbz w21,#0x0, 0x1001ae654             ; ★ 常量比较为 false ⇒ 恒跳 0x1001ae654
----- 0x1001ae654（"else" 支）-----
1001ae654: ldrsw x8,[x19,#0x18]                  ; FOV[0]
1001ae658: add x8,x20,x8
1001ae65c: ldp x19,x0,[x8]                       ; block.FOV[0]（String）
1001ae660: bl 0x100976d18                        ; retain
1001ae664: mov x1,x0 ; b 0x1001ae734             ; 返回 (x0=word0, x1=word1)
----- 0x1001ae5f0（比较为真时才会进，实际死路）-----
1001ae5f0..5f8: x2 = 0x8796e6a3ade6 = "正文"（6 字节）
1001ae5fc: ldrsw x8,[x19,#0x18] ; add x8,x20,x8 ; ldp x21,x22,[x8]   ; 取 block.FOV[0]
1001ae608: cmp x21,x2 ; mov x8,#-0x5a00000000000000 (0xa600000000000000) ; ccmp x22,x8,#0x0,eq
1001ae614: b.eq  0x1001ae630                     ; block.FOV[0] == "正文" → 0x1001ae630
1001ae618..628: bl 0x100975ea8  (block.FOV[0] vs "正文")
1001ae62c: tbz w0,#0x0, 0x1001ae66c              ; 不等 → 编号串构造
1001ae630: x0/x1 = block.FOV[0], w2 = 0x74786554 ("Text", 4), x3 = 0xe400000000000000
1001ae64c: bl 0x10019c810                        ; → 结果 = block.FOV[0] 与 "Text" 的（拼接/构造）
1001ae650: b  0x1001ae738
1001ae66c: swift_allocObject(0x48) 的盒子 + Simm(CustomStringConvertible.description) ⇒ 用 [x19+0x24] 那次访问取到的一个 Int（`adds x8,x8,#1`）拼编号串
```
⇒ 闭包返回值 = **`block.FOV[0]`**（当常量比较为 false，即**实际路径**）；只有 ①`w8==1` 直接进 0x1001ae5f0（跳过常量比较）时才会走「`block.FOV[0]`+`"Text"` / 编号串」的构造。**注意这个「`w8==1` 直接进入 0x1001ae5f0」的路径是活的**（`0x1001ae598 b.ne` 只跳过常量比较，不跳 0x1001ae5f0），与 `0x1002d5934` 里「`w8==1`→0x1002d5da0→调闭包」形成闭环：**block 的第 5 字段 == 1 ⇒ 走「编号/标题拼接」路径；否则 ⇒ 返回 `block.FOV[0]`（title 字段）**。

---

## 三、更正

| # | 旧说法（来源） | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| **C-30-1** | 补证29 §四 U-29-A：「`r421c_boolscan.py` 扫 `__swift5_types/__swift5_types2` 全表，**0 个非弹性 FOV** 同时含 0xd2/0xd3/0xd4 ⇒ 不是工程内非泛型 struct」 | **工具错**：`r421c_boolscan.py` 把 `u32(desc+0x18)` 当 FOV 偏移（那是 `FieldOffsetVectorOffset`；`NumFields` 在 `desc+0x14`），且把偏移当**描述符相对**用（应为 **metadata 相对**、单位 8 字节）。**修正后**（`r423b_fov.py`）命中 4 个类型：`EbookSettingsPanel`(FOV 含 0xd2,0xd3,0xd4；size 0x130)、`ReaderBackgroundSettings`(0xd2)、`ReaderDisplaySettings`(0xd2)、`TextReaderPageView`(0xd2)。**结论仍然成立（0xd5 B 值不是工程内非泛型 struct）**，但依据换成：4 个命中者的 VWT size 分别是 304/232/264/296，都不是 0xd5；且 §2.2 的 455 条 VWT 扫描显示 size∈[0xd3,0xd8] **一条都没有** | §2.2 |
| **C-30-2** | 补证29 §2.2(e)：「`0x1002f8d6c` / `0x1002f8db4` 的 **witness 槽** = `0x100b2c2d0` / `0x100b2c2d8`，该表所属 conformance 未定；0x100b2c2a0 为表首」 | **不是协议一致性表**：`0x100b2c2a0` 是 **`SavedMarksEmptyState` 的 ValueWitnessTable**（8 个函数指针 + size 0xd2 + stride 0xd8 + flags 0x02030007 + xi 0x7fffffff）；`0x100b2c2d0`/`0x100b2c2d8` 是它的**第 6/7 槽** = `getEnumTagSinglePayload` / `storeEnumTagSinglePayload`（体内读/写 `+0xd2`、清 `+0xd0`）。metadata 记录在 `0x100b2c300`（VWT 槽）/`0x100b2c308`（address point）→ desc `0x1009da8cc` | §2.1 |
| **C-30-3** | 补证29 §2.2(c)：「尾布局 = `+0xd0` UInt16 + `+0xd2/+0xd3/+0xd4` 三个 Bool」 | `+0xd0` **不是独立字段**：是 `SavedMarksEmptyState.settings`（=`ReaderSettings`，0xc2 B @+0x10）的末两个 Bool 字段 `dayTextMatchesBackground@0xc0` / `nightTextMatchesBackground@0xc1` 被 `ldrh/strh` 成对搬运（`0x1002d4be4/4bec/4be8/4bf0`）。`+0xd2/+0xd3/+0xd4` 也不是 Bool 字段（见 C-30-4） | §2.2、§2.5(e) |
| **C-30-4** | 补证29 §2.2(d)：+0xd2 = 「非空/有数据」、+0xd3 = 「走 0x1002d5eb4 那一支」、+0xd4 = 「空态标志，默认 0」 | 三字节是 **三级 `_ConditionalContent.Storage` 的枚举 tag**：+0xd2 = L1（0=`SavedMarksEmptyState` .trueContent，1=`SavedMarksList` .falseContent）；+0xd3 = L2（0=`L1b`，1=`Group<L1t>`）；+0xd4 = L3（恒 0 = `L2`，`.falseContent(Group<L1t>)` 全镜像从未构造）。方向与补证29 的两条推断一致，但**性质**由「业务 Bool」改为「枚举 case 位」 | §2.4、§2.5 |
| **C-30-5** | 补证29 §四 U-29-A：「0xd5 B 值类型名未定性」 | **闭合**：类型 = 三层嵌套的 `SwiftUI._ConditionalContent<…>` 最外层实例（§2.4 定案串），size 0xd5 = 0xd4(payload) + 1(tag)，stride 0xd8；无静态 VWT/md（SwiftUI library-evolution 泛型，运行期由 `0x1000260c8` 生成） | §2.3、§2.4 |
| **C-30-6** | 历史脚本 dump 里 `0x1002f3384/90/ac`、`0x1002f3870/7c` 看起来只有 1-2 条指令 | `full.asm` **系统性漏 `ret`**：本轮用原始字节复核 `0x1002f338c`、`0x1002f3394`、`0x1002f33b0`、`0x1002f3878`、`0x1002f3880` = `c0035fd6`，`0x1002f8e38` = `c0035fd6`；并确认 `0x1002f8e3c`（`mov w3,#0x30; b swift_allocateGenericValueMetadata`）是**另一个 8 字节函数**（r176 边界 0x1002f8e3c..0x1002f8e44） | §2.1(d)、§2.5(a) |

---

## 四、未证实

| 编号 | 项 | 现状（已排除路径） | 下一步（可执行） |
| --- | --- | --- | --- |
| **U-30-A** | 源级那处 `String` 判定到底怎么写——为什么编译器生成「`"chapter"` vs `"autoBlock"`」常量互比（恒 false） | 事实层已闭合（两处：`0x1002d5d5c` 与 `0x1001ae5ac`，12 条指令逐字节同形）。**已排除**：不是「变量 vs 字面量」的普通形态（两组 4 个寄存器都被立即数写满）；不是 `switch` 表（无跳转表/无 hash 比较）；不是 `Optional` 解包（那是 `getEnumTagSinglePayload` 槽 6 的另一处）。**未排除**：手写 `if x == "chapter"` 里 `x` 已被编译器常量传播成另一个字面量；或源级本就是 `"chapter" == "autoBlock"` 之类的死代码/断言残留；或 `TextBlock` 的某字段被编译器证明恒等于某常量 | lldb 在 `0x1002d5d8c` 断，看 `x0..x3` 与实际返回值 `w19`（预期 bit0=0）；再在 `0x1002d5d40`（`ldrb w8,[x21,x8]`）看 w8 的真实取值分布，确认命中 ①/③ 哪条；同时对照 `TextBlock` 的运行期 FOV（desc 0x1009d8ecc flags 0x00010051、ksf=0x1 ⇒ Singleton，FOV 运行期填，静态只能拿到字段名表：需另行 r412c_desc 展开，本轮未做） |
| **U-30-B** | `SavedTextRow.openIdentifier`(#9) / `deleteIdentifier`(#10) 的产生点（U-29-C 追问的「哪条分支产生 identifier」） | **已确定不在 `0x1002d5934` 内**：该函数只有一个 String 返回（x0/x1），无第三输出、无对 identifier 的写入（§2.6）。行构造器 `0x1002d618c` 侧：`0x1002d62e8 bl 0x1002d5934` 的结果经 `0x1002d6584 stp x10,x8,[x22]` 落字段 #0 `title`（补证29 §2.3(a)）。**未证实**：identifier 两字段的写入指令与取值来源 | lldb：`breakpoint set -a 0x1002d618c` 跑一遍目录页，`watchpoint set -x 8` 或反查主存（行值地址+0x??）；静态侧下一步：在 `0x1002d618c` 的其余 store 里找 `ldrsw x8,[TextRow md + 0x??]` 型的运行期 FOV 取偏移（形式同 `0x1002d62d0 ldrsw x8,[x25,#0x18]`，但 md 换成 SavedTextRow 的 md `0x100b79cb0`），命中后再按 `0x1002d5eb4` 的入参追 |
| **U-30-C** | `0x10019c810`（0x2f8 B）的精确语义 —— 在 `0x1002d5934` 被当「String 三参构造」用，但体内触达 `swift_getKeyPath` / `Observation.ObservationRegistrar.access`（`0x10019c8b8 bl 0x100972b48`） | 只确认：入参 5 个寄存器（x0/x1、x2/x3、x4/x5 三对，前两对在本轮 3 个调用点分别是 ("正文","Main Text")、("Text")、("No highlights yet") 等小串），返回 String；体内 0x10019c844 起读 `__data` 全局槽、0x10019c8a0 `bl 0x100026200`、0x10019c8b8 调 Observation 的 access。**已排除**：不是纯 `+` 运算符（`+` 不会碰 Observation/KeyPath）。**未证实**：它是否为「带本地化/可观察属性的 String 构造器」 | lldb 在 `0x10019c810` 断，`register read x0 x1 x2 x3` + 单步到返回看 x0/x1；或静态：`r408a_fn.py 0x10019c810 0x10019cb08` 全量注解读（0x2f8 B，本轮只读了头 0x70 B） |
| **U-30-D** | typeref `0x100988d98` 的 mangled 串里 `41`(='A') / `62`('b') / `43`('C') / `45`('E') 占位符的语义 | 该串 56 B 里既有 `y A A y …GG` 又有具体类型段（SavedMarksEmptyState / SavedMarksList<Bookmark,SavedTextRow> / Group<…TextAnnotation…>）。**已确认**：`md(0x100988d98)` 在 `0x1002d4784`/`0x1002d4b20` 被当 `TrueContent` 传入、`0x1002d4684` 尺寸账只能对上 0xd4 ⇒ 它就是 §2.4 的 L2。**未证实**：`A/b/C/E` 是「泛型参数引用」还是「canonical specialization 标记」 | 查 `/tmp/txtr/r393a_mangling.rst` 的 generic-param / subscript 段（`A` 在 type mangling 里通常是 depth-0 泛型参数）；或在 lldb 看 `0x1002d4760 bl 0x1000260c8` 返回的 md 的 `[md-8]` VWT 的 size（预期 0xd4） |
| **U-29-D** | `SavedTextRow` 运行期 FOV | 一行判定：lldb 域，不做（desc `0x1009da85c` flags `0x00010051` ksf=0x1 = `MetadataInitialization::Singleton`；`vwtlist.txt` 该类型静态 `size=0 stride=0`，FOV 由 completion function 运行期填） | lldb 打印 md `0x100b79cb0` 的 `[md+0x10..md+0x3c]` |
| 旧项 | U-28-B（两处 `sturb` 的来源级原因）、U-23-B、U-26-B、补证29 U-29-B 的「+0xd3/+0xd4 业务语义」中除 tag 之外的 UI 语义 | 本轮未触碰，原样挂起（+0xd3/+0xd4 已在 C-30-4 结案，不再挂起） | 见补证26/27/28 §四 |

---

## 五、脚本与产物清单

**本轮新脚本（前缀 `r423b_`，全部在 `/tmp/txtr/`）**

| 文件 | 用途 | 用法 / 要点 |
| --- | --- | --- |
| `r423b_mem.py` | 只读内存视图助手：`u8/u16/u32/s32/u64/dump`，并把 `r171_fixups.pkl['fix']` / `r358_binds.json` 的 rebase/bind 注到 dump 行尾 | `python3 r423b_mem.py 0x100b2c180 0x200`。**注意：fix/rev 的键是整数，不是 hex 字符串**（补证29 的 `FIX.get(hex(k))` 之类的写法在这份 pkl 上取不到；本轮统一用 `FIX.get(int_addr)`，rev 用 `rev.get(int_addr)`） |
| `r423b_vwt.py` | 扫 `__DATA_CONST,__const`（0x100b1e460..0x100b4a368）的 **ValueWitnessTable 形状记录**（8 个 rebase→代码指针 + size/stride/flags/xi，带 `stride == align_up(size, align)` 校验），再扫 `[VWT][kind][desc]` 形式的静态元数据记录；支持按 size 过滤 + `rev` 反查宿主 | `python3 r423b_vwt.py`（全量：455 条 VWT）；`python3 r423b_vwt.py size 0xd5`（→ 唯一命中 `0x100b2c2a0` size 0xd2）；`python3 r423b_vwt.py vwt 0x100b2c2a0`；`python3 r423b_vwt.py md 0x100b2c300` |
| `r423b_fov.py` | **修正版 FOV / 描述符扫描**（修 `r421c_boolscan.py` 的字段错位）：`NumFields@desc+0x14`、`FieldOffsetVectorOffset@desc+0x18`（单位 8 B 字、相对 metadata），并解出 VWT size/stride/flags/xi | `python3 r423b_fov.py`（列出 FOV 落在 0xc0..0xf0 的所有 struct）；`python3 r423b_fov.py 0x1009da8cc`（单描述符详解）；`python3 r423b_fov.py scan_d`（FOV 含 0xd2/0xd3/0xd4 的类型 → 4 命中） |
| `r423b_mangle.py` | 解 `__swift5_typeref` 里的符号化 mangled 名：读 `{rel32,u32 len}`，逐字节处理 `01 rel32`（直接符号引用）/`02 rel32`（间接槽 → rebase/bind）/`79`='y'/`47`='G'，符号名按描述符 parent 链拼成 `module.Type` | `python3 r423b_mangle.py 0x100988d98 0x100988da0 0x100988da8 0x100988db0 0x100988db8 0x100988dc0 0x100988d90` |

**复用（只读，未改动）**：`r408a_fn.py`（函数体注解 dump，bl/GOT/adrp 注解）、`r326_dump.py`（区间反汇编，基于 full.asm，**会漏 ret，涉及函数边界需 `r423b_mem.py` 看原始字节**）、`r412c_desc.py`（描述符 + 字段名表）、`r421c_typeref2.py`（typeref 首跳归属，**只到 `Mn` 桩名，不展开泛型实参** → 本轮改用 `r423b_mangle.py`）、`r176_fstarts.json`、`r368_stubmap.json`、`r358_binds.json`、`r171_fixups.pkl`、`/tmp/r380/vwtlist.txt`（618 条静态元数据记录，本轮作为 `r423b_vwt.py` 的交叉验证：`SavedMarksEmptyState` 行 = `M=0x100b2c308 kind=0x200 VWT=0x100b2c2a0 VWTflags=0x2030007 size=210 stride=216 xi=2147483647 | DSC=0x1009da8cc`）、`/tmp/r380/vwtbits.txt`（VWT flags 位解码表）。

**本轮新增只读产物（写到 `/tmp/txtr/` 的中间件，可弃）**：无（表格数据全部落在本报告正文，可复现：`r423b_vwt.py size 0xd5`、`r423b_fov.py scan_d`、`r423b_mangle.py 0x100988d9*`）。

**关键地址速查（本轮定案，供后续轮直接引用）**

| 对象 | 地址 |
| --- | --- |
| `SavedMarksEmptyState` desc / metadata（address point） / VWT / VWT 槽 6 / 槽 7 | `0x1009da8cc` / `0x100b2c308`（VWT 槽在 `0x100b2c300`） / `0x100b2c2a0` / `0x1002f8d6c` / `0x1002f8db4` |
| `SavedMarksEmptyState` FOV | `0x100b2c318` = `[0x0, 0x10]`（text / settings） |
| `ReaderSettings` desc / metadata / size | `0x1009d8e38` / `0x100b26478` / 0xc2（`@0xc0` dayTextMatchesBackground、`@0xc1` nightTextMatchesBackground） |
| `SavedTextRow` desc / metadata / flags | `0x1009da85c` / `0x100b79cb0` / `0x00010051`（ksf 0x1 = Singleton → FOV 运行期） |
| `_ConditionalContent.init(storage:)` stub | `0x100973628` |
| `0x1000260c8`（md 解析桩）/ `0x10002610c` | 取 `{rel32,len}` typeref 串 → md |
| typeref 记录 → 类型 | `0x100988d98`=L2(占位符串) / `0x100988da0`=Group<L1t> / `0x100988da8`=L1b / `0x100988db0`=SavedMarksList<Bookmark,SavedTextRow> / `0x100988db8`=L1t / `0x100988dc0`=SavedMarksList<TextAnnotation,SavedTextRow> / `0x100988d90`=[TextBlock] |
| 5 个 tag setter | `0x1002f3384`(+0xd3:=1) / `0x1002f33ac`(+0xd3:=0) / `0x1002f3390`(+0xd4:=0) / `0x1002f3870`(+0xd2:=1) / `0x1002f387c`(+0xd2:=0) |
| `title(offset:chapterTitle:)` | `0x1002d5934`（0x580 B）；常量比较点 `0x1002d5d8c`；`tbz` `0x1002d5d9c`；`w8==1` 分支判据 `0x1002d5d44`；出口 `0x1002d5e1c..e40` |
| 同形闭包 | `0x1001ae56c`（0x1e4 B，ctx 走 x20；`0x1002d5da4` 调用） |

（本轮报告结束）
