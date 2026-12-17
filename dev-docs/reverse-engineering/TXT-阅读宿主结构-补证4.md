# TXT 阅读宿主结构 · 补证 4（第 208 轮）：`_viewListCount` 垫片本体、`Body` 关联类型绑定、bundle 内其它 Mach-O、TextReaderPageView 残留代码

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = `0x100000000 + fileoff`）。
函数边界一律取自 `/tmp/txtr/r176_fstarts.json`（30460 条）。本轮新增脚本 `/tmp/txtr/r208_scan.py`。

## 结论先行

1. **`0x10005bce0` 本体解出（6 条指令、size `0x18`）**：它是 SwiftUI 协议扩展默认实现的**编译期合成转发垫片**（`bl 0x100973c7c` → 外部符号 `$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ`），**不是** TextReaderPageView 的自定义包装；函数体内没有任何常数装载，返回值完全由 SwiftUI 的默认实现给出；`and w1, w1, #0x1` 是对 `Int?` 返回值的 Optional tag 归一化。**`TextReaderPageView` 没有自己实现 `_viewListCount`。** 详见 §一。
2. 该垫片**不是本类型专属**：一致性表里的见证槽实际指向 4 字节内联跳板 `0x1000c63b0: b 0x10005bce0`，该跳板被 **104 个** 见证槽共用（本轮 numpy 全盘 4-byte rel32 反查；补证3 的 104 数字得到独立复核）；`0x10005bce0` 本体在全二进制反汇编里只有这一处 `b` 引用。详见 §一.3。
3. **`Body` 关联类型绑定闭合（补证2 未证实 A + 补证3 未证实 A 一并关闭）**：见证槽 `0x10098c2d0`（`Body : View` 一致性）与 `0x10098c2d8`（`Body` 类型见证）落到的两个「名」其实是 `__swift5_typeref` 的**类型引用记录**（不是 mangled 名字串）；沿 rel32 一路解到 GOT 槽：`0x100b1c420` = chained-fixup bind **`_$ss5NeverO7SwiftUI4ViewACWP`**（`Swift.Never : SwiftUI.View` 见证表）与 `0x100b1d6f8` = bind **`_$ss5NeverOMn`**（`Swift.Never` 的 nominal type descriptor）。⇒ **`TextReaderPageView : SwiftUI.View` 的 `Body` = `Swift.Never`**（与上面第 1 条「`body` 走 `UIViewRepresentable` 默认实现返回 `Never`」完全一致）。补证2 未证实 A 的 `0x100a5d09b` 同族解出 = kind `0x07` + rel32 → `0x1003b3e68`（本类型 View 见证表访问器）。详见 §二。
4. **app bundle 内只有 1 个 Mach-O**（就是主二进制 `txt-reader`）：`ls -R` 无 `Frameworks/`、`PlugIns/`、`Watch/`、`.appex`、`.dylib`、`.framework`；5 个 `*.bundle` 全是资源包（Info.plist / PrivacyInfo.xcprivacy / strings / 字体），逐个前 4 字节校验均非 Mach-O magic。⇒ **补证3「未证实 C：构造者可能在 bundle 内另一个 Mach-O」在本 bundle 内被否证**。详见 §三。
5. **TextReaderPageView 是「静态不可达但完整残留」的代码**（§四）：本轮把 metadata / VWT / 两条一致性 / 全部见证访问器的 4-byte rel32、adrp+add、chained-fixup 三类引用全量计数，得到一张**闭合且无外部入口的引用图**：`makeUIView(0x1003a16d4)`、`updateUIView(0x1003a1778)`、`makeCoordinator(0x1003a17c8)`、三个协议扩展垫片、VWT 八个函数槽 **全部只有一致性表 / VWT 内的引用（各 1 条）**；`metadata accessor 0x1003b3bb4` 无任何 `bl` 调用点；`metadata` 本体只被 3 个 `adrp+add` 取址（accessor 自身 + 两个 `swift_getWitnessTable` 访问器）；`VWT 基址 0x100b2dd90` 只被 1 条 chained-fixup 引用（`0x100b2ddf0` = metadata-8 槽）。⇒ 静态不可达；只有运行期反射路径（`swift_getWitnessTable` / metadata 访问器被动态调用）才可能激活它。
6. 顺带复核并**修正一个方法学缺口**（§四.1）：补证3 §5.6 曾说「4-byte rel32 全二进制反查」= 1 命中，但该扫描**不覆盖 `b`/`bl` 指令编码**（`bl` 的 32 位字是 `0x94000000|imm26`，不是裸 rel32）。本轮用「反汇编文本 `rg` 目标地址」+「numpy rel32」双轨补齐：`0x1003d6ec4` 有 3 条 `bl`（与补证3 §3.3 一致），`0x1003b3e68` 有 1 条 `b`（0x1003b3e6c 处）。**结论未变，但「零引用」这类措辞必须区分「数据槽 rel32」与「指令立即数」两类引用**。
7. **更正 补证3 §3.2 表第 5 行**：见证目标应写作「`0x1000c63b0`（4 字节 `b` 跳板）→ `0x10005bce0`（SwiftUI 默认实现转发垫片）」；补证3 §5.6 已把 0x1000c63b0 判为「共享尾跳垫片」，本轮把其本体 `0x10005bce0` 解完，链条闭合。

