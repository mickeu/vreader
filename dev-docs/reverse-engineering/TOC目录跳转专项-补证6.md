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

（后续节待补）
