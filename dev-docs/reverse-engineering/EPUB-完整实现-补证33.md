# EPUB 完整实现 · 补证 33：EPUB 完整实现补证33（脚本前缀 `r335_`）

- 二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（txt-reader 1.2.10，arm64，vaddr = 0x100000000 + fileoff）
- 全量反汇编：`/tmp/txtr/full.asm`（101 MB，2,477,276 行；覆盖上界 `0x100977344`，超出需读原始字节）
- 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信）
- 前序：`EPUB-完整实现-补证32.md`（331）、`补证30.md`（315）、`补证31.md`（323）
- 本轮主攻（按优先级，最多两件）：
  1. C 表 `{rel32, 0x00100000}` 语义（315 未证实 4）+ `0x1001ccd34` 本体（`0x1a5c`）逐块归档（315 未证实 5）
  2. `0x100971be0` 自身用途（323 未证实）；315 未证实 2（9 个泛型 completion 的 `w2` 与 numFields 不自洽）；331 未证实（`flags 0x30000` 位含义 / `0x100027dcc` 身份 / `x3=0x100b26ce8`、`0x100b26c58` 归属）
  3. 纯 dyld 不可证项如实标注

---

## 结论速览

| # | 旧未证实项 | 本轮结论 | 节 |
|---|---|---|---|
| 1 | 315 未证实 4：C 表 `{rel32, 0x00100000}` 语义 | **闭合 + 更正**：不是 rel32 表，是 **Swift `ValueWitnessTable`** 的 8 个 8 B 指针槽（高 32 位 = dyld chained-fixup 控制字，`r171_fixups.pkl` 逐槽 rebase 记录 8/8 命中）；Size=Stride=0、Flags=`0x00400000` ⇒ 泛型类型的**未定尺寸** VWT | §1 |
| 2 | 323 未证实 7：`0x100971be0` 自身用途 | **闭合**：`dispatch_once_f(&0x100bd89b0, NULL, 0x10096f8c0)` —— 编译器运行库 `__isPlatformVersionAtLeast` 的主机平台版本缓存初始化跳板（唯一调用点 `0x10096fa2c`，主体用 `_availability_version_check` + `dlsym` CoreFoundation）；与 Swift / JSON / metadata 全无关 | §2 |
| 3 | 331 未证实 4：`0x100027dcc` 身份 | **闭合**：12 条指令的存在体装箱值投影 `(x0=存在体容器, x1=metadata) -> 值本体地址`，按 VWT Flags bit17(`0x20000`) 判内联/装箱 | §3 |
| 4 | 331 未证实 5：`x3=0x100b26ce8/0x100b26c58` 归属 | **闭合**：`AnnotationType` / `AnnotationColor` 的 `Encodable` 见证表（stub = `KeyedEncodingContainer.encode<A: Encodable>(_:forKey:)`；表 `+0x08` 就是两枚举的描述符 `0x1009d90e0` / `0x1009d90c4`） | §4 |
| 5 | 315 未证实 2：`w2` 与 `numFields` 不自洽 | **半闭合（矛盾仍在，但排除了一种解释）**：`stubmap` 钉死 `0x100976fb8 = swift_initStructMetadata`，`w2` 确认就是 `numFields`；栈上 6 个 TypeLayout 与 `w2=6` 自洽，而描述符 `NumFields=8` ⇒ 8 vs 6 矛盾成立。新增硬约束：同记录的 C（VWT）见证按 `md+0x10` 取偏移向量、B 写 `md+0x30` ⇒ A/B/C 不是同一类型的配对 | §5 |
| 6 | 315 未证实 5：`0x1001ccd34`（`0x1a5c`）逐块 | **闭合**：1686 条 / **428 块**全量归档（5 阶段、19 条 cstring 键表、8 个本地 helper 调用计数、逐块表另存 20 KB 文件）；v1 读源 = `dictionaryForKey("reader.settings.v1")`（`0x1001ccf5c`） | §6 |
| 7 | 331 未证实（`flags 0x30000` / 一致性 `+0x08` 恒 0 / VWT Flags 高位 `0x02000000`） | **跳过（纯 libswiftCore 不可证）**，如实列入 §7.7 | §7 |
| 8 | 331 未证实 1/2/3（一致性尾 12 B / `+0x08` 恒 0 / flags 位含义） | 未做（时间全用于 1–6），保留未证实 | §7 |

**更正 7 项、闭合 6 项、半闭合 1 项、未证实 7 项。**

---

## 1. 闭合 315 未证实 4：所谓「C 表 `{rel32, 0x00100000}`」不是 rel32 表，而是 **Swift ValueWitnessTable（VWT）+ dyld 链式修复**

### 1.1 原始字节（`__DATA_CONST.__const`）

`python3 r335_sect.py 100b30258` ⇒ `27.__DATA_CONST.__const +0x11df8`。原始字节（`/tmp/txtr/Payload/txt-reader.app/txt-reader`，fileoff = vaddr - 0x100000000）：

```
100b30258  84 0d 40 00 00 00 10 00 | 54 10 40 00 00 00 10 00   00400d84 00100000 | 00401054 00100000
100b30268  44 11 40 00 00 00 10 00 | c8 13 40 00 00 00 10 00   00401144 00100000 | 004013c8 00100000
100b30278  d0 16 40 00 00 00 10 00 | 50 18 40 00 00 00 10 00   004016d0 00100000 | 00401850 00100000
100b30288  1c 1b 40 00 00 00 10 00 | 9c 1c 40 00 00 00 50 00   00401b1c 00100000 | 00401c9c 00500000
100b30298  00*16                                             （Size=0 / Stride=0）
100b302a8  00 00 40 00 00 00 00 00 | 00*8                      Flags=0x00400000 / ExtraInhabitants=0
```

### 1.2 决定性证据：`r171_fixups.pkl` 对这 8 个槽**逐个**给出 rebase 记录

`r335_vwt.py` 用 `r171_fixups.pkl['fix']` 逐槽查（输出原文节选）：

| 槽 | 原始 8 字节 | 高 32 位 | fixup 条目 | 运行时值 | 是函数入口(r176) |
|---|---|---|---|---|---|
| `0x100b30258` | `00100000_00400d84` | `0x00100000` | `('rebase', 0x100400d84)` | `0x100400d84` | 是 |
| `0x100b30260` | `00100000_00401054` | `0x00100000` | `('rebase', 0x100401054)` | `0x100401054` | 是 |
| `0x100b30268` | `00100000_00401144` | `0x00100000` | `('rebase', 0x100401144)` | `0x100401144` | 是 |
| `0x100b30270` | `00100000_004013c8` | `0x00100000` | `('rebase', 0x1004013c8)` | `0x1004013c8` | 是 |
| `0x100b30278` | `00100000_004016d0` | `0x00100000` | `('rebase', 0x1004016d0)` | `0x1004016d0` | 是 |
| `0x100b30280` | `00100000_00401850` | `0x00100000` | `('rebase', 0x100401850)` | `0x100401850` | 是 |
| `0x100b30288` | `00100000_00401b1c` | `0x00100000` | `('rebase', 0x100401b1c)` | `0x100401b1c` | 是 |
| `0x100b30290` | `00500000_00401c9c` | `0x00500000` | `('rebase', 0x100401c9c)` | `0x100401c9c` | 是 |

⇒ 这 8 个「`{rel32, 0x00100000}` 对」的**低 32 位是 dyld 链式修复的目标偏移（相对镜像基址 0x100000000），高 32 位是链条控制字，不是数据**。按 `DYLD_CHAINED_PTR_64_OFFSET` 解（`r335_vwt.py`）：

```
target = raw & 0xFFFFFFFFF  + 0x100000000     ; 36 位偏移
high8  = (raw >> 36) & 0xFF
next   = (raw >> 51) & 0xFFF                  ; 单位 4 字节
bind   = raw >> 63                            ; 0 = rebase
```

- 前 7 条 `next = 2` ⇒ 下一槽 = +8 字节（链沿 8 个指针槽走）。
- 第 8 条（`0x100b30290`）`next = 10` ⇒ 下一槽 = `0x100b30290 + 40 = 0x100b302b8` —— **正好跳过 `0x100b30298..0x100b302b7` 这 4 个非指针字**（Size / Stride / Flags / ExtraInhabitants），落到下一个指针槽 `0x100b302b8`（该槽在 fixups 里是 `('bind', ...)`）。链条自己对「哪些字是指针」投了票，且投票结果与 §1.3 的 VWT 布局完全一致。

### 1.3 表体语义：标准 Swift `ValueWitnessTable`（8 见证 + Size/Stride/Flags/ExtraInhabitants）