---

## 一、`0x10005bce0`（`_viewListCount` 见证落地点）全函数

### 1.1 r176 函数边界（size 0x18）

| 项 | 值 |
|---|---|
| `r176_fstarts.json` 索引 | 第 **839** 项 = `0x10005bce0`（**精确函数起点**），第 840 项 = `0x10005bcf8` |
| 函数大小 | `0x10005bcf8 - 0x10005bce0 = 0x18`（24 字节 = **6 条指令**） |
| 相邻起点 | 前 `0x10005bcd8` / `0x10005bcdc`（0x4 字节小衬垫族），后 `0x10005bcf8`（`b 0x10004a2c8`）、`0x10005bcfc`（新函数 `stp x22,x21,...`） |

### 1.2 全函数反汇编（`r197_dump2.py 0x10005bce0`，含字节）

字节流 `fd 7b bf a9 fd 03 00 91 e5 5f 24 94 21 00 00 12 fd 7b c1 a8 c0 03 5f d6`：

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `0x10005bce0` | `stp x29, x30, [sp, #-0x10]!` | 建帧（压 fp/lr）。 |
| `0x10005bce4` | `mov x29, sp` | 设帧指针。 |
| `0x10005bce8` | `bl 0x100973c7c` | `0x100973c7c` = `__stubs` 项，stubmap 名 = `$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ` ⇒ 调用 **SwiftUI 框架里 `extension SwiftUI.View { static func _viewListCount(inputs: _ViewListCountInputs) -> Int? }` 的协议扩展默认实现**。 |
| `0x10005bcec` | `and w1, w1, #0x1` | 把返回的第二寄存器 `x1`（`Int?` 的 Optional tag）掩到 1 位 —— 对 Optional 返回值做归一化（`0` = nil、`1` = some）。 |
| `0x10005bcf0` | `ldp x29, x30, [sp], #0x10` | 撤帧。 |
| `0x10005bcf4` | `ret` | 返回；`x0`（`Int` 载荷）与 `x1 & 1`（tag）原样透传自 `bl` 的返回值。 |

**特征判定（为什么能断定「纯转发」）**：全函数**没有**任何 `movz/movn/mov w,#imm` 常数装载、没有 `ldr/ldrb/ldp` 读参数（`x0`/`x1` 未被打断，直接透传给 `bl`）、没有条件分支与 `bl` 之外的调用。⇒ 它不读 `inputs`、不看 `self`、不造常数，**返回值 = SwiftUI 默认实现的返回值**。

### 1.3 定性：SwiftUI 协议要求见证（默认实现转发），且为共享垫片

1. **是 SwiftUI 协议要求见证，不是自定义包装**：stub 名的 mangle 段 `7SwiftUI4ViewPAAE…FZ` 里 `PAAE` = "protocol `View`, extension in module A(=SwiftUI)"，`FZ` = static function；即这是 SwiftUI 里给 `View` 协议扩展写的**默认实现**，本 app 只是把一致性表的对应见证槽指到转发垫片上（Swift 标准行为：类型未实现某个有默认实现的要求时，编译器生成 witness→默认实现 的转发 thunk）。
2. **两层转发**：一致性表见证槽的值并不是 `0x10005bce0`，而是 4 字节内联跳板 `0x1000c63b0`：

   | 地址 | 指令/字节原文 | 说明 |
   |---|---|---|
   | `0x1000c63b0` | `b 0x10005bce0`（r176 第 2144 项，size **0x4**，精确起点） | 4 字节跳板，与 `0x1000c63a0/0x1000c63a4/0x1000c63a8/0x1000c63ac/0x1000c63b4/0x1000c63b8/0x1000c63bc` 形成一整片「4 字节 `b` 跳板表」（每项 `b <共享实现>`），这是 Swift 编译器为主要协议扩展默认实现批量生成、可被大量一致性表复用的 stub 区。 |
   | `0x10098c2f0` | rel32 = `0xff73a0c0` → 目标 `0x1000c63b0` | `TextReaderPageView : SwiftUI.View` 一致性表第 5 条要求（`_$s7SwiftUI4ViewP14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZTq`）的见证槽（补证3 §3.2）。 |

