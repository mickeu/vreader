# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证13

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（覆盖上界 `0x100977344`，只覆盖 `__TEXT.__text`+`__stubs`；**数据段一律直接读原始字节 + `r171_fixups.pkl` 解码**，`r326_dump.py` 对数据段返回 0 行）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`（30460 条）。
承接：`TXT-阅读宿主结构-补证12.md` §四「未证实」4 条 + §六「下轮可接残线」。本轮脚本前缀 `r373_`，全部放 `/tmp/txtr/`。

> 状态：**第 373 轮 · 封口完稿**
> 时间：2026-12-20 01:37 → 02:30（本地，约 53 min）；落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证13.md`
> 范围：4 条点名条目（1 `TextPaginator` 方法表 ↔ `0x1003e8b30`；2 `0x10039fc98` 缓存键三枚；3 `CoreTextPageUIView` `+0x10/+0x18` 语义；4 `0x100223398` 业务名 + `0x100987c48` 传入者）

## 一、结论汇总

1. **（条目 1）`TextPaginator` 在 ObjC 侧没有任何方法 —— `baseMethods = NULL`**。类对象 `0x100b75678` → `+0x20 data = 0x100b5031a`（= `ro|2`，`SWIFT_CLASS_IS_SWIFT_MASK`）→ `class_ro_t 0x100b50318`：`flags=0x80`、`instanceStart=16`、`instanceSize=16`、`name→0x1009bac20 "_TtC10txt_reader13TextPaginator"`、**`+0x20 baseMethods = 0`**、`baseProtocols/ivars/weakIvarLayout/baseProperties` 全 0。⇒ **`0x1003e8b30` 不是它的 ObjC 方法（已证实）**。
2. **（条目 1）它的 Swift vtable 只有 1 槽，且该槽实现指针为 0**。类描述符 `0x1009d98d4`（`__TEXT.__constg_swiftt`）`flags=0x80000050`（kind=`0x10`=Class，typeFlags=`0x8000`=`Class_HasVTable`）、`NumImmediateMembers=1`、`NumFields=0`、`FieldOffsetVectorOffset=10`、`MetadataNegativeSizeInWords=3 / PositiveSizeInWords=11 / ClassSize=0x70 / ClassAddressPoint=0x18`（勾稽：`3*8+11*8=0x70`）。`desc+0x2c` = `TargetVTableDescriptorHeader{VTableOffset=0xa, VTableSize=1}`；唯一 `TargetMethodDescriptor` @`0x1009d9908`：`flags=0x00000001`（Init、非 instance）、`rel32=0` ⇒ 实现目标 `0x1009d990c`（**不在 `__text`**，落在同一节数据里；`0x1009d9910` 已是下一个类描述符）。⇒ **vtable 里没有指向 `0x1003e8b30` 的槽（已证实）**。
3. **（条目 1，否证「0x1003e8b30 是 TextPaginator 方法」）三重反查全 0**：① 全镜像数据段 4 B 对齐扫 `rel32 == 0x1003e8b30` → **0 命中**；② `bl 0x1003e8b30` → **0 条**（`r369_callgraph callers`）；③ 数据槽 rebase/`adrp+ldr` 折叠 → **0 条**（`r371_who.py` + 新脚本 `r373_adrldr.py`）。**唯一入边是 `0x1003e7580: b 0x1003e8b30`**，而 `0x1003e7580` 自身是 `r176_fstarts.json` 里 **size=4 的纯跳板**（同型跳板 `0x1003e757c: b 0x1003e89b0`）。块内 `x20`（当 `self` 用）**在本函数内从未赋值** ⇒ 它是 **Swift `b` 尾并共享块**，挂在某 async 函数的续体分支下，**与 `TextPaginator` 类无关**。补证12 的「真分页入口」应改写为「分页调用点所在共享块」。
4. **（条目 2）三枚函数定性（已证实到指令级；并已认出结构体名 `TextAnnotation`）**：
   - **先给类型**：`0x1003a06d8` 内部 `0x1003a0750 bl 0x1001bca64` 是一枚 field-offset 访问器 thunk（`adrp x1,0x100b735c0; adrp x2,0x1009d8e54; b 0x10002aad8`），其 `x2 = 0x1009d8e54` 是一个类型上下文描述符 → **`flags=0x00010051`（kind=`0x11`=Struct）、`name → "TextAnnotation"`**；其 `FieldDescriptor`（`0x1009d8e54+0x10+s32(...) = 0x100aa5270`，`kind=0`、`FieldRecordSize=12`、`NumFields=11`）的字段名逐条读出：**`id`(UUID)、`bookId`(String)、`startOffset`(Int)、`length`(Int)、`selectedText`(String)、`type`(枚举)、`color`(枚举)、`note`(String?)、`chapterTitle`(String?)、`createdAt`(Date)、`updatedAt`(Date)**（`__swift5_reflstr` 里的名字，见 §2.2 A）。⇒ `view+0x118` 数组的元素类型 = **`TextAnnotation`（批注）**。
   - `0x1003a06d8`（size `0x204`）= **单条 `TextAnnotation` 的 key 构造器**：`x0` = 元素指针、返回值走 `x8`（Swift 间接返回）。产出 `"<UUID.description>-<Int>-<Int>-<颜色名>-<type名>"`：第一段 `id.description`；两个 Int = `startOffset`、`length`（`[x24+0x18]`/`[x24+0x1c]` 取字段偏移）；颜色名四选一 `yellow/green/blue/pink`（`0x1003a07fc/081c/0828/083c` 的 `mov/movk` 立即数拼小串）；末段 = `type` 枚举 → **非 0 → `"note"`、0 → `"highlight"`**（`0x1003a0874..0x1003a08a0`，`csel` + 小串 tag `0xE9` 里带第 9 字符 `'t'`/`'k'`）。
   - `0x1003d54f4`（size `0x14c`）= **UIColor → 串**：`objc_msgSend(color, "getRed:green:blue:alpha:", &r,&g,&b,&a)`（`0x1003d5524..0x1003d553c`）；`cbz w0` → 失败走 `objc_msgSend(color,"description")` + `_unconditionallyBridgeFromObjectiveC`（`0x1003d55dc..0x1003d55fc`）；成功则 4 个 `Double.description` 用 `'-'` 连（`0x1003d5544..0x1003d55b8`，无分隔符以外的文本）。
   - `0x1003d226c`（size `0x1cc`）= **一个 0x78 字节结构体的合成 `==`**（逐字段：`String@0x00`、`String@0x10`、`Double@0x20`、`String@0x28`、`Double@0x38`、`Double@0x40`、`Bool@0x48`（物化成 `"chapter"`/`"autoBlock"` 比较，`0x1003d2320..0x1003d2358`）、`Int@0x50`、`Int@0x58`、`Int@0x60`、`String@0x68`）。字符串比较先用「两字相等」快路，再落 `_$ss27_stringCompareWithSmolCheck__9expecting...`。
   - **在 `0x10039fc98` 中的接线**：`0x10039ff30 ldr x23,[x27,#0x118]`（`TextReaderPageView+0x118` = 数组）→ 对每个元素 `bl 0x1003a06d8`（`0x10039ff94`，循环体 `0x10039ff8c..0x10039ffc4`）→ 结果 append 进数组（`0x10039ffb8`）；`0x1003a00e0 ldr x0,[x27,#0x108]` → `bl 0x1003d54f4`（`0x1003a00e4`，`view+0x108` 是 UIColor 槽）→ 串写 `[sp,#0x20]`；最后 `0x1003a0294/0x1003a0298` 用 `bl 0x1003d226c`（`0x1003a029c`）比较「本次 0x78 B 结构（`[x29-0xf8]`，由 `0x1003a0228..0x1003a0254` 从 `x20` 拷入）」与「缓存份（`[sp,#0x150]`）」，结果 `x23` 当「缓存命中 ⇒ 跳过重建」开关。