| VWT 偏移 | 值 | 语义 |
|---|---|---|
| `+0x00` | `0x100400d84` | VWT[0] `initializeBufferWithCopyOfBuffer` |
| `+0x08` | `0x100401054` | VWT[1] `destroy` |
| `+0x10` | `0x100401144` | VWT[2] `initializeWithCopy` |
| `+0x18` | `0x1004013c8` | VWT[3] `assignWithCopy` |
| `+0x20` | `0x1004016d0` | VWT[4] `initializeWithTake` |
| `+0x28` | `0x100401850` | VWT[5] `assignWithTake` |
| `+0x30` | `0x100401b1c` | VWT[6] `getEnumTagSinglePayload` |
| `+0x38` | `0x100401c9c` | VWT[7] `storeEnumTagSinglePayload` |
| `+0x40` | `0x0000000000000000` | **Size = 0** |
| `+0x48` | `0x0000000000000000` | **Stride = 0** |
| `+0x50` | `0x00400000`（低 u32） | **Flags = 0x00400000（IsIncomplete）** |
| `+0x54` | `0x00000000`（高 u32） | ExtraInhabitants = 0 |

**形状自证（不看 libswiftCore 也能断）**：紧邻其后 0x78 字节处 `0x100b302d0` 是**同形状的一个完整 VWT**：

```
0x100b302d0 +0x00..+0x38 : 10002b868 1002898fc 1004029a8 100402a10 100028b60 100402a8c 1004160d8 100415d1c
0x100b30310 Size   = 0x38
0x100b30318 Stride = 0x38
0x100b30320 Flags|Extra = 0x7fffffff_00030007   (Flags=0x00030007, ExtraInhabitants=0x7fffffff)
```
- 同一个 `0x10002b868` 同时出现在 `0x100b302d0+0x00` 与 `ReaderSettings` 的 VWT `0x100b26410+0x00`（补证30 §5.1 记为 `initializeBufferWithCopyOfBuffer`）⇒ 该槽 = VWT[0]。
- `0x100b30328` 处（紧接该完整 VWT 的 Size/Stride/Flags 之后）= `{0, 0x100b302d0, 0x200, 0x1009dba78}` = 「VWT 指针 + `kind=0x200`(Struct) + 描述符 `ReaderPullDownGestureBridge`」的 metadata pattern ⇒ 完整 VWT 与 metadata 成对，进一步确认 `0x100b302d0` 是 VWT。

⇒ **`flags=0x00400000` 是 VWT 的 IsIncomplete 位**（与补证27「TextAnnotation 静态 VWT flags 0x400000 Incomplete、size 0、stride 0」同形）：这是**泛型类型**的「未定尺寸」VWT，Size/Stride/Flags 会在运行期被 `swift_initStructMetadata` 回填。

### 1.4 更正 315 §4.4 / 补证30 §4.4

| 原表述 | 更正 |
|---|---|
| 「记录第 4 个字 C 指向『表』，形态是 8 B 一对 `{rel32 到函数, 0x00100000}`，每对像方法/见证表，内容语义待验证」 | **不是 `{rel32, 标志}` 的对**。是 **8 个 8 字节指针槽**（Swift VWT 的 8 个见证），高 32 位的 `0x00100000` / `0x00500000` / `0x00400000` 是 **dyld 链式修复（chained fixups）的 next/bind 控制字**，加载后会被 dyld 抹平成真实指针（§1.2 逐槽 fixup 记录）。「0x00100000 是某种标志」的判断作废。 |
| 「C 表的语义未知（是方法表 / 见证表 / 关联类型表？本轮不猜）」 | **是 VWT，不是方法表也不是关联类型表**：8 槽 + Size/Stride/Flags/ExtraInhabitants 的 12 字布局、槽 0 与 ReaderSettings VWT 槽 0 同址共享、以及紧跟其后的完整 VWT + metadata pattern 三重自证（§1.3）。 |

**结论（可直接实现）**：`record + 0x0c` 的 rel32 指向「该泛型类型的 VWT」；`record + 0x08` 的 `0x40000000` 与 VWT Flags 无关（它在 `__TEXT,__const` 的记录里，见 §3 未证实清单）；判「VWT 是否已定尺寸」看 `VWT+0x50 & 0x00400000`。

---

## 2. 闭合 323 未证实 7：`0x100971be0` = 编译器运行库的 **availability 版本探测 dispatch_once 跳板**，与 Swift / JSON / metadata 全无关

### 2.1 本体（`r326_dump.py 0x100971b80 0x100971bf4`，全 28 条）

```
100971be0: adrp x0, 0x100bd8000
100971be4: add  x0, x0, #0x9b0        ; x0 = 0x100bd89b0  （dispatch_once 谓词字）
100971be8: adrp x2, 0x10096f000
100971bec: add  x2, x2, #0x8c0        ; x2 = 0x10096f8c0  （一次性初始化函数）
100971bf0: b    0x10096fd78           ; → mov x1,#0 ; b 0x100976718
```
`stubmap.json`: `0x100976718 = dispatch_once_f` ⇒ **`dispatch_once_f(&0x100bd89b0, NULL, 0x10096f8c0)`**，尾跳（`0x100971bf0` 是 `__text` 倒数第 2 条指令，`__text` 上界 `0x100971bf4`）。

同族 3 个邻居同形（`0x100971bcc`：`dispatch_once_f(&0x100bd89b8, NULL, 0x10096fa50)`；`0x100971b9c/0x100971bb4`：`dispatch_once_f(&0x100bd8ae8, …/0x100bd8af8, …)`，`0x100971bac` 与 `0x100971bc4` 用 `add x0,x1,#8` 取谓词字）。

### 2.2 唯一调用点 `0x10096fa2c` 的语义 = `__isPlatformVersionAtLeast`

`0x10096f8c8` 是该族的主体（栈保护 + `_availability_version_check`）：

```
10096f8d8: adrp x8,0x100b19000 ; ldr x8,[x8,#0xf38] ; ldr x8,[x8] ; str x8,[sp,#0x8]   ; __stack_chk_guard
10096f8e8: adrp x8,0x100bd8000 ; ldr x8,[x8,#0x9b8] ; cmn x8,#1 ; b.ne 0x10096f93c      ; 缓存未初始化 → 冷路径
10096f904: lsl w8, w1, #16 ; bfi w8, w2, #8, #8 ; bfxil w8, w3, #0, #8                  ; (major<<16)|(minor<<8)|subminor
10096f910: stp w0, w8, [sp]                                                              ; {platform, version}
10096f918: mov w0, #0x1 ; mov x1, sp ; bl 0x100976640                                    ; _availability_version_check(1, &pair)
...
10096f93c: ... ; bl 0x100971bcc                                                          ; 冷路径先 init 另一缓存（0x100bd89b8）
10096fa20: mov x19,x3 ; mov x21,x2 ; mov x20,x1 ; bl 0x100971be0                          ; ★ 唯一 bl 0x100971be0
10096fa3c: adrp x8,0x100bd8000 ; ldr w8,[x8,#0x9a0] ; cmp w8,w1 ; b.gt ...               ; 用缓存的主版本号比较
```
- `stubmap.json`：`0x100976640 = _availability_version_check`、`0x100976748 = dlsym`、`0x100976634 = __stack_chk_fail`。
- 初始化函数 `0x10096f8c0` = `mov w0,#1 ; b 0x10096fa58`；`0x10096fa50` = `mov w0,#0 ; b 0x10096fa58`（同一主体，只带一个 bool 实参）。主体 `0x10096fa58` 里逐串 `dlsym(RTLD_DEFAULT=-2, …)`，`r335` 读出的串是 **`kCFAllocatorNull` / `CFDataCreateWithBytesNoCopy` / `CFPropertyListCreateWithData`**（`0x1009d6e6d` / `0x1009d6e7e` / `0x1009d6e9a`）。
- 缓存区：`0x100bd89a0`(w)、`+0x9a4`、`+0x9a8`、`+0x9b0`(谓词)、`+0x9b8`(谓词)、`+0x9c0`。

⇒ **`0x100971be0` 是「按需初始化主机平台版本缓存（主/次/补丁版本号），供 `__isPlatformVersionAtLeast(platform, major, minor, subminor)` 快路径比较」的一次性初始化跳板**：属 clang 编译器运行库（`compiler_rt` 的 availability 支持：dyld 版本信息 + 回落读 `/System/Library/CoreServices/SystemVersion.plist`，后者正是 dlsym 到的 CoreFoundation 三个符号的用途）。它是本镜像 `__text` 的最后 5 条指令，紧贴 `__TEXT,__stubs`（`0x100971bf4`）。

⇒ 对照 323 的结论：**「不是 89 个跳板的目标、更像 `__stub_helper` 类入口」的猜测方向对了一半**——它确实不是 Swift/metadata 机制，而是 C 侧编译器运行库的 `dispatch_once` 包装；调用点只有 `0x10096fa2c` 一处（`r326_dump` 全量确认，全镜像 `971be0` 命中 2 行）。315 §9.3 的「JSON 统一 resolver」「89 个 `b 0x100971be0`」彻底作废（323 已更正在案，本轮补上「它到底是什么」）。

---

---

## 3. 闭合 331 未证实 4：`0x100027dcc` = 存在体（existential）装箱值投影助手（12 条指令，逐条可验）

### 3.1 本体（`rg -N '^100027d..' full.asm`，函数起点 = `0x100027dcc`，隶属 `__text`）