3. **复用规模（本轮独立复核）**：`r208_scan.py 1000c63b0` 全盘 4-byte rel32 反查 = **208 条命中 → 104 个唯一槽地址**（每个地址同时被「raw」与「mask」两路计数，因这些槽值 bit0=0）。首个命中 `0x10097b21c`、`0x10097b2f4`、`0x10097bcc0` … 全部落在 `__TEXT,__const` 的协议见证表区。⇒ 该跳板被 **104 个** 一致性表的要求槽共用，**对判定 TextReaderPageView 无区分力**。
4. `0x10005bce0` 本体的直接引用：`rg '\b0x10005bce0\b' /tmp/txtr/full.asm` = **1 行**，就是 `0x1000c63b0` 那条 `b`。⇒ 没有第二个入口。

### 1.4 返回值语义

| 项 | 结论 | 依据 |
|---|---|---|
| 返回类型 | `Swift.Int?`（Optional<Int>，`x0` = 载荷、`x1` = tag） | stub 名尾段 `SiSg`（`Si` = Swift.Int，`Sg` = Optional）；`0x10005bcec and w1, w1, #0x1` 只对 tag 寄存器操作。 |
| 是否返回本地常数 | **否** | §1.2：函数体内无 `mov w?,#imm`、无 `ldr`、无 `cbnz` 等任何造值指令。 |
| 具体值（nil 还是某 Int） | **本镜像无法证明** | 实现在 SwiftUI dylib，本镜像只有 `__stubs` 蹦床（`0x100973c7c`），没有机器码可读。 |

> 猜测（**未证实**，仅列为待验证假设）：`View._viewListCount(inputs:)` 的协议扩展默认实现极可能是 `return nil`（`Int?` 的空值语义 = 「无法静态计数，请回退到构树」），而返回 `1` 通常出现在 `TupleView`/`_ViewListContent` 之类具体容器类型上。**推断依据**：(a) 返回类型带 Optional；(b) 默认实现不接收类型元数据（`FZ` 静态且无 `self`/metadata 参数）；(c) 若默认恒为 1，则所有非特殊类型都会被 SwiftUI 当成「单元素列表」，与 `_viewListCount` 存在的优化目的相悖。需在 SwiftUI 二进制或运行期 lldb 里确认。

---

## 二、`Body` 关联类型绑定：`0x100a5d07b` / `0x1009eadcb` 实为 typeref 记录，绑定 = **`Swift.Never`**

### 2.1 口径修正（更正 补证3 §3.2 第 1、2 行的措辞）

补证3 把 `0x100a5d07b` / `0x1009eadcb` 记作「两个名（`__swift5_typeref`）」，容易被读成 mangled name 串。本轮实测：**这两个地址不是名字串，而是「类型引用记录」的首字节**（`0x100a5d07b` 处 = `07`，`0x1009eadca` 处 = `02`）。附近能看到的 ASCII 串是**协议名**，不是 `Body` 绑定的具体类型名：

| 地址 | 串原文 | mangled 解码 | 引用数（本轮实测） |
|---|---|---|---|
| `0x100a5d088`（`__TEXT,__cstring` 之前的 typeref 内联串区） | `"$s7SwiftUI4ViewP"` | `7SwiftUI` = 模块 SwiftUI；`4View` = 标识符 View（长度 4）；结尾 `P` = **protocol** ⇒ `SwiftUI.View`（协议描述符的 mangled 名） | **108 个槽 / 216 条 rel32**（raw+mask 双计），说明是共享的协议符号引用，不是本记录专属 |
| `0x1009eadd8` | `"$s7SwiftUI19UIViewRepresentableP"` | `19UIViewRepresentable`（长度 19）+ `P` ⇒ `SwiftUI.UIViewRepresentable`（协议） | 29 条 rel32 |

### 2.2 两个见证槽的原文与落点

| # | 要求（补证3 §3.2 编号 1 / 2） | 见证槽地址 | 槽内 4 字节 | 落点（掩 bit0 / 按原值） |
|---|---|---|---|---|
| 1 | `_$s7SwiftUI4ViewP4BodyAC_AaBTn`（关联类型一致性 `Body : View`） | `0x10098c2d0` | `ab 0d 0d 00` = `0x000d0dab`（bit0 = 1） | `0x100a5d07a` / `0x100a5d07b` |
| 2 | `_$s4Body7SwiftUI4ViewPTl`（关联类型描述符 `Body`） | `0x10098c2d8` | `f3 ea 05 00` = `0x0005eaf3`（bit0 = 1） | `0x1009eadca` / `0x1009eadcb` |

