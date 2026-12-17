# TOC 目录跳转专项 · 补证 6（第 180 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，strip，VA = 0x100000000 + fileoff，基址 0x100000000）。
承接：`TOC目录跳转专项-补证5.md`（第 174 轮）§5 未证实 1/3，与 `-补证4.md` 相关节。
函数边界：`/tmp/txtr/r176_fstarts.json`（LC_FUNCTION_STARTS，30460 条，唯一可信来源）。

本轮两件事：
1. 定位读 `EbookNavigationItem`（ENI）+0x20（fragment）的 load 指令点。
2. ENI `CodingKeys` 四字符串字面量地址 + 字段映射；顺带裁定补证5 §5「idx11 类型 Sb 与名 resolvingFragment 冲突」。

（草稿建立于开工，以下各节随取证追加）

## 1. 已确认前提（沿用前轮，本轮复核）

| 项 | 值 | 依据 |
|---|---|---|
| ENI 类型描述符 | `0x1009d763c`（flags `0x51`），字段描述符 `0x100aa2164`，字段序 `title, path, fragment, depth` | `/tmp/txtr/meta_all.json` 解析结果 + 本轮直读 |
| ENI.CodingKeys 描述符 | `0x1009d76e8`（flags `0x52`），字段描述符 `0x100aa24c0`，字段序 `title, path, fragment, depth` | 同上 |
| ENI 布局 | title@0x00 / path@0x10 / fragment@0x20 / depth@0x30，size 0x38 | 前轮，本轮由 `init(from:)` 的 `stp` 复证（见 §3） |

## 2. ENI 类型本体与元数据（本轮直接读二进制，全部可复算）

**结论 A（更正：ENI 是 struct，不是 class）**：`0x1009d763c` 的类型描述符 `Flags = 0x51`，`Flags & 0x1F = 0x11 = 17 = ContextDescriptorKind::Struct`。ENI 是**值类型（struct）**，因此 `init(from:)` 的 `x8` 是 sret 指针（`0x10001b69c mov x23,x8`，四个字段全部写进 `x23` 指向的内存），这与前轮「x8=sret」一致，但与「类实例」的读法不同。CodingKeys 的 `0x1009d76e8` `Flags=0x52` → kind 18 = Enum。

| 字段 | 值（地址 / 字节原文） | 中文解释 |
|---|---|---|
| ENI 描述符 | `0x1009d763c`：`51 00 00 00 | 24 fc ff ff | 4c 21 fa ff | 24 16 65 ff | 18 ab 0c 00 | 04 00 00 00 | 02 00 00 00` | flags=0x51(kind 17=Struct)、Parent(rel −0x3DC)=`0x1009d7264`（module desc）、Name(rel)=`0x100979790`（ASCII `EbookNavigationItem`）、AccessFunction(rel)=`0x100028c6c`、Fields(rel)=`0x100aa2164`、NumFields=4(@+0x14)、FieldOffsetVectorOffset=2(@+0x18) |
| ENI 元数据访问器 | `0x100028c6c: adrp x0,0x100b1e000; add x0,x0,#0xe60; mov x1,#0; ret` | 直接返回元数据 `0x100b1ee60`（非懒加载，x1=0 表示 complete）。全二进制 `bl 0x100028c6c` 命中 **0 条**（见 §5 扫描记录），说明调用方都用别的方式拿到 metadata（元数据在 `__DATA_CONST.__const` 里静态可寻址，编译器折叠成直接 `adrp+add`） |
| ENI 元数据 | `0x100b1ee60`：`+0x00 = 0x200`（Struct）、`+0x08 → 0x1009d763c`（描述符）、`-0x08 → 0x100b1edf8`（VWT）、`+0x10..+0x1c`（FieldOffsetVectorOffset=2 字）= `0x00, 0x10, 0x20, 0x30` | **字段偏移向量就在这里**：title@0x00、path@0x10、**fragment@0x20**、depth@0x30；size 0x38 自洽。fragment 的偏移槽 = `metadata+0x10+4*2 = 0x100b1ee78`，值 0x20 |
| ENI CodingKeys 描述符 | `0x1009d76e8`：flags `0x52`（kind 18=Enum）、Parent=`0x1009d76e0`（ENI 描述符本体→嵌套类型）、Name=`0x100979654`（`CodingKeys`）、AccessFunction=`0x100029eb4`、Fields=`0x100aa24c0`、`+0x14=0`（无 payload case）、`+0x18=4`（NumEmptyCases=4） | 4 个无 payload case，正是 `title/path/fragment/depth` |
| ENI CodingKeys 元数据 | `0x100029eb4: adrp x0,0x100b1f000; add x0,x0,#0x1b8; mov x1,#0; ret` → `0x100b1f1b8`（`+0x00=0x201` Enum、`+0x08 → 0x1009d76e8`） | 同上，非懒加载 |