```
100027dcc: ldur x8, [x1, #-0x8]         ; x8 = *(metadata - 8) = 该类型的 VWT 指针（x1 = metadata 入参）
100027dd0: ldr  w8, [x8, #0x50]         ; w8 = VWT.Flags（低 u32，与 §1.3 同一布局）
100027dd4: tbz  w8, #0x11, 0x100027dec  ; bit17 = 0x20000（VWT 的 IsNonInline 位）为 0 ⇒ 值内联，x0 原样返回
100027dd8: ldr  x9, [x0]                ; 值被装箱 ⇒ 存在体首字 = 堆 box 指针
100027ddc: and  x8, x8, #0xff           ; 对齐掩码（VWT.Flags 低 8 位 = AlignmentMask - 1）
100027de0: add  x10, x8, #0x10          ; +(HeapObject 头 16 B)
100027de4: bic  x8, x10, x8             ; 对齐上取整：(alignMask + 16) & ~alignMask
100027de8: add  x0, x9, x8              ; x0 = box + 对齐后偏移（= 值本体地址）
100027dec: ret
```

- 语义：**`x0` 传入「存在体容器地址」，`x1` 传入「元素类型的 metadata」，返回「值本体地址」**——若 VWT 的 bit17（`0x20000`）置位，说明值不内联（堆上 box），取 `*x0` 再跳过 `(alignMask+16)&~alignMask` 字节的 box 头；否则直接返回 `x0`。
- 调用点（补证32 §4 记录的 `0x1001af970..990`）：`mov x0,x20 ; mov x1,x25 ; bl 0x100027dcc` ⇒ `x20` = `Encoder` 存在体容器、`x25` = 其 metadata；返回的地址即 `encode(to:)` 随后要打到存在体见证上的 `self`。
- 前一函数 `0x100027d88` 是惰性 metadata getter（`ldr x0,[0x100b6e2d0] ; cbz → bl 0x100976f64(mangled 0x100979408, ctx 0x100b1e9a0) ; stlr`），再前 `0x100027d08` 是一个 4 字段类型的 completion（`mov w1,#0x100 ; mov w2,#0x4 ; bl swift_initStructMetadata(md, 0x100, 4, sp, md+0x10)`）——三者相邻，属同一编译单元。

⇒ 331 未证实 4「`0x100027dcc` 身份未定名」**闭合**：不是业务 helper，是 **`(ExistentialContainer*, Metadata*) -> void*` 的值投影助手**（Swift 存在体开箱）。

---

## 4. 闭合 331 未证实 5：`x3 = 0x100b26ce8` / `0x100b26c58` = `AnnotationType` / `AnnotationColor` 的 **`Encodable` 见证表**（与调用点实参型别严格一致）

### 4.1 调用点实参（`rg -N '^1001afa[e-f]|^1001afb[0-6]'`）

```
1001afae0: adrp x3, 0x100b26000
1001afae4: add  x3, x3, #0xce8          ; x3 = 0x100b26ce8
1001afae8: sub  x0, x29, #0x46          ; x0 = 值拷贝（1 B，ldrb w8,[x24,x8]; sturb w8,[x29,#-0x46]）
1001afaec: sub  x1, x29, #0x47          ; x1 = 码位（= 5）
1001afaf0: mov  x2, x19                 ; x2 = KeyedEncodingContainer
1001afafc: bl   0x100975d64             ; $ss22KeyedEncodingContainerV6encode_6forKeyyqd___xtKSERd__lF
                                        ;   = KeyedEncodingContainer.encode<A: Encodable>(_ value: A, forKey: Key)
...
1001afb1c: bl   0x1001d2d84             ; AnnotationColor 的 metadata accessor
1001afb24: adrp x3, 0x100b26000 ; add x3, x3, #0xc58   ; x3 = 0x100b26c58   (同一 stub，第 7 个字段)
```
- `stubmap.json`：`0x100975d64 = $ss22KeyedEncodingContainerV6encode_6forKeyyqd___xtKSERd__lF`（**`encode<A>(_:forKey:) where A: Encodable`**）。该泛型实参的见证表就是第 4 个参数 `x3`（Swift 泛型调用约定：`(value, key, container, witnessTable, metadata)`）。

### 4.2 两个实参结构的字节（fixup 用 `r171_fixups.pkl` 解）

```
0x100b26ce8: 01 02 00 00 00 00 00 00 | →0x1009d90e0 | →0x100026a70 | →0x100026300 | →0x100026a70 | →0x100026a70 | →0x100026a70 | →0x100026a70
0x100b26c58: 01 02 00 00 00 00 00 00 | →0x1009d90c4 | →0x100026a70 | →0x100026300 | →0x100026a70 | →0x100026a70 | →0x100026a70 | →0x100026a70
```
- `+0x00` u64 = `0x00000000_00000201`（**不是指针**：fixups 表对它无条目）＝两个 u32 `{0x201, 0}`。
- `+0x08` 起每 8 B 一个指针槽（fixups 全部有 rebase/bind 记录）：
  - `0x100b26cf0` → **`0x1009d90e0`**（`r335_tcd.py`：`flags=0x52` = kind 18 **Enum** + IsGeneric；Name → `'AnnotationType'`；AccessFunction → `0x1001d32ec`；Fields → `0x100aa549c`）。
  - `0x100b26c60` → **`0x1009d90c4`**（同形：Name → `'AnnotationColor'`；AccessFunction → `0x1001d32dc`）。
  - 之后 6 个槽全是 `0x100026a70` / `0x100026300`（两个见证 thunk）。
- `0x100b26ce0`（本结构前 8 B）是 `('rebase', 0x100b26c68)`：即**紧邻的前一个结构内部地址**，说明这两张表是被连续排布的一组「一致性 + 见证表」。

⇒ 331 未证实 5「只确认前面 `bl 0x1001d2d44/0x1001d2d84` 是 metadata accessor，未验证 `x3` 是否即见证表」**闭合**：**是**。依据：① 调用点 3 个实参的语义由 stub 的 mangled 名钉死（`encode<A: Encodable>`）；② `x3` 表内 `+0x08` 就是对应枚举的描述符（`AnnotationType`/`AnnotationColor`），且与同函数里紧前的 accessor 调用同一个类型；③ 两表同形（同一个 0x201 头 + 同一组见证 thunk）。

**待验证（列入 §7）**：`+0x00` 的 `{0x201, 0}` 究竟是 Swift ABI 里哪个头（本镜像无 libswiftCore 源码可比对，只做事实记录）。

---

## 5. 半闭合 315 未证实 2：`w2` 不是「模板描述符的 numFields」，而是 `swift_initStructMetadata` 的第 3 实参 —— 矛盾**仍在**，但矛盾面已缩到一处口径

### 5.1 先把 `stubmap` 钉死

`0x100976cb8 = swift_allocateGenericValueMetadata`、`0x100976fb8 = swift_initStructMetadata`（`stubmap.json` 实测）。⇒ 补证30 §4.2 的两处「尾跳/调用」名字成立。

### 5.2 逐字读 `0x100400cb8`（= 记录里的 B，ReaderCatalogItemRow 那一组的应用侧函数）

```
100400ccc: ldr  x8,[0x100b1c528] ; add x8,x8,#0x40 ; str x8,[sp]        ; fieldTypes[0] = 外部类型 VWT+0x40
100400cdc: ldr  x1,[x0,#0x20] ; ldr x2,[x0,#0x10]                        ; 取 metadata 里的两个字段偏移
100400cf4: mov  w0,#0xff ; bl 0x100976e38                                 ; 0xff 长度的 mangled 名查类型
100400d00: mov  w0,#0x13f ; bl 0x10097556c                                ; → 本地类型 metadata
100400d10: ldur x8,[x0,#-8] ; add x8,x8,#0x40 ; ... stp x8,x9,[sp,#0x8]   ; fieldTypes[1] = 该 VWT+0x40
100400d18: add  x9,x9,#0x488 → 0x10098d488  {size 0xc2/stride 0xc8/0x7fffffff_02030007}  ; fieldTypes[2]
100400d24: ldr  x8,[0x100b1c538] ; add x8,x8,#0x40 ; stp x8,x9,[sp,#0x18] ; fieldTypes[3], fieldTypes[4]
100400d40: add  x8,x8,#0xea0 → 0x10098bea0 ; str x8,[sp,#0x28]            ; fieldTypes[5]
100400d4c: mov  x3,sp ; add x4,x19,#0x30 ; mov x0,x19 ; mov x1,#0 ; mov w2,#6
100400d60: bl   0x100976fb8        ; swift_initStructMetadata(md, flags=0, numFields=6, fieldTypes=sp, offsets=md+0x30)
```
- 栈上恰好 **6 个 TypeLayout 指针**（sp+0/8/0x10/0x18/0x20/0x28），与 `w2=6` **自洽** ⇒ `w2` 就是 `numFields`，不是别的字段（302 §1.5 的读法对）。
- 而 `Fields` → `0x100aa947c` 的 FieldDescriptor（本轮修正解码头，见 §5.3）`NumFields = 8`。**8 ≠ 6，矛盾成立**。
- 追加的硬证据（新）：**记录 C 指的 VWT 的见证读的是 `md+0x10` 的偏移向量**：
  ```
  100400d84: ... 100400da4: ldr x1,[x2,#0x20] ; ldr x2,[x2,#0x10]   ; x2 = metadata ⇒ 字段偏移取自 md+0x10 / md+0x20
  ```
  而 `0x100400cb8` 把偏移向量交给 `md+0x30`。**同一个 16 B 记录里的 B 与 C 不是同一个类型的（偏移向量基址不同），A/B/C 三元组的归属需重新审视**。