> 本区段的记录外形：大量 8 字节组 `[00 00 ff 07][rel32]`（如 `0x100a5d068` → `0x1003b3de0`、`0x100a5d070` → `0x1003b3e24`、`0x100a5d078` → `0x10008c8e8`、`0x100a5d098` → `0x1003b3e68`），中间夹着 mangled 名串。落点处的记录读法见下。

### 2.3 记录 1（`Body : View` 一致性见证）→ `Swift.Never : SwiftUI.View` 见证表

| 地址 | 字节 / 指令原文 | 中文解释 |
|---|---|---|
| `0x100a5d07b` | `07` | 记录首字节 kind = `0x07`（若把 `0x100a5d07a` 对齐读，则是 2 字节标签 `ff 07` = `0x07ff` 小端，与同区段其它记录的 `00 00 ff 07` 外形一致）。 |
| `0x100a5d07c` | `6c f8 62 ff` = rel32 `-0x9d0794`，`0x100a5d07c - 0x9d0794 = 0x10008c8e8` | 指向本地取址函数。 |
| `0x10008c8e8` | `adrp x0,0x100b1c000` / `ldr x0,[x0,#0x420]` / `ret` | 纯取指针：返回 GOT 槽 `0x100b1c420` 的内容，无计算无分支。 |
| `0x100b1c420` | chained-fixup **bind**：`_$ss5NeverO7SwiftUI4ViewACWP` | 该槽绑定到 **`Swift.Never : SwiftUI.View` 的 protocol witness table**（`WP` = witness table pattern）。 |

⇒ `View` 一致性的「`Body : View`」这一条要求，由 **`Swift.Never : SwiftUI.View`** 这条一致性满足。

### 2.4 记录 2（`Body` 类型见证）→ `Swift.Never` 的 nominal type descriptor

| 地址 | 字节原文 | 中文解释 |
|---|---|---|
| `0x1009eadca` | `02` | 记录首字节 kind = `0x02`。 |
| `0x1009eadcb` | `2d 29 13 00` = rel32 `+0x13292d`，`0x1009eadcb + 0x13292d = 0x100b1d6f8` | 指向 GOT 槽。 |
| `0x100b1d6f8` | chained-fixup **bind**：`_$ss5NeverOMn`（节 = `__DATA_CONST,__got`） | `Mn` = **nominal type descriptor**（类型描述符）of `Swift.Never`。GOT 槽经 dyld 绑定后指向 Swift 标准库里的 `Swift.Never` 类型描述符；这正是「外部模块类型做关联类型见证」的标准编码（相对指针 → GOT → 类型描述符）。 |

旁证（同一片 GOT 的邻居，`r171_fixups.pkl` 原文）：`0x100b1d6c0` bind `_$ss5Int32VN`、`0x100b1d6c8` `_$ss5Int64VMn`、`0x100b1d6d8` `_$ss5Int64VSEsWP`、`0x100b1d700` `_$ss5NeverON`、`0x100b1d710` `_$ss5SliceVMa` —— 全是 Swift 标准库常见类型的 `Mn/N/WP/Ma` 符号，说明这是「外部类型引用」的常规 GOT 区。

### 2.5 绑定结论

**`TextReaderPageView : SwiftUI.View` 的 `Body` = `Swift.Never`**，两条互相独立的证据：

1. 关联类型**一致性**见证（槽 `0x10098c2d0`）→ `Swift.Never : SwiftUI.View` 见证表（GOT bind `_$ss5NeverO7SwiftUI4ViewACWP`）。
2. 关联类型**类型**见证（槽 `0x10098c2d8`）→ `Swift.Never` 的 nominal type descriptor（GOT bind `_$ss5NeverOMn`）。

与补证3 §3.3 闭环：`body` 见证垫片 `0x1003a191c` 尾调 `$s7SwiftUI19UIViewRepresentablePAAE4bodys5NeverOvg`（返回 `Never` 的协议扩展默认实现）。三者一致 —— `UIViewRepresentable` 自带默认 `associatedtype Body = Never`，`TextReaderPageView` 没有自己写 `body`，于是 `View` 一致性里的 `Body` 被绑成 `Never`。