5. **（条目 3）`CoreTextPageUIView +0x10/+0x18` = `CFRange`/`NSRange`（loc, len），16 B，不是 CGRect —— 已证实**。铁证在 `0x1003d5bb8`（`drawRect:` 的被调）：
   - `0x1003d5c00/04: ldr x8,[0x100b7c000+0x600]`（= `0x10`）→ `add x22, x20, x8`（x22 = 视图 `+0x10`）；
   - `0x1003d5c0c ldr x8,[x22,#0x8]`（= `+0x18`）`cmp x8,#1; b.lt 返回`（长度 < 1 直接不画）；
   - `0x1003d5c18 ldr x9,[x22]`（= `+0x10`）`tbnz x9,#0x3f 返回`（location 为负 → 不画）；
   - `0x1003d5c20 add x23, x9, x8`（location+length）后与 `objc_msgSend(attrString,"length")` 比（`0x1003d5c24..0x1003d5c34`）⇒ 典型的 `NSRange` 夹紧校验（整数语义：`add/cmp/tbnz #63`，若是 `CGRect` 会是 4 个 double + `fcmp`）；
   - **`0x1003d5cf0 ldp x20, x23, [x22]` → `0x1003d5cfc..0x1003d5d0c`: `mov x1,x20; mov x2,x23; mov x3,x21(path); mov x4,#0; bl 0x1009764fc = _CTFramesetterCreateFrame`** ⇒ 这对 16 B 就是传给 CoreText 的 **`CFRange stringRange`**。
6. **（条目 3 附带）`0x1003a1308` 的真实签名是 `(x20=已持有的 CoreTextPageUIView, x0=NSAttributedString, x1=loc, x2=len)`**，且 x20 由调用者传入（函数体内只保存不赋值，`0x1003a1324/0x1003a132c/0x1003a1330` 只用 `x22=x0`、`x23=0x8`、`x24=[x20+0x8]`）。调用点 `0x1003a05f4` 的 `x1=x27`（= `[sp,#0x38]`，由 `0x10039ff40 stp x27,x24,[sp,#0x30]` 存下的**夹紧后 loc**）、`x2=x23`（`0x1003a05ac ldp x8,x23,[sp,#0x48]` → `[sp,#0x50]` = **夹紧后 len**）；同一对值先写进 `Coordinator+0x10/+0x18`（`0x1003a05b0 stp x27,x23,[x0,#0x10]`，x0 = coordinator）。
7. **（条目 4，AFP 记录）`0x100987c48` = Swift **async function pointer 记录** `{rel32 → 0x1002b8ff4, u32 = 0x40}`（已证实结构 + 目标；u32 语义为强推断）**，与 `0x1002b8ff4`（async ramp，`b _swift_task_switch`）严格互指。**全镜像没有任何静态引用者**：数据 rebase 0、`adrp+add` 折叠 0（`r370_adrpx` 无该键）、`adrp+ldr` 折叠 0（`r373_adrldr.py` 全量扫，已用 `0x100b7c5f8` 做过正例校验 6 命中）。同族兄弟记录（`0x100987c28/c30/c50/c58/c60`）同样 0 引用，其目标分别是 `0x1002b8738`、`0x1002c2e38`、`0x1002c30a8`、`0x1002b9054`、`0x1002c3168`，均带 async prologue `orr x29,x29,#0x1000000000000000`。
8. **（条目 4，`0x100223398`）业务名仍未钉死，但性质前进一步（强推断）**：它的被调子图里出现 `NSCache` 三件套 selector —— `objectForKey:`、`setObject:forKey:cost:`、`lock`、`unlock`（局部函数 `0x10021b5dc`，size `0x728`）+ `UUID.uuidString` + `localizedStringForKey:value:table:` ⇒ 它是「**带 NSCache 缓存、带本地化文案、带 `Task.isCancelled` 取消检查的字符串检索**」，而不是分页。命名仍缺直接证据（详见 §四-4）。

## 二、逐条证据

### 2.1 条目 1：`TextPaginator` 的 ObjC 方法表 + Swift vtable ↔ `0x1003e8b30`

**A. 类对象 → ro → 方法表（原始字节直读，`python3 r373_meth.py cls 0x100b75678`）**

| 地址 | 原始字 / fixup | 中文解释 |
|---|---|---|
| `0x100b75678` | `rebase → 0x100b75638` | 类对象的 `isa` = 元类（元类是类对象 - `0x40`） |
| `0x100b75680` | `bind _OBJC_CLASS_$__TtCs12_SwiftObject` | 父类 = Swift 根类 |
| `0x100b75688` | `bind __objc_empty_cache` | ObjC 方法缓存（空） |
| `0x100b75690` | `0x0` | ObjC `vtable` 字（Swift 类不用） |
| `0x100b75698` | `rebase → 0x100b5031a` | **`data`**：`ro | 0x2`；掩掉低 3 位 = `0x100b50318`。`0x2` 见 `GenMeta.cpp getClassDataPointerHasSwiftMetadataBits()`（`IGM.UseDarwinPreStableABIBit ? 1 : 2`） |
| `0x100b50318` | `flags=0x00000080`，`instStart=16`，`instSize=16`，`reserved=0` | `class_ro_t` 头（`0x80` 位的确切语义本镜像未证，仅记录原值）；实例 16 B |
| `0x100b50330` | `rebase → 0x1009bac20` | `ro+0x18 name` = `"_TtC10txt_reader13TextPaginator"`（串在 `__TEXT.__cstring`，`0x1009bac20`；同节 `0x1009bac32` 还有纯名 `"TextPaginator"`） |
| **`0x100b50338`** | **`0x0000000000000000`** | **`ro+0x20 baseMethods = NULL`** ⇒ **ObjC 方法表为空** |
| `0x100b50340/48/50/58` | `0` | `baseProtocols / ivars / weakIvarLayout / baseProperties` 全 0 |
| `0x100b4a508` | `rebase → 0x100b75678` | `__objc_classlist`（`0x100b4a368..0x100b4af58`，382 条）里登记该类的条目；**全镜像对该类对象的 rebase 引用只此 1 条**；`bind` 名中**没有** `_OBJC_CLASS_$_TtC10txt_reader13TextPaginator` ⇒ 没有代码按 ObjC 类名引用它 |

**B. Swift 类描述符与 vtable（ABI 直译，`python3 r373_meth.py vtable 0x1009d98d4`）**

类元数据 `0x100b75678+0x40 = 0x100b756b8` → `rebase → 0x1009d98d4` = `TargetClassDescriptor`：