### 5.3 修正解码头（可复用的解码规则）

| 结构 | 正确布局（本轮逐字节验证） |
|---|---|
| `TypeContextDescriptor` | `+0x00 u32 flags`（bits0..4 = kind，**16=Class / 17=Struct / 18=Enum**；bit5=IsUnique，**bit6=0x40=IsGeneric**，本轮实测：本文涉及的全部为 `0x51`(Struct+IsGeneric) 或 `0x52`(Enum+IsGeneric)）、`+0x04 rel32 parent`、`+0x08 rel32 Name`、`+0x0c rel32 AccessFunction`、`+0x10 rel32 Fields`（class 再加 `+0x14 rel32 Superclass`） |
| `FieldDescriptor` | **`+0x00 rel32 MangledTypeName`、`+0x04 rel32 Superclass`、`+0x08 u16 Kind、+0x0a u16 FieldRecordSize(=0xc)`、`+0x0c u32 NumFields`、`+0x10` 起记录**（头 0x10 B，记录 12 B/条） |
| `FieldRecord` | `{u32 flags, rel32 type, rel32 name}`；`flags=0x2` 出现在可变的第 6 条记录（`0x100aa94cc`） |

⇒ **更正 补证30 §4.3 的 flags 读法**：`0x51` 不是「Struct/IsUnique/IsGeneric=0」，而是「Struct + **IsGeneric=1**」——这两个描述符确实是**泛型**类型（与 completion / `swift_allocateGenericValueMetadata` / 未定尺寸 VWT 三者一致），「IsGeneric=0 所以 `IsUnique`…」的推断作废。

⇒ 315 未证实 2 的**四条可能**中，「**w2 不是字段数**」被排除；剩下的矛盾（8 vs 6、2 vs 7）仍未定论，见 §7。

---

## 6. 闭合 315 未证实 5：`0x1001ccd34`（`0x1a5c` = 6748 B）全函数逐块归档

### 6.1 总参数

- 起点 `0x1001ccd34`，终点 `0x1001ce790`（r176_fstarts 之后的下一个函数），**1686 条指令 / 428 个基本块**（脚本 `r335_ccd34.py`；全量原始 dump 在 `/tmp/txtr/r261_ccd34.txt`，1687 行）。
- 参数（序言 `0x1001ccd64..0x1001ccd78`）：`x0=格式名(x20)`、`x1=?(x28)`、`x2=?(x23)`、`x3=?(x24)`、**`x8=out 结构指针(x19)`**（`mov x19, x8`；`0x1001cea00..0x1001cea18` 的 `add x8, sp, #0x3f0 ; bl 0x1001ccd34` = 194 B `ReaderSettings`，见 设置应用链专项-补证18 §5）。
- 返回：无（`void`；全部结果写 `x19` 指向的 194 B 结构）。

### 6.2 五个阶段（地址区间 / 语义）

| 阶段 | 区间 | 语义 |
|---|---|---|
| P1 | `0x1001ccd34..0x1001cce1c` | 保存 5 个入参；`mov x25/x22/x26` 装入若干 **Swift 小串（smol）字**（判别半字节 `0xA`=UTF-8，count=12）；`0x1001ccd88 bl 0x1001cc9f4(x3)` 返回 1 字节枚举，`b.le/b.eq/b.ne` 四路选择不同的 (word0,word1) 串对 —— 例：`x22=0xbbe6_8bb8_e48a_b8e4` + `x26=0xac00_0000_a88a_e59a`，拼出 UTF-8 = **「上下滚动」**（12 B，判别 `0xA`/count `0xC`）；另一支 `x22`+`x26=0xac00_b5a1_e9bb`。 |
| P2 | `0x1001cce1c..0x1001ccf30` | 装常量：`x27 = 0xD000000000000013`（Swift 常量串 `count|flags`，长度 19）、`d10 ∈ {21.0, 24.0}`、`d9 ∈ {0.0, 2.0}`、`d12 ∈ {32.0(0x4040…), 30.0}`（全部由 `tst w20,#0x1 ; fcsel` 选择 = 按 `x20` 最低位二选一，**推断：该位 = 「是否夜间/暗色」**）；`x23==0` 直接跳 `0x1001ccf30`；`0x1001cce80 bl 0x10018c2f4`（串比较/哈希类，见 6.4）、`0x1001cce94 bl 0x100029598`（`Dictionary.subscript.getter`）、`0x1001cceb4 bl 0x100029a78`、`0x1001cced4 bl 0x100976dcc swift_dynamicCast`。 |
| P3 | `0x1001ccf30..0x1001ccfb4` | **`objc_msgSend(x23, sel_dictionaryForKey:, "reader.settings.v1")`**（`0x1001ccf34` 取 cstring `0x1009b9a90`；`0x1001ccf5c` 调 `objc_msgSend`；`0x1001ccf94 bl $sSD10FoundationE36_unconditionallyBridgeFromObjectiveCySDyxq_GSo12NSDictionaryCSgFZ` = `Dictionary<String,Any>` 桥接）⇒ 得到 v1 全局档字典。 |
| P4 | `0x1001ccfb4..0x1001ce6c4` | **18 个键逐个读**：每个键 = 「cstring keys → `objc_msgSend(NSUserDefaults?)`/`Dictionary.subscript` → `swift_dynamicCast` → 数值键过 `0x1001b4598`（clamp/缺省，补证27 已闭合）→ 写 `x19+off`」。键序与地址见 §6.3。 |
| P5 | `0x1001ce6c4..0x1001ce790` | 收尾：`0x1001ce6c4..0x1001ce734` 4 次 `objc_msgSend`（`release` 类清理）；`0x1001ce784 ldr x8,[x23,#0x10] ; cbnz → 0x1001cd520` 是**回边**（`x23` 字典还有可用槽 → 回到 P4 头部继续，构成「逐键重试」循环尾）；`0x1001ce78c: b 0x1001ce7a0`（函数外）——按 r176，函数跨界到此为止。 |

### 6.3 本函数物化的全部 `__TEXT.__cstring`（19 条，`adrp+add` 折叠后逐条去重）

| # | cstring vaddr | 串 | 首个物化点 |
|---|---|---|---|
| 1 | `0x1009b9a90` | `reader.settings.v1` | `0x1001ccf34` |
| 2 | `0x1009b9ad0` | `paragraphSpacing` | `0x1001cd0a4` |
| 3 | `0x1009b9af0` | `characterSpacing` | `0x1001cd0d8` |
| 4 | `0x1009b9b10` | `reader.firstLineIndentCharacters` | `0x1001cd14c` |
| 5 | `0x1009b9b40` | `firstLineIndentCharacters` | `0x1001cd274` |
| 6 | `0x1009b9b60` | `showReadingStatusBar` | `0x1001cd5b4` |
| 7 | `0x1009b9b80` | `reader.showReadingStatusBar` | `0x1001cd62c` |
| 8 | `0x1009b9ba0` | `showReadingProgress` | `0x1001cd6f4` |
| 9 | `0x1009b9bc0` | `reader.showReadingProgress` | `0x1001cd770` |
| 10 | `0x1009b9be0` | `reader.lightBackgroundHex` | `0x1001cd930` |
| 11 | `0x1009b9c00` | `nightBackgroundHex` | `0x1001cdab4` |
| 12 | `0x1009b9c20` | `reader.nightBackgroundHex` | `0x1001cdb0c` |
| 13 | `0x1009b9c40` | `backgroundAppearanceVersion` | `0x1001cdc88` |
| 14 | `0x1009b9c60` | `dayBackgroundDesign` | `0x1001cddc0` |
| 15 | `0x1009b9c80` | `nightBackgroundDesign` | `0x1001cdeb0` |
| 16 | `0x1009b9ca0` | `reader.dayTextHex` | `0x1001cdff4` |
| 17 | `0x1009b9cc0` | `reader.nightTextHex` | `0x1001ce1d0` |
| 18 | `0x1009b9ce0` | `dayTextMatchesBackground` | `0x1001ce33c` |
| 19 | `0x1009b9d00` | `nightTextMatchesBackground` | `0x1001ce3e4` |