**旁带闭合（补证2 未证实 A）**：补证2 曾把 `0x100a5d09b`（`UIViewRepresentable : View` 一致性表里「继承一致性」要求的见证）记作「首 4 字节 `0xff956dcc` → `0x1003b3e67`，未定性」。本轮按同一记录格式解出：**`0x100a5d09b` 处 kind = `0x07`，其 rel32 在 `0x100a5d09c` = `0xff956dcc` → 目标 `0x1003b3e68`**，即 `TextReaderPageView : SwiftUI.View` 见证表访问器的入口跳板（`0x1003b3e68: b 0x1003b3e6c`，补证3 §3.3 已解）。⇒ 该记录 = 「`UIViewRepresentable : View` 的继承一致性见证」，其值就是本类型的 View 见证表访问器。**补证2 未证实 A 本轮闭合**（它确实是「返回 View 一致性 witness table 的 thunk」，而不是别的）。

**未证实细节（不影响结论）**：记录头的字节对齐 —— 记录 1 的首字节落在落点 +1（`0x100a5d07b` 的 `07`）而记录 2 落在落点本身（`0x1009eadca` 的 `02`）。两种读法（1 字节 kind 还是 2 字节标签 `0x07ff`/`0x2d02`）本轮都不能唯一确定；但两条链路的终点（GOT bind）都是 `Swift.Never`，结论不受影响。

---

## 三、app bundle 内其它 Mach-O：只有 1 个

### 3.1 目录结构（`ls -R /tmp/txtr/Payload`）

```
/tmp/txtr/Payload/txt-reader.app/
  txt-reader                     <- 唯一的 Mach-O
  Assets.car / Info.plist / PkgInfo / PrivacyInfo.xcprivacy / SC_Info/ / ThirdPartyLicenses/
  AppIcon60x60@2x.png / AppIcon76x76@2x~ipad.png
  Fonts/                          LXGWWenKai-Regular.ttf, NotoSerifCJKsc-Regular.otf + LICENSE/README
  MarkdownEngine/                 marked.umd.js
  CryptoSwift_CryptoSwiftResources.bundle/          Info.plist, PrivacyInfo.xcprivacy
  ZIPFoundation_ZIPFoundation.bundle/               （同上）
  ReadiumZIPFoundation_ReadiumZIPFoundation.bundle/ （同上）
  Readium_ReadiumShared.bundle/                     Info.plist + en/fr/it.lproj/*.strings
  Readium_ReadiumStreamer.bundle/                   Info.plist + Assets/fonts/OpenDyslexic-Regular.otf
  {ar,cs,da,de,el,en,es,et,fi,fr,he,hi,hr,hu,id,it,ja,ko,lv,ms,nb,nl,pl,pt-BR,ro,ru,sk,sl,sv,th,tr,uk,vi,zh-Hans,zh-Hant}.lproj
  _CodeSignature/
```

### 3.2 全量 Mach-O 校验（对 bundle 内每个普通文件读前 4 字节）

扫描方式：`find /tmp/txtr/Payload -type f | while read f; do head -c4 "$f" | od -An -tx1; done`，比对 magic `cffaedfe`(arm64) / `cefaedfe`(armv7) / `cafebabe`(fat) / `bebafeca`。

| 结果 | 命中 |
|---|---|
| `cffaedfe` | **1 个**：`/tmp/txtr/Payload/txt-reader.app/txt-reader` |
| 其它 Mach-O magic | 0 |
| `*.dylib` / `*.framework` / `*.appex` / `*.so` / `Frameworks/` / `PlugIns/` | **全部不存在**（`find` 输出为空；只有 5 个 `*.bundle` **资源**目录） |

### 3.3 结论

- **补证3「未证实 C（构造者属于另一个 Mach-O 映像）」在本 bundle 范围内被否证**：这份 IPA 只有一个可执行体，`TextReaderPageView` 不可能由第二个 app 侧 Mach-O 构造。
- 顺带否证「Readium 是外挂 framework」的猜想：`Readium_*.bundle` 只有本地化 strings / 字体，Readium 代码本身 StaticLink 在主二进制内。
- 仍存的「非本镜像」可能性只剩系统框架（SwiftUI / UIKit）在运行期以泛型/反射方式构造该值，这已超出静态范围（§四.4）。

---

## 四、`TextReaderPageView` 是否残留代码：引用计数全表与闭合引用图

### 4.0 扫描方法（可复现）

