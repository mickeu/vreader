# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证13

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（覆盖上界 `0x100977344`；数据段一律直接读原始字节 + `r171_fixups.pkl` 解码）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`（30460 条）。
承接：`TXT-阅读宿主结构-补证12.md` §四「未证实」4 条 + §六「下轮可接残线」。本轮脚本前缀 `r373_`，全部放 `/tmp/txtr/`。

> 状态：**第 373 轮 · 进行中（已落 §一~§二.1，其余逐节追补）**
> 时间：2026-12-20 01:37 → （本地）
> 范围：4 条点名条目（1 `TextPaginator` 方法表 ↔ 0x1003e8b30；2 `0x10039fc98` 缓存键三枚；3 `CoreTextPageUIView` +0x10/+0x18 语义；4 `0x100223398` 业务名 + `0x100987c48` 传入者）

## 一、结论汇总

1. **（条目 1）`TextPaginator` 的 ObjC 方法表是空的 —— `baseMethods = NULL`**：类对象 `0x100b75678` → `+0x20 data = ro|0x2`（`0x100b5031a`，低 2 位 = `FAST_IS_SWIFT_STABLE`）→ `class_ro_t 0x100b50318`，其 `+0x20 baseMethods = 0`（`0x100b50338` 原始字 `00000000…`）、`baseProtocols/ivars/props` 全 0，`name → 0x1009bac20 "_TtC10txt_reader13TextPaginator"`、`instanceStart=16 / instanceSize=16`。⇒ **`0x1003e8b30` 不可能是它的 ObjC 方法**。
2. **（条目 1）它的 Swift vtable 只有 1 个槽，且该槽的实现指针为 0**：类描述符 `0x1009d98d4`（`__TEXT.__constg_swiftt`，`flags=0x80000050`：kind=`0x10`=Class，typeFlags=`0x8000`=`Class_HasVTable`）`NumImmediateMembers=1 / NumFields=0 / FieldOffsetVectorOffset=10`；`desc+0x2c` 的 `TargetVTableDescriptorHeader = {VTableOffset=0xa, VTableSize=1}`，唯一 `TargetMethodDescriptor` 在 `0x1009d9908`：`flags=0x00000001`（Init，非 instance）、`rel32=0` ⇒ 目标 `0x1009d990c`（**不在 `__text`**，0x1009d9910 已是下一个类描述符）。⇒ **vtable 里没有指向 `0x1003e8b30` 的槽**（对全镜像数据段做 `rel32 == 0x1003e8b30` 扫描：**0 命中**；`bl 0x1003e8b30` 调用点：**0 条**）。
3. **（条目 1）`0x1003e8b30` 是「被 `b` 尾并进来的共享块」**：唯一入口是 `0x1003e7580: b 0x1003e8b30`，而 `0x1003e7580` 本身是一个 **4 字节 fstart 跳板**（`r176_fstarts.json` 里 `0x1003e7580` size=`0x4`；同型跳板还有 `0x1003e757c: b 0x1003e89b0`）。块内 `x20` 未赋值即被当 `self` 用（`0x1003e8bdc add x0, x20, x19`），⇒ 它是**某 async/continuation 函数的尾调用共享块**，不是可 `bl` 的独立入口。
4. （条目 2 / 3 / 4 见 §二.2~§二.4，写入中）

## 二、逐条证据

### 2.1 条目 1：`TextPaginator` 的 ObjC 方法表 + Swift vtable ↔ `0x1003e8b30`

**A. 类对象 → ro → 方法表（原始字节直读，`r373_meth.py cls 0x100b75678`）**

| 地址 | 原始字 / fixup | 中文解释 |
|---|---|---|
| `0x100b75678` | `rebase → 0x100b75638` | 类对象的 `isa` = 元类（元类对象比类对象低 `0x40`） |
| `0x100b75680` | `bind _OBJC_CLASS_$__TtCs12_SwiftObject` | 父类 = Swift 根类 |
| `0x100b75688` | `bind __objc_empty_cache` | ObjC 方法缓存（空） |
| `0x100b75690` | `0x0` | ObjC `vtable` 字（Swift 类不用） |
| `0x100b75698` | `rebase → 0x100b5031a` | **`data`**：`ro | 0x2`，掩掉低 3 位 → `0x100b50318`（`0x2` = `SWIFT_CLASS_IS_SWIFT_MASK`，`GenMeta::getClassDataPointerHasSwiftMetadataBits()` 返回 `2`） |
| `0x100b50318` | `flags=0x00000080`，`instStart=16`，`instSize=16`，`reserved=0` | `class_ro_t` 头：相当于「有 C++ 析构」位，实例 16 B（`isa` + 1 个字） |
| `0x100b50330` | `rebase → 0x1009bac20` | `ro+0x18 name` = `"_TtC10txt_reader13TextPaginator"` |
| **`0x100b50338`** | **`0x0000000000000000`** | **`ro+0x20 baseMethods = NULL`** ⇒ **ObjC 方法表为空** |
| `0x100b50340/48/50/58` | `0` | `baseProtocols / ivars / weakIvarLayout / baseProperties` 全 0 |
| `0x100b4a508` | `rebase → 0x100b75678` | `__objc_classlist` 中登记该类的条目（382 条之一；`0x100b4a368..0x100b4af58`）；全镜像对该类对象的 rebase 引用只有这 1 条；`bind` 名里 **没有** `_OBJC_CLASS_$_TtC10txt_reader13TextPaginator` ⇒ 本镜像代码里没有任何地方按 ObjC 类名引用它 |

**B. Swift 类描述符与 vtable（ABI 直译，`r373_meth.py vtable`）**

类元数据 `0x100b75678+0x40 = 0x100b756b8` → `rebase → 0x1009d98d4` = `TargetClassDescriptor`：

| 字段（偏移） | 值 | 解释 |
|---|---|---|
| `+0x00 Flags` | `0x80000050` | 低 5 位 `0x10` = **ContextDescriptorKind::Class**（本镜像校准：`0x11`=Struct、`0x12`=Enum，见 `__swift5_types` 1110 条统计 312/208/198/125…）；高 16 位 `0x8000` = **`Class_HasVTable`**（`r262_MetadataValues.h:2188 Class_HasVTable = 15`） |
| `+0x04 Parent` | `0xfff fd98c` → `0x1009d7264` | 模块描述符 |
| `+0x08 Name` | `0xfffaaab4` → `0x100984390` | `"TextPaginator"` |
| `+0x0c AccessFunction` | `0xff856144` → `0x10022fa24` | 元数据访问器（`r176` fstart） |
| `+0x10 Fields` | `0x000ccb10` → `0x100aa63f4`（`__swift5_fieldmd`） | 字段描述符 |
| `+0x14 SuperclassType` | `0` | 无（相对 0 = null） |
| `+0x18 MetadataNegativeSizeInWords` | `3` | `AddressPoint/8`（`GenMeta::addLayoutInfo`） |
| `+0x1c MetadataPositiveSizeInWords` | `11` | `offsetToEnd/8`；`3*8+11*8 = 0x70 = ClassSize` ✓ |
| `+0x20 NumImmediateMembers` | `1` | 仅 1 个 immediate member（= `FieldOffsetVectorOffset` 那个字段偏移槽） |
| `+0x24 NumFields` | `0` | 可导出字段 0（`countExportableFields`） |
| `+0x28 FieldOffsetVectorOffset` | `10` | 字段偏移向量在 address point + 10 字 = `0x100b75678+0x18+0x50 = 0x100b756e0` |
| `+0x2c VTableOffset` | `0x0a` | vtable 在 address point + 0xa 字 |
| `+0x30 VTableSize` | **`1`** | **vtable 只有 1 个槽** |
| `+0x34` 槽 0 | `flags=0x00000001`（Init、非 instance），`rel32=0` → `0x1009d990c` | **实现指针解析到数据段内，非 `__text`** ⇒ 该槽在本编译产物里是「空/未填」态 |
| `+0x3c` | 下一个类描述符起点 `0x1009d9910`（`flags=0x80000050`） | 说明本描述符有效载荷只到 `0x1009d9910` |

- 布局校准（同轮验证，`r373_meth.py` 对 402 个类描述符扫描）：`LoggerStub`（`0x1009dccf0`，`VTableOffset=0xa, VTableSize=2` → `0x1009dcd24 flags=0x1 → 0x10046965c [fstart]`、`0x1009dcd2c flags=0x10(Method,instance) → 0x100469674 [fstart]`）、`Facet`（`0x1009dcd34`，`size=7`：`0x12/0x13/0x14` = Getter/Setter/ModifyCoroutine+instance）、`Group`（`0x1009dce8c`，`size=13`）。⇒ **`desc+0x2c` = `{VTableOffset, VTableSize}`、`desc+0x34` 起 8 B/条 `{flags, rel32 impl}` 的读法在本镜像成立**（80 个类按 `h=0x2c` 全通过，8 个泛型类需 `h=0x38`）。

**C. `0x1003e8b30` 的入边（三重否证「它是 TextPaginator 方法」）**

| 查询 | 结果 | 命令/依据 |
|---|---|---|
| 全镜像数据段 `rel32 == 0x1003e8b30` | **0 命中**（`__TEXT/__DATA` 全部节 4 B 对齐扫） | `r373_meth.py relref 0x1003e8b30` |
| `bl 0x1003e8b30`（`r369_callgraph.py callers`） | **0 条** | |
| `r371_who.py 0x1003e8b30` | 数据槽 rebase 入边 **0** | |
| `full.asm` 文本命中 | **2 条**，仅 `0x1003e7580: b 0x1003e8b30` 与本函数首行 | `r373_meth.py blref 0x1003e8b30` |
| `0x1003e7580` 自身 | `r176_fstarts.json` 里 **size = 4**（纯跳板）；同型跳板 `0x1003e757c: b 0x1003e89b0` | |

**D. `0x1003e8b30` 本体（fstart size `0xd0`，`r368_prof.py`）**

```
1003e8b30  sub sp, sp, #0x40                       ; 独立栈帧
1003e8b44  mov x0,#0 ; bl _$s10Foundation4UUIDVMa    ; Foundation.UUID 元数据访问器
1003e8b48..1003e8b70  ldr/ldrb [x8,#0x40/#0x50]     ; 读元数据 Size / AlignMask 算对齐
1003e8b74  mov x0,#0 ; bl 0x1001bdce0 [fstart]      ; 另一枚元数据访问器
1003e8b78..1003e8bb4  一串 add/and #0xf/#0x17/#0xc9  ; 算出 6 个相对偏移（x19,x9,x8,x10,x11,x12,x22,x21）
1003e8bb8  ldr x1, [x20, x21]                       ; self+off → 参数1
1003e8bc0  ldp x2, x3, [x13]                        ; 参数2,3
1003e8bc8  ldp d0, d1, [x10]                        ; 参数4,5（两个 CGFloat）
1003e8bd0  ldp x6, x7, [x10]                        ; 参数6,7
1003e8bd8  str x10, [sp]                            ; 栈上参数 8
1003e8bdc  add x0, x20, x19
1003e8be0  add x4, x20, x9
1003e8be4  add x5, x20, x8
1003e8be8  bl 0x100220090 [fstart]                  ; 唯一调用（补证12：→0x1002449c8 CTFramesetter 分页）
1003e8bec  ldp x29,x30 / ldp x20,x19 / ldp x22,x21 / add sp / ret
```

- **关键**：`x20`（被当 `self` 用）在本函数内**从未赋值**，只在 `0x1003e8a40..0x1003e8b2c` 那段「同一函数族」的收尾块里可见 `mov x0, x20; b _swift_deallocObject` ⇒ `0x1003e8b30` 是 **同一 `self` 寄存器约定下的共享尾块**（Swift `b` 尾并），入口只能来自 `0x1003e7580` 的 `b`。
- 上邻块（0x1003e8974/0x1003e89b0 两个 fstart 之后的 `0x1003e8a40..0x1003e8b2c`）是一段 **释放收尾**：`blr x24` 逐字段 destroy + 一串 `bl _swift_bridgeObjectRelease`（`+0x10/+0x58/+0x88/+0xb0` 等 Swift 字段）+ `b _swift_deallocObject`。
- 再上邻 `0x1003e757c`/`0x1003e7580` 两个 4 B 跳板，其前 `0x1003e7500..0x1003e7578` 是 ** async ramp**：`bl _swift_task_alloc` → `stp x22, 0x1000c63ac, [x0]`（续体指针 + async 上下文）→ `mov x29, x29 & ~0x1000000000000000`（async 标记）→ `b 0x100390afc`。⇒ **`0x1003e8b30` 所在的这一族是 async 函数的分支块，而不是 TextPaginator 的方法**。

**E. 结论（条目 1）**
- `TextPaginator` 在 ObjC 侧**没有方法**（`baseMethods = NULL`，`__objc_classlist` 登记但无类引用 bind）。
- Swift 侧 vtable **1 槽且实现为 0**（`0x1009d9908 flags=1 rel=0 → 0x1009d990c`，落在 `__constg_swiftt` 而非 `__text`）。
- `0x1003e8b30` **不是** `TextPaginator` 的方法：它没有任何 vtable 槽（0 条 rel32）、没有 `bl` 入边、唯一入边是 `0x1003e7580` 的 `b` 尾跳板，且它使用未初始化的 `x20` 作为 `self`（Swift 尾并共享块特征）。
- **（强推断）** 补证12 描述的「真分页入口 `0x1003e8b30`」应表述为「**分页调用点所在块**：`0x1003e8b30`（共享尾块）→ `bl 0x100220090` → `0x1002449c8`（CTFramesetter 分页本体）」，它挂在某个 async 函数的 continuation 分支下，**与 `TextPaginator` 类无关**。

### 2.2 条目 2：`0x10039fc98` 的缓存键三枚（写入中）

### 2.3 条目 3：`CoreTextPageUIView` 的 `+0x10/+0x18`（写入中）

### 2.4 条目 4：`0x100223398` 业务名 + `0x100987c48` 传入者（写入中）

## 三、更正前轮

（写入中）

## 四、未证实

（写入中）

## 五、本轮新脚本清单

| 文件 | 说明 |
|---|---|
| `r373_meth.py` | `cls <class_obj>`（类对象→ro→方法表 + 描述符头部 + 尾部对象）、`find <name>`（全镜像找串）、`vtable <desc>`（VTableDescriptorHeader + MethodDescriptor 解析）、`relref <tgt>`（数据段 rel32 反查）、`blref <tgt>`（full.asm 里 b/bl 文本命中） |

```bash
cd /tmp/txtr
python3 r373_meth.py cls 0x100b75678          # TextPaginator：baseMethods=NULL, desc 0x1009d98d4
python3 r373_meth.py vtable 0x1009d98d4       # VTableSize=1, 槽 0 impl rel32=0
python3 r373_meth.py relref 0x1003e8b30       # 0 命中
python3 r373_meth.py blref 0x1003e8b30        # 唯一 0x1003e7580: b 0x1003e8b30
```

## 六、下轮可接残线

（写入中）