- 另：每条键读取块里都出现一次 `MEM 0x1009b8fe0`（`sub x8, x8, #0x20`）——那是 **Swift 常量串对象头**（`adrp x8,0x1009b8000; add x8,x8,#0xa90` 得 `0x1009b9a90`），`cstr()` 读出的「『… %d 个文件，请重新选择。』」是 page 内相邻串的残留，**不是**本函数用的串（设置应用链专项-补证18 已记同一陷阱）。
- 旧/新键成对：`reader.*` 系（4/7/9/10/12/16/17 = v1 旧全局键）与同名无前缀新键（2/3/5/6/8/11/14/15/18/19 = `reader.settings.byFormat.v1` 现行键，补证27 §写链）；`backgroundAppearanceVersion`(13) 为新旧切换开关（`cmp x21,#1`，补证27）。

### 6.4 本函数调用的非 stub 本地函数（按块表统计，出现次数）

| 目标 | 次数 | 语义（依据） |
|---|---|---|
| `0x10018c2f4` | 17 | 串比较/哈希类（每次入参为「cstring 常量对 + 常数」；推断：`String.==` 或 `Dictionary` 键哈希） |
| `0x100029598` | 17 | `Dictionary.subscript.getter`（入参 `x0 = 存储 + 索引<<5 = 32 B/槽`，`x1 = sp+0x370` 输出 `Any?`） |
| `0x100029a38` | 12 | `Any?` 容器释放（补证30 §5.3 已闭合为 `VWT[1] destroy(dest, Any?.self)`） |
| `0x100029a78` | 8 | 取类型元数据（入参 `x0=0, x1=0x100b6d5d0, x2=0x100b65f60`） |
| `0x1001b4598` | 4 | 数值键「缺键/NaN → 默认值，越界 → clamp」助手（补证27） |
| `0x1001a442c` | 1 | 在 `0x1001cd400`（51 条的大块）里调用 |
| `0x1000299e0` / `0x100029b14` | 各 1–2 | `Any` 容器相关助手 |
| `0x1001cc87c` / `0x1001ccb88` | 各 1 | 同单元内的串/数值小助手 |
| `0x1001cc9f4` | 1 | 序言里对 `x3` 取 1 字节枚举（决定 P1 的 4 路串选择） |

### 6.5 全 428 块逐块归档（压缩：有外部常量/调用的块逐条列出；无任何外部粘连的块合并成一行「—」）

（下表即全 428 块；「—」行 = 连续若干个「无外部常量、无调用」的块合并。原点表 = `/tmp/txtr/r335_ccd34_table2.md`，同目录另存 `补证33-块表.md`。）

