# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证11

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13414976 字节，vaddr = `0x100000000 + fileoff`）。
承接：`TXT-阅读宿主结构-补证10.md` §七「未证实」6 条（下称「10-未证实 N」）。函数边界唯一来源：`/tmp/txtr/r176_fstarts.json`（30460 条）。本轮脚本前缀 `r349_`，全部放 `/tmp/txtr/`。

> 状态：**第 349 轮 · 完稿**（闭合 2 条：Item 5 / Item 2）

## 结论先行

1. **（闭合）`layoutWidth` 的 GOT 槽 `0x100b1dcf0` 绑定 `ord 0xa22` = `_$s12CoreGraphics7CGFloatVMn`**，即 **`CoreGraphics.CGFloat` 的 nominal type descriptor**（`Mn` 后缀 = nominal type descriptor）。⇒ 字段 #4 `layoutWidth` 的类型是 **`CGFloat`**（8 字节），与 FOV 间距 `0xe8→0xf0 = 8` 自洽。补证10 的「未解出，只能按间距推断」**已升级为静态实证**。
2. **（闭合）`UIViewType` 类名 = `txt_reader.CoreTextPageUIView`**（ObjC 类符号 `_TtC10txt_reader18CoreTextPageUIView`）。`makeUIView` 的 `bl 0x1003a1c4c` → `objc_opt_self(0x100b7c610)` → `0x100b7c610` 是 `CoreTextPageUIView` 的**元类对象**（isa=`_OBJC_METACLASS_$_NSObject`、superclass=`_OBJC_METACLASS_$_UIView`、data=0x100b51660 → `class_ro_t.name = 0x1009bf160 = "_TtC10txt_reader18CoreTextPageUIView"`）。⇒ **TXT 分页视图宿主是一个继承 `UIView` 的自定义 Swift 类 `CoreTextPageUIView`（名字直指 CoreText）**。
3. 剩余 4 条（10-未证实 1 / 3 / 4 / 6）本轮**未闭合**，判据已更新（§三）。

## 一、闭合

### 1.1 闭合 1：`layoutWidth` 的 GOT `ord 0xa22` = `CoreGraphics.CGFloat`（对应 10-未证实 5）

**方法与工具**：`LC_DYLD_CHAINED_FIXUPS`（`cmd = 0x80000034`，`dataoff = 12255232`，`datasize = 155416`）头部直读：

| 字段 | 值 | 说明 |
|---|---|---|
| `fixups_version` | `0` | |
| `starts_offset` | `0x20` | `dyld_chained_starts_in_image` |
| `imports_offset` | `0xb0` | imports 表起点（相对 fixups 头） |
| `symbols_offset` | `0x334c` | 符号名串池 |
| `imports_count` | **`3239`** | ord 合法范围 `0x000..0xCA6` |
| `imports_format` | `1` | `DYLD_CHAINED_IMPORT`（4 B/条：`lib_ordinal:8 | weak:1 | name_offset:23`） |

`r156_chain.json` 只给「bind + ord」，不给名字；本轮新写 **`r349_imports.py`** 直接把 imports 表展开成 `ord → 符号名`（落盘 `r349_imports.json`），于是可解：

| 地址 | 字节原文 | 中文解释 |
|---|---|---|
| `0x100b1dcf0` | `r156_chain.json`: `["bind", 2594, "_$s12CoreGraphics7CGFloatVMn"]`（`2594 = 0xa22`） | `layoutWidth` 字段 typeref（`02` + rel32）落到的 GOT 槽，绑定的是 **`CoreGraphics.CGFloat` 的 nominal type descriptor** |
| `r349_imports.json[0xa22]` | `[35, 0, "_$s12CoreGraphics7CGFloatVMn"]`（lib 35、非 weak） | 同一名字的 imports 表原文，双路互证 |
| 邻位对照 | `0xa23 = _$s12CoreGraphics7CGFloatVN`（元数据）、`0xa24..0xa28 = …VSBAAMc/…VSEAAMc/…VSQAAMc/…VSeAAMc/…Vs7CVarArgAAMc`（一致性）、`0x7fe = _$sSdN`（`Swift.Double` 元数据） | 同一 import 段里 `CGFloat` 与 `Double` 是**两套独立符号**，故这不是「Double 的别名」而是真的 `CGFloat` |

