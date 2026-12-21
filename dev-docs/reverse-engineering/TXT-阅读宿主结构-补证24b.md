# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证24b

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（iOS arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`（30460 条）。承接：`TXT-阅读宿主结构-补证23.md` §四 未证实 4–7、`TXT-阅读宿主结构-补证24.md`（上一支 433c 到 60 分钟上限超时，只闭合 2 条，本支补剩下 2 条 + 补全 24 的 §三/§四/§五）。

> 状态：**第 433 轮 C 支窄化续支 433c2 · 草稿（进行中，逐条追加）**
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证24b.md`
> 本轮脚本前缀 `r433c2_`，全部放 `/tmp/txtr/`。
> 范围：仅 2 条点名条目（条目 1 `__swift5_capture` 3 条 CaptureDescriptor / 6 条 CaptureTypeRecord 的归属；条目 4 `0x1009d7478` / `0x1009e73f8` 两条假阳性的父描述符结构）+ 回填 `补证24.md` 的 §三/§四/§五 与三处占位。

## 一、结论速览

| # | 点名条目（承接补证23 §四 / 补证24 占位） | 状态 | 一句话结论 |
|---|---|---|---|
| 1 | 未证实-4：`__swift5_capture` 3 条 CaptureDescriptor 归属 | **进行中** | 待填 |
| 2 | 未证实-7：`0x1009d7478` / `0x1009e73f8` 两条假阳性的父描述符结构 | **进行中** | 待填 |
| 3 | 回填 `补证24.md` §三/§四/§五 + 三处占位 | **进行中** | 待填 |

## 二、证据链（地址 / 指令或字节原文 / 中文解释）

### 2.1 条目 1：`__swift5_capture` 3 条 CaptureDescriptor 归属 —— **闭合：表格式 = `__TEXT.__swift5_capture` 内「扁平顺序排列的内联记录」（无索引表），顺序走完全节 1474 条；3 条点名头 = 第 603 / 610 / 648 条；且上一轮「4B/8B/rebase 入边全 0」被推翻 —— 每个头都有一个 chained-fixup **rebase** 槽指向它（`0x100b27dd0` / `0x100b27f10` / `0x100b29008`），槽所在的 0x28 B 结构 = `HeapLayout::buildPrivateMetadata` 生成的「闭包私有元数据」（`GenHeap.cpp:520-566`），结构里同时带 `CaptureDescriptor` 指针 + 析构函数指针；按它追到 3 个 malloc 点（`swift_allocObject`）与 size 逐一与捕获布局吻合，归属到 3 个 `__text` 闭包创建函数**

**结论先行**：

1. **节格式（本轮钉死）**：`__TEXT.__swift5_capture` = `0x100abca00..0x100ac33d8`（0x69d8 = 27,096 B）。**不是** 4B 相对指针表（上一轮按表试解，6774 个 4B 槽解出 4422 落节内，**0 个**能解析成 `CaptureDescriptor`），而是**内联记录顺序拼接**：
   `CaptureDescriptor{u32 NumCaptureTypes, u32 NumMetadataSources, u32 NumBindings}` + `NumCaptureTypes × CaptureTypeRecord{u32 rel32 MangledTypeName}` + `NumMetadataSources × MetadataSourceRecord{rel32, rel32}`（`/tmp/rt_dl/Records_ok.h:486-627`）。
   * 顺序走（`pos += 12 + 4*nc + 8*ns`）**恰好解析 1474 条，终点 = `0x100ac33d8` = 节尾，一分不差**（`r433c2_capture.py`）⇒ 格式与步进公式成立、节内**既无空洞也无索引表**，唯一"索引"就是**记录序号**（由节基址 + 前序记录长度累加得到，运行期只能靠顺序遍历/外部符号锚定）。
   * 节首 48 B 原文：`01 00 00 00 00 00 00 00 00 00 00 00 d2 db f2 ff | 01 00 00 00 00 00 00 00 00 00 00 00 80 db f2 ff | 01 00 00 00 00 00 00 00 00 00 00 00 30 03 fa ff` = 3 条「1 捕获 / 0 源 / 0 绑定」的记录，每条 16 B（12 B 头 + 4 B rel32）。
2. **3 条点名的记录序号与解码**：

