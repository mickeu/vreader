# TXT 阅读宿主结构 · 补证 3（第 190 轮）：TextReaderPageView 构造者的 sret 数据流

## 结论先行（草稿，随扫描进展追加）

本轮开工中，先落盘骨架。当前已复核的前置事实：

- `TextReaderPageView` 类型上下文描述符 `0x1009db754`；`+0x0c` 处 relative pointer `0x1009db760 → 0x1003b3bb4` = metadata accessor。
- `makeUIView = 0x1003a16d4` / `updateUIView = 0x1003a1778` / `makeCoordinator = 0x1003a17c8`，仅在一致性描述符 `0x10098c308` 的见证槽 `0x10098c338/0x10098c340/0x10098c350` 出现（无 direct bl）。
- 待攻：以 `0x1003b3bb4` 与 metadata 槽 `0x100b2de00` 为关键词，扫全二进制与 `full.asm` 的 `adrp+add`、`bl`、值拷贝 thunk（`0x100029670`/`0x10002962c`）数据流。

（后续节：扫描范围、命中表、构造者判定、未证实项。）

---

## 一、扫前先把「锚点」校正：metadata accessor 的真实返回值是 `0x100b2ddf8`

前轮把「metadata」写成 `0x100b2de00`，本轮按 Mach-O 字节复核后**更正**为：metadata 结构体首地址 = `0x100b2ddf8`，`0x100b2de00` 只是它的 `+0x08` 描述符槽。

| 地址 | 字节原文 | 解释 |
|---|---|---|
| `0x1003b3bb4` | `adrp x0,0x100b2d000` / `add x0,x0,#0xdf8` / `mov x1,#0` / `ret` | `TextReaderPageView` metadata accessor：`x0 = 0x100b2ddf8`（metadata），`x1 = 0`（非泛型，cache = null）。 |
| `0x100b2ddf8` | u32 = `0x00000200` | metadata kind = `0x200`（Struct），与 `EbookReaderView` 的 kind 一致（补证19 实证）。 |
| `0x100b2de00` | chained-fixup（rebase）→ `0x1009db754` | `+0x08` = 类型上下文描述符指针槽（前轮报告的「metadata `0x100b2de00`」其实是这一槽）。 |
| `0x100b2de08 + 4*i`（i=0..9） | `0x0,0x10,0xd2,0xd8,0xe8,0xf0,0x108,0x110,0x118,0x120` | `+0x10` 起的 10 项 field-offset vector：静态布局已固化，10 个字段偏移与前轮表完全一致（含唯一的奇数偏移 `0xd2`）。 |
| `0x100b2de30` 起 | `0x2b868` … | 偏移向量之后的 header 尾；struct 实例 size 仍为 `0x128`（见 §二 的 `mov w2,#0x128`）。 |

**结论**：`TextReaderPageView` 是**静态布局、非泛型 struct**，metadata 只有一个（`0x100b2ddf8`），构造值本身不需要 metadata。

## 二、本轮新证：`TextReaderPageView` 的 VWT 全家桶就在 `0x1003b35bc..0x1003b3bc0`

`full.asm` + r176 函数边界（`0x1003b35bc / 0x1003b361c / 0x1003b3760 / 0x1003b396c / 0x1003b3974 / 0x1003b3ae0 / 0x1003b3b28 / 0x1003b3bb4`）逐条读出，10 个字段偏移与 `0x100b2de08` 的偏移向量**逐一吻合**：

| vaddr（函数入口） | 关键指令原文 | 对应 value-witness 操作 |
|---|---|---|
| `0x1003b35bc` | `ldr x0,[x0,#0x8]; bl 0x100976d00`(release) … `ldr x8,[x19,#0x108]; bl 0x100976a24` … `ldr x0,[x19,#0x118]; b 0x100976d00` | `destroy`：释放 `settings` 内的 6 个类引用（+0x8/+0x20/+0x68/+0x98/+0xc0/+0xe0）、两个 UIColor（+0x108/+0x110，走 objc_release 变体）、annotations 数组（+0x118）。 |
| `0x1003b361c` | 逐字段 `ldp/stp`、`ldrb w8,[x1,#0xd2]; strb w8,[x19,#0xd2]`（`0x1003b36cc`）、`ldr q0,[x1,#0xf0]; str q0,[x19,#0xf0]`、`ldp x26,x27,[x1,#0x108]; stp …, [x19,#0x108]`、`ldp x25,x8,[x1,#0x118]; stp …, [x19,#0x118]` | **`initializeWithCopy`（vwt[0x10]）**：把整块 0x128 逐字段复制并对每个类引用 `swift_retain`（`bl 0x100976d18`）。 |
| `0x1003b3760` | `ldr x0,[x1,#0x8]; ldr x21,[x19,#0x8]; str x0,[x19,#0x8]; bl 0x100976d18; mov x0,x21; bl 0x100976d00` … 直至 `ldr x8,[x20,#0x120]; str x8,[x19,#0x120]` | **`assignWithCopy`（vwt[0x18]）**：先 retain 新值再 release 旧值。 |
| `0x1003b396c` | `mov w2,#0x128` / `b 0x1009768d4` | 按 size=0x128 走 `memcpy` 家族的实现（`initializeWithTake` 的位拷贝路径）。 |
| `0x1003b3974` | `ldp x8,x9,[x1]; …; stp x8,x9,[x19,#0x120]`（无 retain，仅 release 目标旧引用） | **`assignWithTake`（vwt[0x28]）** 家族。 |
| `0x1003b3ae0` / `0x1003b3b28` | `0x1003b3b0c ldrb w8,[x0,#0x128]`、`0x1003b3b98 strb w8,[x0,#0x128]` | Optional 额外居民（extra inhabitant）相关：`getEnumTagSinglePayload` / `storeEnumTagSinglePayload` 家族，tag 字节落在 `+0x128`（= struct size，说明 Swift 用 struct 尾部填充位做 Optional tag）。 |