| 块 | 起始 | 条 | 注解 |
|---|---|---|---|
| B000 | 1001ccd34 | 22 | ->1001cc9f4 |
| — | 1001ccd8c | 12/53 | — |
| B013 | 1001cce60 | 2 | →swift_bridgeObjectRetain |
| B014 | 1001cce68 | 7 | ->10018c2f4 |
| — | 1001cce84 | 1/1 | — |
| B016 | 1001cce88 | 4 | ->100029598 |
| B017 | 1001cce98 | 2 | →swift_bridgeObjectRelease |
| B018 | 1001ccea0 | 6 | MEM 100b6d5d0 __DATA.__data ; MEM 100b65f60 __DATA.__objc_classrefs ; ->100029a78 |
| B019 | 1001cceb8 | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cced8 | 1/1 | — |
| B021 | 1001ccedc | 5 | →objc_msgSend |
| B022 | 1001ccef0 | 3 | →objc_release_x20 |
| — | 1001ccefc | 3/13 | — |
| B026 | 1001ccf30 | 6 | MEM 1009b9a90 __TEXT.__cstring ; cstr='reader.settings.v1' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →$sSS10FoundationE19_bridgeToObjec… |
| B027 | 1001ccf48 | 6 | →objc_msgSend |
| B028 | 1001ccf60 | 2 | →objc_retainAutoreleasedReturnValue |
| B029 | 1001ccf68 | 2 | →objc_release_x21 |
| — | 1001ccf70 | 1/1 | — |
| B031 | 1001ccf74 | 9 | MEM 100b1d008 __DATA_CONST.__got ; →$sSD10FoundationE36_unconditional… |
| B032 | 1001ccf98 | 2 | →objc_release_x20 |
| — | 1001ccfa0 | 2/3 | — |
| B035 | 1001ccfac | 2 | →swift_bridgeObjectRelease |
| — | 1001ccfb4 | 1/2 | — |
| B037 | 1001ccfbc | 2 | →swift_bridgeObjectRetain |
| B038 | 1001ccfc4 | 9 | ->10018c2f4 |
| — | 1001ccfe8 | 1/1 | — |
| B040 | 1001ccfec | 4 | ->100029598 |
| B041 | 1001ccffc | 2 | →swift_bridgeObjectRelease |
| B042 | 1001cd004 | 6 | MEM 100b6d5d0 __DATA.__data ; MEM 100b65f60 __DATA.__objc_classrefs ; ->100029a78 |
| B043 | 1001cd01c | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd03c | 1/1 | — |
| B045 | 1001cd040 | 5 | →objc_msgSend |
| B046 | 1001cd054 | 3 | →objc_release_x20 |
| — | 1001cd060 | 3/13 | — |
| B050 | 1001cd094 | 2 | →swift_bridgeObjectRelease |
| — | 1001cd09c | 1/1 | — |
| B052 | 1001cd0a0 | 12 | MEM 1009b9ad0 __TEXT.__cstring ; cstr='paragraphSpacing' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; ->1001b4598 |
| B053 | 1001cd0d0 | 11 | MEM 1009b9af0 __TEXT.__cstring ; cstr='characterSpacing' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; ->1001b4598 |
| B054 | 1001cd0fc | 3 | ->1001ccb88 |
| B055 | 1001cd108 | 15 | ->1001b4598 |
| B056 | 1001cd144 | 7 | MEM 1009b9b10 __TEXT.__cstring ; cstr='reader.firstLineIndentCharacters' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →$sSS10FoundationE19_bridgeToObjec… |
| B057 | 1001cd160 | 6 | →objc_msgSend |
| B058 | 1001cd178 | 2 | →objc_retainAutoreleasedReturnValue |
| B059 | 1001cd180 | 2 | →objc_release_x21 |
| — | 1001cd188 | 1/1 | — |
| B061 | 1001cd18c | 3 | →$ss018_bridgeAnyObjectToB0yypyXlS… |
| B062 | 1001cd198 | 2 | →swift_unknownObjectRelease |
| — | 1001cd1a0 | 3/7 | — |
| B066 | 1001cd1bc | 6 | MEM 100b6d5d0 __DATA.__data ; MEM 100b65f60 __DATA.__objc_classrefs ; ->100029a78 |
| B067 | 1001cd1d4 | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd1f4 | 1/1 | — |
| B069 | 1001cd1f8 | 5 | →objc_msgSend |
| B070 | 1001cd20c | 2 | →objc_release_x20 |
| — | 1001cd214 | 1/1 | — |
| B072 | 1001cd218 | 6 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001cd230 | 4/14 | — |
| B077 | 1001cd268 | 11 | MEM 1009b9b40 __TEXT.__cstring ; cstr='firstLineIndentCharacters' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; ->1001b4598 |
| — | 1001cd294 | 1/3 | — |
| B079 | 1001cd2a0 | 2 | →swift_bridgeObjectRetain |
| B080 | 1001cd2a8 | 7 | ->10018c2f4 |
| — | 1001cd2c4 | 1/1 | — |
| B082 | 1001cd2c8 | 4 | ->100029598 |
| B083 | 1001cd2d8 | 2 | →swift_bridgeObjectRelease |
| B084 | 1001cd2e0 | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd304 | 1/1 | — |
| B086 | 1001cd308 | 4 | →swift_bridgeObjectRetain |
| B087 | 1001cd318 | 4 | ->1001cc87c |
| — | 1001cd328 | 1/3 | — |
| B089 | 1001cd334 | 6 | →swift_bridgeObjectRelease |
| — | 1001cd34c | 1/1 | — |
| B091 | 1001cd350 | 2 | →swift_bridgeObjectRelease |
| — | 1001cd358 | 3/9 | — |
| B095 | 1001cd37c | 2 | →swift_bridgeObjectRetain |
| B096 | 1001cd384 | 7 | ->10018c2f4 |
| — | 1001cd3a0 | 1/1 | — |
| B098 | 1001cd3a4 | 4 | ->100029598 |
| B099 | 1001cd3b4 | 2 | →swift_bridgeObjectRelease |
| B100 | 1001cd3bc | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd3e0 | 1/1 | — |
| B102 | 1001cd3e4 | 7 | →swift_bridgeObjectRelease |
| B103 | 1001cd400 | 51 | ->1001a442c |
| B104 | 1001cd4cc | 3 | ->1000299e0 |
| — | 1001cd4d8 | 4/13 | — |
| B109 | 1001cd50c | 2 | →swift_bridgeObjectRelease |
| — | 1001cd514 | 1/3 | — |
| B111 | 1001cd520 | 2 | →swift_bridgeObjectRetain |
| B112 | 1001cd528 | 9 | ->10018c2f4 |
| — | 1001cd54c | 1/1 | — |
| B114 | 1001cd550 | 4 | ->100029598 |
| B115 | 1001cd560 | 2 | →swift_bridgeObjectRelease |
| B116 | 1001cd568 | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd58c | 2/3 | — |
| B119 | 1001cd598 | 2 | →swift_bridgeObjectRelease |
| — | 1001cd5a0 | 2/4 | — |
| B122 | 1001cd5b0 | 5 | MEM 1009b9b60 __TEXT.__cstring ; cstr='showReadingStatusBar' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →swift_bridgeObjectRetain |
| B123 | 1001cd5c4 | 4 | ->10018c2f4 |
| — | 1001cd5d4 | 1/1 | — |
| B125 | 1001cd5d8 | 4 | ->100029598 |
| B126 | 1001cd5e8 | 2 | →swift_bridgeObjectRelease |
| B127 | 1001cd5f0 | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd614 | 2/3 | — |
| B130 | 1001cd620 | 2 | →swift_bridgeObjectRelease |
| B131 | 1001cd628 | 6 | MEM 1009b9b80 __TEXT.__cstring ; cstr='reader.showReadingStatusBar' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →$sSS10FoundationE19_bridgeToObjec… |
| B132 | 1001cd640 | 5 | →objc_msgSend |
| B133 | 1001cd654 | 2 | →objc_retainAutoreleasedReturnValue |
| B134 | 1001cd65c | 2 | →objc_release_x21 |
| — | 1001cd664 | 1/1 | — |
| B136 | 1001cd668 | 3 | →$ss018_bridgeAnyObjectToB0yypyXlS… |
| B137 | 1001cd674 | 2 | →swift_unknownObjectRelease |
| — | 1001cd67c | 3/7 | — |
| B141 | 1001cd698 | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd6bc | 2/3 | — |
| B144 | 1001cd6c8 | 6 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001cd6e0 | 2/4 | — |
| B147 | 1001cd6f0 | 5 | MEM 1009b9ba0 __TEXT.__cstring ; cstr='showReadingProgress' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →swift_bridgeObjectRetain |
| B148 | 1001cd704 | 5 | ->10018c2f4 |
| — | 1001cd718 | 1/1 | — |
| B150 | 1001cd71c | 4 | ->100029598 |
| B151 | 1001cd72c | 2 | →swift_bridgeObjectRelease |
| B152 | 1001cd734 | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd758 | 2/3 | — |
| B155 | 1001cd764 | 2 | →swift_bridgeObjectRelease |
| B156 | 1001cd76c | 6 | MEM 1009b9bc0 __TEXT.__cstring ; cstr='reader.showReadingProgress' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →$sSS10FoundationE19_bridgeToObjec… |
| B157 | 1001cd784 | 5 | →objc_msgSend |
| B158 | 1001cd798 | 2 | →objc_retainAutoreleasedReturnValue |
| B159 | 1001cd7a0 | 2 | →objc_release_x21 |
| — | 1001cd7a8 | 1/1 | — |
| B161 | 1001cd7ac | 3 | →$ss018_bridgeAnyObjectToB0yypyXlS… |
| B162 | 1001cd7b8 | 2 | →swift_unknownObjectRelease |
| — | 1001cd7c0 | 3/7 | — |
| B166 | 1001cd7dc | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd800 | 2/3 | — |
| B169 | 1001cd80c | 6 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001cd824 | 2/4 | — |
| B172 | 1001cd834 | 2 | →swift_bridgeObjectRetain |
| B173 | 1001cd83c | 8 | ->10018c2f4 |
| — | 1001cd85c | 1/1 | — |
| B175 | 1001cd860 | 4 | ->100029598 |
| B176 | 1001cd870 | 2 | →swift_bridgeObjectRelease |
| B177 | 1001cd878 | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd89c | 3/6 | — |
| B181 | 1001cd8b4 | 2 | →swift_bridgeObjectRelease |
| — | 1001cd8bc | 1/3 | — |
| B183 | 1001cd8c8 | 2 | →swift_bridgeObjectRetain |
| B184 | 1001cd8d0 | 10 | ->10018c2f4 |
| — | 1001cd8f8 | 1/1 | — |
| B186 | 1001cd8fc | 4 | ->100029598 |
| B187 | 1001cd90c | 2 | →swift_bridgeObjectRelease |
| B188 | 1001cd914 | 3 | ->100029b14 |
| — | 1001cd920 | 1/1 | — |
| B190 | 1001cd924 | 2 | →swift_bridgeObjectRelease |
| B191 | 1001cd92c | 8 | MEM 1009b9be0 __TEXT.__cstring ; cstr='reader.lightBackgroundHex' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →$sSS10FoundationE19_bridgeToObjec… |
| B192 | 1001cd94c | 5 | →objc_msgSend |
| B193 | 1001cd960 | 2 | →objc_retainAutoreleasedReturnValue |
| B194 | 1001cd968 | 2 | →objc_release_x21 |
| — | 1001cd970 | 1/1 | — |
| B196 | 1001cd974 | 3 | →$ss018_bridgeAnyObjectToB0yypyXlS… |
| B197 | 1001cd980 | 2 | →swift_unknownObjectRelease |
| — | 1001cd988 | 3/7 | — |
| B201 | 1001cd9a4 | 6 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001cd9bc | 1/2 | — |
| B203 | 1001cd9c4 | 6 | MEM 100b6d5d0 __DATA.__data ; MEM 100b65f60 __DATA.__objc_classrefs ; ->100029a78 |
| B204 | 1001cd9dc | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cd9fc | 1/1 | — |
| B206 | 1001cda00 | 5 | →objc_msgSend |
| — | 1001cda14 | 1/5 | — |
| B208 | 1001cda28 | 3 | →objc_msgSend |
| — | 1001cda34 | 3/10 | — |
| B212 | 1001cda5c | 1 | →objc_release_x20 |
| — | 1001cda60 | 2/3 | — |
| B215 | 1001cda6c | 9 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001cda90 | 3/8 | — |
| B219 | 1001cdab0 | 5 | MEM 1009b9c00 __TEXT.__cstring ; cstr='nightBackgroundHex' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →swift_bridgeObjectRetain |
| B220 | 1001cdac4 | 4 | ->10018c2f4 |
| — | 1001cdad4 | 1/1 | — |
| B222 | 1001cdad8 | 4 | ->100029598 |
| B223 | 1001cdae8 | 2 | →swift_bridgeObjectRelease |
| B224 | 1001cdaf0 | 3 | ->100029b14 |
| — | 1001cdafc | 1/1 | — |
| B226 | 1001cdb00 | 2 | →swift_bridgeObjectRelease |
| B227 | 1001cdb08 | 8 | MEM 1009b9c20 __TEXT.__cstring ; cstr='reader.nightBackgroundHex' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →$sSS10FoundationE19_bridgeToObjec… |
| B228 | 1001cdb28 | 5 | →objc_msgSend |
| B229 | 1001cdb3c | 2 | →objc_retainAutoreleasedReturnValue |
| B230 | 1001cdb44 | 2 | →objc_release_x21 |
| — | 1001cdb4c | 1/1 | — |
| B232 | 1001cdb50 | 3 | →$ss018_bridgeAnyObjectToB0yypyXlS… |
| B233 | 1001cdb5c | 2 | →swift_unknownObjectRelease |
| — | 1001cdb64 | 3/7 | — |
| B237 | 1001cdb80 | 6 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001cdb98 | 1/2 | — |
| B239 | 1001cdba0 | 6 | MEM 100b6d5d0 __DATA.__data ; MEM 100b65f60 __DATA.__objc_classrefs ; ->100029a78 |
| B240 | 1001cdbb8 | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cdbd8 | 1/1 | — |
| B242 | 1001cdbdc | 5 | →objc_msgSend |
| — | 1001cdbf0 | 1/5 | — |
| B244 | 1001cdc04 | 3 | →objc_msgSend |
| — | 1001cdc10 | 3/6 | — |
| B248 | 1001cdc28 | 1 | →objc_release_x20 |
| — | 1001cdc2c | 2/3 | — |
| B251 | 1001cdc38 | 10 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001cdc60 | 3/9 | — |
| B255 | 1001cdc84 | 5 | MEM 1009b9c40 __TEXT.__cstring ; cstr='backgroundAppearanceVersion' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →swift_bridgeObjectRetain |
| B256 | 1001cdc98 | 4 | MEM 100b64008 __DATA.__objc_const ; ->10018c2f4 |
| — | 1001cdca8 | 1/1 | — |
| B258 | 1001cdcac | 4 | ->100029598 |
| B259 | 1001cdcbc | 2 | →swift_bridgeObjectRelease |
| B260 | 1001cdcc4 | 6 | MEM 100b6d5d0 __DATA.__data ; MEM 100b65f60 __DATA.__objc_classrefs ; ->100029a78 |
| B261 | 1001cdcdc | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cdcfc | 1/1 | — |
| B263 | 1001cdd00 | 5 | →objc_msgSend |
| B264 | 1001cdd14 | 2 | →objc_release_x20 |
| — | 1001cdd1c | 2/3 | — |
| B267 | 1001cdd28 | 2 | →swift_bridgeObjectRelease |
| B268 | 1001cdd30 | 5 | MEM 100b73958 __DATA.__data ; MEM 100981198 __TEXT.__const ; ->1000260c8 |
| B269 | 1001cdd44 | 3 | MEM 100b6b830 __DATA.__data ; →swift_initStaticObject |
| B270 | 1001cdd50 | 1 | ->1001a0098 |
| — | 1001cdd54 | 1/3 | — |
| B272 | 1001cdd60 | 2 | ->10018c4b0 |
| — | 1001cdd68 | 1/1 | — |
| B274 | 1001cdd6c | 5 | →swift_bridgeObjectRelease |
| — | 1001cdd80 | 5/15 | — |
| B280 | 1001cddbc | 5 | MEM 1009b9c60 __TEXT.__cstring ; cstr='dayBackgroundDesign' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →swift_bridgeObjectRetain |
| B281 | 1001cddd0 | 5 | ->10018c2f4 |
| — | 1001cdde4 | 1/1 | — |
| B283 | 1001cdde8 | 4 | ->100029598 |
| B284 | 1001cddf8 | 2 | →swift_bridgeObjectRelease |
| B285 | 1001cde00 | 5 | MEM 100b6e4a8 __DATA.__data ; MEM 10097b680 __TEXT.__const ; ->1000260c8 |
| B286 | 1001cde14 | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cde34 | 1/4 | — |
| B288 | 1001cde44 | 2 | →swift_bridgeObjectRelease |
| — | 1001cde4c | 1/1 | — |
| B290 | 1001cde50 | 3 | ->1001f20f8 |
| B291 | 1001cde5c | 2 | →swift_bridgeObjectRelease |
| — | 1001cde64 | 1/18 | — |
| B293 | 1001cdeac | 5 | MEM 1009b9c80 __TEXT.__cstring ; cstr='nightBackgroundDesign' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →swift_bridgeObjectRetain |
| B294 | 1001cdec0 | 4 | MEM 100b64002 __DATA.__objc_const ; ->10018c2f4 |
| — | 1001cded0 | 1/3 | — |
| B296 | 1001cdedc | 4 | ->100029598 |
| B297 | 1001cdeec | 2 | →swift_bridgeObjectRelease |
| B298 | 1001cdef4 | 5 | MEM 100b6e4a8 __DATA.__data ; MEM 10097b680 __TEXT.__const ; ->1000260c8 |
| B299 | 1001cdf08 | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001cdf28 | 2/7 | — |
| B302 | 1001cdf44 | 2 | →swift_bridgeObjectRelease |
| — | 1001cdf4c | 1/1 | — |
| B304 | 1001cdf50 | 2 | ->1001f20f8 |
| B305 | 1001cdf58 | 2 | →swift_bridgeObjectRelease |
| — | 1001cdf60 | 1/13 | — |
| B307 | 1001cdf94 | 2 | →swift_bridgeObjectRetain |
| B308 | 1001cdf9c | 8 | ->10018c2f4 |
| — | 1001cdfbc | 1/1 | — |
| B310 | 1001cdfc0 | 4 | ->100029598 |
| B311 | 1001cdfd0 | 2 | →swift_bridgeObjectRelease |
| B312 | 1001cdfd8 | 3 | ->100029b14 |
| — | 1001cdfe4 | 1/1 | — |
| B314 | 1001cdfe8 | 2 | →swift_bridgeObjectRelease |
| B315 | 1001cdff0 | 8 | MEM 1009b9ca0 __TEXT.__cstring ; cstr='reader.dayTextHex' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; MEM 100b63ffe __DATA.__objc_const ; →$sSS10FoundationE19_bridgeToObjec… |
| B316 | 1001ce010 | 6 | →objc_msgSend |
| B317 | 1001ce028 | 2 | →objc_retainAutoreleasedReturnValue |
| B318 | 1001ce030 | 2 | →objc_release_x21 |
| — | 1001ce038 | 1/1 | — |
| B320 | 1001ce03c | 3 | →$ss018_bridgeAnyObjectToB0yypyXlS… |
| B321 | 1001ce048 | 2 | →swift_unknownObjectRelease |
| — | 1001ce050 | 3/7 | — |
| B325 | 1001ce06c | 6 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001ce084 | 1/2 | — |
| B327 | 1001ce08c | 6 | MEM 100b6d5d0 __DATA.__data ; MEM 100b65f60 __DATA.__objc_classrefs ; ->100029a78 |
| B328 | 1001ce0a4 | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001ce0c4 | 1/1 | — |
| B330 | 1001ce0c8 | 5 | →objc_msgSend |
| — | 1001ce0dc | 1/5 | — |
| B332 | 1001ce0f0 | 3 | →objc_msgSend |
| — | 1001ce0fc | 3/9 | — |
| B336 | 1001ce120 | 1 | →objc_release_x20 |
| — | 1001ce124 | 2/3 | — |
| B339 | 1001ce130 | 8 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001ce150 | 3/7 | — |
| B343 | 1001ce16c | 2 | →swift_bridgeObjectRetain |
| B344 | 1001ce174 | 9 | ->10018c2f4 |
| — | 1001ce198 | 1/1 | — |
| B346 | 1001ce19c | 4 | ->100029598 |
| B347 | 1001ce1ac | 2 | →swift_bridgeObjectRelease |
| B348 | 1001ce1b4 | 3 | ->100029b14 |
| — | 1001ce1c0 | 1/1 | — |
| B350 | 1001ce1c4 | 2 | →swift_bridgeObjectRelease |
| B351 | 1001ce1cc | 9 | MEM 1009b9cc0 __TEXT.__cstring ; cstr='reader.nightTextHex' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →$sSS10FoundationE19_bridgeToObjec… |
| B352 | 1001ce1f0 | 6 | →objc_msgSend |
| B353 | 1001ce208 | 2 | →objc_retainAutoreleasedReturnValue |
| B354 | 1001ce210 | 2 | →objc_release_x21 |
| — | 1001ce218 | 1/1 | — |
| B356 | 1001ce21c | 3 | →$ss018_bridgeAnyObjectToB0yypyXlS… |
| B357 | 1001ce228 | 2 | →swift_unknownObjectRelease |
| — | 1001ce230 | 3/7 | — |
| B361 | 1001ce24c | 6 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001ce264 | 1/2 | — |
| B363 | 1001ce26c | 6 | MEM 100b6d5d0 __DATA.__data ; MEM 100b65f60 __DATA.__objc_classrefs ; ->100029a78 |
| B364 | 1001ce284 | 8 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001ce2a4 | 1/1 | — |
| B366 | 1001ce2a8 | 5 | →objc_msgSend |
| — | 1001ce2bc | 1/5 | — |
| B368 | 1001ce2d0 | 3 | →objc_msgSend |
| — | 1001ce2dc | 3/9 | — |
| B372 | 1001ce300 | 1 | →objc_release_x20 |
| — | 1001ce304 | 2/3 | — |
| B375 | 1001ce310 | 8 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001ce330 | 1/2 | — |
| B377 | 1001ce338 | 5 | MEM 1009b9ce0 __TEXT.__cstring ; cstr='dayTextMatchesBackground' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →swift_bridgeObjectRetain |
| B378 | 1001ce34c | 4 | MEM 100b64005 __DATA.__objc_const ; ->10018c2f4 |
| — | 1001ce35c | 1/2 | — |
| B380 | 1001ce364 | 4 | ->100029598 |
| B381 | 1001ce374 | 2 | →swift_bridgeObjectRelease |
| B382 | 1001ce37c | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001ce3a0 | 5/11 | — |
| B388 | 1001ce3cc | 2 | →swift_bridgeObjectRelease |
| — | 1001ce3d4 | 1/3 | — |
| B390 | 1001ce3e0 | 5 | MEM 1009b9d00 __TEXT.__cstring ; cstr='nightTextMatchesBackground' ; MEM 1009b8fe0 __TEXT.__cstring ; cstr='�� %d 个文件，请重新选择。' ; →swift_bridgeObjectRetain |
| B391 | 1001ce3f4 | 4 | MEM 100b64007 __DATA.__objc_const ; ->10018c2f4 |
| — | 1001ce404 | 1/1 | — |
| B393 | 1001ce408 | 4 | ->100029598 |
| B394 | 1001ce418 | 1 | →objc_release_x28 |
| B395 | 1001ce41c | 3 | →swift_bridgeObjectRelease_n |
| — | 1001ce428 | 1/1 | — |
| B397 | 1001ce42c | 2 | →swift_bridgeObjectRelease |
| B398 | 1001ce434 | 4 | →swift_bridgeObjectRelease |
| B399 | 1001ce444 | 1 | →objc_release_x28 |
| — | 1001ce448 | 1/3 | — |
| B401 | 1001ce454 | 9 | MEM 100b1d008 __DATA_CONST.__got ; →swift_dynamicCast |
| — | 1001ce478 | 2/3 | — |
| B404 | 1001ce484 | 6 | MEM 100b6d590 __DATA.__data ; MEM 10097e690 __TEXT.__const ; ->100029a38 |
| — | 1001ce49c | 1/1 | — |
| B406 | 1001ce4a0 | 93 | ->10009a5cc |
| B407 | 1001ce614 | 2 | ->10009c7b8 |
| B408 | 1001ce61c | 28 | ->10019fd44 |
| — | 1001ce690 | 4/13 | — |
| B413 | 1001ce6c4 | 4 | →objc_msgSend |
| — | 1001ce6d4 | 3/8 | — |
| B417 | 1001ce6f4 | 4 | →objc_msgSend |
| — | 1001ce704 | 1/2 | — |
| B419 | 1001ce70c | 4 | →objc_msgSend |
| — | 1001ce71c | 1/2 | — |
| B421 | 1001ce724 | 4 | →objc_msgSend |
| — | 1001ce734 | 6/23 | — |