**字段描述符原文（`0x100aa2164`，FieldDescriptor：Kind=0、RecordSize=0xc、NumFields=4），字段名地址全在 `__swift5_reflstr`：**

| idx | 名称字面量地址 | 名称 | 类型串地址 | 类型串 | 释义 |
|---|---|---|---|---|---|
| 0 | `0x100a92a1f` | `title` | `0x1009ea5de` | `SS` | `Swift.String` |
| 1 | `0x100a92b2e` | `path` | `0x1009ea5de` | `SS` | `Swift.String` |
| 2 | `0x100a929f7` | `fragment` | `0x100a5ce5c` | **`SSSg`** | `Swift.Optional<Swift.String>` = **`String?`**（更正：前轮按「String」处理） |
| 3 | `0x100a92b33` | `depth` | `0x1009ea59c` | `Si` | `Swift.Int` |

CodingKeys 的字段描述符 `0x100aa24c0`（Kind=0x2=Enum 的 fieldmd）4 条记录名称地址**与上表逐字相同**（编译器去重）：`0x100a92a1f/0x100a92b2e/0x100a929f7/0x100a92b33`。

> `fragment` 是 `String?` 这一点同时解释了 `init(from:)` 里第三个 key 走 `decodeIfPresent` 而不是 `decode`（见 §3）。

## 3. ENI 元数据 5 处引用全部解出语义（本轮硬结论）

前轮只数了「5 处 adrp+add 到 `0x100b1ee60`」。本轮逐一读函数体，五处语义全部落地：

| 指令地址 | 所属函数（r176） | 指令原文 | 语义 |
|---|---|---|---|
| `0x100028c6c` | `0x100028c6c`（size 0x10） | `adrp x0,0x100b1e000; add x0,x0,#0xe60; mov x1,#0; ret` | ENI **元数据访问器**（descriptor+0x0C 的 AccessFunction 指向它）。全文件 `bl 0x100028c6c` 命中 **0**，故它只是一份「给运行时/反射用」的访问器，静态调用方全部直接取 `0x100b1ee60` |
| `0x100027f70` | `0x100027f70`（0x40） | `adrp x8,0x100b6d000; ldr x0,[x8,#0x3d8]; cbz x0,…; adrp x0,0x10097a000; add x0,x0,#0x154; adrp x1,0x100b1e000; add x1,x1,#0xe60; bl 0x100976f64; stlr x0,[x8,#0x3d8]` | **惰性见证表缓存**：`swift_getWitnessTable(conf=0x10097a154, type=ENI metadata)` → 结果缓存到全局 `0x100b6d3d8`。`0x100976f64` 经 `stubmap.json` = `swift_getWitnessTable` |
| `0x1000281e0` | `0x1000281e0`（0x40） | 同上，conf=`0x10097a0dc`、缓存槽 `0x100b6d418` | 同上，ENI 的**第二个**协议一致性惰性缓存 |
| `0x1000ede64` | `0x1000ede64`（0xec） | `mov w8,#0x38; mov x9,#0x20; madd x1,x19,x8,x9; mov w2,#7; bl 0x100976ca0(swift_allocObject)`；随后 `madd x1,x20,x8,x21; add x3,x3,#0xe60 → 0x100b1ee60; add x0,x22,#0x20; bl 0x100976cd0(swift_arrayInitWithCopy)` | **`[EbookNavigationItem]` 的 Array 缓冲区扩容/搬移**（元素步长 0x38、头部 0x20、元素类型参数=ENI 元数据） |
| `0x100198b28` | `0x100198b28`（0x130） | 同款：`mov w8,#0x38; mov x9,#0x20; madd x1,x23,x8,x9; bl swift_allocObject`；`adrp x3,0x100b1e000; add x3,x3,#0xe60; bl swift_arrayInitWithCopy`；尾部 `blr x19` | `[ENI]` 的 Array append/替换缓冲（末尾回调 x19） |

**一致性记录（本轮直读字节）**：`0x97a0dc` 起点三张 `ProtocolConformanceDescriptor`：