**要点**：`+0x128` 的 tag 字节出现在 `0x1003b3b98 / 0x1003b3b0c`，说明编译器把 `Optional<TextReaderPageView>` 的标签放在 `+0x128`，与 size 0x128 自洽（无额外增长）——进一步佐证该元数据属于 `TextReaderPageView`。

## 三、MA（metadata accessor）静态引用扫描：0 命中

扫描范围与结果（可复现）：

| 扫描 | 范围 | 命中 |
|---|---|---|
| `adrp_index.txt` 第 5 列（adrp+add 物化目标）= `1003b3bb4` | 全文件 5,004,209 字节索引（对应全二进制所有 adrp+add 对） | **0** |
| `full.asm` 全 2,477,276 行文本 `rg 1003b3bb4` | 全 `__text` 反汇编 | **1**（仅 `0x1003b3bb4` 自身那条 `adrp x0,0x100b2d000`，即题头行，不是引用） |
| 该 metadata 地址 `100b2ddf8` 的 adrp+add 命中 | 同上 | **3**：`0x1003b3bb8`（accessor 自身）、`0x1003b3e90`（见 §四）、`0x1003d6ee8`（见 §四） |

⇒ 与补证 2 一致：**没有任何 `bl 0x1003b3bb4`，也没有任何 adrp+add 把访问器当地址常量物化**。构造者只能靠「直接字段存储」或「值拷贝 VWT 调用」两条路，本轮在 §四/§五 走的是第二条之外的新边。

## 四、本轮突破口：metadata 地址的另外两处静态用户 = 一致性见证表懒加载器

`0x100b2ddf8` 除 accessor 自身外只被 **两处** adrp+add 引用，二者是同一模板的 `swift_getWitnessTable` 懒加载访问器（缓存槽 + `stlr` 发布）：

| vaddr | 指令原文 | 解释 |
|---|---|---|
| `0x1003d6ec4` | `adrp x8,0x100b7c000; ldr x0,[x8,#0x990]; cbz x0,0x1003d6ed4; ret` ／ 慢路径 `adrp x0,0x10098c000; add x0,x0,#0x308; adrp x1,0x100b2d000; add x1,x1,#0xdf8; bl 0x100976f64; adrp x8,0x100b7c000; add x8,x8,#0x990; stlr x0,[x8]; ret` | **`TextReaderPageView : UIViewRepresentable` 一致性见证表访问器**。`x0 = 0x10098c308`（补证2 已闭的 UIViewRepresentable 一致性描述符），`x1 = 0x100b2ddf8`（本类型 metadata），`bl 0x100976f64` = `swift_getWitnessTable(conformance, type)`；结果缓存在 `0x100b7c990`（`stlr` 原子发布）。 |
| `0x1003b3e6c`（先经 `0x1003b3e68 b 0x1003b3e6c` 垫片） | 同模板，慢路径 `x0 = 0x10098c2b8`（= `TextReaderPageView` 的**另一条**一致性描述符，其 `+0x04` 即补证2 记录过的 `0x10098c2bc → 0x1009db754`），`x1 = 0x100b2ddf8`，`bl 0x100976f64`，缓存槽 `0x100b7c918` | `TextReaderPageView` 对**第二个协议**的一致性见证表访问器（协议待解，见未证实 A）。 |

**`0x1003d6ec4` 的 3 个调用者**（`rg '\b0x1003d6ec4\b' full.asm` 仅 3 行，全部落在 `0x1003a187c..0x1003a193c`，紧邻 `makeCoordinator 0x1003a17c8`）：

| 函数入口（r176） | 指令原文 | 解释 |
|---|---|---|
| `0x1003a187c` | `mov x19,x2; mov x21,x1; mov x22,x0; mov x23,x8;` `0x1003a18a0 bl 0x1003d6ec4` `; mov x3,x0; mov x8,x23; mov x0,x22; mov x1,x21; mov x2,x19;` `b 0x100973604` | **见证垫片（witness thunk）**：取 UIViewRepresentable 见证表 → 放进 `x3`，再尾跳 SwiftUI 侧的实现（`x8` 保留 sret）。`x3` = 协议见证表，正是 SwiftUI 默认实现（`UIViewRepresentable` 协议扩展）的 swiftself-协议调用参数位。 |
| `0x1003a18cc` | 同形，尾跳 `0x1009735b0` | 同上，另一个协议要求槽的垫片。 |
| `0x1003a191c` | `mov x19,x0` `bl 0x1003d6ec4` `mov x1,x0; mov x0,x19; bl 0x1009735f8; brk #0x1` | 同上（`brk #0x1` = 尾随不可达，说明该协议要求是非返回或编译器已知走不到）。 |

**意义**：这三个垫片正是 `TextReaderPageView` **`View` 一致性（或其它协议一致性）见证表里的默认实现槽**——也就是说 `TextReaderPageView` 自己作为 `View` 使用时，`body`/`_makeView` 等由 SwiftUI 的 `UIViewRepresentable: View` 默认实现承担；仍**没有**值构造者。

（后续节：§五 值拷贝/构造扫描（进行中）、未证实。）