| 序号 | 头地址 | NumCaptureTypes / Sources / Bindings | CaptureTypeRecord 址 → 解析 |
|---|---|---|---|
| **#603** | `0x100abf5a0` | 2 / 0 / 0 | `[0] 0x100abf5ac rel=-749516 → 0x100a085e0` = **ASCII mangled `So7UIImageC`**（ObjC 类 `UIImage`）；`[1] 0x100abf5b0 rel=-675860 → 0x100a1a59c` = `sym01` → `0x1009d9518 flags=0x51 kind=17 Struct name='ReaderBackgroundCropGeometry'` |
| **#610** | `0x100abf614` | 2 / 0 / 0 | `[0] 0x100abf620 rel=-679536 → 0x100a197b0` = `sym01` → `0x1009d94c8 flags=0x10051 kind=17 Struct name='ReaderBackgroundCropper'`；`[1] 0x100abf624 rel=-675976 → 0x100a1a59c` = `sym01` → `0x1009d9518 'ReaderBackgroundCropGeometry'` |
| **#648** | `0x100abf8c4` | 1 / 0 / 0 | `[0] 0x100abf8d0 rel=-732680 → 0x100a0cac8` = `sym01` → `0x1009d8848 flags=0x51 kind=17 Struct name='LibraryTXTFilter'` |

   ⇒ 三条捕获布局分别是 **`{UIImage, ReaderBackgroundCropGeometry}`**、**`{ReaderBackgroundCropper, ReaderBackgroundCropGeometry}`**、**`{LibraryTXTFilter}`**（全部 `NumMetadataSources=0 / NumBindings=0`，即都是非泛型具象闭包，无元数据源表）。

3. **上一轮「入边全 0」被推翻（本条的关键更正）**：上一轮只在 3 个头 + 6 个记录址上跑了 4B rel32 / 8B 绝对 / 指针反查（确实全 0，本轮复核仍全 0），**漏了 chained-fixup 槽这一形态**。本轮用 `r171_fixups.pkl` 的 `rev` 反查（+ 直接扫 8B 槽位）命中 3 条 **rebase**：

```
0x100b27dd0  word=0x0010000000abf5a0  → 0x100abf5a0  (#603)
0x100b27f10  word=0x0010000000abf614  → 0x100abf614  (#610)
0x100b29008  word=0x0010000000abf8c4  → 0x100abf8c4  (#648)
```
（`DYLD_CHAINED_PTR_64_OFFSET`：bind bit63=0、target = word & 0xfffffffff（= 内联 image base 低 32 位形态）⇒ 三个字逐条解出点名头地址。）

4. **槽所在结构 = 闭包私有元数据（决定归属的枢纽）**：三个槽都是 0x28 B 结构的**第 4 个字**，结构本体（`/tmp/irgen_dl/GenHeap.cpp:520-566` `buildPrivateMetadata`，字段顺序 = 析构指针 / 空 witness 指针 / `MetadataKind` / `offsetToFirstElement`（u32，后跟 4 B 填充）/ `CaptureDescriptor`）：

```
desc #603  0x100abf5a0:
  0x100b27db0  0x00400000001f94f4  → rebase 0x1001f94f4  = 析构函数（load [x20,#0x10] → bl 0x100976a24）
  0x100b27db8  0x0000000000000000  = 空 WitnessTable 指针
  0x100b27dc0  0x0000000000000400  = MetadataKind 0x400 = HeapLocalVariable ★（= 传给 swift_allocObject 的 metadata 指针）
  0x100b27dc8  0x0000000000000010  = offsetToFirstElement = 0x10（首捕获在对象 +0x10）
  0x100b27dd0  0x0010000000abf5a0  = CaptureDescriptor → 0x100abf5a0 ★

desc #610  0x100abf614:
  0x100b27ef0  0x00400000001f97d4  → rebase 0x1001f97d4 = 析构函数
  0x100b27ef8  0                    空 witness
  0x100b27f00  0x400                MetadataKind
  0x100b27f08  0x0000000000000000  offsetToFirstElement = 0（首元素非定长 ⇒ 动态布局，代码里 size 也是动态算的）
  0x100b27f10  0x0010000000abf614  = CaptureDescriptor → 0x100abf614 ★

desc #648  0x100abf8c4:
  0x100b28fe8  0x004000000024cf98  → rebase 0x10024cf98 = 析构函数（ldr x0,[x20,#0x10] → bl 0x100976d00）
  0x100b28ff0  0                    空 witness
  0x100b28ff8  0x400                MetadataKind
  0x100b29000  0x0000000000000010  offsetToFirstElement = 0x10
  0x100b29008  0x0010000000abf8c4  = CaptureDescriptor → 0x100abf8c4 ★
```
（`GenHeap.cpp:563` `buildPrivateMetadata(..., MetadataKind::HeapLocalVariable)`；`getPrivateMetadata()` 的返回值是 `GEP var,{0,2}` = 该结构**第 3 个字** = `0x400` 那个地址 ⇒ 真正当 `metadata` 传给 `swift_allocObject` 的是 `0x100b27dc0` / `0x100b27f00` / `0x100b28ff8`，与下面 3 个 `adrp+add` 的落点逐一吻合。）

