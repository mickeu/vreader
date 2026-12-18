# TOC 目录跳转专项 · 补证 8（第 222 轮）

> 对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff）。
> 承接：`TOC目录跳转专项-补证7.md`（205 轮）§5 未证实清单 U1 / U2 / U3 / U5。
> 函数边界：`/tmp/txtr/r176_fstarts.json`（30460 条，唯一可信函数边界）。反汇编：`/tmp/txtr/full.asm`（**漏所有 ret 行**）。本轮脚本一律 `r222_` 前缀。
> Swift 模块名（本轮新证）：`_TtC10txt_readerP33_33470547BB55D77A6BC4CCCD5EDD896325EbookCatalogAnchorTracker`（0x1009aa5b0）→ 模块 `txt_reader`。

## 0. 结论先行

| # | 项 | 结论 | 关键地址 |
|---|---|---|---|
| 1 | **U1** `0x10001f17c` | **函数起点，size 0x4048，4113 条指令；它是「静页打印源（print source）构建 / 打印文档拼装」流程的一个 async 大函数**：读源 HTML 文件（`URL.resourceValues[.fileSizeKey]` + `String(contentsOf:encoding:.utf8)`）→ 正则切 `<head>/<body>/<h1|h2>/<p>/<link href>` → 生成带 `data-jingye-print` / `data-jingye-print-member` / `id="jingye-source-N"` / `data-jingye-print-footer` 的打印 HTML → `NSJSONSerialization` + `String.write(to:atomically:encoding:)` 落盘缓存；循环里有 `Task.checkCancellation` 与 `FileManager`。**与 TOC 点击跳转无直接关系**，它复用了 TOC 侧同一批 helper（`0x10001edd8` fragment 重映射、`0x10001e820` 标题规范化、`0x10001c984`）。 | `0x10001f17c`（串 `0x1009aa2a0/0x1009aa2c0/0x1009aa310/0x1009aa330/0x1009aa350/0x1009aa390`、正则 `0x1009aa1c0..0x1009aa240`） |
| 2 | **U2** `0x100060ca4` | **纯叶子函数（size 0x194，100 条指令，0 个 bl、0 个间接调用）**：入 `([Double] 长度表 A, [Double] 起点表 B, y, start, end)`，出 **`EbookLocation`（0x41 字节）**；算法 = 夹取 y → 近尾快路径（`end-start` 距尾 0.5pt 内直接取最后一个下标、比值 1.0）→ 对 B 做下界二分 → 出 `下标 i` + 两个 `[0,1]` 比值。**补证 6/7 的「Int 键」= A/B 两个数组的下标（页/段索引），不是页号字符串哈希**。 | `0x100060ca4`，`0x100060d2c..0x100060d64`（二分），`0x100060db0/0x100060dc8`（两个 fdiv） |
| 3 | **U3** `0x100060838` | **size 0x348，209 条指令，13 个 bl，0 间接调用**。语义 = 「滚动位置去抖提交门」：state（0x50 字节，`+0x00..+0x40` 为上一份 `EbookLocation`、`+0x48` 为上次提交时间戳）比较新位置；**`w1 & 1`（force 位）为 1 时必提交并返回 true**；否则走 `==`（`0x10001b9c4`）+ **0.1 秒**（`0x10097add8` = 0.1f64）时间窗节流。**R2 的调用点传 `w1=1`，且该处 `EbookLocation +0x28` 恒为 0 ⇒ 0x100060838 在 R2 里恒返回 true**，所以 0x100070950 的 `tbz` 在 R2 路径上实际永不跳转。 | `0x1000609e8 tbnz w21,#0`、`0x1000609ec..0x100060a1c`（节流窗）、`0x10097add8` |
| 4 | **U5** R3 async 任务本体入口 | **入口存根 = `0x10005ace0`（size 0x1c，7 条）**：把参数搬进 async 上下文（`+0x110/+0x118/+0x120`）后 `0x10005acf8 b 0x100977114`（`swift_task_switch`，续体 `x0 = 0x10005acfc`）。续体 `0x10005acfc`（0x9c）在 `0x10005ad24 bl 0x10009859c` 调 R3 宿主，返回类型 0x100 字节。async 函数指针记录 = `0x100ae2f90`（4 字节相对偏移 → `0x10005acfc`，第 3 字 = 0x9c = 该函数大小） | `0x10005ace0`、`0x10005acfc`、`0x100ae2f90` |

---

## 1. U1 —— `0x10001f17c` 的业务身份

### 1.1 函数边界与被调关系（硬事实）

| 项 | 值 | 依据 |
|---|---|---|
| 起点 / 大小 / 指令数 | `0x10001f17c` / `0x4048` / 4113 条 | `r176_fstarts.json` 中 `0x10001f17c` 本身是 fstart；下一 fstart `0x1000231c4`，差 0x4048 |
| 直接调用者 | 仅 2 处，且**在同一个函数里**：`0x1000096fc`、`0x100009ef4`（均 `bl 0x10001f17c`） | `rg $'\tbl\t0x10001f17c' full.asm` 命中 2 行 |
| 父函数 | `0x1000083b0`（size 0x2044） | `r222_lib.fn_of(0x1000096fc) == 0x1000083b0` |
| 祖父链 | `0x1000083b0` ← `0x1000080f8`(0x260) @`0x1000081c0` / `0x100008358`(0x58) @`0x100008370` / `0x100029408`(0x60) @`0x100029428` | `r222_chain.py` |
| 再上一级 | `0x1000080f8` ← `0x10009859c`(0xd58) @`0x100098708`、`0x100169d94`(0x878) @`0x10016a35c`、`0x10020f45c`(0x7d0) @`0x10020fad8` | 同上 |

**注意**：`0x10009859c` 就是补证 5/7 里 R3 的宿主（补证 7 §4：`0x100098708` 处 `bl 0x1000080f8`）。也就是说 **R3 那条 async 任务链与打印源构建共用宿主函数**，这解释了补证 7 为什么会把 R1/R3 归到同一族。

### 1.2 体内 callee（500 个 bl / 34 个间接调用，按次数排序，取关键项）