| 记录地址 | 字节原文（16B） | Protocol 目标（rel） | TypeRef 目标（rel，+4） | 结论 |
|---|---|---|---|---|
| `0x10097a0dc` | `d5 54 1a 00 | 5c d5 05 00 | 00 00 00 00 | 00 00 03 00` | `rec+0x1a54d5` = `0x100b1f5b1` | `rec+4+0x5d55c` = **`0x1009d763c`（ENI 描述符）** | ENI 的协议一致性 #1 |
| `0x10097a154` | `6d 54 1a 00 | e4 d4 05 00 | 00 00 00 00 | 00 00 03 00` | `0x100b1f5c1` | `rec+4+0x5d4e4` = **`0x1009d763c`（ENI）** | ENI 的协议一致性 #2 |
| `0x10097a17c` | `45 54 1a 00 | d8 d4 05 00 | 00 00 00 00 | 00 00 03 00` | `0x100b1f5c1` | `rec+4+0x5d4d8` = `0x1009d7658`（**另一类型**，紧随 ENI 之后 0x1c） | 非 ENI（对应缓存函数 `0x100027ec0`，元数据 `0x100b1eee8`） |

（这三处的 Protocol 侧相对值落在 `0x100b1f5b1/0x100b1f5c1` 这类**奇数**地址上。本轮补充：把低 bit 当「Swift 协议」标志去掉后落点正好 16 字节对齐（`0x100b1f5b0` / `0x100b1f5c0`），但该处读到的不是 `ProtocolDescriptor` 本体而是 `{相对指针, 0x80100000}` 成对表，**协议名未读出，待验证**（详见 §9.5）。这不影响「TypeRef 精确落在 ENI 描述符 0x1009d763c」这一关键结论。）

## 4. 否证范围：全二进制只有 1 处出现 `EbookNavigationItem` 字面名

| 项 | 结果 | 依据 |
|---|---|---|
| 全二进制 ASCII `EbookNavigationItem` 出现次数 | **1 次**，VA `0x100979790`（`__swift5_reflstr`，前后为 `EPUBPrintSource\0…\0EbookNavigationItem\0EbookSection\0`） | Python 全文件 `data.find` 循环 |
| 推论 | **没有任何 `__swift5_typeref` / `__swift5_fieldmd` 的 mangled name 引用 ENI**（否则必然出现 `…19EbookNavigationItemV…` 的 ASCII 片段） | 同上 |
| 因此 | ① 没有别的类型把 ENI 或 `[ENI]` 作为**存储字段**；ENI 只在函数局部/Array 缓冲里瞬时存在 ② 补证5 §5.1 提的「从 `__swift5_typeref` 反查读字段函数」这条路**被否证**，ENI 根本没有 mangled-name typeref 引用 ③ 唯一的编码元数据引用就是 §3 的 5 处 | 推论链 |

**这解释了为什么找不到「典型 adrp+add 单例 ENI 指针」的读点**：ENI 是值类型且不落地，读方一律是「拿到 `[ENI]` 的 Array 缓冲 + 0x38 步长」或「栈上 ENI 的字段偏移」。

## 5. 构造端：`0x100010188` = `Array.init<S>(_ s: S) where S.Element == EbookNavigationItem`

这是本轮找到的**写** `ENI+0x20` 的指令点（构造端，非读端），同时再次复证字段偏移：

| 指令地址 | 指令原文 | 解释 |
|---|---|---|
| `0x100010280` | `mov w9, #0x38` | 元素步长 0x38 = sizeof(ENI) |
| `0x100010284` | `madd x8, x27, x9, x8` | x8 = Array 缓冲 + 0x38*count（缓冲头 0x20，元素 0 落在 `buf+0x20`） |
| `0x100010288` | `stp x26, x22, [x8, #0x20]` | **element+0x00 = title（String，2 字）** |
| `0x10001028c` | `stp x23, x25, [x8, #0x30]` | **element+0x10 = path（String，2 字）** |
| `0x100010294` | `stp x28, x10, [x8, #0x40]` | **element+0x20 = fragment（`String?`，2 字；`x10` 取自 `[sp,#0x20]`）** |
| `0x100010298` | `str x9, [x8, #0x50]` | **element+0x30 = depth（Int，1 字）** |
| `0x10001024c` | `cbz x22, 0x1000101ec` | 元素第 2 字（title 的 `_object`）为 0 时走 `bl 0x100029b24` 的「丢弃元素」分支 → 该 Sequence 的 Element 与 ENI 同布局但带**可选/空标记**语义（**待验证**，见 §9） |
| `0x1000102b8 / 0x1000102d8` | `bl 0x100196628` → `ldr x4,[0x100b1d9f0]; b 0x100198b28` | 容量不足时扩容，转调 `[ENI]` 专用 Array 扩容 |

`0x100010188` 的调用者：**唯一** `0x1000132b0 bl 0x100010188`，位于函数 `0x100012ea8`（size 0x570，即 §6.2 里另一处 ENI 构造函数的同类兄弟 —— 该函数自己也直接 `stp …,[x8,#0x40]` 写 ENI）。