| 字段（偏移） | 值 | 解释 |
|---|---|---|
| `+0x00 Flags` | `0x80000050` | 低 5 位 `0x10` = **ContextDescriptorKind::Class**（本镜像校准：`__swift5_types` 1110 条里 `0x10`=Class 402 个 / `0x11`=Struct / `0x12`=Enum；例 `CGRect`/`_NSRange`=0x11、`EbookError`=0x12）；高 16 位 `0x8000` = **`Class_HasVTable`**（`r262_MetadataValues.h` 中 `Class_HasVTable = 15`） |
| `+0x04 Parent` | `0xfff fd98c` → `0x1009d7264` | 模块描述符 |
| `+0x08 Name` | `0xfffaaab4` → `0x100984390` | `"TextPaginator"` |
| `+0x0c AccessFunction` | `0xff856144` → `0x10022fa24` | 元数据访问器（fstart） |
| `+0x10 Fields` | `0x000ccb10` → `0x100aa63f4` | 字段描述符（`__swift5_fieldmd` 内） |
| `+0x14 SuperclassType` | `0` | 无（相对 0 = null） |
| `+0x18 MetadataNegativeSizeInWords` | `3` | `= AddressPoint/8`（`GenMeta.cpp addLayoutInfo` 注释：`MetadataLayout->getSize().AddressPoint / PointerSize`） |
| `+0x1c MetadataPositiveSizeInWords` | `11` | `= offsetToEnd/8`；与 `ClassSize=0x70`、`ClassAddressPoint=0x18` 三方勾稽：`3*8+11*8=0x70` |
| `+0x20 NumImmediateMembers` | `1` | 仅 1 个 immediate member（= 下面那个字段偏移槽） |
| `+0x24 NumFields` | `0` | `countExportableFields` = 0 |
| `+0x28 FieldOffsetVectorOffset` | `10` | 字段偏移向量在 address point + 10 字 = `0x100b75678+0x18+0x50` |
| **`+0x2c VTableOffset`** | `0x0a` | `TargetVTableDescriptorHeader.VTableOffset` |
| **`+0x30 VTableSize`** | **`1`** | 只有 1 个 vtable 槽 |
| `+0x34` 槽 0 | `flags=0x00000001`（Init、非 instance）、`rel32=0` → `0x1009d990c` | **实现指针解析到数据段，不是 `__text`** |
| `+0x3c` | 下一个类描述符起点 `0x1009d9910`（`flags=0x80000050`） | 本描述符有效载荷只到 `0x1009d9910` |

- **布局校准（同轮实证）**：对 `__swift5_types` 402 个类描述符做 `{VTableOffset,VTableSize}` + 8 B/条 `{flags, rel32}` 解析：80 个类按 `desc+0x2c` 全部通过（槽实现全落 `__text` fstart 上），8 个泛型类要按 `desc+0x38`（前面多 12 B 的泛型上下文头）。抽样：
  - `LoggerStub` `0x1009dccf0`：`{off=0xa, size=2}` → `0x1009dcd24 flags=0x1 → 0x10046965c [fstart]`、`0x1009dcd2c flags=0x10(Method,instance) → 0x100469674 [fstart]`；
  - `Facet` `0x1009dcd34`：`{0xc, 7}` → 槽 flags 依次 `0x12/0x13/0x14`（Getter/Setter/ModifyCoroutine + instance）；
  - `Group` `0x1009dce8c`：`{0xe, 13}`。

**C. `0x1003e8b30` 的入边（三重否证「它是 TextPaginator 的方法」）**

| 查询 | 结果 | 命令 / 依据 |
|---|---|---|
| 全镜像数据段 `rel32 == 0x1003e8b30`（4 B 对齐，全部节） | **0 命中** | `r373_meth.py relref 0x1003e8b30` |
| `bl 0x1003e8b30` | **0 条** | `r369_callgraph.py callers 0x1003e8b30` |
| 数据槽 rebase 入边 | **0** | `r371_who.py 0x1003e8b30` |
| `adrp+ldr` 折叠 | **0**（正例校验通过：同脚本对 `0x100b7c5f8` 给 6 命中） | `r373_adrldr.py 0x1003e8b30` |
| `full.asm` 文本命中 | 仅 2 条：`0x1003e7580: b 0x1003e8b30` 与本函数首行 | `r373_meth.py blref 0x1003e8b30` |
| `0x1003e7580` 自身 | `r176_fstarts.json` 里 **size = 4**（纯跳板）；左邻 `0x1003e757c: b 0x1003e89b0` 同型 | |
| `0x1003e8b30` 的 fstart | `0x1003e8b30`，**size `0xd0`**，下一 fstart `0x1003e8c00` | `r176_fstarts.json` |

**D. `0x1003e8b30` 本体（`r368_prof.py`，全函数骨架）**

```
1003e8b30  sub sp, sp, #0x40                                  ; 独立栈帧
1003e8b44  mov x0,#0 ; bl _$s10Foundation4UUIDVMa              ; Foundation.UUID 元数据访问器
1003e8b48..1003e8b70  ldrb w9,[x8,#0x50]; ldr x8,[x8,#0x40]; add/and #0xf/#7   ; 按 Size/AlignMask 算偏移
1003e8b74  mov x0,#0 ; bl 0x1001bdce0 [fstart]                ; 另一枚元数据访问器（0x14 B thunk）
1003e8b78..1003e8bb4  add/and #0xc9/#0x17 …                   ; 连算 6 个相对偏移（x19,x9,x8,x10,x11,x12,x22,x21）
1003e8bb8  ldr x1, [x20, x21]                                 ; 实参1 = self+off
1003e8bc0  ldp x2, x3, [x13]                                  ; 实参2,3
1003e8bc8  ldp d0, d1, [x10]                                  ; 实参4,5（两个 CGFloat）
1003e8bd0  ldp x6, x7, [x10]                                  ; 实参6,7
1003e8bd8  str x10, [sp]                                      ; 栈上第 8 个实参
1003e8bdc  add x0, x20, x19
1003e8be0  add x4, x20, x9
1003e8be4  add x5, x20, x8
1003e8be8  bl 0x100220090 [fstart]                            ; 唯一调用（补证12：→ 0x1002449c8 CTFramesetter 分页本体）
1003e8bec..1003e8bfc  ldp x29,x30 / ldp x20,x19 / ldp x22,x21 / add sp,#0x40 / ret
```

- **`x20` 在本函数内 0 次赋值**却当 `self` 基址用（`0x1003e8bdc/be0/be4` 的 `add x0/x4/x5, x20, xN`，以及 `ldr x1,[x20,x21]`）⇒ 入口必须由「同一 `x20` 约定」的调用者 `b` 过来，即 `0x1003e7580`。
- 上邻块 `0x1003e8a40..0x1003e8b2c`（属 fstart `0x1003e89b0` 一族）= **对象释放收尾**：`blr x24` 逐字段 destroy + 多枚 `bl _swift_bridgeObjectRelease`（`+0x10/+0x18/+0x20/+0x28/+0x30/+0x58/+0x88/+0xb0`）+ 尾跳 `b 0x100976d84 = _swift_deallocObject`。
- 再上邻 `0x1003e7500..0x1003e7578` = **async ramp**：`bl 0x1009770c0 = _swift_task_alloc` → `stp x22, 0x1000c63ac, [x0]`（续体指针 + async 上下文）→ `and x29, x29, #0xefffffffffffffff`（async 标记）→ `b 0x100390afc`。⇒ 这一族是**async 函数的分支块**。

**E. 结论（条目 1，已证实）**：`TextPaginator` 无 ObjC 方法、Swift vtable 1 槽且实现为空；`0x1003e8b30` 无 vtable 槽、无 `bl`/数据入边，唯一入边是 `0x1003e7580` 的 `b` 尾跳板，且它把未赋值的 `x20` 当 `self`。**`0x1003e8b30` 不是 `TextPaginator` 的方法**。补证12 §2.1 D 的「真分页入口 `0x1003e8b30`」应改写为「**分页调用点所在共享尾块**」。

### 2.2 条目 2：`0x10039fc98` 的缓存键三枚

**A0. 元素类型 = `TextAnnotation`（本轮新证，直接解开 key 的业务语义）**

| 地址 | 原文 / 值 | 说明 |
|---|---|---|
| `0x1003a0750` | `bl 0x1001bca64` | field-offset 访问器 thunk |
| `0x1001bca64` | `adrp x1,0x100b73000; add x1,x1,#0x5c0`（→`0x100b735c0`）；`adrp x2,0x1009d8000; add x2,x2,#0xe54`（→**`0x1009d8e54`**）；`b 0x10002aad8` | 标准「field offset accessor」形态：`x1` = 字段偏移向量表，`x2` = **类型的上下文描述符** |
| `0x1009d8e54` | `flags=0x00010051`（kind=`0x11`=**Struct**），`name → "TextAnnotation"` | 元素类型 = `TextAnnotation` |
| `0x1009d8e54+0x10+s32` | `0x100aa5270`（`__swift5_fieldmd`）：`kind=0`、`FieldRecordSize=12`、`NumFields=11` | `FieldDescriptor` |