| 地址 | 次数 | 名字 | 解释 |
|---|---|---|---|
| `0x100976d00` | 164 | `swift_bridgeObjectRelease` | 大量 String 拼接/释放 |
| `0x100976d18` | 28 | `swift_bridgeObjectRetain` | |
| `0x100974c60` | 24 | `$sSS6appendyySSF`（`String.append(_: String)`） | 拼 HTML |
| `0x100975650` | 19 | `String.replacingOccurrences(of:with:options:range:)` | 模板替换 |
| `0x100977000` | 17 | `swift_isUniquelyReferenced_nonNull_native` | 数组/字典原地写 |
| `0x10001c984` | 6 | localfn 0x2d0（补证 7 U4 的标题截取函数） | 复用 TOC 侧 helper |
| `0x10001e820` | 2 | localfn 0x5b8（标题规范化，正则 `^(第[一二三四五六七八九十百零〇0-9]+章)`） | 同上 |
| `0x10001edd8` | 1 | localfn 0x3a4（**R1**：print source path/fragment 重映射） | 同上 |
| `0x10001d388` | 1 | localfn 0x1498 | 待验证 |
| `0x10001cc54` | 2 | localfn 0x734 | 待验证 |
| `0x10000a5f0` | 2 | localfn 0x758 | 待验证 |
| `0x1009750ec` | 2 | `Task.checkCancellation()` | **async 函数**；循环体两处检查取消 |
| `0x10097238c` / `0x100972224` | 1 / 1 | `URL.resourceValues(forKeys:)` / `URLResourceValues.fileSize` | 读文件大小（限长） |
| `0x100974930` | 1 | `String(contentsOf:encoding:.utf8)` | **读源 HTML 文件** |
| `0x1009756b0` | 1 | `String.write(to:atomically:encoding:)` | **写结果文件** |
| `0x1009769f4` 等 | 7 | `objc_msgSend` | FileManager/NSJSONSerialization 等 ObjC 桥接 |
| `0x10097712c` | 1 | `swift_unknownObjectRelease` | |

### 1.3 体内 GOT import（`r222_strs.py`）

| 地址 | 槽 | import | 解释 |
|---|---|---|---|
| `0x10001b08` | `0x100b1cc78` | `_$sSiN` | `Int` 类型元数据 |
| `0x100021bd0` | `0x100b65f40` | `_OBJC_CLASS_$_NSFileManager` | 文件系统操作 |
| `0x1000223e8` | `0x100b65f98` | `_OBJC_CLASS_$_NSJSONSerialization` | **写 JSON** |
| `0x100022488` | `0x100b1c948` | `_$sSSSHsWP` | `String: Hashable` 见证 |
| `0x100022550` | `0x100b19598` | `_$s10Foundation4DataVN` | `Foundation.Data` |
| `0x10001f690` | `0x100b1a318` | `_NSURLFileSizeKey` | 文件大小限制 |
| `0x100022c90` | `0x100b1d980` | `__swiftEmptySetSingleton` | `Set<String>` 去重 |

### 1.4 体内字符串字面量（决定性证据，全部为 adrp+add 直读）

| 地址 | 字面量 | 解释 |
|---|---|---|
| `0x10001f6ac` | `<head\b[^>]*>(.*?)</head>` | 正则：抽 head |
| `0x10001f6b4` | `<body\b[^>]*>(.*?)</body>` | 正则：抽 body |
| `0x10001f6c8` | `<h[12]\b[^>]*>(.*?)</h[12]>` | 正则：抽 h1/h2（**标题**） |
| `0x10001f6d0` | `<p\b[^>]*>(.*?)</p>` | 正则：抽段落 |
| `0x10001f6ec` | `<link\b[^>]*href=["\']([^"\']+)["\']` | 正则：抽外链资源 |
| `0x100021858` | `<!DOCTYPE html><html><head><meta charset="utf-8"/>` | 打印文档头 |
| `0x10002186c` | ` data-jingye-print="` | body 上的打印配置属性（JSON） |
| `0x100021820` | `.jingye-print-v1-` | 版本化 class/id 后缀 |
| `0x10002183c` | ` style="margin:0!important;padding:0!important" data-jingye-print-member="` | 每个成员包一层 |
| `0x100021850` | `" id="jingye-source-` | **锚点 id 前缀（= R1 写的 fragment 前缀）** |
| `0x100021830` | ` data-jingye-print-footer="` | 页脚标记 |
| `0x1000231a8` | `Swift/arm64e-apple-ios.swiftinterface` | 越界/断言 fatalError 串（非业务） |

与 205 轮结论一致：`id="jingye-source-"` 是 R1（`0x10001edd8`）产出 fragment 前缀的同一份 HTML 侧约定，本轮把它定位到了**具体生产者**（`0x10001f17c` 的 `0x100021850` 处）。

### 1.5 判定：属于哪条流程

**结论：打印/导出（静页打印 print）流程，不是 TOC 点击跳转流程。** 依据（全部为指令级）：

1. 字符串证据：`data-jingye-print` / `data-jingye-print-member` / `data-jingye-print-footer` / `id="jingye-source-` / `<!DOCTYPE html>…` 全部集中在 `0x100021820..0x100021880` 这一段（HTML 拼装），配合 `0x10001f6ac..0x10001f6ec` 5 条正则抽取源 HTML 的 head/body/h1h2/p/link。
2. 文件 I/O 证据：`0x10001f840`（`URLResourceValues.fileSize`）、`0x10001f8c4`（`String(contentsOf:encoding:.utf8)`）、`0x100022bf4`（`String.write(to:atomically:encoding:)`）、`0x1000223e8`（NSJSONSerialization）+ `0x100022550`（Foundation.Data）→ 「读源 HTML → 生成打印 HTML → 写 JSON/Data」。
3. 取消检查：`0x10001f740` 两处 `Task.checkCancellation()` ⇒ 该函数是 **async**（大循环里逐成员检查取消）。
4. 与之共享 helper 的证据：`0x100022cac bl 0x10001edd8`（R1 的 print-source 重映射）、`0x1000205e0 bl 0x10001e820`（标题规范化）⇒ 与补证 7 §2 的 R1 同属打印族。
5. 下层调用者佐证：`0x1000083b0` 体内唯一字面量 = `publication.json`（`0x10000885c`，EPUB 容器的出版元数据文件）；`0x1000080f8` 把一个小枚举映射成 `"TXT"/"PDF"/"EPUB"/"AZW"/"AZW3"/"MOBI"`（见 §1.6），⇒ 这是一条「按书格式/元数据准备打印源」的链。

**与 TOC 的关系**：TOC 跳转侧的 ENI 三读点（R1/R2/R3）与打印族的接口就是 R1（`0x10001edd8`）——它把 TOC 锚点翻译成打印文档锚点。`0x10001f17c` 本身不碰 TOC 数组，所以 **U1 结案：打印族，非跳转流程**。

