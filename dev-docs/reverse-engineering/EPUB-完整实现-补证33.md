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

## 3. 未证实（本轮，含 331 遗留）

（草稿建立，正文随取证追加。）