`FieldDescriptor`（`0x100aa5270`，records 自 `+0x10`，每条 12 B = `{flags u32, mangledTypeName rel32, fieldName rel32}`）逐条：

| # | fieldName（串在 `__swift5_reflstr`） | mangledTypeName 可读部分 | 推断类型 |
|---|---|---|---|
| 0 | `id` | （间接） | `UUID` |
| 1 | `bookId` | （间接） | `String` |
| 2 | `startOffset` | `Si` | `Int` |
| 3 | `length` | `Si` | `Int` |
| 4 | `selectedText` | `SS` | `String` |
| 5 | `type` | `\x01C…`（间接） | 枚举（`note`/`highlight`） |
| 6 | `color` | `\x01!…`（间接） | 枚举（`yellow`/`green`/`blue`/`pink`） |
| 7 | `note` | `SSSg` | `String?` |
| 8 | `chapterTitle` | `SSSg` | `String?` |
| 9 | `createdAt` | （间接） | `Date` |
| 10 | `updatedAt` | （间接） | `Date` |

⇒ **`0x1003a06d8(TextAnnotation) -> "\(id)-\(startOffset)-\(length)-\(color)-\(type)"`**（业务：批注条目的身份串；`type` 非 0 = `note`，0 = `highlight`）。

**A. `0x1003a06d8`（size `0x204`）—— 单元素 key 构造器**

签名直证：`0x1003a06f8 mov x23, x0`（实参 = 元素指针）、`0x1003a06fc mov x22, x8`（**Swift 间接返回缓冲在 `x8`**，末尾 `0x1003a08b4 ldp x8,x9,[sp,#0x10]; stp x8,x9,[x22]` 写回 16 B 的 String）。

| 地址 | 指令原文 | 说明 |
|---|---|---|
| `0x1003a0700/04` | `mov x0,#0`；`bl 0x100972824` | `_$s10Foundation4UUIDVMa`（UUID 元数据） |
| `0x1003a0714..0x1003a0724` | `adrp x0,0x100b6f000; add x0,#0xcf8`（`0x100b6fcf8`）、`ldr x2,[0x100b19760]`（`bind _$s10Foundation4UUIDVs23CustomStringConvertibleAAMc`）、`bl 0x100026200` | 取 `UUID : CustomStringConvertible` 协议一致性 |
| `0x1003a0734` | `bl 0x100975ddc`（`_$ss23CustomStringConvertibleP11descriptionSSvgTj`） | **key 第一段 = `UUID.description`**（落 `[sp,#0x10]` 的 String） |
| `0x1003a0740/44/48` | `mov w0,#0x2d`（`'-'`）；`mov x1,#-0x1f00000000000000`（小串 tag `0xE1`）；`bl 0x100974c60`（`_$sSS6appendyySSF`） | **追加 `"-"`**（后面每次分段前都重复这一组） |
| `0x1003a0750/54/58/5c` | `bl 0x1001bca64`（field-offset 访问器 thunk）→ `ldrsw x8,[x0,#0x18]` → `ldr x8,[x23,x8]` | **取元素字段 1（Int）**：偏移来自访问器描述符 `+0x18`，值从 `元素 + 偏移` 读 |
| `0x1003a0778/80` | `mov x0,_$sSiN`；`mov x1,_$sSis23CustomStringConvertiblesWP`；`bl 0x100975ddc` | `Int.description` → 追加 |
| `0x1003a07a8..0x1003a07ac` | `ldrsw x8,[x24,#0x1c]` → `ldr x8,[x23,x8]` | **取元素字段 2（Int）**（同访问器 `+0x1c`）→ `Int.description` → 追加 |
| `0x1003a07e8..0x1003a07f4` | `ldrsw x8,[x24,#0x28]` → `ldrb w8,[x23,x8]` → `cmp w8,#1` | **取元素字段 3（枚举 Byte，按小串立即数分支）** |
| `0x1003a07fc..0x1003a080c` | `mov x0,#0x6579; movk #0x6c6c lsl16; movk #0x776f lsl32`（tag `0xE6`） | `"yellow"`（值 0） |
| `0x1003a081c..0x1003a0824` | `mov w0,#0x6c62; movk #0x6575 lsl16`（tag `0xE4`） | `"blue"`（值 2） |
| `0x1003a082c..0x1003a0834` | `mov x0,#0x7267; movk #0x6565 lsl16; movk #0x6e lsl32`（tag `0xE5`） | `"green"`（值 1） |
| `0x1003a083c/40` | `mov w0,#0x6970; movk #0x6b6e lsl16`（tag `0xE4`） | `"pink"`（其他值） |
| `0x1003a0868..0x1003a08a0` | `ldrsw x8,[x24,#0x24]` → `ldrb w8,[x23,x8]`；`csel x0, x8("note"), x9("highlight"), ne`；`csel x23, tag, tag, ne` | **取元素字段 4（Bool）**：非 0 → `"note"`，0 → `"highlight"`（`"highlight"` 9 字符，第 9 字符 `'t'` 与 tag `0xE9` 由 `0x1003a0890/94 mov x8,#0x74; movk x8,#0xe900,lsl 48` 组成，符合 Swift 小串布局） |

⇒ **key 形态（已证实，与 `TextAnnotation` 字段一一对应）**：`"<id>-<startOffset>-<length>-<yellow|green|blue|pink>-<note|highlight>"`。
`view+0x118` 数组 = `[TextAnnotation]`；本函数是该数组每条批注的身份串构造器（用于「批注集合变了 ⇒ 重排」的指纹）。

**B. `0x1003d54f4`（size `0x14c`）—— 颜色对象 → 串**

| 地址 | 指令原文 | 说明 |
|---|---|---|
| `0x1003d551c/20` | `stp xzr,xzr,[sp,#0x28]`；`stp xzr,xzr,[sp,#0x18]` | 4 个 `CGFloat` 清零（r@sp+0x30, g@sp+0x28, b@sp+0x20, a@sp+0x18） |
| `0x1003d5524/28` | `ldr x1,[0x100b65010]` → `rebase → 0x100ab69ad "getRed:green:blue:alpha:"` | selector |
| `0x1003d552c..0x1003d553c` | `add x2,sp,#0x30; add x3,sp,#0x28; add x4,sp,#0x20; add x5,sp,#0x18; bl 0x100976964` | `objc_msgSend(color, "getRed:green:blue:alpha:", &r,&g,&b,&a)` 返回 `BOOL` |
| `0x1003d5540` | `cbz w0, 0x1003d55dc` | 失败分支 |
| `0x1003d5544/48`（及 `5560/5564`、`558c/5590`、`55b8/55bc`） | `ldr d0,[sp,#0x30]`（0x28/0x20/0x18 依次）+ `bl 0x10097514c`（`_$sSd11descriptionSSvg`） | 4 个 `Double.description` |
| `0x1003d5554/58`（及 `557c/5580`、`55a8/55ac`） | `mov w0,#0x2d`；tag `0xE1`；`bl 0x100974c60` | 段间 `"-"` |
| `0x1003d55d4/5d8` | `ldp x0,x1,[sp,#0x8]` → `b 0x1003d5610` | 返回拼好的串 |
| `0x1003d55dc..0x1003d55fc` | `ldr x1,[0x100b65348]` → `"description"`；`objc_msgSend`；`_objc_retainAutoreleasedReturnValue`；`bl 0x10097496c`（`_unconditionallyBridgeFromObjectiveC`） | 失败时退回 `color.description` |

⇒ **颜色串 = `"<r>-<g>-<b>-<a>"`（4 个 Double.description，`-` 连接）或 `"<NSObject.description>"`**。