5. **归属到 `__text` 闭包创建点（3/3 全中，size 与捕获布局逐一吻合）**：

| 记录 / 描述符 | metadata 指针 | `adrp+add` 站点 | 所在的 `__text` 函数 | 调 `swift_allocObject` 的 size/alignMask | 与捕获布局对账 |
|---|---|---|---|---|---|
| #603 `0x100abf5a0` {UIImage, ReaderBackgroundCropGeometry} | `0x100b27dc0` | `0x1001df8a8 adrp x0,0x100b27000` + `0x1001df8ac add x0,x0,#0xdc0` | **`0x1001df7e8`**（size 0x208） | `w1=#0x50 w2=#0x7` | 0x10 头 + UIImage 8 B（`str x22,[x0,#0x10]`，0x1001df8c0）+ ReaderBackgroundCropGeometry 56 B（`stur q0,[x0,#0x18]`…`str x8,[x0,#0x48]`，0x1001df8c8-8d8）= **0x50** ✓ |
| #610 `0x100abf614` {ReaderBackgroundCropper, ReaderBackgroundCropGeometry} | `0x100b27f00` | `0x1001ee870 adrp x0,0x100b27000` + `0x1001ee874 add x0,x0,#0xf00` | **`0x1001ee2a8`**（size 0xa80） | `add x1,x20,#0x38`; `orr x2,x27,#0x7`（**动态 size/align**） | `offsetToFirstElement=0`（非定长）⇒ size 现算，一致 ✓ |
| #648 `0x100abf8c4` {LibraryTXTFilter} | `0x100b28ff8` | `0x10020cd50 adrp x0,0x100b28000` + `0x10020cd54 add x0,x0,#0xff8` | **`0x10020c738`**（size 0xc4c） | `w1=#0x20 w2=#0x7` | 0x10 头 + LibraryTXTFilter 8 B（`str x24,[x28,#0x10]!`，0x10020cd68）= 0x18 → 8 B 对齐 = **0x20** ✓ |

   * `0x100976ca0` = **`_swift_allocObject`**（`r368_stubmap.json`：`{'_swift_allocObject': GOT 0x100b1d9b0}`），三个调用点 `0x1001df8b8` / `0x1001ee880` / `0x10020cd60` 都 `bl 0x100976ca0`。
   * 同一批 code 站点的邻近 `bl` 还能对上：站点 1 的 `0x1001df8b8` 后紧跟 `mov x21,x0; str x22,[x0,#0x10]`（把捕获写进闭包对象），`0x1001df8f0` 又 `bl 0x100976ca0` 分配另一个对象（另有一条 metadata `0x100b27de8`）——即这个函数里**一个闭包创建点连着另一个内嵌闭包**，与「A 闭包捕获 B 闭包所需值」形态一致。
   * **代码不再引用捕获描述符**：`adrp_index.txt`（132,022 条 adrp+add）里**完全没有** `0x100a9/0x100aa/0x100ab/0x100ac` 页（0 命中）⇒ 代码从不直接取 `__swift5_capture` 里的地址；对描述符的唯一静态可达路径就是**闭包私有元数据里的那个 rebase 槽**（`metadata + 0x10`）。这与 `GenReflection.cpp:1318-1320` 的注释「For now capture descriptors are only used by out-of-process reflection」一致：描述符是伴随闭包元数据一起发射的、给带外反射用的附带数据。

