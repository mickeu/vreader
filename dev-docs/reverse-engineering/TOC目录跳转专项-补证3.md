# TOC 目录跳转专项 · 补证 3（第 161 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，基址 0x100000000，strip，VA=0x100000000+fileoff）。
素材：`/tmp/txtr/full.asm`、`/tmp/txtr/r156_rebases.json`、`/tmp/txtr/adrp_map.pkl`、`/tmp/txtr/meta_all.json`、`/tmp/txtr/stubmap.json`。
承接：`TOC目录跳转专项-补证2.md`（第 156 轮）。
节号/地址均为 VA。段表：`__TEXT.__text` 0x100004000+0x96dbf4；`__DATA_CONST.__got` 0x100b18000+0x6460；`__DATA_CONST.__const` 0x100b1e460+0x2bf08；`__DATA_CONST.__constg_swiftt` 0x1009d70d4+0x1330c；`__TEXT.__swift5_fieldmd` 0x100aa1cb4+0x13150；`__TEXT.__swift5_proto` 0x100ac33d8+0x1d40。

---

## 1. 结论速览

1. **0x100b1ee48 不是一个"元数据块"，而是「VWT + 类型元数据」的连续排布**：
   - `0x100b1edf8` = `EbookNavigationItem` 的 **value witness table**（8 个函数指针 + size + stride + flags/extraInhabitants，共 0x58 字节，实际占位到 0x100b1ee4f）；
   - `0x100b1ee60` = **类型元数据指针**（Metadata\*），`[-8]=VWT 指针`、`[0]=0x200`(MetadataKind::Struct)、`[+8]=类型描述符 0x1009d763c`；`0x100b1ee48` 这个"魔数"只是 VWT 尾部的 `flags/extraInhabitantCount`（`0x02030007 / 0x7fffffff`），不是结构体头。
2. **EbookNavigationItem 字段布局（字节级）**：`title:String @+0x00`、`path:String @+0x10`、`fragment:String? @+0x20`、`depth:Int @+0x30`；`size=stride=0x38`、8 字节对齐。字段偏移来自元数据之后的 4 个 u32 向量 `0x100b1ee70..0x100b1ee7f`。
3. **EbookNavigationItem 的一致性只有 3 个**：`Swift.Equatable`(0x100979a38)、`Swift.Encodable`(0x10097a0dc)、`Swift.Decodable`(0x10097a154)，均在 `__swift5_proto` 有登记（0x100ac3428 / 0x100ac34a8 / 0x100ac34b4）。
4. **引用 0x100b1ee60（=ENI 元数据）的代码点全二进制只有 5 条**（adrp+add，无 adrp+ldr、无索引读、无静态代码指针），分别落在 5 个宿主函数里（§4）。
5. **数据来源已对上**：`__cstring` 内嵌 JS `renderReadOnlyMarkdown`（0x1009a99a0）生成 `{title, path:'document.html', fragment: id, depth}` 的对象数组 —— 与 ENI 的四个字段一一对应（`fragment` 就是 `'jingye-heading-' + n` 标题锚点 id）。跳转端的 JS `0x1009af850` 用 `document.getElementById(fragment)` 求滚动位置。（§5）

---

## 2. 0x100b1edf8..0x100b1ee80 原始字节与解读（事实）

原始 8 字节字（`Payload/txt-reader.app/txt-reader` @ fileoff = VA-0x100000000）：

```
0x100b1edf8 001000000002b868   rebase -> 0x10002b868   VWT[0] initializeBufferWithCopyOfBuffer
0x100b1ee00 0010000000028a40   rebase -> 0x100028a40   VWT[1] destroy
0x100b1ee08 0010000000028a70   rebase -> 0x100028a70   VWT[2] initializeWithCopy
0x100b1ee10 0010000000028acc   rebase -> 0x100028acc   VWT[3] assignWithCopy
0x100b1ee18 0010000000028b60   rebase -> 0x100028b60   VWT[4] initializeWithTake
0x100b1ee20 0010000000028b7c   rebase -> 0x100028b7c   VWT[5] assignWithTake
0x100b1ee28 0010000000028bd8   rebase -> 0x100028bd8   VWT[6] getEnumTagSinglePayload
0x100b1ee30 0050000000028c20   rebase -> 0x100028c20   VWT[7] storeEnumTagSinglePayload（next 域非 0，末项）
0x100b1ee38 0000000000000038   size  = 0x38
0x100b1ee40 0000000000000038   stride= 0x38
0x100b1ee48 7fffffff02030007   flags = 0x02030007（低 32 位）, extraInhabitantCount = 0x7fffffff（高 32 位）
0x100b1ee50 0000000000000000   0（对齐填充 / VWT 尾部）
0x100b1ee58 0020000000b1edf8   rebase -> 0x100b1edf8   metadata[-8] = VWT 指针
0x100b1ee60 0000000000000200   metadata[0]  = 0x200      MetadataKind::Struct
0x100b1ee68 00300000009d763c   rebase -> 0x1009d763c   metadata[+8] = EbookNavigationItem 类型描述符
0x100b1ee70 0000001000000000   u32 向量: 0x00, 0x10
0x100b1ee78 0000003000000020   u32 向量: 0x20, 0x30
```