对本轮每个目标做三路扫描：
- **数据槽 rel32**：`/tmp/txtr/r208_scan.py <target>`（numpy 分块，覆盖**全部字节偏移**、非仅 4 字节对齐；同时判 `field+(v&~1)==t` 与 `field+v==t` 两式）。
- **取址（adrp+add）**：`/tmp/txtr/adrp_index.txt` 第 5 列（本文件实为 **132022 行**，不是补证3 写的 5,004,209 行；补证3 那个数字应是把读取行数/字节数说错了 —— **更正 补证3 §5.1**）。
- **指令立即数（`b`/`bl`）**：`rg -c "\b0x<target>\b" /tmp/txtr/full.asm`（`bl` 的 32 位字是 `0x94000000|imm26`，**不是**裸 rel32，必须靠反汇编文本或解码 opcode 才能查到；见 §4.1 更正）。
- **chained fixup（指针槽）**：`/tmp/txtr/r171_fixups.pkl` 反查。

### 4.1 更正 补证3 §5.6 的扫描口径

补证3 §5.6 的「4-byte rel32 全二进制反查」只匹配裸 rel32，**对 `b`/`bl` 指令无效**。本轮补齐后：
- `0x1003d6ec4`（UIViewRepresentable 见证表访问器）：rel32 = 0，但 `rg` **3 行** = `0x1003a18a0` / `0x1003a18f0` / `0x1003a192c` 三条 `bl`（与补证3 §3.3 一致，结论不变）。
- `0x1003b3e68`（View 见证表访问器入口跳板）：rel32 = 1（`0x100a5d09c`）+ `0x1003b3e6c` 那条 `b`；`0x1003b3e6c` 本体 `rg` = 1 行（即 `0x1003b3e68` 的 `b`）。
⇒ 凡「零引用 / N 引用」的结论，必须分「数据槽」与「指令立即数」两栏看。

### 4.2 引用计数全表（本轮实测）

| 对象 | 地址 | 数据槽 rel32 | adrp+add 取址 | fixup 指针槽 | `b`/`bl` 立即数 | 判定 |
|---|---|---|---|---|---|---|
| 类型 metadata | `0x100b2ddf8` | **0** | **3**：`0x1003b3bb8`（自身 accessor）、`0x1003b3e90`（View 见证表访问器）、`0x1003d6ee8`（UIViewRepresentable 见证表访问器） | 0 | 0 | 只有 3 个「自家人」取址 |
| VWT 基址 | `0x100b2dd90` | **0** | **0** | **1**：`0x100b2ddf0`（= metadata 前一槽的 VWT 指针，补证3 §一） | 0 | 无任何代码取址 |
| VWT 8 个函数槽 | `0x1003b35bc`(destroy) / `0x1003b361c` / `0x1003b3760` / `0x1003b396c` / `0x1003b3974` / `0x1003b3ae0` / `0x1003b3b28` / `0x10002b868` | — | — | — | `rg` 各 **0 行** | 复制/析构函数无直接调用者（补证3 §5.2 复核通过） |
| metadata accessor | `0x1003b3bb4` | 0 | 0（代码内无取址） | 0 | `rg` **0 行** | **无任何 `bl` 调用点**（补证3 §5.1 复核通过） |
| `SwiftUI.View` 一致性描述符 | `0x10098c2b8` | **1**：`0x100ac3bf8`（`__swift5_proto` 记录） | **1**：`0x1003b3e88`（View 见证表访问器内） | 0 | 0 | 仅登记 + 自身访问器 |
| `UIViewRepresentable` 一致性描述符 | `0x10098c308` | **1**：`0x100ac3bfc`（`__swift5_proto` 记录） | **1**：`0x1003d6ee0`（UIViewRepresentable 见证表访问器内） | 0 | 0 | 同上 |
| 类型描述符 | `0x1009db754` | 19（补证2 §已测） | — | — | — | 未变 |
| 类型名串 `"TextReaderPageView"` | `0x10098c080`（`__TEXT,__cstring`） | **1**：`0x1009db75c`（= 类型上下文描述符的 `+0x08` name 字段） | 0 | 0 | 0 | **没有日志/反射用途的第二次引用** |
| 嵌套类型名串 `"18TextReaderPageView11Coordinator"` | `0x1009bf0e7`（`__cstring`） | 1（其自身的 typeref/mangle 槽，属 Coordinator 描述符） | — | — | — | 同上 |
| View 见证表访问器 | `0x1003b3e68`（入口 `b 0x1003b3e6c`） | **1**：`0x100a5d09c`（`__swift5_typeref`，即 `UIViewRepresentable:View` 一致性表里那条「继承一致性」见证记录） | 0 | 0 | `0x1003b3e68`→`0x1003b3e6c` = 1 条 `b` | 唯一外部引用来自 Swift 运行时的类型引用记录 |
| UIViewRepresentable 见证表访问器 | `0x1003d6ec4` | **0** | 0 | 0 | **3 条 `bl`**：`0x1003a18a0` / `0x1003a18f0` / `0x1003a192c` | 调用者只有三个本地协议扩展垫片 |
| `_makeView` 垫片 | `0x1003a187c` | **1**：`0x10098c2e0` | 0 | 0 | 0 | 仅 View 一致性表见证槽 |
| `_makeViewList` 垫片 | `0x1003a18cc` | **1**：`0x10098c2e8` | 0 | 0 | 0 | 同上 |
| `body` 垫片 | `0x1003a191c` | **1**：`0x10098c2f8` | 0 | 0 | 0 | 同上 |
| `makeUIView` | `0x1003a16d4` | **1**：`0x10098c338`（UIViewRepresentable 一致性表见证槽） | 0 | 0 | **0** | 无业务调用者（补证2 的结论复核） |
| `updateUIView` | `0x1003a1778` | **1**：`0x10098c340` | 0 | 0 | **0** | 同上 |
| `makeCoordinator` | `0x1003a17c8` | **1**：`0x10098c350` | 0 | 0 | **0** | 同上 |
| 更新实体（`updateUIView` 内被调） | `0x10039fc98` | — | — | — | `rg` **1 行**（`updateUIView` 内部） | 只在自身调用链内 |