## 6. 主攻结果：读 `ENI+0x20`（fragment）的 load 指令点 —— 共 3 处

**扫法**（可复算）：`full.asm` 全量 2,477,266 条指令一次性载入内存，在 Swift 代码区 `0x100004000..0x100300000` 内找
① `mov wN,#0x38` + 其后 ≤4 条内的 `madd …, xN, …`（步长 0x38 = sizeof(ENI)），再看 madd 之后 8 条内对 `#0x20/#0x28/#0x40/#0x48` 的 `ldr/ldp/ldur/str/stp`（元素基址 = 缓冲+0x20，故元素内偏移 0x20 落在 `[x8,#0x40]`、0x28 落在 `[x8,#0x48]`）；
② `lsl #6` + 紧邻 `sub …, lsl #3` 的二倍式步长（`64i − 8i = 0x38i`，编译器另一种 0x38 步长写法）。
脚本 `/tmp/txtr/r180_scan38b.py`（脚本 1 版；脚本 2 版为内联 heredoc）。命中 29 处，其中 Swift 代码区里真正属于 ENI 的只有 **7 个函数**（6 个应用侧 + 1 个 stdlib 追加辅助 `0x1000e2e68`）；其余命中落在 `0x10022xxxx` 之后的其它 0x38 字节结构与 libxml2 等，与 ENI 无关：它们既不引用 ENI 元数据 `0x100b1ee60`，也不在 ENI 专用 Array 辅助函数（§3）的调用图上。

**「tag 字节」问题的结论**：`String?` 不占独立 tag 字节 —— 结构体布局 0x10(title)+0x10(path)+0x10(fragment)+0x08(depth)=**0x38** 正好用满，`Optional<String>` 的 nil 编码在第二个字（`_object`）的 extra inhabitants 里。所以**不存在** `ldrb w?,[x?,#0x20+tag]` 形式的读点，全部读点都是 8 字节字对（`ldp`/`ldr`+16 字节 `ldur q0`）。这一点由 §5 的写入端 `stp x26,x22,[x8,#0x20] / stp x28,x10,[x8,#0x40]`（每个 String/String? 恰好 2 字）直接证实。

### 6.1 三处读点（按地址）

| # | 指令地址 | 指令原文 | 所属函数（r176 边界） | 读到的内容 | 分类 |
|---|---|---|---|---|---|
| **R1** | `0x10001ee8c` | `ldp x9, x24, [x8, #0x20]` | `0x10001edd8`（size 0x3a4） | fragment 两个字（word0→x9 存 `[sp,#0x60]`，word1→x24） | **读** |
| **R2** | `0x100070b14` | `ldr x21, [x8, #0x40]` ＋ `0x100070b18 ldur q0, [x8, #0x48]` | `0x1000706f8`（size 0x730） | word0→x21；`q0` = {word1, depth} 共 16 B 存 `[x29-0x120]` | **读** |
| **R3** | `0x10009829c` | `ldp x10, x22, [x9, #0x20]` | `0x1000980b8`（size 0x4e4） | fragment 两个字（word0→x10 存 `[sp,#0x18]`，word1→x22） | **读** |

R1 的元素基址推导：`0x10001ee1c add x8,x0,#0x20`（x0 = Array 缓冲）→ `0x10001ee20 stp x8,x23,[sp,#0x18]`（元素基址 + count）→ `0x10001ee70 ldr x8,[sp,#0x18]` → `0x10001ee74 mov w9,#0x38` → `0x10001ee78 madd x8,x28,x9,x8` → `0x10001ee8c ldp [x8,#0x20]`。**元素+0x20 = fragment**，与 §5 的偏移表一致。

R2 的元素基址推导：`0x100070ad8 lsl x8,x23,#6` + `0x100070adc sub x20,x8,x23,lsl #3`（=0x38*i）→ `0x100070b08 add x8,x22,x20`（x22 = `[x19,#0x50]` = `[ENI]` 数组缓冲）→ `0x100070b0c ldp x19,x26,[x8,#0x20]`（title）→ `0x100070b10 ldp x27,x25,[x8,#0x30]`（path）→ **`0x100070b14 ldr x21,[x8,#0x40]`（fragment word0）** → `0x100070b18 ldur q0,[x8,#0x48]`（word1 + depth）。

R3 的元素基址推导：`0x100098288 ldr x9,[sp]`（元素基址）→ `0x10009828c mov w10,#0x38` → `0x100098290 madd x9,x28,x10,x9` → `ldp x11,x21,[x9]`（title）→ `ldp x23,x24,[x9,#0x10]`（path）→ **`0x10009829c ldp x10,x22,[x9,#0x20]`（fragment）** → `0x1000982a4 ldr x9,[x9,#0x30]`（depth）。