- `0x1009d7620..0x1009d7674` 三个相邻描述符（步长 0x1c）：`0x1009d7620=EPUBPrintSource`、`0x1009d763c=EbookNavigationItem`、`0x1009d7658=EbookSection`（`meta_all.json` / `__swift5_types` 0x100ac5188/0x100ac518c/0x100ac5190 一一对应）。
- 三个同构单元互相对齐，证实每个单元的规格是 `[VWT 0x58][pad 8][metadata 前导字 8][kind 8][desc 8][字段偏移 4*n]`：

| 单元 | VWT | metadata | 描述符 | 字段偏移向量 | size/stride |
|---|---|---|---|---|---|
| EPUBPrintSource | `0x100b1ed60` | `0x100b1edc8` | `0x1009d7620` | `0x100b1edd8..0x100b1edf7` = 0,0x10,0x18,0x20,0x28,0x30,0x40,0x48（8 项） | 0x50 |
| EbookNavigationItem | `0x100b1edf8` | `0x100b1ee60` | `0x1009d763c` | `0x100b1ee70..0x100b1ee7f` = 0,0x10,0x20,0x30（4 项） | 0x38 |
| EbookSection | `0x100b1ee80` | `0x100b1eee8` | `0x1009d7658` | `0x100b1eef8` = 0,0x10（2 项） | 0x20 |

（第 156 轮把 `0x100b1ee48`+`0x7fffffff02030007` 称为"元数据块首 / 魔数"是误读：该 8 字节是 VWT 的 flags+extraInhabitantCount 字段；`0x100b1edb0` / `0x100b1eed0` 同理。）

---

## 3. EbookNavigationItem 字段布局（字段名 / 偏移 / 类型）

字段名/类型来自字段描述符 `0x100aa2164`（`FieldDescriptor{Kinds, FieldRecordSize=12, NumFields=4}`，FieldRecord=`{u32 flags; rel32 mangledTypeName; rel32 fieldName}`）现场解码：

| # | 字段名 | mangled 类型 | 偏移（元数据内 u32 向量） | 大小 | 证据 |
|---|---|---|---|---|---|
| 0 | `title` | `SS` = `String` | +0x00 | 0x10 | `0x100b1ee70` 低 u32 = 0 |
| 1 | `path` | `SS` = `String` | +0x10 | 0x10 | `0x100b1ee70` 高 u32 = 0x10 |
| 2 | `fragment` | `SSSg` = `String?`（Sg=Optional） | +0x20 | 0x10 | `0x100b1ee78` 低 u32 = 0x20 |
| 3 | `depth` | `Si` = `Int` | +0x30 | 0x08 | `0x100b1ee78` 高 u32 = 0x30 |

`size=0x38=0x30+8`、`stride=0x38`、`flags=0x02030007`（非 POD，含强引用/String，需 destroy）、`extraInhabitantCount=0x7fffffff`（无额外栖息值）。四个 FieldRecord 的 flags 均为 `0x2`（`FieldRecordFlags::IsVar`）——与 `title/path/fragment/depth` 全是 `let` 的 Decodable 值类型结构体一致。

同一轮补解的另外两个字段描述符（`__swift5_fieldmd`）：

| 字段描述符 | 所属类型 | 字段记录（名 : 类型） |
|---|---|---|
| `0x100aa94ec` | `ReaderCatalogList`(desc `0x1009db9e4`) | `items : SayxG`（`Array<τ_0_0>`，泛型参数引用）、`currentID : 符号引用`、`settings : 符号引用`、`maximumListHeight : 符号引用`、`row : q_xc`（`(τ_0_0) -> ()` 闭包）、`_contentHeight : 符号引用`（6 项，FieldRecordSize=12） |
| `0x100aa9d24` | `ReaderCatalogPanel`(desc `0x1009dbd48`) | `blocks : Say…`（`Array<…>`，元素类型为符号引用）、`currentBlockIndex : Si`(Int)、`settings : 符号引用`、`maximumListHeight : 符号引用`、`onSelect : y…c`（`() -> ()` 无参闭包）（5 项） |