---

## 7. 未证实（本轮）

1. **315 未证实 2 的数值矛盾仍未解**：`ReaderCatalogItemRow`（`0x1009db9c8`，FieldDescriptor `0x100aa947c` `NumFields=8`）的配对函数 `0x100400cb8` 以 `swift_initStructMetadata(md, 0, 6, 6×TypeLayout, md+0x30)` 只认 6 个字段；`SavedMarksEmptyState`（`0x1009da8cc`，`NumFields=2`）配对站点 `0x1002f8ed8` 记录到 `w2=7`。本轮新增的硬约束：**同一记录里 C（VWT）的见证按 `md+0x10` 取偏移向量，而 B 写 `md+0x30`**（§5.2）⇒ 三者不可能是同一类型的 ACPI 配对。下一步建议：把 9 条记录的 A/B/C 与 9 个描述符（AccessFunction 反查）做**全表二分匹配**，并对 `0x100400cb8` 的 6 个 TypeLayout 逐个解出类型名（本轮的 `0x10098d488` 是 size 0xc2/stride 0xc8 的 194 B 类型 = 与 `ReaderSettings` 同尺寸，不能直接断名）。
2. **16 B 记录（`{rel32 A, rel32 B, u32 0x40000000, rel32 C}`）自身是什么 ABI 结构**：本轮把 C 解成 VWT、B 解成 `swift_initStructMetadata` 调用者、A 解成「accessor 内部的 `mov w3,#imm` 处」——但**没有任何 Swift ABI 结构能同时容纳「指向函数中段」的 A**。全镜像 `adrp+add` 对 9 张 C 表与 9 条记录**均 0 命中**（`r315_xref.py` 实测），fixups 表里也**没有任何 rebase 指向记录** ⇒ 它只能由 libswiftCore 通过描述符尾部数据到达。该记录在 `__TEXT.__const`（`0x100979200` 起），紧邻都是 VWT 尾/类型串，属 ld64 合并段的字形。**待验证**（需要同版本 libswiftCore 的 `Metadata.h`）。
3. **`0x40000000` 这个 u32**：9 条记录恒为 `0x40000000`（补证30 §4.1 全 9 条实测），本轮无新数据。不猜。
4. **`0x100b26ce8` / `0x100b26c58` 的 `+0x00 = {0x201, 0}` 头**：已确认是「见证表 + 描述符」结构（§4），但 `0x201` 对应 Swift ABI 哪个标志位未定（本镜像无 libswiftCore；`0x201` 也可能是两个 u16）。
5. **`0x10018c2f4` / `0x100029a78` / `0x1000299e0` / `0x100029b14` / `0x1001cc87c` / `0x1001ccb88` / `0x1001cc9f4` / `0x1001a442c` 的精确符号名**：本轮只由调用点形状给出语义标注（§6.4），未逐个进函数体（`r326_dump.py` 单次约 110 s，8 连发超出单条命令预算）。
6. **P1 的「上下滚动」串与 `tst w20,#0x1` 选择位的落点**：字符串字（12 B UTF-8）已decoded，`d10/d9/d12` 三组 `fcsel` 的默认值已读出，但它们最终写入 `x19` 的哪个偏移未逐条追（§6.2 P1/P4 的写点未做偏移级标注）。
7. **纯 dyld 不可证项（保留）**：`+0x08` 恒 0 的一致性描述符字、VWT Flags 高位（`0x02000000`）含义、`ConformanceFlags 0x30000` 位含义——这三项都要 libswiftCore 版本对照，本轮跳过并如实标注。