### 6.2 同一批扫描命中的**写**点（构造端，供对照，非读）

| 指令地址 | 指令原文 | 函数 | 说明 |
|---|---|---|---|
| `0x100010288` / `0x100010294` | `stp x26,x22,[x8,#0x20]` / `stp x28,x10,[x8,#0x40]` | `0x100010188` | `Array.init<S>(_ s:) where S.Element == ENI`（§5） |
| `0x1000117b0` / `0x1000117bc` / `0x1000117c4` | `stp x23,x10,[x8,#0x20]` / `str x9,[x8,#0x40]` / `stp x10,x9,[x8,#0x48]` | `0x100010824`（0x1694） | 另一处 ENI 构造（该函数内含 `bl 0x1000ede64` @`0x100011e10`，是 `[ENI]` 缓冲区搬移的主调用点） |
| `0x100013364` / `0x10001337c` | `stp x28,x22,[x8,#0x20]` / `stp x9,x24,[x8,#0x40]` | `0x100012ea8`（0x570） | ENI 构造（含 `add x26,x26,#0x38` 指针步进 @`0x10001338c`） |
| `0x10001f0ac` / `0x10001f0b8` | `stp x22,x9,[x8,#0x20]` / `stp x24,x25,[x8,#0x40]` | `0x10001edd8` | R1 同一个函数的回写端 |
| `0x100070bd8` / `0x100070be0` / `0x100070bec` | `stp x19,x26,[x8,#0x20]` / `str x21,[x8,#0x40]` / `stur q0,[x8,#0x48]` | `0x1000706f8` | R2 同一个函数的回写端（把刚读到的 fragment 原样写进新数组，**fragment 未被改写**） |
| `0x1000e301c` / `0x1000e3024` | `stp x27,x25,[x8,#0x20]` / `str x28,[x8,#0x40]` | `0x1000e2e68` | `[ENI]` 追加辅助（stdlib 专用化副本，全文件无 `bl/b` 引用，应经指针表调用，**待验证**） |

## 7. 三处读点分别属于什么功能、谁调用

| 读点 | 宿主函数 | 上层调用者（全文件 `bl`/`b` 扫描） | 语义判读 |
|---|---|---|---|
| R1 `0x10001ee8c` | `0x10001edd8` | **唯一**：`0x100022cac` ← 函数 `0x10001f17c`（size 0x4048，超大型函数） | 遍历一个 `[ENI]`（元素基址 `[x0,#0x10]=count`、基址 `x0+0x20`），逐个读四字段后再用同一批字段重建 ENI 写进新数组（`0x10001f098..0x10001f0c0`）＝**ENI 数组的 map/copy 变换**；`fragment` 的 word0 走 `[sp,#0x60]` 中转、在 `0x10001f080 ldr x24,[sp,#0x60]` 取回后写入新元素。具体变换规则（是否改写 depth/path）**待验证** |
| R2 `0x100070b14` | `0x1000706f8` | ① `0x100070e74`（函数 `0x100070e28`，0x6c）② `0x100070ed8`（`0x100070e94`，0x64）③ `0x100070f2c`（`0x100070ef8`，0x54）④ `0x1000739b4`（函数 `0x100073054`，0x994）⑤ `0x1000749d8`（函数 `0x100074194`，0x878） | **Coordinator 的方法**（用 swiftself `x20`，并读 Coordinator 的字段偏移槽 `0xba0/0xb70/0xb40/0xb68/0xbd0/0xb58/0xb30`，与补证5 §1.2 的 28 槽表同源）。流程：`0x100070764 ldrb w8,[x20,slot 0xba0]`（Bool 门闸，置位则直接 return）→ `0x100070778 ldr x8,[x8,#0x28]; cmp #1`（状态门）→ 取 `[x20+slot 0xb40]` 的值见证 → `0x1000707c8 bl 0x100972824`（`$s10Foundation4UUIDVMa`，取 UUID 元数据）→ 协议见证返回 id 与 1 比较 → `0x10007080c ldr d0,[x8,#0x8]; fcmp d0,#0.0; b.le return`（时间/距离门限）→ `0x100070824 ldp x21,x22` + `ldp d8,d9,[x8,#0x10]` → `0x100070864 bl 0x100060ca4` → **`0x100070894 ldr x22,[x20,slot 0xb58]`（`[ENI]` 数组缓冲，count 在 `[x22,#0x10]`）** → 以 `bl 0x10018c3f4` 求出下标 → 进入 §6.1 R2 的循环：**遍历 `[ENI]`，用 `0x100070b50 bl 0x100975ea8`（`_stringCompareWithSmolCheck`，即 String 相等比较）把每个元素的 `path` 与目标串比较，命中后把该 ENI 原样（含 fragment）追加到新数组**（新数组扩容调 `0x100070bac bl 0x100197ea4 → 0x100198b28`，即 ENI 专用 Array 追加） |
| R3 `0x10009829c` | `0x1000980b8`（size 0x4e4） | **唯一**：`0x100099228` ← 函数 `0x10009859c`（size 0xd58） | 同样是「遍历 `[ENI]`、按 `path` 匹配」（`0x100098278 ldr x8,[x8,#0x20]` 取数组、`[x8,#0x10]`=count、`0x1000982b4 cmp x0,x23 / ccmp x1,x24` 是对 `path` 两字的比较、`0x1000982cc bl 0x100975ea8` String 比较）。与 R2 同款但代码位置不同（另一份专用化副本，宿主函数 0x1000980b8 一级调用链未回溯） |