### 1.6 附：`0x1000080f8` 的格式枚举 → 字符串（顺带证出的旁证）

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100008130` | `cmp w8,#0x2` / `cmp w8,#0x5` / `cmp w8,#0x3` / `cmp w8,#0x4` | 输入 `w1 & 0xff` 的 6 路分支（0..5） |
| `0x100008218` | `mov w0,#0x4450; movk w0,#0x46,lsl#16` + `mov x25,#-0x1d00000000000000` | Swift 小字符串 `"PDF"`（小端 `50 44 46`，长度 3 写在 x25 高位） |
| `0x100008228` | `mov w0,#0x5854; movk w0,#0x54,lsl#16` | `"TXT"` |
| `0x10000818c` | `mov w2,#0x5045; movk w2,#0x4255,lsl#16` | `"EPUB"`（与前面串用 `_stringCompareWithSmolCheck` 比较） |
| `0x100008138..0x100008184` | `0x5a41|0x57<<16`=`"AZW"`、`0x5a41|0x3357<<16`=`"AZW3"`、`0x4f4d|0x4942<<16`=`"MOBI"` | 其余 4 个格式名 |
| `0x1000081c0` | `bl 0x1000083b0` | 6 路分支之后统一调父函数（打印源构建） |

---

## 2. U2 —— `0x100060ca4` 内部（`EbookLocation` 生产者）

### 2.1 边界与形状

| 项 | 值 | 依据 |
|---|---|---|
| 起点 / 大小 / 指令数 | `0x100060ca4` / `0x194` / **100 条** | fstart + 下一边界 `0x100060e38` |
| `bl` / 间接调用 | **0 / 0** | `r222_callees.py 0x100060ca4` |
| 返回方式 | `x8` = sret（`0x100060e08 str x9,[x8]` … `0x100060e1c strb w10,[x8,#0x40]`） | 见下 |
| 有 4 个 `brk #0x1` 陷阱 | `0x100060e28/e2c/e30/e34` | Swift 越界 trap |

调用约定（由 R2 调用点 `0x100070850..0x100070864` 直接读出）：

```
0x100070850 sub x8, x29, #0xb0     ; sret 目标
0x100070854 mov x0, x21            ; A
0x100070858 mov x1, x22            ; B
0x10007085c fmov d1, d8            ; start（= geometry +0x10）
0x100070860 fmov d2, d9            ; end  （= geometry +0x18）
      d0 = 0x100070848 objc_msgSend(x19,"contentOffset") 的返回 d1（CGPoint.y）
0x100070864 bl 0x100060ca4
```

`x21`/`x22` 来自 `0x100070824 ldp x21,x22,[x8]`（`x8 = self + [0x100b6dbd0]` = 字段 idx20 `geometry`），随后 `0x100070830/0x100070838` 对 `x21`/`x22` 各做一次 `swift_bridgeObjectRetain`（引用计数对象），`0x100070868/0x100070874` 在调用后各 `swift_bridgeObjectRelease` ⇒ **`x21`/`x22` 是同一个 `[Double]` 数组缓冲指针**。

`[Double]` 缓冲布局（本轮复核，硬证据）：`0x10001ee00 ldr x23,[x0,#0x10]`（count）+ `0x10001ee1c add x8,x0,#0x20`（元素基址）⇒ **count 在 `+0x10`、元素在 `+0x20`**（`_ContiguousArrayStorage`：metadata@0 / refCounts@8 / count@0x10 / capacity@0x18 / elements@0x20）。所以 `0x100060ca8 ldr x10,[x0,#0x10]` = `A.count`、`0x100060d14 ldr x11,[x1,#0x10]` = `B.count`、`0x100060d4c ldr d2,[x12,x14,lsl #3]` = `B[mid]`。

### 2.2 逐段语义（地址 → 指令 → 中文）