---

## 8. 更正

| # | 原表述（位置） | 更正（附证据） |
|---|---|---|
| 1 | 315 §4.4 / 补证30 §4.4：「C 表形态是 8 B 一对 `{rel32 到函数, 0x00100000}`，每对像方法/见证表」 | **不是 `{rel32, 标志}` 对**：是 8 个 8 B 指针槽，高 32 位是 dyld chained-fixup 控制字（`next`/`bind`）。`r171_fixups.pkl` 对 8 槽逐条给出 rebase 目标（§1.2），链条 `next` 步长还自动跳过中间 4 个非指针字。 |
| 2 | 315 §6 未证实 4：「C 表语义未知（方法表 / 见证表 / 关联类型表？）」 | **是 Swift `ValueWitnessTable`**：8 见证 + `Size`(+0x40) + `Stride`(+0x48) + `Flags`(+0x50) + `ExtraInhabitants`(+0x54)；本文 3 张为**未定尺寸**（Size=Stride=0、Flags=`0x00400000`），同址 `0x100b302d0` 那张为完整 VWT（0x38/0x38/`0x00030007`）作对照（§1.3）。 |
| 3 | 补证30 §4.3：「flags `0x51`（Struct / IsUnique / **IsGeneric=0** / mi=0 / numFields 8）」 | flags `0x51` = kind 17(Struct) + **IsGeneric=1**(bit6=0x40)；`NumFields` **不在** flags 里，而在 FieldDescriptor `+0x0c`。`NumFields=8` 这个数字对（`ReaderCatalogItemRow`），但来源被改判（§5.3）。 |
| 4 | 补证30 §4.2 注「`0x100976cb8`=swift_allocateGenericValueMetadata」为推测 | 已闭合为事实：`stubmap.json` 直接给出 `0x100976cb8 = swift_allocateGenericValueMetadata`、`0x100976fb8 = swift_initStructMetadata`、`0x100975d64 = $ss22KeyedEncodingContainerV6encode_6forKeyyqd___xtKSelf...`（§4.1/§5.1）。 |
| 5 | 323 §7 未证实 7：「`0x100971be0`…更像 `__stub_helper` 类入口，未定论」 | 定为**编译器运行库 availability 版本探测的 `dispatch_once_f` 跳板**：`dispatch_once_f(&0x100bd89b0, NULL, 0x10096f8c0)`；主体 `0x10096f8c8` 用 `_availability_version_check` + `dlsym` CoreFoundation 三符号（§2）。 |
| 6 | 331 §7 未证实 4：「`0x100027dcc` 只能确定在 `encode(to:)` 开头把存在体投影出某物」 | **闭合**：`(x0=存在体容器, x1=metadata) -> 值本体地址`，按 VWT Flags bit17(`0x20000`) 判内联/装箱（§3）。 |
| 7 | 331 §7 未证实 5：「未验证 `x3=0x100b26ce8/0x100b26c58` 是否即 `Encodable` 见证表」 | **闭合为是**：stub 名 = `KeyedEncodingContainer.encode<A: Encodable>(_:forKey:)`；两表的 `+0x08` 分别就是 `AnnotationType`(`0x1009d90e0`)/`AnnotationColor`(`0x1009d90c4`) 的上下文描述符（§4.2）。 |

---

## 9. 脚本清单（`/tmp/txtr/`，前缀 `r335_`）

| 脚本 | 用途 |
|---|---|
| `r335_sect.py` | vaddr → 节名（`sections.json` 二分） |
| `r335_vwt.py` | 解 `DYLD_CHAINED_PTR_64_OFFSET` 的 rebase/bind，打印 VWT 8 槽 + Size/Stride/Flags，并核对 `r171_fixups.pkl` 与 `r176_fstarts.json` |
| `r335_tcd.py` | Swift `TypeContextDescriptor` + `FieldDescriptor` 解码（含本轮的 0x10 B 字段头修正） |
| `r335_ccd34.py` | `0x1001ccd34` 逐块归档器（块边界、adrp+add 折叠、cstring/selref 解码、stubmap 名称、movz/movk 常量与小串判别） |
| `r335_ccd34_blocks.txt` / `r335_ccd34_table2.md` | 块归档原文 / 压缩表（428 块） |
| `r326_dump.py`（沿用） | 区间 dump（⚠️ 单次约 110 s，**不要连发多次**） |
| `r315_xref.py`（沿用） | adrp+add / ldr / b / bl 反查（本轮对 9 张 C 表 0 命中） |

## 10. 落盘说明

- 主报告：`/var/minis/shared/vreader-re/EPUB-完整实现-补证33.md`（本文件）。
- 块表另存：`/var/minis/shared/vreader-re/补证33-块表.md`（全 428 块，20 KB）。