### 4.3 闭合引用图（为什么叫「静态不可达」）

```
[类型元数据注册]  __swift5_types 记录 0x100ac5660 ──► 类型上下文描述符 0x1009db754
                                                        │ name → "TextReaderPageView"(0x10098c080)  ← 唯一引用
                                                        │ MetadataAccess → 0x1003b3bb4（accessor, 0 callers）
[一致性注册]     __swift5_proto 0x100ac3bf8 ──► 一致性 0x10098c2b8 (View)
                 __swift5_proto 0x100ac3bfc ──► 一致性 0x10098c308 (UIViewRepresentable)
                                                        │
   一致性表见证槽 ──► 0x1003a187c / 0x1003a18cc / 0x1003a191c / 0x1000c63b0(=0x10005bce0)   (View, 4 槽)
                    ──► 0x1003a16d4 / 0x1003a1778 / 0x1003a17c8 / 0x10098c320(typeref)      (UIViewRepresentable)
   上述每个目标：数据槽引用数 = 1，指令级引用数 = 0。没有任何业务代码 `bl` 它们。
```

- 进入这条图只有两条路：**(a)** `swift_getWitnessTable(0x10098c2b8|0x10098c308, 0x100b2ddf8)`；**(b)** metadata accessor `0x1003b3bb4`。
- 路 (a) 的两个访问器都在本二进制里，且**它们自己**的调用者也只有：路 (a) 的 `swift_getWitnessTable` 内部（不发散）、`UIViewRepresentable:View` 那条 typeref 记录、以及三个本地垫片 —— 而三个本地垫片又只被 View 一致性表见证槽引用 ⇒ **闭环**。
- 路 (b) 的 accessor 在全二进制里 **0 个 `bl`**、`adrp+add` 0 处（除自身）。

### 4.4 判定

| 判定项 | 结论 | 依据 |
|---|---|---|
| 是否「残留代码」 | **是（静态不可达 + 元数据完整保留）** | §4.2 / §4.3：所有入口引用的入度都来自它自身的一致性表 / VWT；无业务调用者，无字符串日志引用，无 ObjC 桥接（value type，无 `@objc` 名字串）。 |
| 是不是被编译期删掉（DCE） | **不是**——代码、VWT、两条一致性、field descriptor、类型名串都在镜像里 | 上述各表都有实体；`__swift5_proto` 有两条记录。 |
| 运行期是否可能被激活 | **只有反射路径**：`swift_getTypeByMangledNameInContext`/`_typeByName` 之类按名字查找，或 SwiftUI 运行期按类型查一致性；本镜像内**没有**任何静态代码走这条路 | §4.3 闭合图；补证3 §5.6 两条一致性各只有 1 处 rel32 引用。 |
| 与「TXT 真实宿主」的关系 | 与补证1 的纠错一致：TXT 正文真实渲染宿主是 `ReaderFormattedTextView`/`ReaderSelectableTextView`；`TextReaderPageView` 在本版本属**未启用/遗留**路径 | 与本轮全部零入度证据方向一致（合并补证2/3 的否证） |

---

## 五、更正汇总（对旧报告）