**C. `0x1003d226c`（size `0x1cc`）—— 0x78 字节结构体的合成 `==`**

| 顺序 | 地址 | 字段偏移 | 比较方式 |
|---|---|---|---|
| 1 | `0x1003d2288..0x1003d22a4` | `+0x00` String | 先比较两个 64 位字（`cmp x0,x2; ccmp x1,x3,#0,eq`），不等才 `bl 0x100975ea8`（`_$ss27_stringCompareWithSmolCheck__9expecting...`），`tbz w0,#0` → 返回 false |
| 2 | `0x1003d22ac..0x1003d22c8` | `+0x10` String | 同上 |
| 3 | `0x1003d22cc..0x1003d22d8` | `+0x20` Double | `fcmp d0,d1; b.ne fail` |
| 4 | `0x1003d22dc..0x1003d22fc` | `+0x28` String | 同 1 |
| 5 | `0x1003d2300..0x1003d230c` | `+0x38` Double | `fcmp` |
| 6 | `0x1003d2310..0x1003d231c` | `+0x40` Double | `fcmp` |
| 7 | `0x1003d2320..0x1003d23b4` | `+0x48` Bool | 先把两边的 Bool 各自物化成小串（`csel x0,x9,x8,ne`）：`x8`=`"chapter"`（`0x6863/0x7061/0x6574/0x72` + tag `0xE7`）、`x9`=`"autoBlock"`（`0x7561/0x6f74/0x6c42/0x636f` + `x11 = 'k'|0xe900<<48`）→ 再走 `_stringCompareWithSmolCheck`（等价于比较两个 Bool，但编译器按枚举描述文本生成） |
| 8 | `0x1003d23b8..0x1003d23d4` | `+0x50` Int | `cmp x8,x9` |
| 9 | `0x1003d23c8..0x1003d23d4` | `+0x58` Int | `cmp` |
| 10 | `0x1003d23d8..0x1003d23e4` | `+0x60` Int | `cmp` |
| 11 | `0x1003d23e8..0x1003d2400` | `+0x68` String（16 B） | 字比较 → 相等 `mov w0,#1`；不等再 `bl 0x100975ea8`（`0x1003d2420`） |

- **调用者（2 条，`r369_callgraph callers 0x1003d226c`）**：`0x1003a029c`（fn `0x10039fc98`）与 `0x1003a16bc`（fn `0x1003a1654`）。
- 现场：`0x1003a0228..0x1003a0254` 把 `x20` 指向的 0x78 B 结构拷进 `[x29-0xf8]`（`ldp q0,q1,[x20,#0x10]`/`#0x30`/`#0x50` + `ldur x8,[x20,#0x70]`，共 12 个字 + 尾字），`0x1003a0294/98: sub x0,x29,#0xf8; add x1,sp,#0x150; bl 0x1003d226c` ⇒ **「本次构造的 0x78 B 参数结构」vs「缓存快照（`sp+0x150`）」**，结果 `x23` 控制是否重建。
- **该结构不是「键串」，是「键结构」**：3 个 String + 3 个 Double + 1 个 Bool(`chapter`/`autoBlock`) + 3 个 Int + 1 个 String。业务含义**未证**（见 §四-3）。

**D. 三枚在 `0x10039fc98` 内的接线（顺序直证）**

```
10039ff30  ldr x23, [x27, #0x118]                 ; view+0x118 = 数组（元素带 stride，ldr x27,[x8,#0x48]）
10039ff34  ldr x19, [x23, #0x10]                  ; 元素个数
10039ff8c..10039ffc4  循环： mov x0,x23 ; bl 0x1003a06d8 ; -> 结果 append 到 __swiftEmptyArrayStorage 派生数组
1003a00e0  ldr x0, [x27, #0x108]                  ; view+0x108 = 颜色对象（UIColor）类槽
1003a00e4  bl 0x1003d54f4                         ; 颜色 → 串，落 stp x1,x0,[sp,#0x20]
1003a0158/0x1003a0284/0x1003a02b8/0x1003a02c8  bl 0x100029c5c / 0x100029a38 (泛型 copy/赋值 thunk)
1003a029c  bl 0x1003d226c                         ; 0x78 B 参数结构 == 缓存快照 → x23 (bool)
```

### 2.3 条目 3：`CoreTextPageUIView +0x10/+0x18` = `CFRange`/`NSRange`（16 B）

**A. 字段写侧（`0x1003a1308`，size `0x90`，`r368_prof.py` 全函数）**

| 地址 | 指令原文 | 说明 |
|---|---|---|
| `0x1003a131c/20/24` | `mov x19,x2`；`mov x21,x1`；`mov x22,x0` | 实参：`x0`=NSAttributedString、`x1`=loc、`x2`=len；**接收者 `x20` 由调用者带进来**（体内只保存不赋值） |
| `0x1003a132c` | `ldr x23,[0x100b7c5f8]` → `0x8` | 常量池里的偏移 = `+0x08` |
| `0x1003a1330/38` | `ldr x24,[x20,x23]`；`cmp x24,x0`；`b.eq 0x1003a135c` | `view+0x08`（旧串）== 新串 → 跳过重建 framesetter |
| `0x1003a1340` | `bl 0x100976508` | `_CTFramesetterCreateWithAttributedString` |
| `0x1003a1348..0x1003a1354` | `ldr x8,[0x100b7c608]`（`0x20`）；`ldr x9,[x20,x8]`；`str x0,[x20,x8]`；`objc_release_x9` | **`view+0x20 = CTFramesetterRef`** |
| `0x1003a135c` | `str x22,[x20,x23]` + `objc_retain_x22` | **`view+0x08 = NSAttributedString`** |
| `0x1003a136c..0x1003a1374` | `ldr x8,[0x100b7c600]`（`0x10`）；`add x8,x20,x8`；**`stp x21,x19,[x8]`** | **`view+0x10 = x1`、`view+0x18 = x2`**（16 B 成对写） |
| `0x1003a137c/94` | `ldr x1,[0x100b652b8]` → `"setNeedsDisplay"`；`b objc_msgSend(x20)` | 触发重绘 |

**B. 字段读侧（`0x1003d5bb8`，size `0x238`，`drawRect:` 的唯一被调）**

| 地址 | 指令原文 | 说明 |
|---|---|---|
| `0x1003d5be4/0x1003d5be8` | `ldr x19,[0x100b7c5f8]`（`0x8`）；`ldr x0,[x20,x19]` → `objc_msgSend(x0, "length")`；`cmp x0,#1; b.lt 返回` | `view+0x08`（串）长度 < 1 直接返回 |
| `0x1003d5c00/04/08` | `ldr x8,[0x100b7c600]`（`0x10`）；`add x22,x20,x8` | **x22 = `view+0x10`** |
| `0x1003d5c0c..0x1003d5c14` | `ldr x8,[x22,#0x8]`（= `view+0x18`）；`cmp x8,#1`；`b.lt` 返回 | **length < 1 → 不画** |
| `0x1003d5c18/1c` | `ldr x9,[x22]`（= `view+0x10`）；`tbnz x9,#0x3f` 返回 | **location < 0 → 不画**（整数符号位测试） |
| `0x1003d5c20` | `add x23,x9,x8` | `location + length` |
| `0x1003d5c24..0x1003d5c34` | `ldr x0,[x20,x19]`；`objc_msgSend "length"`；`cmp x0,x23; b.lt 返回` | `location+length > 串长度` → 不画 |
| `0x1003d5ce0..0x1003d5cec` | `ldr x8,[0x100b7c608]`（`0x20`）；`ldr x8,[x20,x8]`；`cbz` 返回 | `view+0x20`（framesetter）非空才画 |
| **`0x1003d5cf0`** | **`ldp x20, x23, [x22]`** | 把 `view+0x10`/`view+0x18` 读成一对（`loc`,`len`） |
| **`0x1003d5cfc..0x1003d5d0c`** | `mov x1,x20`；`mov x2,x23`；`mov x3,x21`（path）；`mov x4,#0`；**`bl 0x1009764fc = _CTFramesetterCreateFrame`** | **这对 16 B 就是 CoreText 的 `CFRange stringRange` 实参** |
| `0x1003d5d14/0x1003d5d18` | `bl 0x1009764f0 = _CTFrameGetVisibleStringRange`；`cmp x1,#1; b.lt` | 之后按可见区间继续（`0x1003d5dac..`） |

