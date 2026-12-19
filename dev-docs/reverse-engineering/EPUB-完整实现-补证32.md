# EPUB 完整实现 · 补证 32：`TextAnnotation` 编码路径闭合（fieldmd typeref / `Encodable` 见证表 / `encode(to:)` 本体）+ 22 个 encode 站点类型全解（脚本前缀 `r331_`）

- 轮次：第 331 轮（EPUB 补证 32）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`（30460 条）
- 前序：`EPUB-完整实现-补证31.md`（323）、`EPUB-完整实现-补证30.md`（315）
- 本轮主攻：323 未证实 1（13 个未定名 encode 站点类型）、未证实 2（`TextAnnotation` 的容器归属）、未证实 3（`Encodable` 见证表 + `encode(to:)` 本体）
- 全程自写脚本（`r331_*`），未用 rg 直接扫 `full.asm`（流式 Python 单遍扫），未用 r304 / r197 / r261 / r214 / r260

---

## 0. 闭合清单（结论先行）

| # | 323 未证实项 | 本轮结论 | 依据 |
|---|---|---|---|
| 1 | 未证实 3：`TextAnnotation` 的 `Encodable` 见证表 | **闭合**。一致性描述符 `0x100980f88`：protocol rel32 → `_$sSEMp`（Swift.Encodable 协议描述符）、typeRef → `0x1009d8e54`（`TextAnnotation` 上下文描述符）。其**内联见证表**紧随描述符：`+0x10` 条目数 `N=1`，`+0x14` 需求描述符 → `_$sSE6encode2toys7Encoder_p_tKFTq`（`Encodable.encode(to:)`），`+0x18` 见证 → `0x1001b03d0`。该 thunk 在全镜像只被 `0x100980fa0` 一处 rel32 引用（无 rebase 引用） | §3 |
| 2 | 未证实 3（续）：`encode(to:)` 本体 | **闭合**。`0x1001b03d0` = `stp x29,x30,[sp,#-0x10]!; mov x29,sp; bl 0x1001af900; ldp x29,x30,[sp],#0x10; ret`；本体 `0x1001af900`（区间 `0x1001af900..0x1001afc70`，size `0x370`，219 条）逐块还原：11 个 key 0..10、字段偏移向量 `md+0x10+4*i`（`FieldOffsetVectorOffset=2`）、三类 `KeyedEncodingContainer` encode 重载 | §4 |
| 3 | 未证实 2：`TextAnnotation` 的容器归属 | **闭合，且更正问法**。1110 个上下文描述符 / 4893 个字段逐一解类型后，**没有任何字段的类型是 `TextAnnotation`**（唯一命中是它自己的 11 个字段）。真正的容器是 **`[TextAnnotation]`**（`Array<TextAnnotation>`）：`JSONEncoder.encode<[TextAnnotation]>` 站点 = `0x100247ad0`（宿主 `0x100247840`） | §2 / §5 |
| 4 | 未证实 1：13 个未定名 encode 站点 | **闭合（13 → 0，无一剩余）**：`[EPUBTextAnnotation]`×2、`[UUID]`、`[TextBlock]`、`[PageRange]`、`[ReadingSessionRecord]`、**`[TextAnnotation]`**、`[String]`×2、`[Int]`（这 10 个是 31 §8.2 的 Array 系/未取到站点）；`0x100227240` 是泛型 helper `0x1002270e8` 内部的 encode 站点，其 metadata 走运行期入参 `x2/x3/x4`，**不是常量**；该 helper 的 4 个调用点分别实例化为 `[Bookmark]`×2、`[TextEditHistoryItem]`、`[TextAnnotation]` | §6 |
| 5 | 315 未证实 2（`w2` 与 `numFields` 不自洽）、315 未证实 4（C 表 `{rel32,0x00100000}` 语义）、`0x1001ccd34` 本体、`0x100971be0` 用途 | **本轮未做**（时间用于 1–4），仍为未证实 | §7 |

---

## 1. 本轮新增的解码规则（fieldmd 字段类型的两种符号引用形态）

**事实（可复核）**。`__TEXT,__swift5_fieldmd`（`0x100aa1cb4`，size `0x13150`）里每个 `FieldDescriptor` 的字段记录 12 B：`[flags u32][type rel32][name rel32]`，`rec_i = fd + 16 + 12*i`，`type` 与 `name` 的 rel32 **以自身字段地址为基准**（`type` 字段在 `rec+4`、`name` 字段在 `rec+8`）。字段类型（mangled type name）有三种形态：

### 1.1 `0x01` = Context / Direct —— `target = 该 0x01 字节地址 + 1 + rel32`

现场用例（`TextAnnotation` 的 `type` 字段）：

```
0x100aa52bc +4/+8 的记录，type_v = 0x100a1459c
0x100a1459c  01 43 4b fc ff   ; 0x01 + rel32 0xFFFC4B43 (= -242877)
  base = 0x100a1459c + 1 = 0x100a1459d ; + (-242877) = 0x1009d90e0
0x1009d90e0  52 00 00 00 80 e1 ff ff da 85 fa ff ...   ; flags=0x52（Enum，kind 0x12）
  名字 = cstr(0x1009d90e0 + 8 + s32(0x1009d90e8)) = cstr(0x1009d90e0 + 8 + 0xffffff80…) = "AnnotationType"
```

⇒ `0x01` 的目标是**本镜像内的上下文描述符**，取其 `+8` 的 rel32 名字即得类型名。`type` 字段 → `AnnotationType`（描述符 `0x1009d90e0`），`color` 字段 → `AnnotationColor`（描述符 `0x1009d90c4`）。

（对照实验：用 `base+0 / base+4 / base+8` 都无法读出可打印名字，只有 `base+1` 命中合法描述符与名字，见 `r331_typeref.py`。）

### 1.2 `0x02` = Context / Indirect —— `slot = 该 0x02 字节地址 + 1 + rel32`，槽内是**指向上下文描述符的指针**

槽是 8 B 指针，由 chained fixup 决定内容，两类都见过：

| 槽 vaddr | fixup | 含义 |
|---|---|---|
| `0x100b19738` | `('bind', 363, '_$s10Foundation4UUIDVMn')` | 外部模块类型的 nominal type descriptor（`Mn`）→ `Foundation.UUID` |
| `0x100b196c0` | `('bind', 348, '_$s10Foundation4DateVMn')` | → `Foundation.Date` |
| `0x100b180e0` | `('rebase', 0x1009d8e54)` | 本镜像内类型描述符 → `TextAnnotation` |
| `0x100b183b8` | `('rebase', 0x1009d91a8)` | → `Bookmark` |

现场用例（`TextAnnotation.id` 字段）：

```
type_v = 0x1009eaae4
0x1009eaae4  02 53 ec 12 00   ; 0x02 + rel32 0x0012ec53
  slot = 0x1009eaae4 + 1 + 0x12ec53 = 0x100b19738  → bind 363 → _$s10Foundation4UUIDVMn  → Foundation.UUID
```

⇒ 规则：`0x02` 槽解出的是**上下文描述符地址**（本镜像 rebase）或**`…Mn` 符号**（外部 bind）；名字取描述符 `+8` rel32 或 `Mn` 前的标识符。

### 1.3 纯 mangled 串（无符号引用）

`Si` = `Swift.Int`；`SS` = `Swift.String`；`SSSg` = `Swift.Optional<Swift.String>`（`String?`）；`SaySiG` = `[Int]`；`SaySSG` = `[String]`；`Say<…>G` = `Array<…>`（`S`=Swift 模块代换，`a`=Array，`y…G`=泛型实参包裹）。

### 1.4 `0x02` 之外的第三种形态（记录 kind = 6 / 9 / 0x0c）

`__TEXT,__const` 里存在 8 B「type metadata record」：`{rel32 → typeref, u32 kind}`（本轮遇到 `kind=9`（数组/泛型实例）、`kind=6`（标准类型如 `Si`/`SS`）、`kind=0x0c`（类，如 `_ContiguousArrayStorage`、`KeyedEncodingContainer`））。`bl 0x1000260c8(cache_ptr, record_ptr)` 把该记录解析成 metadata。这条是判定「encode 站点类型」的主入口（§6）。

---

## 2. `TextAnnotation` 的类型学（描述符 + 11 字段类型逐条）

### 2.1 上下文描述符 `0x1009d8e54`

字节原文（`0x1009d8e54` 起 0x1c B）：

```
0x1009d8e54  51000100 0ce4ffff 387cfaff 043c7eff 0cc40c00 0b000000 02000000
```

| 偏移 | 字节 | 解释 |
|---|---|---|
| `+0x00` | `0x00010051` | flags：kind = `0x11`（Struct）+ bit6 + mi=1（与 315 §9.2 一致） |
| `+0x04` | rel32 `0xffffe40c` | parent → `0x1009d7264` |
| `+0x08` | rel32 `0xfffa7c38` | name → `0x100980a94` = `"TextAnnotation"` |
| `+0x0c` | rel32 `0xff7e3c04` | accessFunction → **`0x1001bca64`**（metadata accessor，`adrp x1,0x100b73000; add #0x5c0` = 缓存字 `0x100b735c0`；`adrp x2,0x1009d8000; add #0xe54` = 描述符自身；`b 0x10002aad8`） |
| `+0x10` | rel32 `0x000cc40c` | fields → **`0x100aa5270`**（FieldDescriptor） |
| `+0x14` | `11` | numFields |
| `+0x18` | `2` | **FieldOffsetVectorOffset = 2** ⇒ 字段偏移向量 = `md + 8*2` = **`md+0x10`**，第 i 个字段偏移在 `md+0x10+4*i`（i=0..10，末字在 `md+0x38`） |

### 2.2 `FieldDescriptor 0x100aa5270` 与 11 个字段类型

记录区自 `fd+16 = 0x100aa5280` 起，`rec_i = 0x100aa5280 + 12*i`；`kind=0`、`recordSize=12`、`numFields=11`；字段描述符自身的 mangled type name 在 `0x100a14596`（`0x01` + rel32 → 回到 `0x1009d8e54` 自身，属正常自引用）。

| i | rec | flags | 字段名 | type_v | 类型（解码结果） | 依据 |
|---|---|---|---|---|---|---|
| 0 | `0x100aa5280` | 0 | `id` | `0x1009eaae4` | `Foundation.UUID` | `0x02` → 槽 `0x100b19738` → bind 363 `_$s10Foundation4UUIDVMn` |
| 1 | `0x100aa528c` | 0 | `bookId` | `0x1009eaae4` | `Foundation.UUID` | 同上（两字段共用同一 typeref） |
| 2 | `0x100aa5298` | 2 | `startOffset` | `0x1009ea59c` | `Int` | 串 `Si` |
| 3 | `0x100aa52a4` | 2 | `length` | `0x1009ea59c` | `Int` | 串 `Si` |
| 4 | `0x100aa52b0` | 2 | `selectedText` | `0x1009ea5de` | `String` | 串 `SS` |
| 5 | `0x100aa52bc` | 2 | `type` | `0x100a145a...`（`0x100a1459c`） | **`AnnotationType`** | `0x01` → 描述符 `0x1009d90e0`，flags `0x52`（Enum） |
| 6 | `0x100aa52c8` | 2 | `color` | `0x100a145a2` | **`AnnotationColor`** | `0x01` → 描述符 `0x1009d90c4`，flags `0x52`（Enum） |
| 7 | `0x100aa52d4` | 2 | `note` | `0x100a5ce5c` | `String?` | 串 `SSSg` |
| 8 | `0x100aa52e0` | 2 | `chapterTitle` | `0x100a5ce5c` | `String?` | 串 `SSSg` |
| 9 | `0x100aa52ec` | 2 | `createdAt` | `0x100a5cdf8` | `Foundation.Date` | `0x02` → 槽 `0x100b196c0` → bind 348 `_$s10Foundation4DateVMn` |
| 10 | `0x100aa52f8` | 2 | `updatedAt` | `0x100a5cdf8` | `Foundation.Date` | 同上 |

⇒ **`TextAnnotation` 的 11 个字段类型**：`UUID / UUID / Int / Int / String / AnnotationType / AnnotationColor / String? / String? / Date / Date`。与 §4 的 `encode(to:)` 逐 key 读取的宽度（16 B 地址传参 / 8 B `ldr` / 2-word `ldp` / 1 B `ldrb`）**完全对得上**（§4 表第 4 列）。

（`flags` 值 0 与 2 的原样记录，语义未证实，见 §7。）

---

## 3. `TextAnnotation` 的 4 条一致性记录 与 `Encodable` 见证表

### 3.1 `__TEXT,__swift5_proto` 正确解码法（本轮踩坑修正）

`__TEXT,__swift5_proto = 0x100ac33d8`、size `0x1d40` ⇒ **1872** 条 rel32 条目，每条 `c = entry + s32(entry)` 指向一致性描述符（全落在 `__TEXT,__const`）。

描述符前 4 字（16 B）：

```
+0x00 protocol   rel32，**低 bit=1 表示间接**（指向 8 B 槽，槽 bind 出协议描述符符号 `…Mp`）
+0x04 typeRef    rel32，低 bit=0 → 直接指向类型上下文描述符（flags 低 3 bit = TypeReferenceKind = 0 = DirectTypeDescriptor）
+0x08            **恒为 0**（1872 条逐条统计：全部为 0，见 §7 未证实 2）
+0x0c flags      = 0x00030000（本轮遇到的 4 条及抽样同族均同值）
```

**关键**：+0x10 起是**内联见证表**（不是别的记录）：

```
+0x10  N（条目数 u32）
+0x14 + 8*i   req[i] rel32（低 bit=1 间接 → GOT 槽 → bind 出「协议需求描述符」符号，尾部 `Tq`）
+0x18 + 8*i   wit[i] rel32 → 见证实现（函数/thunk）
+0x14+8*N     尾部 12 B：{0x00010000, 0x00000000, rel32 → mangled 名区}（4 条全同形，语义未证实）
```

验证（不同协议的 `N` 与需求数吻合）：`EbookError: Error` N=4（4 对）、`EbookError: LocalizedError` N=5（5 对）、`CodingKeys: CodingKey` N=6（6 对）、`X: Identifiable` N=3（3 对：`ID` 关联类型一致性 + `ID` 约束 + `id` 需求）、`X: Equatable/Encodable/Decodable` N=1（1 对）。

### 3.2 `TextAnnotation` 的 4 条一致性（`0x100980f60 / …f88 / …fb0 / …fd8`）

| 一致性描述符 | protocol（bind 名） | typeRef | N | req[0]（需求） | wit[0]（见证） |
|---|---|---|---|---|---|
| `0x100980f60` | `_$sSQMp` = `Swift.Equatable` | `0x1009d8e54` | 1 | `_$sSQ2eeoiySbx_xtFZTq` | `0x1001b03e4`（`b 0x1001c8fbc`） |
| **`0x100980f88`** | **`_$sSEMp` = `Swift.Encodable`** | `0x1009d8e54` | **1** | **`_$sSE6encode2toys7Encoder_p_tKFTq`** | **`0x1001b03d0`** |
| `0x100980fb0` | `_$sSeMp` = `Swift.Decodable` | `0x1009d8e54` | 1 | `_$sSe4fromxs7Decoder_p_tKcfCTq` | `0x1001b03bc`（`bl 0x1001afc70`） |
| `0x100980fd8` | `_$ss12IdentifiableMp` | `0x1009d8e54` | 3 | `ID` 一致性 / `ID` 约束 / `_$ss12IdentifiableP2id2IDQzvgTq` | `0x100a145f0` / `0x1009eaae4` / `0x1001dc830` |

`0x100980f88` 的字节原文（16+8+12 = 36 B，含见证表）：

```
0x100980f88  a9 66 1a 00   protocol rel32 0x001a66a9，低 bit=1 → 槽 0x100b27630 → bind 2777 _$sSEMp
0x100980f8c  c8 7e 05 00   typeRef rel32 0x00057ec8 → 0x1009d8e54（TextAnnotation）
0x100980f90  00 00 00 00   （+0x08 = 0）
0x100980f94  00 00 03 00   flags = 0x00030000
0x100980f98  01 00 00 00   N = 1
0x100980f9c  9d 66 1a 00   req[0] rel32 0x001a669d，低 bit=1 → 槽 0x100b27638 → bind 2778 _$sSE6encode2toys7Encoder_p_tKFTq
0x100980fa0  30 f4 82 ff   wit[0] rel32 0xff82f430 → 0x1001af… = 0x1001b03d0     ← 唯一的 rel32 引用
0x100980fa4  00 00 01 00 / 0x100980fa8  00 00 00 00 / 0x100980fac  24 47 23 00 → 0x100bb56d0（尾部 12 B）
```

**唯一性反查（全文件 4 B 对齐 rel32 扫描 + fixup rebase 扫描）**：

```
0x1001b03d0  rel32 引用: ['0x100980fa0']   rebase 引用: []
0x1001b03bc  rel32 引用: ['0x100980fc8']   rebase 引用: []      （Decodable 的 init(from:) thunk）
0x1001b03e4  rel32 引用: ['0x100980f78']   rebase 引用: []      （Equatable 的 == thunk）
0x1001af900  rel32 引用: ['0x100aebcf4']   rebase 引用: []      （落在 __TEXT,__eh_frame ⇒ 函数入口）
0x1001afc70  rel32 引用: ['0x100aebd2c']   rebase 引用: []
```

### 3.3 见证 thunk（`0x1001b03d0`）本体

```
0x1001b03d0  stp x29, x30, [sp, #-0x10]!     ; 建立帧
0x1001b03d4  mov x29, sp
0x1001b03d8  bl  0x1001af900                 ; ★ 真正的 encode(to:)
0x1001b03dc  ldp x29, x30, [sp], #0x10
（ret 行被 full.asm 略去 —— 按规则用 0xd65f03c0 判定，函数区间 = r176: 0x1001b03d0..0x1001b03e4）
```

⇒ thunk 只做帧建立后 `bl`，**不改参数**：`x0` = `self`（值缓冲指针）、`x1` = `encoder`（`any Encoder` 存在体指针）。与 `Encodable.encode(to:)` 的 ABI 一致。

---

## 4. `TextAnnotation.encode(to:)` 本体：`0x1001af900`（逐块）

函数区间 `0x1001af900..0x1001afc70`（size `0x370`，实测 219 条指令，`r331_f_af900.txt`）。

### 4.1 序言与容器搭建

| 地址 | 指令/字节原文 | 解释 |
|---|---|---|
| `0x1001af920..928` | `mov x23,x21` / `mov x24,x20` / `mov x20,x0` | 保存入参：`x24` 之后当 `self` 基址用（`x0` = TextAnnotation 值指针），`x23/x21` 保存 swifterror |
| `0x1001af92c..93c` | `adrp x0,0x100b73000; add x0,#0xa00` → `0x100b73a00`（缓存字）；`adrp x1,0x100981000; add x1,#0x5e8` → `0x1009815e8`（type metadata record）；`bl 0x1000260c8` | 取 **`KeyedEncodingContainer<CodingKeys>` 的 metadata**。record `0x1009815e8` = `{rel32 0x930b6 → typeref 0x100a1469e, kind=0x0c}`；`0x100a1469e` = `02 59 8e 10` → 槽 `0x100b1d4f8` → bind `_$ss22KeyedEncodingContainerVMn` |
| `0x1001af944..968` | `ldur x28,[x0,#-8]`（VWT）；`ldr x9,[x28,#0x40]`（**VWT+0x40 = Size**）；`add x8,x9,#0xf; and …#-0x10`；`ldr x16,[0x100b19f28]; blr x16`（`___chkstk_darwin`）；`sub x22,sp,x8` | 按该 metadata 的 Size 在栈上开缓冲，`x22` = 容器返回缓冲（泛型结构体尺寸运行期由 VWT 决定） |
| `0x1001af96c` | `ldp x25, x26, [x20, #0x18]` | 从 `encoder` 存在体取 **metadata(x25) 与见证表(x26)**（`any Encoder` = 3 字值缓冲 + `+0x18` metadata + `+0x20` 见证表） |
| `0x1001af970..990` | `mov x0,x20; mov x1,x25; bl 0x100027dcc`；`bl 0x1001d2c84` | 前者=项目内 helper（取存在体自身的 metadata/投影，未定名）；后者 = **CodingKeys metadata**（函数体：`ldr x0,[0x100b739e8]`，未命中则 `bl 0x100976f64(mangled 0x1009822f8, ctx 0x100b26850)` 后 `stlr`，即 `swift_getTypeByMangledNameInContext` 的惰性缓存） |
| `0x1001af9a0` | `bl 0x1009760e8`（stub → GOT `0x100b1d890` → bind 2454 **`_$ss7EncoderP9container7keyedBys22KeyedEncodingContainerVyqd__Gqd__m_ts9CodingKeyRd__lFTj`**） | `encoder.container(keyedBy: CodingKeys.self)`；实参 `x0=x1=0x100b26850`、`x2=CodingKeys md`、`x3=x25`、`x4=x26`、`x8=x22`（返回值落栈） |
| `0x1001af9a4` | `sturb wzr, [x29, #-0x41]` | **key 0** 的 key 字节 = 0（`stur` 存 1 B 到栈，后面 `sub x1,x29,#0x41` 取址传参） |

### 4.2 11 个字段逐个 encode（key 值 = 字段序号 0..10）

每站形态固定：`ldrsw x8,[x25,#偏移]`（取**字段偏移**）→ 按字段宽度取值 → `mov w8,#key; sturb w8,[x29,#-X]` → `bl encode*` → `mov x23,x21; cbnz x21, 0x1001afc3c`（swifterror 出错则跳到收尾）。

| key | 地址 | 偏移取自 | 取值指令 | encode 调用（stub → 符号） | 对应字段（§2.2） |
|---|---|---|---|---|---|
| 0 | `0x1001af9dc..9f0` | 隐式 0（`x0 = x24`，未 add） | 地址传参 | `bl 0x100975d64` = `_$ss22KeyedEncodingContainerV6encode_6forKeyyqd___xtKSERd__lF`（泛型 `encode<T: Encodable>`） | `id`（UUID,16 B → 地址） |
| 1 | `0x1001afa08..30` | `md+0x14` | `add x0,x24,x8` | `0x100975d64` | `bookId`（UUID） |
| 2 | `0x1001afa3c..5c` | `md+0x18` | `ldr x0,[x24,x8]` | `0x100975d4c` = `_$ss22KeyedEncodingContainerV6encode_6forKeyySi_xtKF`（**`encode(_:Int,forKey:)`**） | `startOffset`（Int） |
| 3 | `0x1001afa68..88` | `md+0x1c` | `ldr x0,[x24,x8]` | `0x100975d4c` | `length`（Int） |
| 4 | `0x1001afa94..b8` | `md+0x20` | `ldp x0,x1,[x8]`（2 word） | `0x100975d28` = `_$ss22KeyedEncodingContainerV6encode_6forKeyySS_xtKF`（**`encode(_:String,forKey:)`**） | `selectedText`（String） |
| 5 | `0x1001afac4..afc` | `md+0x24` | `ldrb w8,[x24,x8]; sturb w8,[x29,#-0x46]`（1 B） | `0x100975d64`，`x3 = 0x100b26ce8`、`x4 = bl 0x1001d2d44`（AnnotationType metadata） | `type`（AnnotationType,1 B 枚举） |
| 6 | `0x1001afb08..b40` | `md+0x28` | `ldrb`（1 B） | `0x100975d64`，`x3 = 0x100b26c58`、`x4 = bl 0x1001d2d84`（AnnotationColor metadata） | `color` |
| 7 | `0x1001afb4c..b70` | `md+0x2c` | `ldp x0,x1,[x8]` | `0x100975ce0` = `_$ss22KeyedEncodingContainerV15encodeIfPresent_6forKeyySSSg_xtKF`（**`encodeIfPresent(_:String?,forKey:)`**） | `note`（String? → 走 IfPresent） |
| 8 | `0x1001afb7c..ba0` | `md+0x30` | `ldp x0,x1,[x8]` | `0x100975ce0` | `chapterTitle`（String?） |
| 9 | `0x1001afbac..bf8` | `md+0x34`（提前 `ldrsw x20` 并跨调用保活） | `add x0,x24,x20`（Date 8 B 按地址） | 先 `bl 0x1009727c4`（`_$s10Foundation4DateVMa`）→ `bl 0x100026200`（`x0=0x100b6d968`、`x1=[0x100b196b8]`、`x2=[0x100b196c8]`）取 `Date: Encodable` 见证 → `0x100975d64` | `createdAt`（Date） |
| 10 | `0x1001afc0c..c34` | `md+0x38` | `add x0,x24,x8` | `0x100975d64`（复用 key 9 的 Date 见证 `x26/x27`） | `updatedAt`（Date） |

（`0x100026200` = 315/323 §3 已核的「惰性 cache + `swift_getWitnessTable`」helper；`0x100972824` = `Foundation.UUID.Ma`，key 0 亦用它 + `bl 0x100026200(x0=0x100b6d960, x1=[0x100b19000+0x730 → 0x100b19730], x2=[0x100b19740])` 取 `UUID: Encodable` 见证，见 `0x1001af9ac..9cc`。）

### 4.3 收尾

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `0x1001afc3c..c48` | `ldr x8,[x28,#0x8]`；`mov x0,x22`；`mov x1,x19`；`blr x8` | `x28` 是 `KeyedEncodingContainer` metadata 的 VWT ⇒ `VWT[1]` = **destroy(value, self)**（与补证 30 §5 结论一致），销毁栈上容器 |
| `0x1001afc4c..c68` | `mov x21,x23`；`sub sp,x29,#0x50`；`ldp x29,x30,[sp,#0x50]` … `ldr x28,[sp],#0x60` | 恢复 swifterror、拆栈帧 |

⇒ **结论**：`TextAnnotation` 的编码路径 = 合成 `encode(to:)` → `Encoder.container(keyedBy: CodingKeys.self)` → 11 个字段逐个 `encode(ifPresent)`，其中 Optionals（`note`/`chapterTitle`）走 `encodeIfPresent`，基础类型（`Int`/`String`）走 `KeyedEncodingContainer` 的**专用重载**，其余走泛型 `encode<T: Encodable>`。**它自身不创建 `JSONEncoder`**（22 个 `JSONEncoder` 实例里没有它），走的是 `any Encoder` 存在体 —— 与 323 §4 的机制解释一致，本轮把它落到了见证表与函数本体。

---

## 5. 容器归属：`[TextAnnotation]`（`JSONEncoder.encode<[TextAnnotation]>` @ `0x100247ad0`）

### 5.1 负结果：没有任何类型的**字段**是 `TextAnnotation`

做法（`r331_types.py`）：从 `__TEXT,__swift5_types`（`0x100ac5118`，size `0x1158`，1110 条）与 `__TEXT,__swift5_protos`（`0x100ac9520`，size `0x1a0`）取**全部** 1110 个上下文描述符，凡 `flags & 0x1f ∈ {0x10,0x11,0x12}`（Class/Struct/Enum）就解 `+0x10` 的 fields rel32 → FieldDescriptor → 逐字段解类型（`0x01`/`0x02`/mangled 串，含"数组/可选里嵌的符号引用"展开）。

```
# descriptors with fields: 1110
# rows 4893
命中的含 "TextAnnotation" 字段类型的情形 = 11 行，全部是 TextAnnotation 自己的 11 个字段
（另有 EPUBTextAnnotation / EPUBMarksLibraryView.onAnnotation 两处，是 0x1009d7cc0 的另一个类型，不是本类型）
```

⇒ **不存在**「哪个 T 的字段类型是 `TextAnnotation`」这样的 T。§8 更正 1。

### 5.2 真正的容器 = `Array<TextAnnotation>`

`JSONEncoder.encode<[TextAnnotation]>(_:)` 站点 `0x100247ad0`，宿主函数 `0x100247840`（`r176` 下一入口 `0x100247bb4`）：

```
0x100247aa4  adrp x0, 0x100b75000 ; add x0, x0, #0xbf0   → 0x100b75bf0（惰性 metadata 缓存字）
0x100247aac  adrp x1, 0x100988000 ; add x1, x1, #0x160   → 0x100988160（type metadata record）
0x100247ab4  bl  0x1000260c8                              → x23 = [TextAnnotation] metadata
0x100247ab8  mov x23, x0
0x100247abc  bl  0x100249e20                              → x2 = 见证表（Array<TextAnnotation>: Encodable）
0x100247ac0  mov x2, x0
0x100247ac4  sub x0, x29, #0x60                           → 值缓冲（数组）
0x100247ac8  mov x1, x23                                  → [TextAnnotation] metadata
0x100247ad0  bl  0x100971e1c                              → ★ JSONEncoder.encode<[TextAnnotation]>
```

record → typeref → 元素类型（字节原文）：

```
record 0x100988160: 3a 4b 09 00 | 09 00 00 00
   rel32 0x00094b3a → 0x100988160 + 0x94b3a = 0x100a1cc9a（__TEXT,__swift5_typeref 内）；kind = 9
0x100a1cc9a: 53 61 79 02 42 b4 0f 47        = "Say" + 0x02 + rel32 + "G"
   0x02 位于 0x100a1cc9d，rel32 = 0x000fb442
   slot = 0x100a1cc9d + 1 + 0xfb442 = 0x100b180e0
   fixup(0x100b180e0) = ('rebase', 0x1009d8e54)  → TextAnnotation 上下文描述符
   ⇒ 元素 = TextAnnotation，整体 = Array<TextAnnotation>
```

⇒ 回答 323 §5 未证实 2：**`TextAnnotation` 是被当作 `[TextAnnotation]` 的数组元素编码的**（`JSONEncoder` 实例在 `0x100247840` 内部就地 `alloc+init`），因此 22 个 `JSONEncoder.encode<T>` 站点里 T 是 `[TextAnnotation]` 才是正确落点（不是「22 选 1」，是「第 22 个站点的 T = 数组」）。

---

## 6. 22 个 encode 站点里 13 个未定名的：全部定名（含 `0x100227240` 实参）

### 6.1 判定法（与 323 §8.2 不同之处：不再猜 mangled 串）

对每个站点，在 `[site-0x200, site)` 窗口内折叠 `adrp+add`，取落在 `__TEXT,__const` 的常量作「type metadata record」（8 B：`{rel32 → typeref, u32 kind}`），解 `rel32` 到 `__swift5_typeref` 再展开 `0x01`/`0x02` 符号引用 ⇒ 类型名。站点紧邻的那条 record 就是 `x1`（metadata）的来源。

### 6.2 结果表（13 个未定名站点 → 全部闭合）

| encode 站点 | 宿主函数 | record | typeref | typeref 字节/串 | 展开（类型） |
|---|---|---|---|---|---|
| `0x100084b38` | `0x100084548` | `0x10097b5d8` | `0x1009eaff6` | `Say 01 c6ccfeff G` | `[EPUBTextAnnotation]`（`0x1009d7cc0`） |
| `0x10009e8c8` | `0x10009e7dc` | `0x10097b5d8` | `0x1009eaff6` | 同上 | `[EPUBTextAnnotation]` |
| `0x1000f9c28` | `0x1000f9aec` | `0x10097d750` | `0x100a5d1f4` | `SaySSG` | `[String]` |
| `0x10010b8f0` | `0x10010b774` | `0x10097b490` | `0x1009ea58c` | `SaySiG` | `[Int]` |
| `0x1001477ac` | `0x100147574` | `0x10097f178` | `0x100a0c944` | `Say 02 f0cd10` | `[UUID]`（槽 `0x100b19738` → bind `_$s10Foundation4UUIDVMn`） |
| `0x10021f1e0` | `0x10021ebac` | `0x100988d90` | `0x100a5d2ec` | `Say 02 f0b00b` | `[TextBlock]`（`0x1009d8ecc`，9 字段） |
| `0x1002204d0` | `0x100220090` | `0x100984568` | `0x100a1caf6` | `Say 02 c6b80f` | `[PageRange]`（`0x1009d8ea4`，7 字段） |
| `0x10023cf6c` | `0x10023cd10` | `0x10097f1d8` | `0x100a0ff06` | `Say 02 4e8310` | `[ReadingSessionRecord]`（`0x1009d8e7c`，9 字段） |
| **`0x100247ad0`** | `0x100247840` | `0x100988160` | `0x100a1cc9a` | `Say 02 42b40f G` | **`[TextAnnotation]`**（`0x1009d8e54`，11 字段） |
| `0x100291a24` | `0x100291998` | `0x10097d750` | `0x100a5d1f4` | `SaySSG` | `[String]` |
| `0x100227240` | `0x1002270e8` | 运行期入参 | — | — | 见 §6.3 |

（`0x1000f9c28`/`0x100291a24` 为 `[String]`、`0x10010b8f0` 为 `[Int]`，与 323 §8.2 的结论一致；其余 7 个是 323 只能断「Array 系」的。）

### 6.3 `0x100227240` 的实参：泛型 helper 的运行期入参（不是常量）

`0x1002270e8` 的序言（`0x100227108..110`）：

```
0x100227108  mov x23, x4        ; x4 = 见证访问函数（后面 blr x23）
0x10022710c  mov x24, x3        ; x3 = type metadata record
0x100227110  mov x25, x2        ; x2 = 惰性 metadata 缓存字
```

站点前（`0x100227218..0x100227240`）：

```
0x100227218  mov x0, x25
0x10022721c  mov x1, x24
0x100227220  bl  0x1000260c8     → x20 = 该 T 的 metadata（record 由调用者给）
0x100227228  blr x23             → x2 = 见证表（value witness / Encodable 见证）
0x10022722c  mov x2, x0
0x100227230  sub x0, x29, #0x60  → 值缓冲
0x100227234  mov x1, x20         → metadata = T
0x100227240  bl  0x100971e1c     → JSONEncoder.encode<T>（T 运行期决定）
```

调用者反查（流式扫 `full.asm`，`bl 0x1002270e8` 恰 4 处）：

| 调用点 | 宿主 | x2（cache） | x3（record） | x4（见证函数） | 实例化 T |
|---|---|---|---|---|---|
| `0x100227068` | `0x100226f28` | `0x100b75c08` | `0x1009847b0` | `0x100249eac` | `[Bookmark]`（record → typeref `0x100a5d2c8` = `Say 02 ecb00b` → 槽 `0x100b183b8` → rebase `0x1009d91a8`） |
| `0x10022a6bc` | `0x10022a2b8` | `0x100b75c20` | `0x1009847b8` | `0x100249f38` | `[TextEditHistoryItem]`（typeref `0x100a1cca4` = `Say 02 58b50f` → 槽 `0x100b18200` → rebase `0x1009d9180`） |
| `0x10022a730` | `0x10022a2b8` | `0x100b75c08` | `0x1009847b0` | `0x100249eac` | `[Bookmark]` |
| `0x10022a7a8` | `0x10022a2b8` | `0x100b75bf0` | `0x100988160` | `0x100249e20` | **`[TextAnnotation]`**（与 §5.2 同一 material record/见证） |

⇒ 更正 323 §8.2 的「`0x100227240`：窗口内未取到 metadata 实参（`acc=None`），未证实」：它不是常量缺失，而是**泛型函数内部**的站点；`0x1002270e8` 是「给定 T 的 metadata 与见证，把值编码成 JSON」的通用 helper（4 个调用点各自传入具体 T）。

---

## 7. 未证实（本轮）

1. **一致性记录尾部 12 B**：`+0x14+8*N` 起恒为 `{0x00010000, 0x00000000, rel32 → 一段 mangled 名区}`（4 条 TextAnnotation 一致性、抽样数十条同形）。其 `rel32` 落点读出的串是**别的符号的中段**（如 `0x100bb56d0` → `"ResourceValuesV17fileAllocatedSizeSiSgvg"`），像是一张被共享的「符号名/类型名 blob」的尾部指针。**语义未证实**（不猜它是什么表）。
2. **一致性描述符 `+0x08` 为何恒为 0**（1872/1872 逐条统计=0）。按 Swift ABI 该字一般是 `WitnessTablePattern` 相对指针；本镜像全 0，而见证表实际**内联紧随**在 `+0x10`。是否本 Swift 版本（或链接器）改用「内联见证表 + 0 占位」布局，**未证实**（需要对照 libswiftCore 侧的同版本实现）。
3. **`flags = 0x00030000` 的位含义**：本轮只做事实记录（4 条 TextAnnotation 一致性与大量抽样同值 0x30000；`0x10097b85c` 等 `Array<...>: Encodable` 条件一致性也是 0x30000）。位 16/17 具体对应 ABI 里哪个 flag **未证实**。
4. **`0x100027dcc`**（`0x1001af970..978` 调用，`x0`=Encoder 存在体指针、`x1`=其 metadata）身份未定名；只能确定它在 `encode(to:)` 开头被用来把存在体投影出某物。
5. **字段 5/6 的 `x3 = 0x100b26ce8` / `0x100b26c58`** 未验证是否即 `AnnotationType: Encodable` / `AnnotationColor: Encodable` 见证表（只确认紧随其前的 `bl 0x1001d2d44 / 0x1001d2d84` 是相应 metadata accessor）。
6. **FieldRecord `flags` 值 0 / 2 的位语义**：只记原值（11 个字段里 `id`/`bookId` 为 0，其余为 2），未对照 `FieldRecordFlags` 定义。
7. **`[TextAnnotation]` 的落盘形态**：`0x100247840` 全函数（`..0x100247bb4`）未逐块；该站点把 JSON 写到哪个文件/键、是否与 `Position`（323 §3 的 `…json` + UUID 文件名）同构，未证实。
8. **本轮未做（时间全用于主攻 1–4）**：315 未证实 2（9 个 completion 的 `w2` 与模板 `numFields` 不自洽复核：`ReaderCatalogItemRow` 8 vs 6、`SavedMarksEmptyState` 2 vs 7）、315 未证实 4（C 表 `{rel32, 0x00100000}` 语义）、`0x1001ccd34` 本体（`0x1a5c`）逐块、`0x100971be0` 用途。

---

## 8. 更正

| # | 原表述（位置） | 更正（附证据） |
|---|---|---|
| 1 | 补证 31 §5 未证实 2 / §8.3：「要定『哪个 encoder』必须找出**哪个上述 T 的字段类型是 `TextAnnotation`**（用 `__swift5_fieldmd` typeref 查 `0x1009d8e54`）」 | **不存在这样的 T**。1110 个上下文描述符 / 4893 个字段全解类型后，唯一把 `0x1009d8e54` 当类型的只有它自己的 11 个字段（§5.1）。真正的容器是 **`[TextAnnotation]`**：`JSONEncoder.encode<[TextAnnotation]>` @ `0x100247ad0`（§5.2） |
| 2 | 补证 31 §8.2/§8.3：「Array 系未定元素 7 站 + 未取到 1 站」，并给出 `0x100227240` = `acc=None` | 13 个未定名站点**全部定名**：`[EPUBTextAnnotation]`×2、`[String]`×2、`[Int]`、`[UUID]`、`[TextBlock]`、`[PageRange]`、`[ReadingSessionRecord]`、**`[TextAnnotation]`**（§6.2）；`0x100227240` 不是「取不到」，而是泛型 helper `0x1002270e8` 内部站点，T 由 `x2/x3/x4` 运行期传入，4 个调用点 = `[Bookmark]`×2 / `[TextEditHistoryItem]` / `[TextAnnotation]`（§6.3） |
| 3 | 补证 31 §8.2：「`0x100084b38`/`0x10009e8c8` 等 7 站只能断定都是 Array 系（`Say…G` 开头），元素类型仍**未证实**（需解 Swift mangling 的相对引用节点）」 | 已解：`0x01` 节点 = `自身+1+rel32` → 上下文描述符；`0x02` 节点 = `自身+1+rel32` → 8 B 槽 → fixup（rebase 到描述符 / bind 到 `…Mn`）（§1.1/§1.2）。据此 `0x100084b38` 与 `0x10009e8c8` 的元素是 **`EPUBTextAnnotation`（`0x1009d7cc0`）**，不是 `TextAnnotation`（`0x1009d8e54`）——这两个同名前缀类型必须区分（前者 6 字段，后者 11 字段） |
| 4 | 补证 30 §3.1 / 补证 31 §2.2 隐含：「`TextAnnotation` 的 `Codable` 只在某个容器的 `encode(to:)` 内被调」 | 方向对，但更准确的是：它的 `encode(to:)` 确实只被**见证表**（`0x100980fa0`）引用，而**容器**是数组 `[TextAnnotation]`，其编码走 `JSONEncoder.encode<[TextAnnotation]>`（§5.2），`JSONEncoder` 在 `0x100247840` 内就地 `alloc+init` |

---

## 9. 本轮脚本与命令（前缀 `r331_`，全部在 `/tmp/txtr/`）

```sh
cd /tmp/txtr
# ① fieldmd 全量解析（738 条 FieldDescriptor）
python3 r331_fieldmd.py --dump 0x100aa5270          # TextAnnotation 的 11 字段原始解析（type 为符号引用）
python3 r331_typeref.py show 0x100aa5270            # ★ 11 字段类型定名（UUID/Int/String/AnnotationType/AnnotationColor/String?/Date）
python3 r331_typeref.py find TextAnnotation         # （确认没有别的类型把 TextAnnotation 当字段类型）
# ② 1110 个上下文描述符 / 4893 字段全量类型扫描（含数组/可选内嵌符号引用展开）
python3 r331_types.py > r331_types_all.txt          # 末行 "# rows 4893"；grep TextAnnotation 只有自身 11 行
# ③ 协议一致性（1872 条）+ 见证表内联结构
python3 r331_proto.py > r331_proto_all.txt          # TextAnnotation 4 条：0x100980f60/f88/fb0/fd8
python3 r331_blocks.py                              # 见证表布局（N + {req,wit} 对）与各协议 N 值对照
# ④ encode(to:) 本体 + 见证 thunk
python3 r326_dump.py 0x1001af900 0x1001afc70 > r331_f_af900.txt   # 219 条
python3 r326_dump.py 0x1001b03d0 0x1001b03e4                      # thunk: bl 0x1001af900
python3 -c '...'   # 全文件 4B 对齐 rel32 反查（r331_refs.txt）：0x1001b03d0 只有 0x100980fa0 一处
# ⑤ stub → GOT → bind 名（encode 重载定名）
python3 r331_stubnames.txt 生成脚本（import r323_stubs.parse_stubs）
#    0x100975d64 = KeyedEncodingContainer.encode<T:Encodable>(_:forKey:)
#    0x100975d4c = encode(_:Int,forKey:)   0x100975d28 = encode(_:String,forKey:)
#    0x100975ce0 = encodeIfPresent(_:String?,forKey:)   0x1009760e8 = Encoder.container(keyedBy:)
# ⑥ encode 站点类型（13 → 0）
python3 r331_sitetype2.py 0x100084b38 0x200         # 逐站点折叠 adrp+add → record → typeref → expand
python3 r331_sitetype2.py 0x100247ad0               # [TextAnnotation]
# ⑦ 0x1002270e8 的 4 个调用点（流式扫 full.asm，非 rg）
python3 - <<EOF  → r331_caller_2270e8.txt（4 处：0x100227068 / 0x10022a6bc / 0x10022a730 / 0x10022a7a8）
```

**脚本清单**：`r331_fieldmd.py`（fieldmd 解析）、`r331_typeref.py`（field 类型 + 符号引用）、`r331_types.py`（1110 描述符 / 4893 字段全量）、`r331_proto.py`（协议一致性 1872 条）、`r331_site.py` / `r331_sitetype2.py`（站点窗口折叠 + record→typeref→类型）、`r331_refs.txt|r331_proto_all.txt|r331_types_all.txt|r331_blocks.txt|r331_caller_2270e8.txt`（产物）。
**踩坑记录**：
- `__swift5_proto` 的 `protocol` 字段与见证表里的 `req[i]` 都是 **RelativeIndirectablePointer**：低 bit=1 表示「指向 8 B 槽」，槽里是 bind（`…Mp` 协议描述符 / `…Tq` 需求描述符）；不解低 bit 会得到「奇数地址 → 空名字」。
- 一致性描述符的 `typeRef` 低 bit=0 时是**直接指向上下文描述符**（不是 mangled 串）；把描述符字节当 cstring 读会得到 `"Q"`/`"R"` 这类假名字（本轮第一版 `r331_proto.py` 就踩了）。
- `0x02` 槽遇到 rebase 时，rebuild 出的是**描述符地址**（不是 metadata 地址），取名字要用 `desc+8+rel32`。

---

## 10. 同轮追加（写完 §1–§9 后又核到的 4 条小结论，均附地址/字节）

### 10.1 key 0 / 9 / 10 的见证来源 = Foundation 的 `…SEAAMc`（`Encodable` 一致性描述符）

`bl 0x100026200(cache, accessor, conformanceDesc)` 的三个入参（`0x1001af9b4..9cc` 与 `0x1001afbc4..bdc`）：

| 调用 | cache | accessor 槽 | 一致性描述符槽 | bind 名 |
|---|---|---|---|---|
| `0x1001af9cc`（key 0，UUID） | `0x100b6d960` | `0x100b19730` → bind 362 `_$s10Foundation4UUIDVMa` | `0x100b19740` → bind 364 **`_$s10Foundation4UUIDVSEAAMc`** | `UUID: Encodable` |
| `0x1001afbdc`（key 9/10，Date） | `0x100b6d968` | `0x100b196b8` → bind 347 `_$s10Foundation4DateVMa` | `0x100b196c8` → bind 349 **`_$s10Foundation4DateVSEAAMc`** | `Date: Encodable` |

⇒ key 0/1 用 `UUID: Encodable` 见证，key 9/10 用 `Date: Encodable` 见证（`x3`/`x4` 传给 `encode<T>`）。这解释了为什么 key 0/1/9/10 是同一个 `0x100975d64` 而见证不同。

### 10.2 `0x1001d2d44` / `0x1001d2d84` = 两个枚举的惰性 metadata accessor

```
0x1001d2d44  adrp x8,0x100b73000 ; ldr x0,[x8,#0xa08] ; cbz x0,0x1001d2d54   → 缓存字 0x100b73a08
0x1001d2d84  adrp x8,0x100b73000 ; ldr x0,[x8,#0xa10] ; cbz x0,0x1001d2d94   → 缓存字 0x100b73a10
```

按调用位置（key 5 = `type`、key 6 = `color`）与 §2.2 的字段类型，它们分别对应 `AnnotationType` / `AnnotationColor` 的 metadata accessor；**归属于哪一个尚未逐一核对 accessor 尾跳里的描述符地址**（列入未证实 §7.5）。

### 10.3 `0x100b26850` = `CodingKeys` 的 mangled-name 上下文描述符

`0x1001d2c84`（CodingKeys metadata 访问器）以 `x0 = 0x1009822f8`（mangled name 引用）、`x1 = 0x100b26850`（上下文）调 `0x100976f64`（= `swift_getTypeByMangledNameInContext` 系），结果 `stlr` 到 `0x100b739e8`。同一 `0x100b26850` 又被当作 `x0/x1` 传给 `0x1009760e8`（`container(keyedBy:)` 的 `Tj` thunk）。⇒ 该字是**类型上下文**而非 metadata（`FIX.get(0x100b26850) = None`，说明它不是指针槽）。

### 10.4 `0x1001af900` 的入口证明

`0x1001af900` 在 `__TEXT,__eh_frame`（`0x100ae1790..0x100b111e4`）里有 1 条 rel32 引用 `0x100aebcf4`（FDE 的 `pcBegin`），`0x1001afc70` 对应 `0x100aebd2c`。⇒ 两个地址都是**函数入口**，与 `r176_fstarts.json` 的 `[0x1001af900, 0x1001afc70)` / `[0x1001afc70, …)` 一致。