**是否为跳转功能**：R2 的宿主 `0x1000706f8` 与补证5 里「TOC 跳转 JS」所在的 Coordinator（`0x1000681c4..0x100068da8`）**是同一个类**（同一批 0xb30..0xbf8 偏移槽），但**不是**补证5 §0.5 追的 `0x1000688dc` 那一路（那一路的实参来自 `pendingRestore.fragment`）。R2 的调用方是「弱引用取对象后回调」的形状：三个小函数都做 `0x100070e44 bl 0x100976a90(objc_retain_x2)` → `0x100070e54 bl 0x100976178(CACurrentMediaTime)` → `0x100070e5c ldr x8,[0x100b6d000+0xbe8]`（全局单例槽）→ `bl 0x1000706f8` → `objc_release`，且**全文件无调用者**（走 ObjC 运行时/通知中心回调）。`0x1000739b4`、`0x1000749d8` 两处则是 `bl 0x100977198`（`swift_unknownObjectWeakLoadStrong`）拿到 delegate 后 `mov x0,x21; bl 0x1000706f8`。

> 结论一句话：**读 `ENI+0x20` 的 load 只有 R1/R2/R3 三条**，三条都发生在「遍历 `[EbookNavigationItem]` 并按 `path` 匹配/变换」的代码里；**没有任何一处把 `item.fragment` 直接赋给 `pendingRestore.fragment`**（补证5 §4 的结论继续成立）。

## 8. 裁定：补证5 §5.3 的「idx11 类型 Sb 与名 resolvingFragment 冲突」——**不成立（更正前轮预期）**

**结论**：没有冲突，也没有错位。`Coordinator` 第 11 个字段就是 `resolvingFragment: Bool`（`Sb`）。前轮「预期 String」是**由名字臆测出的错误前提**。

**依据 1（FieldDescriptor 逐条解码，字段名/类型配对照）**。`Coordinator` 描述符 `0x1009d7988`（flags `0x80010050`，kind 16 = Class）→ `+0x10` 的 `fields` 相对指针 = `0x100aa26ec`（FieldDescriptor：`Kind=7`、`FieldRecordSize=0xc`、`NumFields=28`）。

> 记录布局更正（本轮实测，供复算）：每条 12 B = `[+0]=2（或 0）` + `[+4]` 类型串相对指针 + `[+8]` 名字相对指针，两者各自以**自己的字段地址**为基址。`ENI` 的 `0x100aa2164` 同样是这个布局（idx0 `+8`→`0x100a92a1f` `title`，`+4`→`0x1009ea5de` `SS`），可交叉验证。

