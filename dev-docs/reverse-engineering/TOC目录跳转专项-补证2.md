# TOC 目录跳转专项 · 补证 2（第 156 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，strip，VA = 0x100000000 + fileoff）。
工具：`/tmp/txtr/r156_ldr.py`（带寄存器跟踪的 adrp+ldr/add 扫描）、`/tmp/txtr/r156_rebases.json`（LC_DYLD_CHAINED_FIXUPS 全量 25766 条 rebase 解码）。

> 本文件为进行中草稿，随结论追加。

---

## 0. 先纠正上一轮交接里的一处字段串位（事实）

| 类型 | type descriptor | field descriptor | 字段 |
|---|---|---|---|
| `EbookNavigationItem` | `0x1009d763c` | `0x100aa2164` | `title:SS`、`path:SS`、`fragment:SSSg`、`depth:Si`（4 字段） |
| `EbookCatalogEntry` | `0x1009d7d58` | `0x100aa2f74` | `id:Si`、`title:SS`、`section:Si`、`depth:Si`、`fragment:SSSg`、`pdfPoint:?`（6 字段） |

依据：`meta_all.json`（`ptr=0x100ac518c, desc=0x1009d763c, name=EbookNavigationItem, fields=[title,path,fragment,depth], fielddesc=0x100aa2164`；`ptr=0x100ac522c, desc=0x1009d7d58, name=EbookCatalogEntry, fields=[id,title,section,depth,fragment,pdfPoint], fielddesc=0x100aa2f74`）。
结论：第 156 轮任务书里写的「EbookNavigationItem descriptor 0x1009d763c，字段 {id,title,section,depth,fragment,pdfPoint}」是两行串位；`{id,title,section,depth,fragment,pdfPoint}` 属于 `EbookCatalogEntry`。后续按实际字段名处理。

---

## 1. 从 chained fixups 解出指向 0x1009d763c 的全部数据 rebase（事实）

解析方式：`LC_DYLD_CHAINED_FIXUPS`（`dataoff=0xbb0000`），`dyld_chained_starts_in_image seg_count=5`，其中两段有链：
- seg 2 `__DATA_CONST`（`segment_offset=0xb18000`, `page_size=0x4000`, `page_count=13`, `pointer_format=6 = DYLD_CHAINED_PTR_64_OFFSET`）
- seg 3 `__DATA`（`segment_offset=0xb4c000`, `page_size=0x4000`, `page_count=25`, 同 format）

两段共解出 **25766** 条 rebase（非 bind）。其中目标为 `0x1009d763c` 的**恰好 2 条**：

| 落点 VA | 区段 | 字节原文（64 位小端） | 解码 |
|---|---|---|---|
| `0x100b181e8` | `__DATA_CONST.__got`（段内 +0x1e8） | `3c 76 9d 00 00 00 10 00` | target=0x9d763c(36bit)、high8=0、next=2、bind=0 |
| `0x100b1ee68` | `__DATA_CONST.__const`（段内 +0xa08） | `3c 76 9d 00 00 00 30 00` | target=0x9d763c、next=6、bind=0 |

周边（同 8 字节步长的连续 rebase 指针表）：

```
0x100b181a8 -> 0x1009d82b8   0x100b181b0 -> 0x1009d7cc0
0x100b181b8 -> 0x1009dc408   0x100b181c0 -> 0x1009db954
0x100b181c8 -> 0x1009db970   0x100b181d0 -> 0x1009d9258
0x100b181d8 -> 0x1009d9364   0x100b181e0 -> 0x1009d7f9c
0x100b181e8 -> 0x1009d763c   <-- EbookNavigationItem
0x100b181f0 -> 0x1009d859c   0x100b181f8 -> 0x1009dbd64
0x100b18200 -> 0x1009d9180   0x100b18208 -> 0x1009da728
0x100b18210 -> 0x1009d9214   0x100b18218 -> 0x1009d8274
```

即：`0x100b181e8` 是一张「Swift 类型上下文描述符指针表」中的一格（该段 `__DATA_CONST.__got` 起始 0x100b18000 长 0x6460，前 0xc00 字节多为 8 字节指针，既有代码指针如 `0x100b18000 -> 0x1001a4390`，也有上下文描述符指针）。

---

## 2. 谁引用这两个 rebase 落点（事实 + 未命中）