- **Mangling 解析**（标准 Swift mangling，非推断）：`$s` 前缀 → `12CoreGraphics` = 模块名 `CoreGraphics`（长度 12）→ `7CGFloat` = 标识符 `CGFloat`（长度 7）→ `V` = struct → **`M` = nominal type descriptor** → `n` = 结束。⇒ `_ $s12CoreGraphics7CGFloatVMn` = "nominal type descriptor for CoreGraphics.CGFloat"。
- 结论：`TextReaderPageView.layoutWidth: CGFloat`（offset `0xe8`，8 B，`0xe8+8 = 0xf0 = pageTextRange` 起始，与 FOV 自洽，补证10 §2.2 的「Double(推测)」更正为 **CGFloat**）。

> 附带收获：`0x100b1e430`（`pageTextRange` 的 GOT 槽）是 `["rebase", 4305285856 → 0x1009d72e0]` 而非 bind ⇒ 那是**本镜像内的类型描述符**（非 dylib import），补证10 记为 `_NSRange` 的口径本轮未改动（不在 6 条未证实里）。

### 1.2 闭合 2：`UIViewType` = `txt_reader.CoreTextPageUIView`（对应 10-未证实 2）

**A. `makeUIView` 的调用面（沿用补证10 §4.2，本轮复核）**

```
1003a16e8  bl  0x1003a1c4c     ; 元数据访问器（= 本闭合的主角）
1003a16ec  bl  swift_getObjCClassFromMetadata
1003a16f0  bl  objc_allocWithZone
```

**B. `0x1003a1c4c` 全函数（size 0x20，第 5 条 ret 由 `u32` 直证）**

```
1003a1c4c  stp  x29, x30, [sp, #-0x10]!
1003a1c50  mov  x29, sp
1003a1c54  adrp x0, 0x100b68000
1003a1c58  add  x0, x0, #0xbd0        ; => 0x100b68bd0  (__DATA.__objc_data)
1003a1c5c  bl   0x10097697c           ; -> objc_opt_self (stub)
1003a16c0  mov  x1, #0x0              ; (行首地址实为 1003a1c60)
1003a1c64  ldp  x29, x30, [sp], #0x10
```

- `0x100b68bd0` 不是类对象本身，而是**指向类对象/元数据的槽**：`r156_chain.json["0x100b68bd0"] = ["rebase", 4307011088]`，`4307011088 - 0x100000000 = 0xB7C610` ⇒ 取出的值是 **`0x100b7c610`**。

**C. `0x100b7c610` 逐字（ObjC 元类对象）**

| 偏移 | 字节原文 | 绑定 / 目标 | 解释 |
|---|---|---|---|
| `+0x00` | `80 10 00 00 00 00 0c 9b` | bind ord 3227 = **`_OBJC_METACLASS_$_NSObject`** | `isa` = 根元类（NSObject 的元类）⇒ 本对象是**元类** |
| `+0x08` | `80 10 00 00 00 00 0c a2` | bind ord 3234 = **`_OBJC_METACLASS_$_UIView`** | `superclass` = UIView 的元类 ⇒ **该类直接继承 `UIView`** |
| `+0x10` | `80 20 00 00 00 00 0b aa` | bind ord 2986 = **`__objc_empty_cache`** | 方法缓存空 |
| `+0x18` | `0` | — | vtable 空 |
| `+0x20` | `0x0040000000b4c0b2` | rebase → `0x100b4c0b2`，掩低 3 位（`FAST_DATA_MASK`）= **`0x100b4c0b0`** | `data` → `class_ro_t` |

**D. `class_ro_t` @ `0x100b4c0b0` → 类名**

| 字段 | 值 | 解释 |
|---|---|---|
| `+0x00` flags | `0x00000081` | bit0 `RO_META` ⇒ 确认是元类的 ro |
| `+0x08` instanceSize | `0x28` | 元类实例大小 |
| `+0x18` name | `["rebase", 4305187168] → 0x1009bf160` | 类名字符串指针 |
| `0x1009bf160` 内容 | **`_TtC10txt_reader18CoreTextPageUIView`** | ObjC 可见的 Swift 类名 |

- 同区相邻串（`0x1009bf140` 起）：`…xt\0colorSignature\0…\0_TtC10txt_reader18CoreTextPageUIView\0…v48@0:8{CGRect={` ⇒ 该类所在类的 ivar/类型编码区里还带着 **`colorSignature`** 与 **`CGRect`** 方法类型编码，与「分页视图按 CGRect 排版」吻合。
- Mangling 解析：`_TtC` = ObjC 暴露的 Swift 类前缀 → `10txt_reader`（模块 `txt_reader`，长 10）→ `18CoreTextPageUIView`（长 18）⇒ **`txt_reader.CoreTextPageUIView`**。