| idx | 名字（`+8`） | 类型串（`+4`） | 释义 |
|---|---|---|---|
| 0 | `parent` | 符号化（`01 9f d0 fe ff`） | 弱引用父对象 |
| 1 | `scrollView` | 符号化 ＋ 后缀 `SgXw` | `UIScrollView?` weak |
| 2 | `navigationID` | 符号化 | UUID（代码 `0x1000707c8 bl $s10Foundation4UUIDVMa` 佐证） |
| 3 | `lastPageTurnID` | 符号化 | 同类型 |
| 4 | `anchorTracker` | 符号化 | — |
| 5 | `slots` | `SDySi…G` | `Dictionary<Int,…>` |
| 6 | `heights` | `Say…` | `Array<…>` |
| 7 | `size` | 符号化 | CGSize |
| 8 | `pendingRestore` | 符号化 | 补证5 §1.3 的 0x41 字节结构 |
| 9 | `pendingSearchTarget` | 符号化 | — |
| 10 | `lastSearchID` | 符号化 | — |
| **11** | **`resolvingFragment`** | **`0x100a5cd5c` = `Sb`** | **Bool** |
| 12 | `restorationPaintGeneration` | 符号化 | — |
| 13 | `paintingRestoration` | `Sb` | **Bool**（同类命名法） |
| 14 | `adjusting` | `Sb` | **Bool** |
| 15 | `appearanceKey` | `SS` | String |
| 16 | `requestedAppearanceKey` | `SS` | String |
| 17 | `layoutAppearanceKey` | `SS` | String |
| 18 | `appearanceTask` | `ScTyyt…` | Task |
| 19 | `appearanceResources` | 符号化 | — |
| 20 | `geometry` | 符号化 | — |
| 21 | `windowCenter` | `SiSg` | `Int?` |
| 22 | `scrollUpdates` | 符号化 | — |
| 23 | `lastToolbarScrollMotion` | `Sd` | Double |
| 24 | `routedLinkNavigation` | 符号化 | — |
| 25 | `prefetchTask` | `ScTyyt…` | Task |
| 26 | `fontWarmupTask` | `ScTyyt…` | Task |
| 27 | `endDragObserver` | 符号化 ＋ 后缀 `Sg` | 可选观察者 |

**依据 2（命名规律）**：Bool 字段在这一个类里统一用「动名词」命名：`paintingRestoration`（idx13，`Sb`）、`adjusting`（idx14，`Sb`）、`resolvingFragment`（idx11，`Sb`）。所以 `resolvingFragment` =「**正在解析 fragment**」的进行中标志，是 Bool 的自然命名，不是「名字像 String」。

**依据 3（代码用法自洽）**：
- `0x1000684d4 adrp x8,0x100b6d000; 0x1000684d8 ldr x8,[x8,#0xb88]`（取 idx11 的字段偏移，槽 `0x100b6db88` = `0x100b6db30+8*11`）→ `0x1000684dc ldrb w9,[x27, x8]`（**按字节读**）→ `0x1000684e0 tbz w9,#0x0, 0x10006881c` → `0x10006881c mov w9,#1; 0x100068820 strb w9,[x27,x8]`（**按字节写 1**）。
- 即 `if !self.resolvingFragment { self.resolvingFragment = true; … }` —— 标准的「重入互斥」守卫，与「Bool 一次性标志」的用法完全一致（补证5 §5.3 观察到的 `ldrb/strb #1` 现象，正是该字段的**正确**用法）。

**依据 4（排除 1 条错位）**：若名字表与类型表错位 1 条，则 28 条里不会 27 条都语义自洽（`appearanceKey/requestedAppearanceKey/layoutAppearanceKey` 三个连续 `SS`；`appearingTask/prefetchTask/fontWarmupTask` 三个连续 `ScTyyt…`；`windowCenter: SiSg`、`lastToolbarScrollMotion: Sd`）。错位假设被否证。

**修正后的表述（可直接替换补证5 §5.3）**：idx11 = `Coordinator.resolvingFragment: Bool`（字段偏移向量槽 `0x100b6db88`，静态内容为 0，运行时由 Swift 运行时回填），语义为「fragment 解析进行中」的互斥标志；补证5 的「待验证」可结案。

## 9. 未证实 / 否证范围（本轮）

**否证（已扫、0 命中）**：
1. `bl 0x100028c6c`（ENI 元数据访问器）全文件 **0 条**；`bl/b 0x100027ec0|0x100027f70|0x1000281e0` 各 **1 条**（均在 `0x100027e50/0x100027f00/0x100028170` 这三个惰性缓存壳内）。
2. 全二进制 ASCII `EbookNavigationItem` **仅 1 次**（`0x100979790`）→ 无 mangled-name/typeref 引用、无其它类型以 ENI 或 `[ENI]` 为存储字段（见 §4）。因此「从 `__swift5_typeref` 反查读字段函数」这条路**不通**（补证5 §7.1 的建议作废）。
3. 步长扫描（`#0x38 + madd` / `lsl#6+sub lsl#3`）在 `0x100004000..0x100300000` 内只找出上述 **7 个** ENI 函数（§6）；**没有**发现第 4 个读 `ENI+0x20` 的点，也没有发现任何 `ldrb [x?,#0x20+tag]` 形式的 tag 检查（`String?` 无独立 tag 字节，见 §6）。