**A. 前置：空表短路（`0x100060ca8..0x100060cd0`）**

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100060ca8` | `ldr x10,[x0,#0x10]` | `n0 = A.count` |
| `0x100060cac` | `cbz x10,0x100060cd0` | 空表 → 走「空」出口 |
| `0x100060cd0..0x100060cec` | `mov x9,#0; mov w11,#1; strb w11,[sp,#8]; strb w11,[sp]; fmov d0,xzr; fmov d1,xzr; mov w10,#1; b 0x100060e08` | 空出口：`key=0, +0x08=0.0, +0x10=0.0, +0x18=1, +0x20..0x3f=0, +0x40=1` |

**B. 把 y 夹进 [0, span]（`0x100060cb0..0x100060cfc`）**

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100060cb0` | `fsub d3,d2,d1` | `span = end - start` |
| `0x100060cb4` | `fcmp d0,#0.0; b.ls 0x100060cf8` | `y <= 0` → `y = 0` |
| `0x100060cbc` | `fcmp d3,#0.0; b.ls 0x100060cf0` | `span <= 0` → 0xcf0：若 `y>0` 则 `y=0`（`0x100060cf0 fcmp d0,#0.0; b.le 0x100060cfc` 否则落到 `0x100060cf8 fmov d0,xzr`） |
| `0x100060cc4` | `fcmp d3,d0; fcsel d0,d3,d0,mi` | `y = min(span, y)` |

**C. 近尾快路径（`0x100060cfc..0x100060d10` → `0x100060dec`）**

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100060cfc` | `fcmp d1,d2; b.pl 0x100060d14` | `start >= end` ⇒ 跳过近尾判定（`pl` = 结果非负） |
| `0x100060d04` | `fmov d2,#-0.5; fadd d2,d3,d2` | `span - 0.5`（**半个 point 的回弹余量**） |
| `0x100060d0c` | `fcmp d2,d0; b.ls 0x100060dec` | `span-0.5 <= y` ⇒ 近尾出口 |
| `0x100060dec..0x100060e04` | `mov w11,#0; sub x9,x10,#1; strb wzr,[sp,#0x18]; strb w10(=1),[sp,#0x10]; fmov d0,#1.0; fmov d1,#1.0` | 近尾出口：`key = A.count-1`，`+0x08 = +0x10 = 1.0`，`+0x18 = 0` |

**D. 对 B 的下界二分（`0x100060d14..0x100060d68`）**

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100060d18` | `cmp x11,#0x2; b.lo 0x100060d6c` | `B.count < 2` ⇒ 直接 `lo=0`（不二分） |
| `0x100060d20..0x100060d48` | `adds x14,x9,x13; b.vs 0x100060e28`；`cmn x14,#0x1; b.lt 0x100060e2c`；`add x14,x14,x14,lsr #63; asr x14,x14,#1`；`cmp x14,x11; b.ge 0x100060e2c` | `mid = (lo+hi)/2` 的**溢出/下溢/越界检查**，全部 trap（Swift 数组下标的硬 trap） |
| `0x100060d4c` | `ldr d2,[x12,x14,lsl #3]`（`x12 = x1+0x20`） | `d2 = B[mid]` |
| `0x100060d50..0x100060d5c` | `fcmp d2,d0; csel x9,x14,x9,ls; add x15,x9,#1; csel x13,x13,x14,ls` | 若 `B[mid] <= y` → `lo = mid`，否则 `hi = mid` |
| `0x100060d60` | `cmp x15,x13; b.lt 0x100060d2c` | `while lo+1 < hi` |
| 结果 | `x9 = max{i : B[i] <= y}`（B.count<2 时 = 0） | |

**E. 越界 trap 与两个比值（`0x100060d70..0x100060de8`）**

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100060d70` | `cmp x9,x10; b.ge 0x100060e30` | `lo >= A.count` → trap |
| `0x100060d78` | `cmp x9,x11; b.ge 0x100060e34` | `lo >= B.count` → trap |
| `0x100060d84` | `lsl x10,x9,#3; add x12,x0,x10; ldr d2,[x12,#0x20]` | `d2 = A[lo]` |
| `0x100060d94` | `fadd d4,d1,d3`（`d3=1.0`） | `d4 = start + 1.0` |
| `0x100060d98` | `fsub d1,d2,d1` | `d1 = A[lo] - start` |
| `0x100060d9c` | `fcmp d4,d2; fcsel d1,d1,d2,mi` | `denom = (start+1.0 < A[lo]) ? (A[lo]-start) : A[lo]` |
| `0x100060da8` | `ldr d4,[x10,#0x20]`（`x10 = x1 + lo*8`）`；fsub d4,d0,d4` | `delta = y - B[lo]` |
| `0x100060db0` | `fdiv d0,d4,d1` + `0x100060db4..0x100060dc4` 两次 `fcsel` | `r0 = clamp(delta/denom, 0, 1)` |
| `0x100060dc8` | `fdiv d2,d4,d2` + `0x100060dcc..0x100060dd8` 两次 `fcsel` | `r1 = clamp(delta/A[lo], 0, 1)` |
| `0x100060ddc` | `strb wzr,[sp,#0x28]`；`0x100060de0 mov w10,#1`；`0x100060de4 strb w10,[sp,#0x20]` | 出口标志（见 2.3） |

**F. 出口写回（`0x100060e08..0x100060e20`，三条路径共用）**

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100060e08` | `str x9,[x8]` | `+0x00 = key`（Int） |
| `0x100060e0c` | `stp d0,d1,[x8,#0x8]` | `+0x08 = r0`，`+0x10 = r1` |
| `0x100060e10` | `strb w11,[x8,#0x18]` | `+0x18` 判别位（0/1） |
| `0x100060e14..0x100060e18` | `movi.16b v0,#0; stp q0,q0,[x8,#0x20]` | `+0x20..+0x3f` 全 0 |
| `0x100060e1c` | `strb w10,[x8,#0x40]` | `+0x40` 判别位（本函数恒 1） |
| `0x100060e20` | `add sp,sp,#0x30`（+ 漏掉的 ret） | 返回 |

### 2.3 产物类型 = `EbookLocation`（0x41 字节），字段布局

类型名的硬证据（不是推测）：`0x100060838` 体内两处 VWT 调用（`0x1000609cc`、`0x1000609e4`、`0x100060b54`）带的 typeref 记录解出的**上下文描述符名 = `EbookLocation`**：

| 地址 | 内容 | 解释 |
|---|---|---|
| `0x10097d420` | `02 b1 d4 12 00 53 67`，symref → `0x100b18098` → rebase 到描述符 `0x1009d737c` | 描述符名字 `EbookLocation`（flags 81）；记录里尾随 `53 67` = mangled `Sg`（Optional） |
| `0x10097b4f0` | `02 d3 d1 12 00 53 67 5f 41 42 74` | 同描述符 `EbookLocation`，尾随 `Sg_ABt` |

字段布局由本轮的 `EbookLocation ==`（`0x10001b9c4`，size 0xfc）逐条定出（这是等价比较，字段顺序即偏移顺序）：

| 偏移 | 类型 | 证据（`0x10001b9c4`） |
|---|---|---|
| `+0x00` | Int | `0x10001b9c4 ldr x8,[x0]; ldr x9,[x1]; cmp x8,x9; b.ne → false` |
| `+0x08` | Double | `0x10001b9d4 ldr d0,[x0,#0x8]` + `fcmp` |
| `+0x10` | Double + 判别位 `+0x18` | `0x10001b9e4 ldrb w9,[x0,#0x18]; tbz w9,#0,0x10001b9f8`（位 0 为 0 → 再 `fcmp [x0+0x10]` vs `[x1+0x10]`）；位 0 非 0 → 要求两边都是非 0 |
| `+0x20` | `String`（`+0x20` = `_countAndFlagsBits`，`+0x28` = `_object`） | `0x10001ba0c ldr x8,[x0,#0x28]; cbz x8 → 要求 x3([x1+0x28]) 也为 0`；`0x10001ba34..0x10001ba54` 把 `(x9=[x0+0x20], x8=[x0+0x28])` 与 `([x1+0x20],[x1+0x28])` 送 `_stringCompareWithSmolCheck` |
| `+0x30`/`+0x38` | Double, Double + 判别位 `+0x40` | `0x10001ba98/0x10001baa8 ldr d0,[x0,#0x30] / [x0,#0x38]`；`0x10001ba78 ldrb w9,[x0,#0x40]` 位 0 为 1 时只比判别位、为 0 时比两个 Double |

**把 `0x100060ca4` 的写回映射上去**（`0x100060e08..0x100060e1c`）：

```
EbookLocation {                    // 0x41 字节，本轮定名
    index  : Int      = lo        // +0x00  A/B 数组下标
    ratio0 : Double   = clamp((y - B[lo]) / ((start+1 < A[lo]) ? A[lo]-start : A[lo]), 0, 1)   // +0x08
    ratio1 : Double   = clamp((y - B[lo]) / A[lo], 0, 1)                                        // +0x10
    disc18 : UInt8    = 0（三出口中两个）；1（空表出口，+0x30/+0x38 同时为 0）                    // +0x18
    name   : String   = ""（+0x20/+0x28 被 stp q0,q0 清零 = 空串）                              // +0x20
    dbl30  : Double   = 0.0                                                                     // +0x30
    dbl38  : Double   = 0.0                                                                     // +0x38
    disc40 : UInt8    = 1（本函数所有出口恒为 1）                                                // +0x40
}
```

**U2 结案**：补证 7 §3.2 问的「Int 键的物理含义」= **A/B 两个数组的共同下标**（两个数组由 `self.geometry`（字段 idx20，`[0x10006dbd0]`）提供：`A = [Double]`、`B = [Double]`、`start = Double`、`end = Double`，共 0x20 字节，见 §3.4）。它同时被当作 `slots` 字典键（`0x1000708a4..0x1000708c8`）与 `parent.+0x20` 数组下标（补证 7 §3.2），所以「同一整数既是页/段索引又是槽键」。**「页索引」这个叫法本轮降级为「下标（idx）」**，数组语义（每元素是长度还是页高）见 §6 未证实 V2。

---

## 3. U3 —— `0x100060838` 内部

### 3.1 边界与调用约定

| 项 | 值 | 依据 |
|---|---|---|
| 起点 / 大小 / 指令数 | `0x100060838` / `0x348` / **209 条** | fstart + 下一边界 `0x100060b80` |
| `bl` / 间接 | 13 / 0 | `r222_callees.py 0x100060838` |
| 被调（4 个） | `0x100029a38`×5（VWT[0x08] destroy）、`0x100028350`×4（`EbookLocation` 的值拷贝，内含 `swift_bridgeObjectRetain(x0=[src+0x28])`）、`0x100029c5c`×3（VWT[0x10] initWithCopy）、`0x10001b9c4`×1（`EbookLocation ==`） | 同上 |
| 调用者（5 个 `bl`） | `0x1000705ec`（fn `0x1000701cc` 0x4d8）、`0x100070940`（fn `0x1000706f8` 0x730 = **R2**）、`0x100082530`（fn `0x100081ebc` 0x78c）、`0x100082770`（fn `0x100082648` 0x1a0）、`0x10008296c`（fn `0x10008283c` 0x298） | `r222_lib.callers` |

寄存器约定（由 R2 调用点 `0x100070930..0x100070940` + 函数序言读出）：

| 寄存器 | 含义 | 依据 |
|---|---|---|
| `x0` | `&new: EbookLocation` | `0x100070930 sub x0,x29,#0xb0`（与 `0x100060ca4` 的 sret 同一地址）；体内 `0x100060864 ldp q0,q1,[x0]` 读全部字段 |
| `x1` (w1) | `force: Bool`（R2 传 1） | `0x100060858 mov x21,x1`；`0x1000609e8 tbnz w21,#0x0,0x100060a20` |
| `d0` | `now: Double`（R2 传 `NSProcessInfo.systemUptime`） | `0x10006085c fmov d8,d0`；R2 侧 `0x1000708e0..0x10007090c` `objc_opt_self(NSProcessInfo)` + `objc_msgSend("systemUptime")` → `fmov d8,d0` |
| `x20` | `&self.scrollUpdates`（inout 状态结构，0x50 字节） | 体内 `0x10006088c ldp q0,q4,[x20]` 读、`0x100060a60 stp q0,q1,[x20]` 写；R2 侧 `0x100070934 add x20,x24,x20`（`x20 = self + [0x100b6dbe0]` = 字段 idx22） |
| 返回 | `w0` = Bool | `0x100060a7c mov w0,#1` / `0x10006094c mov w0,#0` / `0x100060b5c mov w0,#0` |

`scrollUpdates` 结构布局（本轮由此函数读法反推）：

| 偏移 | 类型 | 依据 |
|---|---|---|
| `+0x00..+0x40` | `EbookLocation`（**上一次已提交的位置**） | `0x100060a5c..0x100060a78` 把 `new` 的 5 个片段（`[x29-0xd0]`、`[x29-0xb0]`、`x25`、`[x29-0xf0]`、`[x29-0xe0]`）原样写进 `[x20+0x00..0x40]` |
| `+0x48` | `Double`（上次提交时间） | `0x100060a80 str d8,[x20,#0x48]`；`0x100060a08 ldr d0,[x20,#0x48]` |

### 3.2 控制流（三条路，`+0x28` 判别位决定）

```
0x1000608dc cmp x25,#0x1        ; new.+0x28 == 1 ?
0x1000608e0 b.ne 0x100060954    ;  否 → 0x954
0x1000608e4 cmp x9,#0x1         ; state.+0x28 == 1 ?（x9 = [x29-0x78] = state+0x28）
0x1000608e8 b.ne 0x10006095c    ;  否 → 0x95c
        ── 路径 A：new.+0x28==1 且 state.+0x28==1 → 0x8ec…0x950 → return false
0x100060954 cmp x9,#0x1
0x100060958 b.ne 0x100060a88    ; state.+0x28 != 1 → 路径 C → 0xa88
        ── 路径 B：new.+0x28!=1 且 state.+0x28==1 → 0x95c
        ── 路径 C：两者都 !=1 → 0xa88
```

各路径语义：

| 路径 | 地址段 | 做了什么 | 返回 |
|---|---|---|---|
| A | `0x1000608ec..0x100060950` | `0x100028350` 拷 `new` 到 `[sp+0x1b0]`；`0x100029c5c` 拷到 `[x29-0xa0]`；`0x100029a38` 析构临时；再把 `new` 的 `+0x28` 换成 `state.+0x28`（`0x1000608f8 stp x8,x9,[sp,#0xc0]`）后 `0x100028350` 再拷一次并析构 | **false**（`0x10006094c`） |
| B | `0x10006095c..0x100060a1c` | 建两份临时副本（`[sp+0xa0]`=new、`[sp+0xe0]`=state）→ `0x100028350`/`0x100029c5c`/`0x100029a38` 做值语义拷贝+析构 | 见下判定 |
| C | `0x100060a88..0x100060b58` | 把 state 与 new 各拷一份（`[sp+0x50]`、`[sp+0x1b0]`），`0x100060ae0 bl 0x10001b9c4` = **`EbookLocation ==`** → `0x100060ae4 mov x22,x0`；`0x100060b58 tbz w22,#0, 0x1000609e8` ⇒ **相等 → 汇入 0x9e8 判定；不等 → `0x100060b5c return false`** | 见下判定 |

三路汇合到 `0x1000609e8` 之后的**提交门（`0x1000609e8..0x100060a1c`）**：

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x1000609e8` | `tbnz w21,#0x0, 0x100060a20` | **`force` 位为 1 → 直接提交** |
| `0x1000609ec` | `ldr x8,[x20,#0x28]; cmp x8,#1; b.eq 0x100060a20` | `state.+0x28 == 1` → 提交 |
| `0x1000609f8` | `ldr x8,[x20]; ldr x9,[x19]; cmp x8,x9; b.ne 0x100060a20` | `state.index != new.index` → 提交（位置换了） |
| `0x100060a08` | `ldr d0,[x20,#0x48]; fsub d0,d8,d0` | `elapsed = now - lastTime` |
| `0x100060a10` | `adrp x8,0x10097a000; ldr d1,[x8,#0xdd8]` | 常量 `0x10097add8 = 0.1`（IEEE754 = `9a 99 99 99 99 99 b9 3f`） |
| `0x100060a18` | `fcmp d0,d1; b.lt 0x100060b5c` | `elapsed < 0.1s` → **不提交，return false**（节流） |

**提交体（`0x100060a20..0x100060a84`）**：

| 地址 | 指令 | 解释 |
|---|---|---|
| `0x100060a3c..0x100060a40` | `mov x0,x19; mov x1,sp; bl 0x100028350` | 把 `new` 拷到栈临时 `[sp]` |
| `0x100060a44..0x100060a58` | `0x100029a38` 析构 state 的临时副本 | 值语义收尾 |
| `0x100060a5c..0x100060a78` | `stp q0,q1,[x20]` / `stp x8,x25,[x20,#0x20]` / `stur q0,[x20,#0x30]` / `sturb w8,[x20,#0x40]` | **`self.scrollUpdates = new`**（整份 0x41 字节覆盖） |
| `0x100060a7c` | `mov w0,#0x1` | 返回 true |
| `0x100060a80` | `str d8,[x20,#0x48]` | **`lastTime = now`** |

### 3.3 结论与对补证 7 的影响

`0x100060838` = **`@discardableResult func commitScrollLocation(_ new: EbookLocation, force: Bool, now: Double) -> Bool`**（`self` = `scrollUpdates` 状态盒）：

```
if state.indexEquals(new) && !force && state.tagged28 != 1 && (now - state.lastTime) < 0.1 {
    return false                       // 节流：同位置 + 100ms 内 → 丢弃
}
state.location = new
state.lastTime = now
return true
```

**对 R2（`0x1000706f8`）的硬结论**：R2 的调用点 `0x10007093c mov w1,#0x1` ⇒ `force = true` ⇒ `tbnz w21,#0,0x100060a20` **必跳**，因此：

- `0x100060838` 在 R2 的这次调用里**恒返回 true**（唯一返回 false 的路径 A 要求 `new.+0x28 == 1`，而 R2 的 `new` 来自 `0x100060ca4`，它把所有出口的 `+0x20..+0x3f` 清零，`+0x28` 恒为 0 —— 见 §2.2 F）。
- 所以 `0x100070950 tbz w20,#0x0,0x1000709f0` 这条「跳过去只析构」的边，**在 R2 现有的调用方式下不可达**。补证 7 §3.3 写的「Bool 只决定 0x100070954 那段走不走」在**控制流上是真的**，但**在运行时这两条边只有 true 那条会被走到** —— 这是本轮对补证 7 §3.3 的细节更正（写进 §5 更正 1）。

**其他 4 个调用者**（`0x1000705ec`/`0x100082530`/`0x100082770`/`0x10008296c`）在另外 4 个函数里；它们不在本轮范围（U1/U2/U3/U5）内，列入 §6 未证实 V3。

---

## 4. U5 —— R3 那条 async 任务本体的**精确入口**

### 4.1 结论

```
0x10005ace0  (size 0x1c, 7 条)  = async 函数入口存根（prologue stub）
0x10005acfc  (size 0x9c, 39 条) = 同一条 async 的 resume/续体，由入口存根交给 swift_task_switch
async 函数指针记录 = 0x100ae2f90（全二进制中**唯一**指向 0x10005acfc 的相对记录）
```

### 4.2 入口存根 `0x10005ace0` —— 逐条（7 条，全给）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x10005ace0` | `strb w4, [x22, #0x120]` | 把第 4 参（Bool，`w4`）存到 async 上下文 `x22+0x120` |
| `0x10005ace4` | `stp x0, x3, [x22, #0x110]` | 把 `x0` 存到 `x22+0x110`、`x3` 存到 `x22+0x118`（跨 await 保存的两个参数） |
| `0x10005ace8` | `adrp x0, 0x10005a000` | |
| `0x10005acec` | `add x0, x0, #0xcfc` | `x0 = 0x10005acfc` ← **续体函数指针** |
| `0x10005acf0` | `mov x1, #0x0` | 第 2 参 = 0（父任务 / inherited context = nil） |
| `0x10005acf4` | `mov x2, #0x0` | 第 3 参 = 0（executor / flags） |
| `0x10005acf8` | `b 0x100977114` | 尾跳 `swift_task_switch(x0=续体, x1, x2)`（`0x100977114` = `swift_task_switch` 桩） |

⇒ **`0x10005ace0` 就是任务本体入口**：它只做「把参数搬进 async 上下文 + 启动 task switch」，真正的业务在续体 `0x10005acfc` 里。

### 4.3 续体 `0x10005acfc`（size 0x9c，39 条，1 个 bl + 1 个 `br x0`）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x10005acfc` | `orr x29, x29, #0x1000000000000000` | 帧标记（异步续体标准序言） |
| `0x10005ad00` | `sub sp, sp, #0x30` | 开栈 |
| `0x10005ad04..0x10005ad0c` | `str x21,[sp,#0x10]` / `stp x29,x30,[sp,#0x20]` / `str x22,[sp,#0x18]` | 保存被调寄存器 |
| `0x10005ad10` | `add x29, sp, #0x20` | 帧指针 |
| `0x10005ad14` | `ldr x0, [x22, #0x118]` | `x0 = 入口存的 x3`（业务第一实参） |
| `0x10005ad18` | `ldrb w1, [x22, #0x120]` | `w1 = 入口存的 w4`（Bool 实参） |
| `0x10005ad1c` | `add x8, x22, #0x10` | **`x8 = x22+0x10` → async 结果缓冲区（sret）** |
| `0x10005ad20` | `mov x21, #0x0` | 错误槽清 0 |
| `0x10005ad24` | `bl 0x10009859c` | **调业务宿主 `0x10009859c`（size 0xd58），x0=参数、w1=Bool、x8=结果缓冲** |
| `0x10005ad28` | `cbz x21, 0x10005ad38` | 没抛错 → 正常返回路径 |
| `0x10005ad2c..0x10005ad34` | `ldr x0,[x22,#0x8]; mov x20,x21; b 0x10005ad84` | 抛错路径：`x20 = 错误`，`x0 = [x22+0x8]`（返回续体） |
| `0x10005ad38` | `ldr x8, [x22, #0x110]` | `x8 = 入口存的 x0`（调用方的结果目的地） |
| `0x10005ad3c..0x10005ad78` | 8 组 `ldp q…,[x22,#0x10..0xf0]` + `stp q…,[x8,#0x00..0xe0]` | **把 `x22+0x10` 起的 0x100 字节结果整体拷回 `x8`** ⇒ **该 async 的返回类型大小为 0x100 字节** |
| `0x10005ad7c` | `ldr x0, [x22, #0x8]` | 异步返回续体 |
| `0x10005ad80` | `mov x20, #0x0` | 无错误 |
| `0x10005ad84..0x10005ad94` | 恢复寄存器 + `br x0` | **异步尾返回**（`br` 到 [x22+0x8]，即调用方续体） |

### 4.4 async 函数指针记录（唯一命中）

| 地址 | 字节原文 | 解释 |
|---|---|---|
| `0x100ae2f90` | `6c 7d 57 ff` = `int32 −0xa88294` | `0x100ae2f90 + (−0xa88294) = 0x10005acfc` ⇒ **记录指向续体 0x10005acfc**（这就是「`$s…TY` async 函数指针」的 4 字节相对偏移字段） |
| `0x100ae2f94` | `ff ff ff ff` = `−1` | 第 2 字（无第二入口） |
| `0x100ae2f98` | `9c 00 00 00` = `0x9c` | **= `0x10005acfc` 的函数大小（fstart 边界 `0x10005ad98 − 0x10005acfc = 0x9c`）** ⇒ 反向印证这条记录描述的正是 `0x10005acfc` |
| `0x100ae2f9c` | `00 00 00 00` | 0 |

搜索方法与覆盖度（避免「没找到 = 不存在」的误判）：
- 4 字节相对偏移扫描：遍历全文件每个 4 字节对齐位置，`addr + int32 == 0x10005acfc` → **唯一命中 `0x100ae2f90`**（同法对 `0x10009859c` 也扫，命中 `0x100ae4e20`，属别的数据表，本轮不追）。
- 代码引用扫描：`r213_idx.pkl`（adrp+add 全段索引 + adrp+ldr 仅 `__DATA 0x100b00000..0x100c00000`）对 `0x100ae2f90` **0 命中**；`rg '0x100ae2000' full.asm`（该页的 adrp）**0 命中**；8 字节对齐 rebase 指针扫描（`v & 0xFFFFFFFFF == 0xae2f90`）**0 命中** ⇒ **该记录不被本二进制的代码直接取址**（可能经由数据侧的相对表引用，见 §6 V4）。

**U5 结案**：R3 那条链的 async 任务本体入口 = **`0x10005ace0`**（0x1c，7 条），续体 = `0x10005acfc`，业务宿主 = `0x10009859c`（唯一 bl 在 `0x10005ad24`）；async 返回类型 0x100 字节；该 async 的「谁创建（swift_task_create 调用点）」仍未证实（§6 V4）。

---

## 5. 更正

1. **更正 补证 7 §3.3**（「`0x100060838` 的 Bool 返回值只控制 `0x100070954` 那段走不走（两条边都汇合到 `0x1000709f8`）」）：
   控制流结论正确，但补一句硬结论 —— **R2 的这次调用里 Bool 恒为 true，`0x100070950 tbz` 的「false 边」不可达**。依据：
   - `0x10007093c mov w1,#0x1`（force 位 = 1）→ `0x1000609e8 tbnz w21,#0x0,0x100060a20` 必跳到提交体；
   - 唯一返回 false 的路径 A 需要 `new.+0x28 == 1`（`0x1000608dc cmp x25,#0x1`），而 R2 的 `new` 由 `0x100060ca4` 生产，它在所有出口都执行 `0x100060e14..e18 movi.16b v0,#0 / stp q0,q0,[x8,#0x20]`，把 `+0x20..+0x3f`（含 `+0x28`）清零。
2. **更正 补证 7 §3.2「Int 键的物理含义（页索引？）」**：不是「页索引」这个层面的概念，而是 **`EbookLocation.index`：`self.geometry` 里 `A:[Double]` 与 `B:[Double]` 两个数组的共同下标**（`0x100060d70/d78` 两处越界 trap 分别对 `A.count`/`B.count` 检查），随后同一整数又当 `slots` 字典键与 `parent.+0x20` 下标用（补证 7 §3.2 已证）。**数组元素的物理含义（是页高、页长还是起始 y）本轮未证** —— 见 §6 V2。
3. **补正 补证 7 §2.0 的一句话**（R1 与「打印/导出 PDF」的关系）：205 轮说「打印/导出 PDF 的打印源」，本轮把生产者定位到 `0x10001f17c`，它**不只**做 PDF：体内没有 CoreGraphics/PDF 相关 import，落盘是 `NSJSONSerialization` + `String.write(to:atomically:encoding:)` + 文件名串 `publication.json`（`0x10000885c`，在父函数 `0x1000083b0`）。**「打印源」这个命名保留，「PDF」这个后缀本轮无证据，改为「打印/导出（print）流程」**。
4. **更正 205 轮 §5 U1 的「强推断」为已证**：本轮给出 5 条指令级依据（§1.5），U1 从「推断」升级为「已证」。

---

## 6. 未证实 / 下一步

| # | 项 | 现状与已知边界 |
|---|---|---|
| **V1** | `0x10001f17c` 的 `sret` 返回类型与业务入口（谁触发打印） | 已知：`x8` = sret（`0x10001f1b0 str x8,[x19,#0x108]`）、`x0` = self（`0x10001f1ac mov x22,x0`）、`x1` 存 `[x19,#0x130]`；向上只追到 `0x1000083b0`(0x2044) ← `0x1000080f8`(0x260) ← `0x10009859c`/`0x100169d94`/`0x10020f45c`。**这三条上层各自的业务名未证**（`0x10009859c` 与 `0x10020f45c` 体内都引用 `readonly-reading-state.json`，`0x10009859c` 体内还有 `0x1000989b4 add 0x1009aa590`）。 |
| **V2** | `geometry` 的两个 `[Double]` 数组 A/B 的物理含义 | 已知布局：`self.geometry`（字段 idx20，槽 `0x10006dbd0`）= 0x20 字节 `(A:[Double], B:[Double], start:Double, end:Double)`；`B[i]` 与 `contentOffset.y` 比较（`0x100060d50 fcmp d2,d0`）⇒ **B 是起始坐标**；`A[i]` 作分母（`0x100060db0 fdiv d0,d4,d1` / `0x100060dc8 fdiv d2,d4,d2`）⇒ **A 是长度或终点坐标**（`0x100060d9c fcsel` 两种读法都留了）。**哪种是权威语义未证**；写这两个数组的函数（`0x1000619b0`/`0x100064d0c`/`0x100066518`/`0x100067dfc`/`0x1000681c4`/`0x100069328`/`0x10006d468`/`0x10006dc84`/`0x10006efc0`/`0x1000701cc`/`0x100077bf0` 共 11 个读/写点，见 §7 的 `r213_idx.pkl` 查询）未逐个读。 |
| **V3** | `0x100060838` 的另外 4 个调用者 | `0x1000705ec`(fn `0x1000701cc`)、`0x100082530`(fn `0x100081ebc` 0x78c)、`0x100082770`(fn `0x100082648` 0x1a0)、`0x10008296c`(fn `0x10008283c` 0x298)；它们的 `w1`（force）与 `d0`（now）取值未读 ⇒ 「`0x100060838` 在别处是否真的节流」未证。 |
| **V4** | 该 async 任务的创建点（`swift_task_create` 调用者） | `0x100ae2f90` 记录无代码取址（§4.4 三种扫描全 0）；本二进制里没有 `adrp 0x100ae2000`。**推测**（标明为推测）：由数据侧相对表引用，或由动态库/其他模块创建。 |
| **V5** | `EbookLocation` 两个判别位（`+0x18`、`+0x40`）的枚举命名 | 已知：`+0x18` 位 0 为 0 时比较 `+0x10` 的 Double，为 1 时要求另一侧同为非 0（`0x10001b9ec..0x10001ba08`）；`+0x40` 位 0 为 0 时比较 `+0x30`/`+0x38` 两个 Double，为 1 时只比判别位（`0x10001ba78..0x10001bab4`）。**两个枚举的 case 名未证**（无 mangled 名可解）。 |
| **V6** | `0x10001f17c` 的 3 个未读大 callee | `0x10001d388`(0x1498)、`0x10001cc54`(0x734)、`0x10000a5f0`(0x758)，以及本次未展开的 `0x10001c984`（补证 7 U4）。 |
| **V7** | `0x100060ca4` 出口处 `strb` 到 `[sp]`/`[sp,#8]`/`[sp,#0x10]`/`[sp,#0x18]`/`[sp,#0x20]`/`[sp,#0x28]` 的 6 个字节 | 观察：三条出口各写不同的偏移对（空表写 `+0x0/+0x8`、近尾写 `+0x10/+0x18`、主路径写 `+0x20/+0x28`，`0x100060cd8/0x100060cdc`、`0x100060df4/0x100060dfc`、`0x100060ddc/0x100060de4`）。函数内无读出 ⇒ 本轮判为**死存**（编译器为 `Optional` 临时槽生成的初始化），但未做数据流证明。 |

---

## 7. 本轮脚本与产物（全部在 `/tmp/txtr/`）

| 文件 | 作用 |
|---|---|
| `r222_lib.py` | fstart 边界查询（`fn_of`/`fend`/`fsize`）+ rg 加速的区间取行 `rows(lo,hi)` + `callers(target)`（**不把 full.asm 读进内存**，规避 2.4M 行导致的 MemoryError） |
| `r222_dump.py` | 带注释反汇编（adrp+add 字面量、adrp+ldr 解 GOT import（`r172_symref.slot_decode`）、x29 槽折叠、bl 目标名） |
| `r222_callees.py` | 区间内 `bl` 目标统计 + 间接调用列表 |
| `r222_strs.py` | adrp+add 字面量 / adrp+ldr GOT 解析扫描 |
| `r222_chain.py` | 调用者向上递归（bl 图） |
| `r222_type.py` | 上下文描述符名解析（Swift 类型名） |
| `r222_U1_strs.txt` | `0x10001f17c` 全部 adrp+add / GOT 命中（115 行） |
| `r222_U1_head.txt` | `0x10001f17c` 前 297 行带注反汇编（序言、`x19=sp` 帧、sret/self/arg 存档） |
| `r222_U2_60ca4.txt` | `0x100060ca4` 全 100 条带注反汇编 |
| `r222_U3_60838.txt` | `0x100060838` 全 209 条带注反汇编 |
| `r222_f80f8.txt` | `0x1000080f8` 全 151 条（格式枚举 → `"TXT"/"PDF"/"EPUB"/"AZW"/"AZW3"/"MOBI"`） |

复算命令（可直接重跑）：

```
python3 /tmp/txtr/r222_callees.py 0x100060ca4 fn      # U2：100 insns / 0 bl / 0 间接
python3 /tmp/txtr/r222_callees.py 0x100060838 fn      # U3：209 insns / 13 bl / 0 间接
python3 /tmp/txtr/r222_dump.py 0x100060ca4 fn
python3 /tmp/txtr/r222_dump.py 0x100060838 fn
python3 /tmp/txtr/r222_strs.py 0x10001f17c fn | rg '  add  '   # U1 字面量
python3 /tmp/txtr/r222_chain.py 0x10001f17c 2                   # U1 上层链
python3 /tmp/txtr/r222_dump.py 0x10005ace0 fn ; python3 /tmp/txtr/r222_dump.py 0x10005acfc fn   # U5
```

**下一步建议**：① 读 `0x1000619b0`（0x298，最早写 `geometry` 槽 `0x10006dbd0` 的函数）把 A/B 的物理含义（V2）定死；② 读 `0x100081ebc`/`0x100082648`/`0x10008283c` 三个 `0x100060838` 调用点的 `w1`/`d0`，确认节流是否真在别处生效（V3）；③ `0x10009859c`（R3 宿主）与 `0x10001f17c`（打印）共用宿主的这条线，建议在「打印/导出」专项里继续，不再占用 TOC 轮次。