| 编号 | 旧口径 | 本轮更正 | 依据 |
|---|---|---|---|
| 更正 补证3 §3.2 表第 5 行 | 第 5 条见证目标写作「`0x1000c63b0`（本地实现，`__text`）」 | 应写作「`0x1000c63b0`（4 字节 `b` 跳板）→ `0x10005bce0`（SwiftUI 协议扩展默认实现的转发垫片）→ `bl 0x100973c7c`（`$s7SwiftUI4ViewPAAE14_viewListCount…FZ`）」 | §一.2 / §一.3 |
| 更正 补证3 §5.1 | 「`adrp_index.txt` 索引全量 5,004,209 行」 | 该文件实测 **132022 行**（`wc -l`）；结论（accessor 0 引用）不变 | §4.0 |
| 更正 补证3 §5.6 方法学 | 「4-byte rel32 全二进制反查 = 1 命中」当作「无代码引用」 | 裸 rel32 扫描**不覆盖 `b`/`bl`**（`bl` 字 = `0x94000000|imm26`）；必须叠加反汇编文本 `rg` 或 opcode 解码。补扫后：`0x1003d6ec4` 3 条 `bl`、`0x1003b3e68` 1 条 `b` | §4.1 |
| 更正 补证3 §3.2 第 1/2 行措辞 | 「`0x100a5d07b` / `0x1009eadcb` 两个名」 | 二者是 `__swift5_typeref` 的**类型引用记录**（首字节 kind + i32 rel32），不是 mangled 名串；附近的 `$s7SwiftUI4ViewP` / `$s7SwiftUI19UIViewRepresentableP` 是**协议**名（被 108 / 14 个槽共享引用） | §2.1 |
| 补正 补证2 未证实 A | 「`0x100a5d09b` 首 4 字节 `0xff956dcc` → `0x1003b3e67`，未定性」 | 按记录格式解出：kind `0x07` + rel32（字段在 `0x100a5d09c`）= `0xff956dcc` → **`0x1003b3e68`**（`TextReaderPageView : View` 见证表访问器入口跳板）。**该未证实项关闭** | §2.5 |

---

## 六、待验证 / 未证实（本轮）

A. **`0x10005bce0` 的返回值到底是 `nil` 还是某个 `Int`**：实现位于 SwiftUI 框架（外部符号 `$s7SwiftUI4ViewPAAE14_viewListCount6inputsSiSgAA01_ceF6InputsV_tFZ`），本镜像只有 `__stubs` 蹦床 `0x100973c7c`。可静态证明的只有「返回类型 `Int?`」+「本垫片不造常数」。§1.4 里的「默认实现返回 nil」是**推断**，未证实。验证办法：在 SwiftUI 的 `View._viewListCount` 实现里下断点，或运行期在 `0x10005bcec` 处读 `x0/x1`。
B. **`__swift5_typeref` 记录的头部字节对齐**（§2.5 末）：记录 1 首字节在落点 +1（`0x100a5d07b` 的 `07`），记录 2 在落点本身（`0x1009eadca` 的 `02`）；「1 字节 kind + i32 rel32」还是「u16 标签（`0x07ff`/`0x2d02`）+ i32 rel32」本轮不能唯一确定。**不影响 `Body = Swift.Never` 的结论**（两条链路终点都是 `Swift.Never` 的 GOT 绑定）。若要彻底定稿，可再取 5~10 条同类记录（不同 kind 值）做统计。
C. **`_ViewListCountInputs` 结构布局**：本轮未展开（SwiftUI ABI，本镜像内无定义）。
D. 补证3 未证实 D（14 处 typeref 引用与构造点的关系）本轮未动；补证3 未证实 E（该类型本版本是否真的不被使用）本轮把「静态不可达」证到闭合（§4.3），但**动态是否被激活仍未证实**（需 lldb）。
E. **`0x100a5d07c`/`0x1009eadcb` 两条 rel32 之外的其它 kind 记录**：本轮只解了与本类型相关的 3 条（`0x100a5d07b`、`0x1009eadca`、`0x100a5d09b`），未对全 typeref 区段做 kind 分类统计。

## 复现脚本（本轮新增）

- `/tmp/txtr/r208_scan.py <target...>`：numpy 全盘 4-byte rel32 扫描（含非对齐、raw 与 mask 两式）+ `adrp_index.txt` 取址反查 + `r171_fixups.pkl` fixup 反查。单个目标约 12 秒（100MB 分块 1<<22）。本轮用它复核了 `0x100b2ddf8 / 0x100b2dd90 / 0x10098c2b8 / 0x10098c308 / 0x1003b3e68 / 0x1003b3e6c / 0x1003d6ec4 / 0x1003a187c / 0x1003a18cc / 0x1003a191c / 0x1003a16d4 / 0x1003a1778 / 0x1003a17c8 / 0x1000c63b0 / 0x10098c080`。
- 复用：`r197_dump2.py`（单函数注解 dump）、`r182_lib.py`（section 判定）、`stubmap.json`（`__stubs` 名）。