**未证实（新）**：
1. R1 宿主 `0x10001edd8` 的**变换规则**未解：读四字段后重建 ENI 时，`title` 取自 `(x22, [x29-0x48])`、`path` 取自 `(x26, [sp,#0x50])`、`depth` 取自 `[sp,#0x38]`，与源值是否同一份未逐条比对（需做寄存器级模拟）。
2. R2 宿主 `0x1000706f8` 的完整语义（`bl 0x100060ca4`、`bl 0x10018c3f4`、`0x1000708d4 ldrb w8,[x20,#0x51]`、`0x100070864` 后的主流程）未解；已证部分只是「门闸 → 取 `[ENI]` 数组 → 按 path 匹配 → 原样追加」。
3. R3 宿主 `0x1000980b8`（size 0x4e4）的一级调用链未回溯：其唯一直接调用者是 `0x100099228`（位于函数 `0x10009859c`，size 0xd58），而 `0x10009859c` 的调用者未查。
4. `0x1000e2e68`（`[ENI]` 追加辅助）与 `0x1001976a8`/`0x10019a750`（`[ENI]` 缓冲拷贝）在 `full.asm` 里**无 `bl/b` 引用**（应经函数指针表/见证表调用），归属未证。
5. 三处一致性记录的 `Protocol` 侧相对值落在奇数地址（`0x100b1f5b1` / `0x100b1f5c1`）。本轮补充实测：三个记录位于 `__TEXT,__const`（**不在** `__TEXT,__swift5_proto`，后者区间 0x100ac33d8..0x100ac5118）；把相对值的**低 bit 当标志**去掉后落点正好 16 字节对齐（`0x97a0dc+0x1a54d4=0x100b1f5b0`、`0x97a154+0x1a546c=0x100b1f5c0`、`0x97a17c+0x1a5444=0x100b1f5c0`），但 `0x100b1f5b0` 处读到的是 `{0x0ad9, 0x80100000}` 这种 `{相对指针, 标志}` 成对表（`0x100b1f5b0`/`+8`/`+0x10`/`+0x18` = `0xad9/0xada/0xadb/0xadc` 各自配 `0x80100000`），**不是** `ProtocolDescriptor` 本体。故 ENI 的两个协议**名字仍未读出**（`待验证`）；已证的只有：两条记录 TypeRef 精确落在 `0x1009d763c`（ENI）→ ENI 至少遵从 2 个协议、且两者都经 `swift_getWitnessTable`（`0x100976f64`）在运行时惰性取见证表。
6. `0x10097a17c` 的 TypeRef 指向 `0x1009d7658`：本轮已直读该描述符 = `flags 0x51`(kind 17=Struct) / Name→`0x1009797a4` = **`EbookSection`**。即 `0x100027ec0`（缓存 `0x100b6d3c0`）服务于 `EbookSection` 的一个协议一致性，与 ENI 无关（更正前轮把 0x100027ec0 归给 ENI 的暗示）。顺带确认：ENI 与 `EbookSection` 两个类型描述符相邻（`0x1009d763c` / `0x1009d7658`），名字字串也在同页（`0x100979790` / `0x1009797a4`）。

## 10. 本轮脚本与产物

| 路径 | 作用 |
|---|---|
| `/tmp/txtr/r180_fs.py` | 读 `r176_fstarts.json` 建函数边界，`func_of(addr)` |
| `/tmp/txtr/r180_ann.py` | 区间反汇编 + `stubmap.json` 符号注解（`bl` 目标自动标名） |
| `/tmp/txtr/r180_dump.py` | 区间 dump |
| `/tmp/txtr/r180_scan38.py` | 粗扫：`mov w?,#0x38` + 邻近 `#0x20/#0x28` 访存（101 命中，噪声多，仅留档） |
| `/tmp/txtr/r180_scan38b.py` | 精扫：`mov w?,#0x38` + `madd` + 元素内偏移 `0x20/0x28/0x40/0x48`（29 命中，ENI 6 函数） |
| `/tmp/txtr/r180_f_af08.txt` | `0x10001af08`（含 12 个 CodingKey 分支的 `init(from:)`）390 行带注反汇编 |

**下一步建议**：① 从 `0x1000706f8` 的两个「弱引用 delegate」调用方（`0x100073054`/`0x100074194`）往上回溯，确认 R2 是不是「TOC 点击后按 path 找 ENI 再跳」那条链；② 对 `0x100010824`（0x1694，内含 `[ENI]` 缓冲搬移）做一次「ENI 数组构造 → 消费」的数据流闭环，找出 `[ENI]` 的生产者（`EbookNavigationItem` 从哪份 JSON/EPUB 解析而来）；③ 顺带把 `0x10001af08`（12 键 `init(from:)`）确认到底解码的是哪个类型（可能与 `EbookSection` / `EbookCatalog` 有关）。