6. **旁证（同一节里的 Box 描述符）**：`GenReflection.cpp:1297-1315` 的 `BoxDescriptorBuilder` 与 `CaptureDescriptorBuilder`（:1324-1610）**共用** `__swift5_capture` 节，两者头部都是 12 B `{u32,u32,u32}` 且 Box 也写 `1,0,0`（:1302-1304）⇒ 顺序遍历时 Box 与 Capture 混杂，**不能**只看 `nc==1` 去区分；本轮判定依据是「有没有 rebase 槽指向它 + 槽所在结构是否为 `HeapLocalVariable` 私有元数据」，3 条点名头 3/3 都有。

**判定（条目 1 闭合）**：
* `__swift5_capture` = 内联记录数组，1474 条，**序号即索引**（#603 / #610 / #648 是三条点名记录）。
* 3 条 CaptureDescriptor **全部有静态归属**（推翻上一轮「零入边」）：各 1 条 rebase 入边 → 各自所属的「闭包私有元数据」（`Kind=0x400 HeapLocalVariable`，offsetToFirstElement = 0x10 / 0 / 0x10）→ 各 1 个 `adrp+add` 站点 → 各 1 个 `__text` 闭包创建函数 `0x1001df7e8` / `0x1001ee2a8` / `0x10020c738`，且 malloc size 0x50 / 动态 / 0x20 与捕获类型布局（8+56 / 非定长 / 8）逐一对得上。
* **仍不可静态建立的**只有一件：闭包**体函数本身**（`partial_apply` 的被调函数，闭包代码地址存在闭包对象里、运行时才写到 `obj+0x08/0x10` 一带，或其入口在创建点里由 `adrp+add` 取出后 `str`）—— 本轮已把创建点定到函数粒度，但**未**逐个反解闭包体入口地址，列为 §四 未证实 A。停点原因：本轮时间预算用尽，需从 `0x1001df7e8` / `0x1001ee2a8` / `0x10020c738` 的函数体里找 `adrp+add` → `__text` 地址 → 存入闭包对象（及 `swift_allocObject` 返回值寄存器流向）的纸条对。已排除路径：`r176_fstarts.json` 里 `0x1001f9524` / `0x1001f9e58` / `0x10024d7e8` 这些相邻小函数虽然等于 `metadata` 之后 0x18 处的 rebase 字，但**逐条反汇编后证明它们是别条私有元数据的析构指针**（`mov x0,x20; mov w1,#0x20; ...; b 0x100976d84 = _swift_deallocObject`），**不是**本 3 条闭包的体函数（口径更正，见 §三）。

### 2.2 条目 2：`0x1009d7478` / `0x1009e73f8` 两条假阳性的父描述符结构 —— **闭合：不是描述符，是「Parent 字段 rel32 = 0（null）」被旧脚本当成指针算成 `field_addr + 0`（= 自身地址）后，把紧邻的 4 个 0 字节 + 一个恰好落在 `__const`/`__cstring` 里 C 字符串的 rel 拼出来的「伪 Module 描述符」；两串 `UIKit` / `__C` 是裸 C 字符串（不是任何真实描述符的 Name 字段）**

**结论先行**：

1. **两个候选自身就是垃圾**（补证21 §2.x 已判假阳性，本轮给出结构级原因）：
   * `0x1009d7478`：`Flags = 0xff650890` → `kind = 0x10 = 16 (Class)`，但 `kindSpecificFlags = flags>>16 = 0xff65`（高位污染、非任何已知 bit 组合），`Name` 字段 `rel = 0` → `0x1009d7480`（空串）。所在节 `__constg_swiftt`，最近的合法类型描述符是 `0x1009d7454 Flags=0x10051 kind=17(Struct) name='Stamp'` ⇒ 它落在 `Stamp` 描述符的负载中间（距 `Stamp` 头 `+0x24`）。
   * `0x1009e73f8`：`Flags = 0xffe83950` → `kind = 16 (Class)`、`kindSpecificFlags = 0xffe8`（污染），`Name rel = 0` → 空串。回溯最近的合法类型描述符是 `0x1009e7264 Flags=0x10051 kind=17(Struct) name='ProcessedFilePath'`（更远 `0x1009e717c 'ArchiveFile'` / `0x1009e7160 0x52 Enum 'ZipCompression'`）⇒ 落在别人的负载里，根本不是描述符头。
2. **「父 = UIKit / __C」是怎么长出来的**：旧口径（`r428a_cnt628.py:53` `p = rel(va + 4)`，`rel(a) = a + s32(a)`）**没做 null 判定**；而 ABI 明文规定 `Parent` 的相对偏移 0 表示**无父**：