用 `/tmp/txtr/r156_ldr.py`（逐行跟踪 `adrp`/`add` 的寄存器值，遇 `bl/blr/br/ret` 清空；同时匹配 `ldr/ldur x|w, [base, #imm]` 与 `ldr x, [base, xIdx, lsl #n]` 两种形态）扫描 `/tmp/txtr/full.asm` 全量（101MB）：

| 目标 | 直接 `adrp+ldr` | `adrp+add` | 索引形态 `ldr [base, idx, lsl #3]` |
|---|---|---|---|
| `0x100b181e8`（__got 槽） | **0 命中** | 0 命中 | 0 命中（全 __got 范围的索引命中只有 `0x100b1d000`/`0x100b19000` 两个基址，见下） |
| `0x100b1ee68`（__const 格） | 0 命中 | 0 命中 | 0 命中 |
| `0x100b1ee60`（上一格，值 0x200） | — | **5 命中**（见 §3） | — |

说明：`0x100b181e8` 这个 GOT 槽在 `__text` 内**找不到任何静态装入点**（既无 adrp+ldr、无 adrp+add，也不是某个以 `__got` 内地址为基址的索引表成员）。因此仅凭静态数据无法把它接到某条代码边。

---

## 3. 第二个 rebase 落点 0x100b1ee68 所在结构与 5 个引用点（事实）

### 3.1 结构体原文（`__DATA_CONST.__const` 0x100b1ee38..0x100b1eec0）

```
0x100b1ee38  0000000000000038
0x100b1ee40  0000000000000038
0x100b1ee48  7fffffff02030007
0x100b1ee50  0000000000000000
0x100b1ee58  0020000000b1edf8   -> rebase 0x100b1edf8
0x100b1ee60  0000000000000200   <-- 代码以 adrp+add 取此地址
0x100b1ee68  00300000009d763c   -> rebase 0x1009d763c (EbookNavigationItem)
0x100b1ee70  0000001000000000
0x100b1ee78  0000003000000020   (两个 u32: 0x20, 0x30)
0x100b1ee80  001000000002b868   -> rebase 0x10002b868 (代码)
0x100b1ee88  0010000000028c7c   -> 0x100028c7c
0x100b1ee90  0010000000028ca4   -> 0x100028ca4
0x100b1ee98  0010000000028ce0   -> 0x100028ce0
0x100b1eea0  0010000000026318   -> 0x100026318
0x100b1eea8  0010000000028d4c   -> 0x100028d4c
0x100b1eeb0  0010000000028d90   -> 0x100028d90
0x100b1eeb8  0050000000028dd8   -> 0x100028dd8
```

同一区段存在**同构重复块**（每块含 `7fffffff02030007`、`0x200`、一个描述符指针 rebase、若干 32 位字段偏移、若干代码指针）：

| 块首（0x7fffffff02030007 所在） | 描述符指针格 | 指向描述符 |
|---|---|---|
| `0x100b1edb0` | `0x100b1edd0` | `0x1009d7620` |
| `0x100b1ee48` | `0x100b1ee68` | `0x1009d763c`（EbookNavigationItem） |
| `0x100b1eed0` | `0x100b1eef0` | `0x1009d7658` |

（`0x1009d7620`、`0x1009d763c`、`0x1009d7658` 三个描述符相邻，步长 0x1c；下一节会看到 `0x1009d7658` 的字段。）

### 3.2 引用 `0x100b1ee60` 的 5 个代码点与调用语义

用 adrp_map（`/tmp/txtr/adrp_map.pkl`，`target -> [(instr, kind)]`）查 `0x100b1ee60`：

| 指令地址 | 指令原文 | 所在上下文 / 结论 |
|---|---|---|
| `0x100027f94` | `add x1, x1, #0xe60`（前一条 `0x100027f90 adrp x1, 0x100b1e000`） | `0x100027f88..0x100027f98`: `adrp x0,0x10097a000; add x0,x0,#0x154` → **x0=0x10097a154**；`bl 0x100976f64` = `swift_getWitnessTable(conf, type)`；随后 `0x100027fa4 stlr x0,[x8]` 写入 `0x100b6d3d8`（__DATA 懒缓存） |
| `0x100028204` | `add x1, x1, #0xe60` | 同型：`0x1000281f8..0x100028208`，x0=`0x10097a0dc`，`bl swift_getWitnessTable`，结果 `0x100028214 stlr` 到 `0x100b6d418` |
| `0x100028c70` | `add x0, x0, #0xe60` | `0x100028c6c..0x100028c78`: `x0=0x100b1ee60; mov x1,#0; ret` —— 返回该「元数据/描述符」地址与 0 的 getter（典型 metadata/descriptor accessor） |
| `0x1000edf04` | `add x3, x3, #0xe60` | `0x1000edf10 bl 0x100976cd0` = `swift_arrayInitWithCopy`，第 4 参数 x3 = `0x100b1ee60`（元素元数据），即某 `[EbookNavigationItem]`-类数组的拷贝 |
| `0x100198c28` | `add x3, x3, #0xe60` | `0x100198c30 bl 0x100976cd0` = `swift_arrayInitWithCopy`，x3 同上 |