**E. 判据升级**：补证10 的判据是「读 `0x100b68bd0` 槽在 `__objc_classlist` 中的类对象，取 `+0x10` 的 data 里的 rodata name 指针」。本轮走通的是**更短的一条路**：`0x100b68bd0` 直接 rebase 到元类 `0x100b7c610`，元类的 `class_ro_t.name` 就是类名字符串（不需要先找 classlist）。⇒ 10-未证实 2 **闭合**，且「TXT 页视图由 CoreText 负责绘制」获得**类名层面的静态证据**（类名不是证明调用 CoreText 的证据，但把「CoreText 参与」从推测升为强线索）。

**F. 与既有报告的接口**：`makeUIView` 的语义链现在是完整的 —

```
TextReaderPageView.makeUIView(context:)
  → objc_opt_self(0x100b7c610)            ; = CoreTextPageUIView 元类
  → swift_getObjCClassFromMetadata
  → objc_allocWithZone(CoreTextPageUIView)
  → [view init] → [view setBackgroundColor: self.backgroundColor]
  → CGColorGetAlpha(backgroundColor.CGColor) >= 1.0 → [view setOpaque:]
```

## 二、更正

| 编号 | 旧口径（出处） | 本轮更正 | 依据 |
|---|---|---|---|
| **更正 1** | 补证10 §2.2 字段 #4 `layoutWidth`：「`02` + rel → GOT `0x100b1dcf0`（bind `0xa22`，未见符号名）… 推断字段宽度 0x08」（推断为 `Double`） | 类型是 **`CoreGraphics.CGFloat`**（`_$s12CoreGraphics7CGFloatVMn`），不是泛泛的「8 字节类型」/`Double` | §1.1：imports 表 `ord 0xa22` 直读 + `r156_chain.json` 绑定名双证 |
| **更正 2** | 补证10 §4.2 / 10-未证实 2：「`0x1003a1c4c` 走 `objc_opt_self(0x100b68bd0 → fixup 0x100b7c610 → bind _OBJC_METACLASS_$_NSObject)`；该类的 `_OBJC_CLASS_$_…` 名字与 Swift 类符号未定位」 | `0x100b68bd0` 的 rebase 目标是**元类对象**，其 `+0x00` 才是 `_OBJC_METACLASS_$_NSObject`；类名由元类 `class_ro_t.name` 给出 = **`_TtC10txt_reader18CoreTextPageUIView`**。补证10 把「槽→元类」与「元类 isa」压成了同一条链，读起来像 `0x100b7c610` 就是 `_OBJC_METACLASS_$_NSObject`，实际是两类不同对象 | §1.2 C/D |

## 三、未证实

1. **（10-未证实 1）`0x1002b8ff4` 是否「真分页」函数** —— **仍未闭合**。判据更新：
   - 静态侧已穷尽：AFP 记录 `0x100987c48` 全镜像零静态引用（补证10 §5.1）；本轮**新增结论**：这条链的语义上限是「AFP 被当一等值传」，静态不可钉死。
   - **本轮可用的新判据（未执行完）**：`bl 0x10020dd28` 的调用面。`0x10020dd28` 入口 `mov x22, x3` 把第 4 实参存进闭包盒 `+0x10`，因此**只要找到 `bl 0x10020dd28` 的调用点并读出当时的 `x3`**，就能静态闭合：`x3` 若是常量 `0x100987c48` ⇒ 钉死；若是 load/闭包盒 ⇒ 继续追一层。命令：`rg -F $'\tbl\t0x10020dd28' full.asm`（本轮时间不足未展开）。
   - 仍保留运行期判据：断 `0x100168ce0`（`ldp w8, w0, [x1]`）打印 `x1` 是否 == `0x100987c48`。
2. **（10-未证实 3）`View` 见证表访问器 `0x1003b3e6c` 的消费者** —— **标「不可静态证」**。理由加固：该访问器是 `swift_getWitnessTable(0x10098c2b8, 0x100b2ddf8)` 的**惰性缓存包装**（缓存槽 `0x100b7c918`，`stlr x0, [x8]`），`bl 0x1003b3e6c` = 0 条；它的调用者只可能是 SwiftUI 侧泛型代码（`SwiftUI._makeView`/`View.body` 的泛型上下文），在 dyld shared cache 里，不在本镜像。⇒ 维持「不可静态证」，不再投入。
3. **（10-未证实 4）`0x10039fc98`（fstart，size `0xa40`）是否「按 `pageTextRange` 切页绘制」** —— **仍未闭合**（本轮时间用尽，未展开）。**判据更新**：现在的判定目标应改为「**是否向 `CoreTextPageUIView` 写内容**」（类名已闭合，见 §1.2），具体三条检查：
   - `0x10039fc98` 里是否出现 `objc_msgSend` 目标串为 `CoreTextPageUIView` 的 setter（用 `r349_objc.py CoreText` 列出该类的实例方法选择器后交叉）；
   - 是否 `ldr [x20, #0xf0]`（`pageTextRange`）/`[x20, #0xe8]`（`layoutWidth`，已确认 `CGFloat`）；
   - 是否 `ldr [x?, #0xb0]`（Coordinator 的 `NSAttributedString` 槽）。
   - 工具：`python3 r329_ann.py 10039fc98 10039fdb0`。