**C. 判定（已证实）**：`+0x10/+0x18` 是 **`NSRange`/`CFRange`（location, length）**，两个 64 位整数：
- 整数语义校验链：`cmp x8,#1`、`tbnz x9,#0x3f`、`add x23,x9,x8`、`cmp x0,x23` —— 若为 `CGRect` 必是 4 个 double + `fcmp`；
- 直接作为 `CTFramesetterCreateFrame(framesetter, CFRange, path, NULL)` 的第 2 实参；
- 写侧 `stp x21,x19,[x8]` 与读侧 `ldp x20,x23,[x22]` 的偏移完全对应（`0x100b7c600` 常量 = `0x10`）。
- **未证实**：`+0x10/+0x18` 与 `+0x08`（串）/`+0x20`（framesetter）三者谁在语义上「先」——但**都不是 `CGRect`**这一点已定论；`+0x18 .cxx_destruct`（`0x1003a1c14`）只见释放 `+0x08`/`+0x20`（`[x8,#0x5f8]`/`[x8,#0x608]`）⇒ `+0x10/+0x18` 是纯值（非对象），与 NSRange 相符。

**D. 传参来源（`0x1003a05f4` 现场）**：`0x1003a05e8 mov x1,x27`、`0x1003a05ec mov x2,x23`、`0x1003a05f0 mov x20,x24`、`0x1003a05f4 bl 0x1003a1308`：
- `x27` = `[sp,#0x38]`（`0x1003a03e8 ldp x27,x24,[sp,#0x38]` 读回；该槽由 `0x10039ff40 stp x27,x24,[sp,#0x30]` 写入的**夹紧后 location**，`r24` 来自 `0x10039fd58 bic x20,x8,x8,asr #63` 与 `0x10039fd70 csel`、`0x10039fd8c..0x10039fd98` 的 min/max 夹紧）；
- `x23` = `[sp,#0x50]`（`0x1003a05ac ldp x8,x23,[sp,#0x48]` → 高字 = `[sp,#0x50]` = **夹紧后 length**，写于 `0x10039fd9c str x8,[sp,#0x50]`；「全量」分支则是 `0x10039fd48 str x0,[sp,#0x50]` = `utf16.count`）；
- `x24` = `[sp,#0x18]`（视图对象；由 `0x10039ff2c str x23,[sp,#0x18]` 存下的原始 `x0`）⇒ `x20` = **`CoreTextPageUIView`**；
- 同一对值先落到 `Coordinator+0x10/+0x18`：`0x1003a05b0 stp x27,x23,[x0,#0x10]`（`x0` = coordinator），随后 `0x1003a05b4 stp x8,x22,[x0,#0x20]`、`0x1003a05b8 strb wzr,[x0,#0x30]`。

### 2.4 条目 4：`0x100987c48` 传入者 + `0x100223398` 业务名

**A. `0x100987c48` 是一条 Swift async function pointer 记录（已证实结构，u32 语义强推断）**

同段 `__TEXT.__const`（`0x100979200..0x1009a8703`）逐 8 B 读出（word0 = rel32，word1 = u32）：

| 记录地址 | word0（rel32） | 目标 | word1 | 目标性质 |
|---|---|---|---|---|
| `0x100987c28` | `0xff930b10` | `0x1002b8738` | `0x110` | async 续体（`0x1002b8738: orr x29,x29,#0x1000000000000000`，`stp x4,x5,[x22,#0x68]`） |
| `0x100987c30` | `0xff93b208` | `0x1002c2e38` | `0x20` | async 续体（`0x1002c2e38: orr x29,…；mov x19,x0`） |
| `0x100987c38` | `0x000a1c98` | `0x100a298d0` | `0x10` | **`__swift5_typeref` 字节流**（补证12 §2.4 已证） |
| `0x100987c40` | `0x000a1ca2` | `0x100a298e2` | `0x12` | 同上 |
| **`0x100987c48`** | **`0xff9313ac`** | **`0x1002b8ff4`** | **`0x40`** | **async ramp**（`bl 0x100977114 = _swift_task_switch`；续体 `0x1002b9014` 的 fstart size 恰为 `0x40`） |
| `0x100987c50` | `0xff93b458` | `0x1002c30a8` | `0x20` | `r176` fstart |
| `0x100987c58` | `0xff9313fc` | `0x1002b9054` | `0x30` | `r176` fstart |
| `0x100987c60` | `0xff93b508` | `0x1002c3168` | `0x20` | `r176` fstart |

- **结构判据**：Swift IRGen 的 async 函数指针就是「`{相对直指针 → 入口, i32 初值}`」两字；本地源码直证：`/tmp/irgen_dl/GenFunc.cpp:1787 emitAsyncFunctionPointer(IGM, fwd, entity, asyncLayout->getSize())`、`/tmp/irgen_dl/GenDecl.cpp:2164` 同型；`GenConcurrency.cpp:284-289` 提到该记录第二个字段是「initial context size」并会被 padding。⇒ **`0x100987c48 = {→0x1002b8ff4, 初始 async 上下文大小 0x40}`**（u32 语义=初始上下文大小：**强推断**，依据 = GenFunc 参数 `asyncLayout->getSize()` + `0x1002b8ff4` 的续体 fstart size = `0x40` 数值吻合）。
- **引用者全量反查（全部 0 命中）**：
  - `r371_who.py 0x100987c48` → 数据槽 rebase 入边 **0**；
  - `r370_adrpx.json` → 该目标无键（该索引只收 `adrp+add`，82,340 站点全是 `add`）；`0x100987c40` 有 3 条、`0x100987c38` 有 7 条（与补证12 一致）；
  - **新增 `r373_adrldr.py`**：顺扫 `full.asm` 全程跟踪 `adrp` 寄存器基址，命中 `ldr xM,[xN,#imm]` 且 `base+imm == target` → `0x100987c48` **0 命中**（正例校验：`0x100b7c5f8` 6 命中，含 `0x1003a132c`/`0x1003d5be4`/`0x1003a1c28` 等）。
- ⇒ **该记录在本镜像里没有任何静态引用者**（既无数据 rebase、也无 `adrp+add`、也无 `adrp+ldr`）。补证12 §四-2 的结论（`0x1002b8ff4` 由运行期一等值传入）得到加固：**调用方不在本镜像的静态可达范围**（推断在 dyld shared cache 侧，或该函数仅被 `swift_task_create` 一类的反射路径用到）。

**B. `0x100223398` 的性质（前进一步，命名仍未证）**

`python3 r369_blprof.py 0x100223398 0x100223900`（37 个 distinct 目标）新增证据（补证12 已列的那些不重复）：

| 目标 | 导入 / selector | 说明 |
|---|---|---|
| local `0x10021b5dc`（size `0x728`） | `_$s10Foundation4UUIDV10uuidStringSSvg` + selector `objectForKey:`、`setObject:forKey:cost:`、`lock`、`unlock` | **NSCache 缓存**（`setObject:forKey:cost:` 是 NSCache 专有 selector）+ **按 `UUID.uuidString` 做键** |
| local `0x10019c810`（size `0x2f8`） | selector `localizedStringForKey:value:table:` + `_swift_getKeyPath` + `Observation.ObservableRegistrar.access` | **本地化文案** + Observation 访问 |
| local `0x100245ddc`（size `0x818`） | selector `length`、`rangeOfString:options:range:`、`substringWithRange:` + `replacingOccurrences(of:with:options:range:)` | **文本检索/替换**（补证12 已见） |
| local `0x1001ae56c`（size `0x1e4`） | `CustomStringConvertible.description` + `_stringCompareWithSmolCheck` | 串拼/比较 |