注：`0x100027f94 / 0x100028204` 两处把 `0x100b1ee60` 作为 `swift_getWitnessTable` 的 **type 参数**（第二参），而 `0x10097a154 / 0x10097a0dc` 是 conformance descriptor（见 §4）。这证明 `0x100b1ee60` 是「某个类型元数据」而非普通数据块，而该元数据块内部 +0x08 处就存着 `EbookNavigationItem` 的描述符指针（`0x100b1ee68`）。

`0x1000edf04` 与 `0x100198c28` 的 `swift_arrayInitWithCopy`（dst=x0, src=x1, count=x2, elementMetadata=x3）说明：**有代码在按 `0x100b1ee60` 这个元数据做数组拷贝**（候选：`Array<EbookNavigationItem>` 的复制/赋值）。这两处是本轮第一次出现「`EbookNavigationItem` → 元素类型 → 数组搬运」的代码级证据（具体宿主函数见 §5）。

---

## 4. 描述符 0x1009d763c 的非 rebase 相对引用（事实）

对全文件逐字节扫描 4 字节有符号相对量（`target = fieldVA + int32`，含带低 2 位 tag 的 relative-indirectable 形态），命中 `0x1009d763c` 共 **13 处**（去重后）：

| 字段 VA | 形式 | 区段 | 说明 |
|---|---|---|---|
| `0x1009d7634` | rel32 / rel_ind | `__TEXT.__constg_swiftt` | 描述符自身头部（descriptor 起始 0x1009d763c 往前 8 字节是 Parent 相对指针） |
| `0x1009d76e4` | rel32 | `__TEXT.__constg_swiftt` | 描述符之后紧邻的字段描述符/类型引用 |
| `0x1009ea612` | rel32 | `__TEXT.__swift5_typeref` | mangled-name 节点：`53 61 79 01 2a d0 fe ff 47` = `Say` + rel32 + `G`，即 **`Array<EbookNavigationItem>`** 的元素引用 |
| `0x1009ea652` | rel32 | `__TEXT.__swift5_typeref` | 同上，另一处 `Say...G` 节点 |
| `0x1009ea6b3` | rel32 | `__TEXT.__swift5_typeref` | 同上，第三处 |
| `0x100ac518c` | rel32 | `__TEXT.__swift5_types` | 类型注册表条目（`meta_all.json` 里的 `ptr`） |
| `0x100979a3c` | rel32 | `__TEXT.__const` | conformance descriptor `0x100979a38` 的 **+4（Parent）** |
| `0x10097a0e0` | rel32 | `__TEXT.__const` | conformance descriptor `0x10097a0dc` 的 **+4（Parent）** |
| `0x10097a158` | rel32 | `__TEXT.__const` | conformance descriptor `0x10097a154` 的 **+4（Parent）** |

三个 conformance descriptor 均在 `__TEXT.__swift5_proto` 有登记项（该节 0x100ac33d8 长 0x1d40，共 1872 条 rel32）：

| conformance descriptor | `__swift5_proto` 登记槽 | 代码引用点（adrp+add） |
|---|---|---|
| `0x100979a38` | `0x100ac3428` | 未在 adrp_map 中命中该地址（邻近 `0x100979a60` 被 `0x1000290a8` add 引用） |
| `0x10097a0dc` | `0x1000281fc`（add）/ `0x100028208 bl swift_getWitnessTable` | `0x100ac34a8` |
| `0x10097a154` | `0x100027f8c`（add）/ `0x100027f98 bl swift_getWitnessTable` | `0x100ac34b4` |

即：**`EbookNavigationItem` 有 3 个协议一致性（conformance），并且其中 2 个的 witness table 由两条懒获取函数（`0x100027f80`、`0x1000281f0`）通过 `swift_getWitnessTable(conf, 0x100b1ee60)` 缓存到 `0x100b6d3d8` / `0x100b6d418`。**

---

## （以下为进行中，待补：协议名解析、宿主函数边界、UI → targetFragment 判定）