> 说明：`0x100aa94ec` / `0x100aa9d24` 的 mangledTypeName 字段里出现"符号引用"（`rel32` 落到 `__swift5_typeref`/`__swift5_reflstr` 的符号节点，且有几项 mangled 字段为 0 表示复用上一项/上下文类型），故其具体类型名只能部分直读（`Int`、闭包形态、`Array<…>` 可读；`settings`/`currentID`/`maximumListHeight`/`_contentHeight` 只有名字，类型待验证）。**字段名全部闭合**。

---

## 4. 引用 0x100b1ee60（ENI 元数据）的代码点：全量 5 条

扫描方式：`rg -n -A8 '\tadrp\tx[0-9]+, 0x100b1e000' full.asm` 后按寄存器跟踪 `add xN, xN, #off`；同时查 `adrp_map.pkl`（对 0x100b1ee00..0x100b1ef00 区间只有 `0x100b1ee60` 与 `0x100b1eee8` 两个目标）、`r156_rebases.json`（无任何代码指针指向该块；`0x100b1ee58/0x100b1ee68` 两格是 rebase 数据指针，非代码引用）。

`add x?, x?, #0xe60`（基址 0x100b1e000）命中 5 条，全部落在 `__text` 0x1000xxxx..0x100198xxx：

| # | 引用指令地址 | 指令 | 宿主函数（起..止） | 语义 |
|---|---|---|---|---|
| 1 | `0x100027f94` | `add x1, x1, #0xe60`（前一条 `0x100027f90 adrp x1,0x100b1e000`） | `0x100027f80..0x100027fac`（`ret` 结束；fstarts 块 0x100027f80..0x100028030 把相邻 2 个函数并在一起） | `x0=0x10097a154`(ENI:Decodable 一致性描述符)，`bl 0x100976f64`=`swift_getWitnessTable(conf, ENI metadata)`；结果 `stlr` 写入懒缓存 `0x100b6d3d8` |
| 2 | `0x100028204` | `add x1, x1, #0xe60` | `0x1000281f0..0x10002821c` | 同上，`x0=0x10097a0dc`(ENI:Encodable)，`swift_getWitnessTable`，结果存 `0x100b6d418` |
| 3 | `0x100028c70` | `add x0, x0, #0xe60` | `0x100028c6c..0x100028c78`（叶函数：`mov x1,#0; ret`） | **ENI 的类型元数据访问器**（返回 metadata=0x100b1ee60，第二返回值 0） |
| 4 | `0x1000edf04` | `add x3, x3, #0xe60` | `0x1000ede64..0x1000edf50`（size 0xec） | `bl 0x100976cd0`=`swift_arrayInitWithCopy`，x3=元素元数据；内联 `mov w8,#0x38`（stride）与 `mov x9,#0x20` → **Array<EbookNavigationItem> 扩容/拷贝专用化**（`malloc_size`→容量折半算法→`swift_allocObject`） |
| 5 | `0x100198c28` | `add x3, x3, #0xe60` | `0x100198b28..0x100198c54`（size 0x12c） | 同款 `Array<EbookNavigationItem>` 专用化拷贝（`mov w8,#0x38; madd x8,x22,x8,x1`，末尾 `blr x19` 逐元素拷贝、`str xzr,[x20,#0x10]` 清理） |

补充：`0x100028c6c`（元数据访问器）**没有任何 `bl` 调用者、adrp 引用或数据指针** —— 只能经运行时一致性查询（`swift_getWitnessTable(conf, metadata)` 已直接把 metadata 写死在上面两条懒缓存里）触达。

### 4.1 两个 Array<EbookNavigationItem> 专用化的上游

| 专用化函数 | 直接 `bl` 调用者 | 说明 |
|---|---|---|
| `0x1000ede64` | `0x100011e10`（宿主 `0x100010824..0x100012a90`，size 0x226c） | `mov w9,#1; orr x3,x9,x8,lsl #1` 后 `add x1,x22,#0x20`（数组存储区）→ 追加/扩容 |
| `0x100198b28` | `0x100196630`（`0x100196494..0x100196658`，尾调 `b 0x100198b28`）、`0x100197eb8`（`0x100197ea4..0x100197ec4`，尾调） | `0x100196630` 前的 `0x100196634..0x100196654` 还带出 `x6=0x100b1eee8`（EbookSection 元数据）、`x5=0x10097a340`、`x4=0x100b6d630`，是一条通用泛型特化（EbookSection 侧）路径 |

---

## 5. 数据来源与跳转端（事实）

