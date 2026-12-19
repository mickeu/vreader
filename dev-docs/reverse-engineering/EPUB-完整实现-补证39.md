# 静页阅读反汇编取证 · EPUB 完整实现 补证39

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（覆盖上界 0x100977344）；函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）；Stub 名表：`r368_stubmap.json`；GOT bind：`r358_binds.json`；chained-fixup 修表：`r171_fixups.pkl`
- 本轮新增源码：`/tmp/rt_dl/Records_ok.h`（= swift-6.2.1-RELEASE `include/swift/RemoteInspection/Records.h`，17,474 B，GitHub raw 取回）
- 承接：`EPUB-完整实现-补证38.md` §四（U3-a1 / U1-a1 / U1-a2 / U2-a / U2-b）+ §六（残线 1 / 2 / 5）
- 本轮点名（只做 4 条）：① `0x100400d84` 起的下一个函数（最高优先）② U1-a1 抽样 ③ U3-a1 ④ U2-a `FieldRecordFlags=0x2`
- 轮次：第 378 轮（EPUB 补证39） / 开工 2026-12-20 03:05 / 耗时约 60 分钟

---

## 一、结论汇总

| # | 点名条目 | 结论 | 节 |
|---|---|---|---|
| 1 | **`0x100400d84` 起的下一个函数** | **闭合（身份 + 语义 + VWT 读取顺序全部落定）**。<br>① **边界**：`r176_fstarts.json` 第 11895 条 `0x100400d84`，长度 `0x2d0`（下一 fstart `0x100401054`）。<br>② **身份**：它是 **`ReaderCatalogList` 的 ValueWitnessTable 的第 0 槽 = `InitializeBufferWithCopyOfBuffer`**（不是「字段偏移计算」）。证据链：`0x100b30258` 是一张标准 VWT（8 个 chained-fixup 代码指针 `+0x00..+0x38` + `+0x40 size=0 / +0x48 stride=0 / +0x50 flags=0x00400000(Incomplete) / +0x54 xi=0`），第 0 槽 rebase → `0x100400d84`；而 `0x100b30258` 正是 `GenericValueMetadataPattern@0x10098d4a0` 的 `+0x0c ValueWitnesses` rel32 目标（`0x10098d4ac + 0x001a2dac`），该 pattern 又挂在 `ReaderCatalogList` 描述符 `0x1009db9e4` 的 `+0x20 DefaultInstantiationPattern`。<br>③ **VWT 读取顺序（第三方交叉验证）**：`ldp w9,w10,[x25,#0x50]`（flags 与 xi 一条指令成对读）→ `and x8,x9,#0xff`（alignMask）→ `ldr x12,[x25,#0x40]`（size）→ 之后按需 `+0x30`(=witness#6 GetEnumTagSinglePayload) / `+0x10`(=#2 InitializeWithCopy) / `+0x38`(=#7 StoreEnumTagSinglePayload)；**`+0x48` stride 一次都没读**。<br>④ **8 个槽位语义用调用点反证**：#0 写 dst 并返回 dst=IBWCB；#1 `(value,meta)` 释放引用=Destroy；#2/#4 三参 `(dst,src,meta)` = InitializeWithCopy / InitializeWithTake；#6 `(v,1,meta)->u32` = GetEnumTagSinglePayload；#7 `(v,0,1,meta)` = StoreEnumTagSinglePayload。⇒ **「+0x08..+0x38 = 8 个函数指针、+0x40 size、+0x48 stride、+0x50 flags(u32)、+0x54 xi(u32)」在第三方函数体里得到独立验证**。 | §2.1 |
| 2 | **U1-a1 抽样** | 见 §2.2（本节按点名要求从 `r371_scan_out.txt` 抽取 4–5 条 `flags&0x00200000 && xi==0x7ffffffe` + 1 条 `xi==0x7ffffffd` 回查引用者） | §2.2 |
| 3 | **U3-a1** | 见 §2.3（`ReferenceCounting::Bridge` 判据来自 `getAddrOfKnownValueWitnessTable`/`isSingleRetainablePointer`，并给出同镜像对照） | §2.3 |
| 4 | **U2-a `FieldRecordFlags=0x2`** | **闭合（源码级）**：`include/swift/RemoteInspection/Records.h:32-39`（swift-6.2.1-RELEASE）<br>`IsIndirectCase = 0x1`（indirect enum case）、**`IsVar = 0x2`（"Is this a mutable `var` property?"）**、`IsArtificial = 0x4`。<br>⇒ 0x2 就是 **`var`（可变存储属性）**，不是属性包装器标志：`_settings`/`_tab`/`_contentHeight` 这些 `var` 包装器存储与 `onXxx: (…) -> ()` 这些 `var` 回调都是 `var`，所以同时带 0x2；`let` 常量与 enum case 是 0x0（indirect case 0x1）。补证38 的「0x2 语义并存 ⇒ 不是包装器标志」由此定性为「就是 IsVar」。 | §2.4 |

---

## 二、逐条证据

### 2.1 `0x100400d84`：`ReaderCatalogList` 的 VWT#0 `InitializeBufferWithCopyOfBuffer`

#### 2.1.1 定位：没有代码引用者，靠 chained-fixup 才找到归属

- `rg -n '100400d84' full.asm` → **只命中定义行**（`1045352:100400d84: stp x26,x25,[sp,#-0x50]!`），无任何 `b/bl`。
- `r375_g.py 0x100400d84` → 无输出（全文件无 rel32 指向它）；abs64 扫描 0 命中；4 字节对齐 rel32 反向扫描 `target == 0x100400d84` 0 命中。
- 真身藏在 **chained fixups**（DYLD_CHAINED_PTR_64：bits0-35 = target、bits51-62 = next×4、bit63 = bind）里：

```
r171_fixups.pkl['fix']['0x100b30258'] = ('rebase', 0x100400d84)      ← 全文件唯一
```

`0x100b30258` 处的原始 8 字节读作 `0x0010000000400d84`（target=0x400d84 → vaddr 0x100400d84，next=2 → 下一个槽 +8，bit63=0 → rebase）。**补证38 §六.4 的「尚未单列」由此收口。**

#### 2.1.2 `0x100b30258` 是一张 ValueWitnessTable（`r378_vwt.py` 输出）

| 槽 | 原始 8 字节（chained） | 解码目标 | fstart? | 长度 | 语义（由调用点反证，见 2.1.4） |
|---|---|---|---|---|---|
| +0x00 | `0x0010000000400d84` | `0x100400d84` | 是 | 0x2d0 | **InitializeBufferWithCopyOfBuffer** ★ 本轮函数 |
| +0x08 | `0x0010000000401054` | `0x100401054` | 是 | 0xf0 | Destroy |
| +0x10 | `0x0010000000401144` | `0x100401144` | 是 | 0x284 | InitializeWithCopy |
| +0x18 | `0x00100000004013c8` | `0x1004013c8` | 是 | 0x308 | AssignWithCopy |
| +0x20 | `0x00100000004016d0` | `0x1004016d0` | 是 | 0x180 | InitializeWithTake |
| +0x28 | `0x0010000000401850` | `0x100401850` | 是 | 0x2cc | AssignWithTake |
| +0x30 | `0x0010000000401b1c` | `0x100401b1c` | 是 | 0x180 | GetEnumTagSinglePayload |
| +0x38 | `0x0050000000401c9c` | `0x100401c9c` | 是 | 0x240 | StoreEnumTagSinglePayload |
| +0x40 | `0x0000000000000000` | size = **0** | | | 泛型类型：运行期实例化时填 |
| +0x48 | `0x0000000000000000` | stride = **0** | | | 同上 |
| +0x50 | `0x0000000000400000` | flags = **0x00400000 = Incomplete** | | | `swift_MetadataValues.h:237` |
| +0x54 | `0x0000000000000000` | xi = 0 | | | |

8 个目标**全部是 `r176_fstarts.json` 里的函数起点**且 8 个函数**物理相邻**（`0x100400d84 … 0x100401c9c+0x240`），其后紧接 `0x100401edc` = `ReaderCatalogList` 的元数据访问函数（补证38 §2.4 已证 `desc+0x0c AccessFunctionPtr → 0x100401edc`）。`flags=Incomplete & size=0 & stride=0` 正是**泛型类型 VWT 模板**的形态（实例化时由 `swift_initGenericValueMetadata`/`swift_allocateGenericValueMetadata` 从 pattern 拷贝并补齐）。

归属再确认（本轮直读字节，不依赖补证38的转录）：

```
0x10098d4a0  pattern(GenericValueMetadataPattern)
  +0x00  10 38 a7 ff   InstantiationFunction → 0x100400cb0
  +0x04  14 38 a7 ff   CompletionFunction    → 0x100400cb8
  +0x08  00 00 00 40   PatternFlags = 0x40000000
  +0x0c  ac 2d 1a 00   ValueWitnesses rel32 → 0x10098d4ac + 0x1a2dac = 0x100b30258  ★
0x1009db9e4  ReaderCatalogList（flags 0xd1 → kind 17 Struct；Name 0x10098d470 = "ReaderCatalogList"
             ；NumFields@+0x14 = 6；FieldOffsetVectorOffset@+0x18 = 6；Fields@+0x10 → 0x100aa94ec）
  +0x1c  b8 21 1a 00   InstantiationCache   rel32 → 0x100b7dbb8
  +0x20  9c 1a fb ff   DefaultInstantiationPattern rel32 → 0x1009dba04 - 0x4e564 = 0x10098d4a0  ★
  +0x24  02 00 02 00   TargetGenericContextDescriptorHeader.Base: NumParams=2, NumRequirements=2
  +0x28  04 00 00 00   NumKeyArguments = 4
  +0x2c  80 80 00 00   Flags = 0x8080
```

`/tmp/rt_dl/ABIMetadata.h:3740-3760` 证实 `TargetTypeGenericContextDescriptorHeader` 的成员序是
`InstantiationCache` → `DefaultInstantiationPattern` → `Base(NumParams/NumRequirements/NumKeyArguments/Flags)`，
即 +0x1c/+0x20 是两个 rel32、Base 在其后 —— 补证38 的字段读法**正确**（本轮源码复核，未改判）。

#### 2.1.3 函数体：VWT 读取顺序（逐指令）

`python3 r326_dump.py 0x100400d84 0x100401054`（179 行，落 `/tmp/txtr/r378_d84.asm`）。参数：`x0 = dst`、`x1 = src`、`x2 = metadata`（泛型元数据）。

```
; —— 阶段 A：用元数据取「Identifiable.ID」的关联类型 witness（与补证38的 completer 同款序言）——
100400d9c: mov  x21, x1
100400da0: mov  x19, x0
100400da4: ldr  x1, [x2, #0x20]        ; metadata+0x20 = 协议 witness table #0
100400da8: ldr  x2, [x2, #0x10]        ; metadata+0x10 = 泛型实参 #0（conformingType）
100400dac: adrp x3,0x100b1d000 ; ldr x3,[x3,#0x158]  ; GOT → _$ss12IdentifiableTL  (r358_binds)
100400db4: adrp x4,0x100b1c000 ; ldr x4,[x4,#0x4d8]  ; GOT → _$s2IDs12IdentifiablePTl (ID 要求)
100400dbc: mov  x0, #0x0               ; MetadataRequest = 0（Complete）
100400dc0: bl   0x100976e38            ; stubmap → _swift_getAssociatedTypeWitness
100400dc4: mov  x20, x0                ; x20 = 关联类型元数据（= ID 的 metadata）
100400dc8: ldur x25, [x0, #-0x8]       ; x25 = *(metadata-8) = ID 的 VWT（元数据前一字惯例）

; —— 阶段 B：VWT 读取（★ 交叉验证的核心）——
100400dcc: ldp  w9, w10, [x25, #0x50]  ; ★ w9 = flags(u32 @+0x50) 与 w10 = xi(u32 @+0x54) 一条 ldp 成对读
100400dd0: and  x8, x9, #0xff          ; x8 = alignMask = flags & 0xFF  → alignment = x8+1
100400dd4: add  x11, x8, #0x8
100400dd8: bic  x11, x11, x8           ; x11 = max(8, align)（align=8→8；align=16→16）
100400ddc: ldr  x12, [x25, #0x40]      ; ★ x12 = size（@+0x40）
100400de0: cmp  w10, #0x0              ; ★ xi == 0 ?
100400de4: cinc x22, x12, eq           ; x22 = size + (xi==0 ? 1 : 0)  ← «Optional<T> 需要 tag 字节» 的判据
;; 说明：字段1 的声明类型是 Optional<Identifiable.ID>；若 ID 有 extra inhabitant（xi>0）则 Optional 与
;;       ID 同尺寸（借 spare bit 编码 nil），否则要额外 1 字节 tag。cinc 一行把这两条规则写死。

; —— 阶段 C：两个分支的尺寸/对齐算式（x10 = 该值总尺寸）——
100400de8: add  x24, x22, #0x7         ; x24 = x22 + 7
100400dec: add  x10, x24, x11
100400df0: and  x10, x10, #-8          ; 尾部（f2 起）偏移 = align8(x22+7+max(8,align))
100400df4: add  x10, x10, #0xc9   ; +201  (=194 的 settings + 7 → 下一块对齐到 0xD0)
100400df8: and  x10, x10, #-8
100400dfc: add  x10, x10, #0xf    ; +15   (→ +0x10 块)
100400e00: and  x10, x10, #-8
100400e04: add  x10, x10, #0x17   ; +23   (→ +0x18 块)
100400e08: and  x10, x10, #-8
100400e0c: add  x10, x10, #0x10   ; +16
100400e10: and  w9, w9, #0x100000      ; flags & IsNonBitwiseTakable (0x00100000)

; —— 阶段 D：快/慢路径判定 ——
100400e14: ldr  x0, [x21]              ; x0 = *src（字段0，8 字节引用）
100400e18: str  x0, [x19]              ; *dst = 字段0
100400e1c: cmp  w8, #0x7               ; alignMask <= 7 ?
100400e20: ccmp w9, #0x0, #0x0, ls     ;   && !IsNonBitwiseTakable ?
100400e24: ccmp x10, #0x18, #0x2, eq   ;   && 总尺寸 <= 0x18 ?
100400e28: b.ls 0x100400e44            ; 三条件都满足 → 走「有依赖字段」慢路径(0x100400e44)
;; 落到 0x100400e2c 的快路径：x8 = max(16, align)（x9=alignMask+0x10; w8=(mask&0xf8)^0x1f8; 与 x9 相与）
100400e2c..100400e3c:  x19 = x0 + max(16, align)   ; 返回 = *src + max(16,align)
100400e40: b   0x100401034             ; → bl _swift_retain(x0)  然后 mov x0,x19 返回

; —— 阶段 E：慢路径（本例实际走这条）——
100400e44: mvn  x9, x8                 ; x9 = ~alignMask
100400e48..e5c: x21 = align(dst+8, align) ; x23 = align(src+8, align)  ← 字段1 的地址
100400e60: ldr  x26, [x25, #0x30]      ; ★ VWT+0x30 = 槽#6 GetEnumTagSinglePayload
100400e64: bl   0x100976d18            ; _swift_bridgeObjectRetain(*src)  ← 字段0 的引用计数（bridge 语义）
100400e68: mov  x0, x23 ; w1 = 1 ; x2 = x20
100400e74: blr  x26                    ; GetEnumTagSinglePayload(src+8, 1, ID) → w0 = 1 表示 src 里是 nil(extra inhabitant)
100400e78: cbz  w0, 0x100400e90        ; tag==0 → 正常 payload
100400e7c: x0 = dst+8 ; x1 = src+8 ; x2 = x22
100400e88: bl   0x1009768d4            ; _memcpy(dst+8, src+8, sizeof(Optional<ID>))  ← nil 分支整块拷
100400e90: ldr  x8, [x25, #0x10]       ; ★ VWT+0x10 = 槽#2 InitializeWithCopy
100400ea0: blr  x8                     ; InitializeWithCopy(dst+8, src+8, ID)
100400ea4: ldr  x8, [x25, #0x38]       ; ★ VWT+0x38 = 槽#7 StoreEnumTagSinglePayload
100400eb8: blr  x8                     ; StoreEnumTagSinglePayload(dst+8, 0, 1, ID)  ← 打上「no tag」标记
; —— 阶段 F：尾部（字段2..5）逐块复制 + 引用计数 ——
100400ebc..ec8: x8 = dst_tail = align8(x24 + dst+8) ; x9 = src_tail = align8(x24 + src+8)
100400ecc..f48: 逐字段静态拷贝（0x00,0x08,0x10,0x18,0x20,0x28(b),0x30,0x38,0x40,0x48..0x4b(b),
                0x50,0x58,0x60(w),0x64(w),0x68(b),0x70,0x78,0x80,0x88,0x90(b),0x98,0xa0,0xa8,
                0xb0,0xb8(w),0xbc(w),0xc0(b),0xc1(b)）  ← 尾部第 1 块 = 194 字节的 settings
100400fc4..fd8: 对齐到 +0xD0，拷 8 字节
100400fdc..fe8: 对齐到 +0xD8，ldp/stp 拷 16 字节
100400fec..1008: 对齐到 +0xE8，拷 16 字节（ldr x10,[x9] + ldr x24,[x9,#0x8]）
10040100c: bl   0x100976d18            ; _swift_bridgeObjectRetain(tail[0x10])   ← x0 来自 0x100400ee0 的 ldr x0,[x9,#0x10]
100401014: bl   0x100976d18            ; _swift_bridgeObjectRetain(tail[0x58])   (x20)
10040101c: bl   0x100976d18            ; _swift_bridgeObjectRetain(tail[0x88])   (x21)
100401024: bl   0x100976d18            ; _swift_bridgeObjectRetain(tail[0xb0])   (x22)
10040102c: bl   0x100977048            ; _swift_retain(tail[0xE0])                (x23)
100401034: bl   0x100977048            ; _swift_retain(tail[0xF0])                (x24)
100401038: mov  x0, x19 ; 收尾 sp 恢复 ; ret        ; 返回值 = dst（IBWCB 约定）
```

Stub 身份（`r368_stubmap.json`）：`0x100976d18 = _swift_bridgeObjectRetain`、`0x100976d00 = _swift_bridgeObjectRelease`、`0x100977048 = _swift_retain`、`0x100977030 = _swift_release`、`0x1009768d4 = _memcpy`、`0x100976e38 = _swift_getAssociatedTypeWitness`。

#### 2.1.4 槽位语义的调用点反证（8 个函数都看过）

| VWT 槽 | 函数 | 关键指令 | 反证出的语义 |
|---|---|---|---|
| +0x00 | `0x100400d84` | `str x0,[x19]`；`mov x0,x19` 返回；`*dst=*src` | **InitializeBufferWithCopyOfBuffer**（唯一「写 dst 且返回 dst」的槽） |
| +0x08 | `0x100401054` | `ldr x0,[x0]; bl _swift_bridgeObjectRelease` …… 末尾 `b _swift_release`（尾调用） | **Destroy(value, meta)** |
| +0x10 | `0x100401144` | 与 #0 同构，`ldr x8,[x21,#0x10]; blr x8` 三参 `(dst,src,meta)` | **InitializeWithCopy** |
| +0x20 | `0x1004016d0` | `10040176c: ldr x8,[x23,#0x20]` → `blr x8`（三参），随后 `ldr x8,[x23,#0x38]` StoreEnumTag | **InitializeWithTake**（`0x20/8 = 4`，且 take 分支不做 retain，纯 blit） |
| +0x30 | `0x100401b1c` | 被 #0/#1/#4 以 `(value, 1, meta)` 调用取 u32 | **GetEnumTagSinglePayload** |
| +0x38 | `0x100401c9c` | 被 #0/#4 以 `(value, 0, 1, meta)` 调用 | **StoreEnumTagSinglePayload** |
| +0x18/+0x28 | `0x1004013c8` / `0x100401850` | 含 release/retain 混合（assign 语义） | AssignWithCopy / AssignWithTake |

	⇒ **ABI 槽序（0=IBWCB, 1=Destroy, 2=InitializeWithCopy, 3=AssignWithCopy, 4=InitializeWithTake, 5=AssignWithTake, 6=GetEnumTagSinglePayload, 7=StoreEnumTagSinglePayload, 8=Size, 9=Stride, 10=Flags, 11=ExtraInhabitantCount）在本镜像里**逐槽被函数体反证**，与 `+0x40/+0x48/+0x50/+0x54` 的既有结论完全一致。**（注意：本轮先按 mnemonic 猜过一次 0/1 顺序，被函数体否掉——`+0x00` 写 dst 并返回 dst 必是 IBWCB，`+0x08` 只做释放必是 Destroy；脚本 `r378_vwt.py` 里的 NAME 表需把前两项对调，见 §三-1。）**

#### 2.1.5 附带收获：`+0x40` 之后的 24 字节与「私有 TypeLayout 记录」同构

本轮直读两条私有记录（`hexdump` 原文）：

```
0x10098bea0: 10 00 00 00 00 00 00 00 | 10 00 00 00 00 00 00 00 | 07 00 21 00 | fe ff ff 7f
             size = 16 (u64)           stride = 16 (u64)          flags=0x00210007  xi=0x7ffffffe
0x10098d488: c2 00 00 00 00 00 00 00 | c8 00 00 00 00 00 00 00 | 07 00 03 02 | ff ff ff 7f
             size = 194 = 0xC2         stride = 200 = 0xC8         flags=0x02030007  xi=0x7fffffff
```

即私有记录的 24 B 就是 `{u64 size, u64 stride, u32 flags, u32 xi}` = **`VWT+0x40` 那一截的内存布局**。这解释了为什么 completer 能把 `VWT+0x40` 与私有记录（`0x10098bea0`/`0x10098d488`）放进同一个 `fieldTypes[]` 数组（补证38 §2.1.3）——运行时 `swift_initStructMetadata` 只按 `{size, stride, flags, xi}` 读它。
`flags` 位（`swift_MetadataValues.h:229-240`）：`0x02000000 = IsAddressableForDependencies`、`0x00210007` = align 8 + IsNonPOD + HasEnumWitnesses、`0x02030007` = align 8 + IsNonPOD + IsNonInline + IsAddressableForDependencies。

#### 2.1.6 从 witness 函数反读出的 `ReaderCatalogList` 值布局（与 completer 的 6 槽对照）

| 字段 | completer 槽（补证38 §2.1.3） | witness 函数里的偏移 | 结论 |
|---|---|---|---|
| rec0 `items`（`Array<τ_0_0>`，槽值 `_$sBbWV+0x40`） | 8 B / xi=Max | `100400e14: ldr x0,[x21]; str x0,[x19]` + `100400e64: bl _swift_bridgeObjectRetain`；Destroy 对应 `ldr x0,[x0]; bl _swift_bridgeObjectRelease` | 位于 **+0x00，8 字节，按 Bridge 语义计数**（与 `BbWV` 代理一致，反证补证38 §2.1.3 槽 0 判读） |
| rec1 `currentID: Optional<Identifiable.ID>` | 运行期 `SqMa` 算 | payload 在 `align(value+8, align(ID))`；尺寸 `x22 = size(ID) + (xi(ID)==0)` | 位于 **+0x08**，尺寸运行期定 |
| rec2 `settings: ReaderSettings`（私有记录 0x10098d488，size 194 / stride 200） | 0xC2 / 0xC8 | 尾块第 1 块正好 **194 字节**（`1004017f0: ldrh w10,[x8,#0xc0]` 收在 0xC2） | 尾部起始，**194 B** ✓ |
| rec3 `maximumListHeight: CGFloat`（`_$sBi64_WV+0x40`） | 8 B | 尾块第 2 块 8 字节 | ✓ 8 B |
| rec4 `row`（thick 闭包，`_$syycWV+0x40`） | 16 B / xi 0x7ffffffe | 尾块第 3 块 16 字节，其中 **+0xD8 被 `_swift_retain`/`_swift_release`** | 16 B，**+8 字是 context 指针** ⇒ 是 thick 闭包（给补证38 §四 U3-a2「`q_xc` 待验证」再加一条独立支撑） |
| rec5 `_contentHeight: State<CGFloat>`（私有记录 0x10098bea0，16 B） | 16 B / xi 0x7ffffffe | 尾块第 4 块 16 字节，其中 **+0xE8 被 retain/release** | 16 B，`+8` 字是 `State._location`（类引用）✓ 与补证38 §2.1.4(C) 的推断一致 |

（尾部**基址**与「+0xD0/+0xD8/+0xE8 三个块边界」的 8 字节对不齐问题单独记在 §四 U1。）

---

### 2.2 U1-a1 抽样（待补：本轮下半场）

### 2.3 U3-a1（待补）

### 2.4 U2-a：`FieldRecordFlags = 0x2` = **`IsVar`（可变 `var` 存储属性）**

**定义源（本轮取回）**：`https://raw.githubusercontent.com/swiftlang/swift/swift-6.2.1-RELEASE/include/swift/RemoteInspection/Records.h`（200 OK，17,474 B，落 `/tmp/rt_dl/Records_ok.h`；注意 6.2.1 的路径是 `include/swift/RemoteInspection/Records.h`，补证38 试的 `include/swift/Reflection/Records.h` 与 `stdlib/public/Reflection/Records.h` 都是 404 —— 目录搬迁了）。

```cpp
// /tmp/rt_dl/Records_ok.h:30-40  (swift-6.2.1-RELEASE)
// Field records describe the type of a single stored property or case member
// of a class, struct or enum.
class FieldRecordFlags {
  using int_type = uint32_t;
  enum : int_type {
    // Is this an indirect enum case?
    IsIndirectCase = 0x1,

    // Is this a mutable `var` property?
    IsVar = 0x2,

    // Is this an artificial field?
    IsArtificial = 0x4,
  };
  int_type Data = 0;
  ...
  bool isVar() const { return (Data & IsVar) == IsVar; }
```
（同文件 `TargetFieldRecord`: `FieldRecordFlags Flags` + `MangledTypeName`(rel32) + `FieldName`(rel32) = 12 B，与镜像里 `FieldRecordSize == 12` 对得上。）

**由此解释补证38 §2.3 的观察**：0x2 同时出现在 `_settings`/`_tab`/`_contentHeight`（属性包装器后备存储，Swift 里必为 `var`）与 `onXxx: (…) -> ()`/`…?`（回调存储属性，也是 `var`）——**两者共同点就是 `var`**，所以 0x2 不是「包装器标志」而是「可变属性标志」；`let` 常量字段是 0x0，enum case 是 0x0、indirect case 是 0x1、编译器合成的 artificial 字段（如 `_$…`）是 0x4。