```
/tmp/rt_dl/ABIMetadata.h:3078-3080
  /// The parent context, or null if this is a top-level context.
  TargetRelativeContextPointer<Runtime> Parent;
```
   于是 `s32(cand+4) == 0` ⇒ 旧脚本算出 `p = (cand+4) + 0 = cand+4`（**Parent 字段自己的地址**），再把这个地址当描述符读：

```
候选 0x1009d7478                      候选 0x1009e73f8
  +0x00 90 08 65 ff  Flags=0xff650890    +0x00 50 39 e8 ff  Flags=0xffe83950
  +0x04 00 00 00 00  Parent rel=0        +0x04 00 00 00 00  Parent rel=0
  +0x08 00 00 00 00  Name   rel=0        +0x08 00 00 00 00  Name   rel=0
  +0x0c 84 20 fa ff  ← 被当成"父"的 Name
  +0x0c 91 95 fb ff  ← 被当成"父"的 Name

伪父（p = cand+4）:
  0x1009d747c  Flags=0x00000000 kind=0(Module)  ← 4 个 0 字节
         +0x04 0x1009d7480 = 00000000（= 候选自己的 Name rel 字段，也是 0）
         +0x08 0x1009d7484 = 84 20 fa ff rel=-384892 → 0x1009d7484-0x5DF7C = 0x100979508
  0x1009e73fc  Flags=0x00000000 kind=0(Module)
         +0x04 0x1009e7400 = 00000000
         +0x08 0x1009e7404 = 91 95 fb ff rel=-289391 → 0x1009e7404-0x46A6F = 0x1009a0995
```
3. **两串原文（实测）**：

| 靶 | 字节原文 | ASCII | 所在节 | 是否真实描述符的 Name |
|---|---|---|---|---|
| `0x100979508` | `55 49 6b 69 74 00 00 00 39 60 1a 00 48 de 05 00` | `UIKit` | `__TEXT.__const` | **否**（见下） |
| `0x1009a0995` | `5f 5f 43 00 5f 78 6d 6c 58 50 61 74 68 4f 62 6a` | `__C` | `__TEXT.__cstring`（紧跟 `_xmlXPathObj…` 一带的 Clang/ObjC 符号串） | **否** |

4. **「裸字符串」的证据（穷举 `__constg_swiftt` 的全部描述符 `Name` 字段）**：把 `__constg_swiftt`（0x1009d70d4..0x1009ea3e0）每个 4B 边界上以 `kind ∈ {0..4,16..18}` 的候选头做 `Name rel` 取值，**恰好只有 1 个候选的名字指向 `0x100979508`：就是 `0x1009d747c`（那个伪父本尊，Flags=0）**；指向 `0x1009a0995` 的也**只有 1 个：`0x1009e73fc`（同一个伪父）**。⇒ 没有任何真实（Flags 低位合法且高位无污染）描述符把 `UIKit` / `__C` 当自己的名字；这两串是别处（`__const` / `__cstring`）里普通 C 字符串，被 `rel32` 的巧合命中。

**判定（条目 2 闭合）**：`0x1009d7478` / `0x1009e73f8` 的「父描述符」**不是描述符** —— 是 `Parent rel32 == 0`（= null 语义）在不做 null 检查的 `rel()` 公式下退化到自身地址 `cand+4`，再叠加「紧随其后的 4 个 0 字节恰好构成 `Flags=0/kind=0(Module)` + `Parent=0`」和「再后 4 字节的 rel 恰好落在 ASCII 串 `UIKit` / `__C`」两层巧合造出来的**伪 Module 描述符**。补正口径：`module_of` 必须先判 `s32(parent)==0 → 无父（顶层）`（`ABIMetadata.h:3078`），两候选因此直接出局，与「补证19 严格口径 628 vs 补证20 宽松 629」这条历史差异**无残留**（差值 1 条 = `0x1009e0a20`，已在补证24 §2.x/补证23 §2.3 闭合）。对 `__swift5_types` 计数、`hasLazyMetadata`、`isUnique` 等任何结论**无影响**。

### 2.3 条目 3：回填 `补证24.md` 的 §三/§四/§五 与三处占位

（后补）

## 三、更正

（逐条追加）

## 四、未证实

（逐条追加）

## 五、本轮新脚本与产物清单

（逐条追加）