`__TEXT.__cstring` 0x1009a99a0 起一条 JS 字符串（`renderReadOnlyMarkdown`）原文（截取关键句）：

```
renderer.heading = function(token) {
  ...
  const id = 'jingye-heading-' + headingIndex++;
  if (headings.length < 6000) headings.push({title: title(token.tokens), path: 'document.html', fragment: id, depth: token.depth - 1});
  ...
};
...
return {body, headings}
```

- 键名集合 `{title, path, fragment, depth}` 与 ENI 四字段完全一致；`path` 恒为 `'document.html'`，`fragment` 为 `'jingye-heading-<n>'`，`depth` 为 `token.depth - 1`（Int，`Heading` 的 depth 语义），`title` 为标题纯文本。
- 因此 **ENI 不是 EPUB/PDF 的目录项**，而是 **app 自己把 Markdown 渲染成 HTML 时，marked.js 同步产出的「标题锚点清单」经 JSON 回传后在 Swift 侧 Decodable 出来的结果**（数组上限 6000 条，与 `headings.length < 6000` 对应）。
- 跳转端 JS：`0x1009af850` 起字符串 `const target = document.getElementById(fragment) || document.getElementsByName(fragment)[0]; return target ? Math.max(0, target.getBoundingClientRect().top + scrollY) : 0;` —— **给定 fragment 求页面内滚动偏移**，这就是"目录点一下 → targetFragment"的浏览器侧落点。
- 另一条（EPUB 目录条目跳页，属 `EbookCatalogEntry` 家族）在 `0x1009b4020`：`entry.fragment ? document.getElementById(entry.fragment) ...` 换算列页号。

---

## 6.1 追加（同一轮，截止前补记）

- 全二进制 **唯一** 直接引用 `renderReadOnlyMarkdown` 脚本字符串首字节 `0x1009a99a0` 的代码点：`0x100023668 adrp x8,0x1009a9000` + `0x10002366c add x8,x8,#0x9a0`，随后 `0x100023670 sub x8,x8,#0x20`、`0x100023678 orr x1,x8,#0x8000000000000000` —— 正是 Swift 字符串字面量 ABI（`charaddr-0x20 | 0x8000…`）；其后 `0x10002367c bl 0x100974948`（Swift String 构造桩）。宿主即「拼装 Markdown 渲染页 JS」的那段代码。
- 端到端链条（本轮到 JS 两端闭合）：`0x100023668` 处构造并注入 renderReadOnlyMarkdown JS → JS 返回 `{body, headings}` → Swift 侧 JSON 解码出 `[EbookNavigationItem]`（Decodable/Encodable 一致性 + `Array<EbookNavigationItem>` 专用化在 §2/§4 已证）→ 目录行显示 `title` → 点击后把 `fragment` 交给 `0x1009af850` 的 JS 求滚动偏移。中间"Swift 侧 decode 与点击回调"的指令地址本轮未取到（见未证实 3）。

---

## 6. 未证实

1. `0x100010824..0x100012a90`（调用 Array<ENI> 扩容的巨型函数）的 Swift 符号身份：入口用 `bl 0x1000260c8`（x0=缓存 0x100b6d5e0，x1=一致性描述符 0x10097a300）取厚度见证表并做动态栈分配（`blr x16` 于 `0x100b19f28`），需进一步解 0x10097a300 的协议名与 `0x100b6d5e0` 缓存名。
2. ENI 的 `Decodable.init(from:)` 实现体地址：本轮的 3 条一致性描述符采用 0x28 字节紧凑记录（`+0x14` 为 rel→`$sSe4fromxs7Decoder_p_tKcfCTq` 之类的 required 描述符符号槽），witness 实现指针位置尚未定位（`WitnessTablePattern` 字段为 0）。
3. 「谁读 ENI 的字段驱动跳转」的 Swift 侧函数（读 +0x20 fragment 后调用 JS 求偏移的那段）尚未定位到具体地址；目前证据链只到 JS 字符串与 Swift 数据结构两端。

---

## 7. 本轮脚本

- `/tmp/txtr/r161_fix.py`：chained fixups 的导入表解析（bind ordinal → 符号名），用于 0x10097a154/0x10097a0dc/0x100979a38 的 `Protocol` 字段（GOT 槽 bind）解码。
- `/tmp/txtr/r161_scan.py`：adrp+add 目标扫描（本轮因一次性 readlines 101MB 太慢，改用 `rg -n -A8` + 寄存器跟踪；脚本保留作备用）。
- （未落盘的临时命令：字段描述符现场解码、元数据块十六进制转储，均已在正文附原始字节。）