⇒ **（强推断）`0x100223398` = 「对一批文本做去空白 + 按 Locale 的忽略大小写检索（`rangeOfString:options:range:locale:`，options `0x101`）+ NSCache 缓存（键 = UUID.uuidString）+ 取消检查 + 本地化提示」的检索/过滤函数**；结合其唯一调用者 `0x1002b9014`（async 续体）与 `w4=0xc8`（容量 200 的数组），它更可能是**全文/章节内搜索**一类的批处理，而**不是分页**（BFS 深 6 层零 CoreText，补证12 §2.1 D）。

## 三、更正前轮

| 编号 | 旧口径（出处） | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1** | 补证12 §六-1「读 `0x100b50318+0x20` 的相对方法表即可挂上类名」 | **`baseMethods = NULL`，不存在方法表**；`TextPaginator` 的 ObjC 方法数为 0；vtable 1 槽且实现为 0 | §2.1 A/B |
| **更正 2** | 补证12 §2.1 D「真分页入口 `0x1003e8b30`」 | `0x1003e8b30` 是 **`b` 尾并共享块**（唯一入边 `0x1003e7580: b`，跳板 size=4；块内 `x20` 未赋值）；全镜像对它 **0 条 rel32 / 0 条 bl / 0 条 adrp+ldr** | §2.1 C/D/E |
| **更正 3** | 补证12 §2.2 C「`0x1003a1308` 把结果交给视图（x0=视图）」 | `0x1003a1308` 的 `x0` 是 **NSAttributedString**，接收者 `x20` 由调用者带入（`0x1003a05f0 mov x20,x24`，`x24=[sp,#0x18]`=视图）；`x1/x2` = **夹紧后的 (loc,len)** | §2.3 A/D |
| **更正 4** | 补证12 §四-5「`+0x10/+0x18` 待确认是 CGRect 还是 NSRange」 | **确定为 `NSRange`/`CFRange`（loc,len）**：整数比较链 + 作为 `_CTFramesetterCreateFrame` 第 2 实参（`0x1003d5cf0 ldp x20,x23,[x22]` → `0x1003d5d0c bl 0x1009764fc`） | §2.3 B/C |
| **更正 5** | 补证12 §2.2 B「`0x1003a06d8`（UUID.description + String.append）拼一个 key 字符串」 | key = `"<id>-<startOffset>-<length>-<颜色四选一>-<note|highlight>"`，**元素类型已认出是 `TextAnnotation`**（`0x1009d8e54`，11 字段）；颜色名来自小串立即数 `yellow/green/blue/pink`，末段 `type` 枚举物化成 `note`/`highlight` | §2.2 A0/A |
| **更正 5b** | 补证10 §5「`TextReaderPageView` 字段表」未含 `+0x108`/`+0x118` | 本轮实见：**`view+0x108` = 一个颜色对象（UIColor）类槽**（`0x1003a00e0 ldr x0,[x27,#0x108]` → `bl 0x1003d54f4`）、**`view+0x118` = `[TextAnnotation]` 数组**（`0x10039ff30 ldr x23,[x27,#0x118]`，元素 stride 由 `ldr x27,[x8,#0x48]` 取） | §2.2 A0/D |
| **更正 6** | 补证12 §四-2 / §六-2「`0x1003d226c`（`_stringCompareWithSmolCheck` 包装）」 | 是 **0x78 B 结构体的合成 `==`**（3 String + 3 Double + 1 Bool(`chapter`/`autoBlock`) + 3 Int + 1 String），不是「包装」；比较目标是「本次参数结构 vs 缓存快照」 | §2.2 C |
| **更正 7** | 补证12 §2.4「`0x100987c38/c40` 同族记录 = MangledName/typeref 记录」 | 同族里**混装两种记录**：`0x100987c38/c40` 指向 `__swift5_typeref`（typeref 记录，维持）；`0x100987c28/c30/c48/c50/c58/c60` 指向 **async 函数/续体**，是 **async function pointer 记录**（`{rel32 入口, i32 初始上下文大小}`） | §2.4 A |
| **更正 8** | 补证12 §四-2「`0x1002b8ff4` 的 AFP 记录 `0x100987c48` 由谁传入：断 `0x100168ce0`」 | 静态判据已闭合到「**无任何静态引用**」；断点方案可保留但**本镜像内断不到**（推断在 dyld cache 侧或运行期反射） | §2.4 A |

## 四、未证实（逐条，均给判据）

1. **`TextPaginator` vtable 唯一槽（`0x1009d9908`：`flags=0x1`, `rel32=0`）为何是空实现**：`rel=0` → 目标 `0x1009d990c` 落在数据段。可能成因（均未证）：该 `init` 槽被 `@objc`/`@_unavailableFromObjC` 剔除后留空、或链接期 dead-strip 把 thunk 删掉。**判据**：对比同镜像另一个「vtable 槽 flags=0x1 且 rel=0」的类是否普遍；或看 `r176_fstarts` 里是否存在与 `0x1009d990c` 对应的代码地址（目前无）。
2. ~~**`0x1003a06d8` 的元素类型业务名**~~ **已闭合**：元素类型 = **`TextAnnotation`**（`0x1009d8e54`，11 字段见 §2.2 A0），key = `"<id>-<startOffset>-<length>-<color>-<type>"`。**残留（小项）**：`type` 枚举的两个 case 名（`note`/`highlight` 已由物化串确定）与 `color` 的 4 个 case 名（`yellow`/`green`/`blue`/`pink` 已由物化串确定）**与声明顺序的对应关系**未证（只知 `cmp w8,#1` / `cmp w8,#2` 的数值分支：0→yellow、1→green、2→blue、其他→pink）。**判据**：找该枚举的类型上下文描述符（`0x1009d8e54` 的 `FieldDescriptor` 里 `color` 的 mangledTypeName 指向它）读其 `EnumDescriptor` 的 case 名表。
3. **`0x1003d226c` 的 0x78 B 结构体是什么（业务名）**：仅知字段形状与 `Bool→"chapter"/"autoBlock"` 的物化串。**判据**：`0x1003a1654`（另一调用者）内该结构的构造现场；或按字段序（3 String + 3 Double + Bool + 3 Int + String）在 `__swift5_fieldmd` 找同名组合。
4. **`0x100223398` 的 Swift 符号名**：本轮把性质钉到「NSCache(`objectForKey:`/`setObject:forKey:cost:`)+`UUID.uuidString`+`localizedStringForKey:value:table:`+`rangeOfString:options:range:locale:` 检索」，但**没有名字级证据**（无 mangled 名、无 meta 反查）。**判据**：在 `__swift5_reflstr`（`0x100a92830..0x100aa1cb2`）里筛选候选字段名并与 `0x10021b5dc`（NSCache 那段）的字段偏移读对齐；或断 `0x1002b9038` 的 `x0` 返回类型（`swift_getTypeByMangledNameInContext2` 有缓存槽）。
5. **`0x100987c48` 的 u32（`0x40`）= 初始 async 上下文大小**：强推断（GenFunc `emitAsyncFunctionPointer(..., asyncLayout->getSize())` + 续体 fstart size 恰 `0x40`），但其他兄弟记录的 u32 与目标函数尺寸/续体尺寸**不总相等**（`0x1002b8738`：u32 `0x110`，fstart size `0x9c`；`0x1002c2e38`：u32 `0x20`，size `0xb0`）⇒ **判据**：对 `0x1002b8738` 找它的续体 fstart 并看是否 0x110；或读 `GenFunc.cpp:1787` 附近 `asyncLayout->getSize()` 是否指「context size」。
6. **`0x100987c48` 的运行时引用方**：静态 0 引用（rebase/add/ldr 三种都 0）。**判据**：LLDB 断 `0x1002b8ff4` 看返回地址；或扫 dyld shared cache 侧 SwiftUI 的 async 调用点（本任务范围外）。
7. **`ro+0x18 name` 之外 `class_ro_t flags=0x80` 的确切位义**：本轮只记录原值，未在本地 ABI 头里找到对应常量名。**判据**：objc4 `objc-runtime-new.h` 的 `RO_*` 位表。
8. **`+0x10/+0x18` 是否「整页可见区间」还是「本页要画的子区间」**：已证它是 `CTFrameGetVisibleStringRange` 的输入 `CFRange`（`0x1003d5cfc`），来源是 `pageTextRange(+0xf0)` 夹紧（§2.3 D）。**未证**它与 `Coordinator+0x10/+0x18`（`0x1003a05b0` 写入的同值）在别处是否被二次修改。**判据**：对 `Coordinator+0x10/+0x18` 做 `r373_adrldr.py`/`r369_callgraph` 全量读写点统计。