4. **（10-未证实 6）`{rel32, u32 len}` 串记录（`0x100987c38 → 0x100a298d0, len 0x10`；`0x100987c40 → 0x100a298e2, len 0x12`）用途** —— **仍未闭合**。判据不变：这两条记录还夹在 AFP 记录之间（`0x100987c30/0x100987c48/0x100987c50/…`），形态与 Swift 的「相对指针 + 显式长度」串引用一致，需找引用它们（`0x100987c38`/`0x100987c40`）的代码位（`r315_xref.py`）才能定性。

## 四、本轮脚本与命令（可复现）

| 文件 | 字节 | 说明 |
|---|---|---|
| `/tmp/txtr/r349_imports.py` | 2154 | 解析 `LC_DYLD_CHAINED_FIXUPS` 的 imports 表（`ord → 符号名`），`imports_format=1` 的 4 B 条目位域解码；落盘 `r349_imports.json`（3239 条） |
| `/tmp/txtr/r349_imports.json` | — | `[[lib_ordinal, weak, name], …]`，索引 = ord |
| `/tmp/txtr/r349_objc.py` | 4173 | 列 `__DATA_CONST.__objc_classlist`（0x100b4a368，size 0xbf0 ⇒ 382 类）的「类名 / 父类 / 实例方法 / 类方法」，含 `class_t.data` 低 3 位 `FAST_DATA_MASK` 掩码 |

```bash
cd /tmp/txtr
# 1) imports 表 → ord 名（闭合 1）
python3 r349_imports.py                       # 打印 header + 落盘 r349_imports.json
python3 r349_imports.py 0xa22                 # → [_$s12CoreGraphics7CGFloatVMn]
python3 -c "import json;print(json.load(open('r156_chain.json'))['0x100b1dcf0'])"
#    → ['bind', 2594, '_$s12CoreGraphics7CGFloatVMn']

# 2) makeUIView 的 UIViewType（闭合 2）
python3 r329_ann.py 1003a1c4c 1003a1c90      # 访问器：adrp/add 0x100b68bd0 ; bl objc_opt_self
python3 -c "
import json,struct
d=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()
ch=json.load(open('/tmp/txtr/r156_chain.json'))
u=lambda va: struct.unpack_from('<Q',d,va-0x100000000)[0]
print(ch['0x100b68bd0'])                     # ['rebase', 4307011088] → 0x100b7c610
for i in range(0,0x28,8):
    a=0x100b7c610+i; print(hex(a), hex(u(a)), ch.get('0x%x'%a))
#   +0x00 bind _OBJC_METACLASS_$_NSObject / +0x08 bind _OBJC_METACLASS_$_UIView /
#   +0x10 __objc_empty_cache / +0x20 rebase 0x100b4c0b2 (掩低3位=0x100b4c0b0)
"
python3 -c "
import struct
d=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read()
u=lambda va: struct.unpack_from('<Q',d,va-0x100000000)[0]
ro=0x100b4c0b0
print('flags %#x instanceSize %#x' % (u(ro)&0xffffffff, u(ro+8)&0xffffffff))
name=4305187168                      # ro+0x18 rebase
o=name-0x100000000
print(d[o:o+64].split(b'\\0')[0])
#   → b'_TtC10txt_reader18CoreTextPageUIView'
"
python3 r349_objc.py CoreText                 # 该类的方法选择器清单（为 §三-3 准备）
```

## 五、统计

- **闭合：2 条**（Item 5 `layoutWidth: CGFloat`（`ord 0xa22 = _$s12CoreGraphics7CGFloatVMn`）；Item 2 `UIViewType = txt_reader.CoreTextPageUIView`（`_TtC10txt_reader18CoreTextPageUIView`））。
- **更正：2 条**（§二）。
- **未证实：4 条**（Item 1 `0x1002b8ff4` 真分页；Item 3 `View` 见证消费者 = 不可静态证；Item 4 `0x10039fc98` 切页绘制；Item 6 `{rel32,u32 len}` 串记录）——均已更新判据。