## 五、本轮新脚本清单（均放 `/tmp/txtr/`）

| 文件 | 说明 | 关键产物 |
|---|---|---|
| `r373_meth.py` | ① `cls <类对象>`：类对象 → `data`(ro) → `class_ro_t` 全字段 + `name`/`baseMethods`/`protos`/`ivars`/`props` → `+0x40 Description` → `TargetClassDescriptor` 头部与尾字；② `find <串>`：全镜像定位同名串及节；③ `vtable <desc>`：按 ABI 解 `TargetVTableDescriptorHeader{VTableOffset,VTableSize}` + 8 B/条 `TargetMethodDescriptor{flags,rel32}`；④ `relref <tgt>`：数据段 4 B 对齐扫 `rel32`；⑤ `blref <tgt>`：`full.asm` 文本命中（含 `b` 非尾调用跳转） | `TextPaginator`：`baseMethods=NULL`、`VTableSize=1`、槽 0 `rel=0`；`0x1003e8b30`：`relref` 0 / `blref` 唯一 `0x1003e7580: b` |
| `r373_adrldr.py <tgt…>` | **新能力**：补 `r370_adrpx.py` 只收 `adrp+add` 的缺口，顺扫 `full.asm` 做 `adrp` 基址寄存器跟踪 + `ldr xM,[xN,#imm]` 立即数折叠反查（其他写寄存器指令使跟踪失效，保守） | `0x100987c48` **0 命中**；正例 `0x100b7c5f8` 6 命中 |
| `r373_fdesc.py <desc_hex>` | 遍历某 Swift 类型上下文描述符的 `FieldDescriptor`，打印类型名 + 逐字段名/类型（`+0x10` → `FieldDescriptor`，`FieldRecordSize` 在 `+0x0a`（u16）、`NumFields` 在 `+0x0c`，记录 12 B） | `python3 r373_fdesc.py 0x1009d8e54` → `TextAnnotation` 11 字段（`id/bookId/startOffset/length/selectedText/type/color/note/chapterTitle/createdAt/updatedAt`） |
| 转储 | `r373_d5640.asm`（`0x1003d5640` 全函数 349 行，CTFrameGetLines/GetLineOrigins/GetGlyphRuns 逐行）、`r373_d39fc98.asm`（`0x10039fc98` 全函数 655 行） | §2.3 / §2.2 的逐指令引用 |

```bash
cd /tmp/txtr
python3 r373_fdesc.py 0x1009d8e54            # TextAnnotation 11 字段（0x1001bca64 的 x2 目标）
python3 r373_meth.py cls 0x100b75678          # TextPaginator: baseMethods=NULL, desc=0x1009d98d4
python3 r373_meth.py vtable 0x1009d98d4       # {off=0xa,size=1}; 槽0 flags=1 rel=0 -> 0x1009d990c
python3 r373_meth.py find TextPaginator       # 0x100984390(__const) / 0x1009bac32(__cstring)
python3 r373_meth.py relref 0x1003e8b30       # 0 命中
python3 r373_meth.py blref 0x1003e8b30        # 唯一 0x1003e7580: b 0x1003e8b30
python3 r373_adrldr.py 0x100987c48            # 0 命中（正例 0x100b7c5f8 可验）
python3 r373_adrldr.py 0x100b7c5f8            # 6 命中（正例校验）
python3 r368_prof.py 0x1003a1308 0x1003a1398  # framesetter/NSRange setter 全函数
python3 r368_prof.py 0x1003a06d8 0x1003a08dc  # key 构造器全函数
python3 r368_prof.py 0x1003d54f4 0x1003d5640  # 颜色 → 串
python3 r368_prof.py 0x1003d226c 0x1003d2438  # 0x78B 结构体 == 全函数
python3 r369_blprof.py 0x100223398 0x100223900  # NSCache + UUID.uuidString + 本地化
python3 r369_callgraph.py callers 0x1003a06d8   # 唯一 0x10039ff94
python3 r369_callgraph.py callers 0x1003d54f4   # 唯一 0x1003a00e4
python3 r369_callgraph.py callers 0x1003d226c   # 0x1003a029c / 0x1003a16bc
```

## 六、下轮可接残线

1. **`TextPaginator` 的 vtable 槽 0 空实现（§四-1）**：顺手把「`flags=0x1` 且 `rel32=0`」的全镜像统计跑出来（改 `r373_meth.py vtable` 成批量扫描 402 个类），若普遍 → 是编译产物常态（非异常）。
2. ~~**`0x1003a06d8` 的元素类型（§四-2）**~~ 已闭合（`TextAnnotation`）。下轮改做：**`color`/`type` 两个枚举的描述符**，把数值分支与 case 名对齐（`0x1009d8e54` 的 `FieldDescriptor` 里 `color`/`type` 的 mangledTypeName 就是它们的描述符）；顺带把 `TextReaderPageView` 字段表补到 `+0x108`（UIColor 类槽）与 `+0x118`（`[TextAnnotation]`）。
3. **`0x1003d226c` 的 0x78 B 结构体（§四-3）**：`0x1003a1654` 是同型调用者，读它即可拿到字段构造源；这枚结构很可能就是「**排版/分页缓存键**」（3 String + 3 Double + Bool(`chapter`/`autoBlock`) + 3 Int + String），若坐实则补证12 的「缓存键三枚」可以整体改名为「KeyStruct + 批注 key + 颜色描述」。
4. **`0x100223398` 命名（§四-4）**：用 `r373_adrldr.py` 把 `__swift5_reflstr` 的候选字段名与 `0x10021b5dc`（NSCache 段）的 field-offset 访问器对齐；同时用 `r371_who.py` 查 `0x10021b5dc` 的其它调用者（可能暴露同一类型上更多方法 → 进而定名）。
5. **`0x100987c48` 族的 u32 语义（§四-5）**：把 6 条同族记录的 `{目标, u32}` 与各自 `fstart`/续体尺寸、以及 ramp 里 `swift_task_alloc(size)` 的 `size` 立即数三方对齐（ramp 内 `mov x0,#size` 就在 `0x1003e7510` 那一族里出现过 `ldr w0,[x8,#0xc7c]`——那是温哥华式的「读常量池里的 task size」，可直接拿来做第四方校验）。
6. **工具侧**：`r373_adrldr.py` 已能补 `adrp+ldr` 折叠，两枚索引（`r370_adrpx.json` 的 add + 本脚本的 ldr）合起来才是「地址 → 引用点」的完整静态口径；建议下轮把 `r373_adrldr.py` 的输出也落成 JSON（`r373_adrldr.json`）以复用。
