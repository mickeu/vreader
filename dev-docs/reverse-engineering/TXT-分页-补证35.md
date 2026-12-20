# 静页阅读反汇编取证 · TXT 分页 补证35

（第 396 轮，脚本前缀 `r396b_`，均在 `/tmp/txtr/`。承接 `TXT-分页-补证34.md` §四 未证实 2/3/4 与 `TXT-分页-补证33.md`。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，含 r308 回补 ret，地址列冒号后带空格），函数边界只取 `r176_fstarts.json`。已知：`BookTextSearchView` desc `0x1009da400`（25 字段 / @State 15），FOV 基址 = md+0x10，index = (off−0x10)/4；`0x1002ada84` = `BookTextSearchView.body`（929 指令）；`onChange(of:initial:_:)` stub `0x100973f64`；观察值 = `initialQueryID: UUID`（字段 5）。）

## 方法

- `r326_dump.py <lo> <hi>` 取区间反汇编；`r377_tbl.py <desc>` 出字段表 + 包装器归类；`r380b_states.py <dump> --n 5` 列 `State.wrappedValue` 访问器站点；`r369_blprof.py <lo> <hi>` 列 bl 目标语义；`r388c_adrp2.py` / `r388c_adrp3.py` / `r371_who.py` 找「谁把一个函数值/地址物化进寄存器」；`r388c_mn.py <rec>` 解码 mangled 类型记录；`r391b_slot.py <fn> <off…>` 把 `x29` 相对访存折算成有效偏移。
- **本轮新增 `r396b_seq.py <lo> <hi> [--only-bl]`**：线性 dump 并把 `bl/b` 目标就地解析成 `r368_stubmap.json` 的符号名（或 `LOCAL fn`），用于「顺着指令流看某个值被交给哪个 API」。
- 每条结论按「地址 + 指令/字节原文 + 中文解释」给出，闭合 / 强推断 / 未证实分节。
- 另用 `r368_stubmap.json` 校对 SwiftUI 值见证表（VWT）槽位语义：**+0x00 = initializeBufferWithCopyOfBuffer、+0x08 = destroy、+0x10 = initializeWithCopy、+0x40 = size、+0x50 = flags**（由 `0x100029a38` / `0x100029670` / `ldr x9,[VWT,#0x40]` / `ldrb w8,[VWT,#0x50]` 四处互校），据此把 `0x100029a38` 定名「outlined destroy(value, md)」、`0x100029670` 定名「outlined initializeWithCopy(dest, src, Ma)」。

## 一、结论汇总

| 点名项 | 本轮结论 |
|---|---|
| 1 二参闭包 `0x1002c6574` 喂给哪个 API（补证34 §四-2） | **闭合**：= 本 App 自家视图 **`BookSearchDraftField` 的 `onEdit: (String) -> Void` 字段**（desc `0x1009da460`，4 字段中的第 4 个，类型 token `ySSc`）。不是 SwiftUI 的 API：`0x1002b5010/5014` 物化 fn 后 `0x1002b5024 stp x8, x20, [x29, #-0xf8]` 直接把 {fn, ctx} 写进栈上视图值缓冲 —— 该 struct 的 **memberwise init 被同模块内联**，全镜像无 `bl` 消费点。宿主 fn `0x1002b4660` 构造的视图基类型就是 `BookSearchDraftField`（mangled 记录 `0x100987db8` 里的 `<DIRECT 0x1009da460>`）。语义 = 「输入框文本被改写 → `resetSearch(newText, self)`（`0x1002b58bc`）→ 再走一次提交（尾调 `0x1002c62e4 → 0x1002b6b54`）」。 |
| 2 `0x1002b58bc` 的 13 个 State 站点（补证34 §四-4） | **闭合**：13 个访问器站点 = **7 getter + 6 setter**，触及 **7 个字段**：idx 11 `_queryIsEmpty`、15 `_isSearching`、17 `_searchTask`、16 `_editMessage`、12 `_results`、19 `_searchedQuery`、20 `_userSubmittedSearch`。语义 = **重置检索状态**：由入参串算 `_queryIsEmpty = trimmed.isEmpty`；`if _isSearching { _searchTask?.cancel(); _isSearching = false }`；`if _editMessage != nil {=nil}`；`if !_results.isEmpty {=[]}`；`if !_searchedQuery.isEmpty {=""}`；`if _userSubmittedSearch {=false}`。**不写 `_inputDraft`、不写 `_searchedQuery = trimmed`** ⇒ 与 `0x1002b5c40`（applyQuery）不同族。 |
| 3 onChange 调用里 self 的寄存器位（补证34 §四-3） | **闭合（x0..x8 全表）+ 1 条强推断**：x0=&self.initialQueryID（`add x0,x23,x28`）、x1(w1)=0（`initial: false`）、x2=`0x1002c26b0`（action 闭包 fn）、x3=x19（闭包 context）、x4=body 返回类型元数据、x5=UUID 元数据、x6=`swift_getOpaqueTypeConformance2` 结果、x7=UUID:Equatable 见证表、x8=`[x29,#-0xe0]`（间接结果缓冲）。**self（被 onChange 修饰的那个巨型视图值）不占 x0..x7 —— 走 x8 缓冲就地（self-returning）**（强推断，见 §2-3）。（§2-3） |
| 4 `BookTextSearchView` 25 字段全表 | **闭合**：`r377_tbl.py 1009da400` 全字段已并入 §2-4；旧报告的 idx 9/10/12/15/17/19/20/24 与字段名**逐条核对一致**。另附本轮新查的 `BookSearchDraftField`（desc `0x1009da460`）4 字段表。 |

## 二、逐条证据

### 2-1 点名项 1：`0x1002c6574` = `BookSearchDraftField.onEdit`（闭合）

**（a）全镜像只有一个物化点：fn `0x1002b4660`**

```
$ python3 r388c_adrp2.py 1002c6574
== target 0x1002c6574 (page 0x1002c6000)
   0x1002b5014  add  adrp@0x1002b5010 (+1 instrs)  fn 0x1002b4660
   total 1
$ python3 r371_who.py 1002c6574
  数据槽(rebase→本地址): 0
   code 0x1002b5010 add 直接  fn 0x1002b4660
```

**（b）物化上下文（`r326_dump.py 1002b4f40 1002b50d0`，逐指令）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b4eb4..4ecc` | `adrp x0,0x100b2b000` / `add x0,x0,#0x690` / `orr x2,x26,#0x7` / `mov x1,x23` / `bl 0x100976ca0` | `swift_allocObject(md=0x100b2b690, size, align)` → 闭包上下文对象 |
| `1002b4ed0` | `mov x20, x0` | **x20 = 闭包 context** |
| `1002b4ed4` / `1002b4ed8..4ee4` | `add x1, x0, x27` / `mov x0,x19` / `mov x2,x22` / `bl 0x10002962c` | `0x10002962c` = outlined `initializeWithCopy`：把 **self**（BookTextSearchView 值）拷进 `ctx + alignUp(0x10, align)` ⇒ **该闭包只捕获 self** |
| `1002b5010` | `adrp x8, 0x1002c6000` | — |
| **`1002b5014`** | **`add x8, x8, #0x574`** | **x8 = 0x1002c6574（闭包 fn）** |
| `1002b5018..5020` | `sub x9,x29,#0x1ac` / `ldur w9,[x9,#-0x100]` / `sturb w9,[x29,#-0x100]` | 结构体首个 Optional 的 tag 字节落位（见下 (c)） |
| **`1002b5024`** | **`stp x8, x20, [x29, #-0xf8]`** | **把 {fn=0x1002c6574, ctx=x20} 写进栈上视图值缓冲：\*`-0xf8` = fn，`-0xf0` = context** |
| `1002b5028` | `stp x22, x19, [x29, #-0xe8]` | `-0xe8` = x22（`1002b4f48 bl _swift_getKeyPath(0x100987438)`）、`-0xe0` = x19（`1002b4f20 bl 0x100973a9c` = `Font.system(size:weight:design:)`） |
| `1002b502c` | `stur x0, [x29, #-0xd8]` | `-0xd8` = x0（`1002b4f98 ldr x0,[x8]` + `1002b4f9c bl 0x100977048` = `swift_retain`） |

**（c）这个栈上结构就是 `BookSearchDraftField` 的值（17 B `focus` + 紧随的 16 B 闭包）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b4e68` | `bl 0x100972ddc` | `FocusState.projectedValue` → `FocusState<Bool>.Binding`（`1002b4e5c bl 0x1000260c8(0x100b77100, 0x1009872e0)`；`r388c_mn.py 0x1009872e0` = `<GOT FocusState Mn>ySbG` = `FocusState<Bool>`） |
| `1002b4e6c..4e88` | `sub x8,x29,#0x40; ldur x24,[x8,#-0x100]` / `sub x8,x29,#0x38; ldur x25,…` / `sub x8,x29,#0x30; ldurb w8,…` | 从 `[x29,#-0x140]/[-0x138]/[-0x130]` 取回该 Binding 的 2 字 + **1 字节 tag** ⇒ **`Optional<FocusState<Bool>.Binding>` = 17 B**（tag 在 +0x10） |
| `1002b5004` / `1002b500c` | `stur x24,[x8,#-0x100]` / `stur x25,[x8,#-0x100]` | 写 `[x29,#-0x110]` / `[x29,#-0x108]`（x8 = `x29-0x10` / `x29-0x8`） |
| `1002b5020` | `sturb w9,[x29,#-0x100]` | tag 字节写在 `-0x100` ⇒ **`focus` 字段占 `-0x110..-0x100`（偏移 0..17，17 B）** |
| `1002b5024` | `stp x8, x20, [x29, #-0xf8]` | 闭包写在 `-0xf8` = **偏移 0x18 = 24**（对齐到 8 后紧跟 17 B 之后） |

⇒ 布局「17 B `Optional` 在前、16 B 闭包紧随其后（偏移 24）」与 `BookSearchDraftField` 的字段构成吻合（见 (d)）。

**（d）目标 struct：`BookSearchDraftField`（desc `0x1009da460`）**

```
$ python3 r377_tbl.py 1009da460
# desc 0x1009da460 "BookSearchDraftField" kind=17 NumFields(desc)=4 FOVOff=2 | FD@0x100aa74d8 RecSize=12 NumFields=4
  0 f=0 title        普通存储/闭包  SS
  1 f=2 _value       @Binding      <sym02:_$s7SwiftUI7BindingVMn>ySSG
  2 f=2 focus        普通存储/闭包  <sym02:_$s7SwiftUI10FocusStateV7BindingVMn>ySb_GSg
  3 f=2 onEdit       普通存储/闭包  ySSc
# TALLY {'普通存储/闭包': 3, '@Binding': 1} total=4
```

| idx | 字段 | 类型 token | 解读 |
|---|---|---|---|
| 0 | `title` | `SS` | `String` |
| 1 | `_value` | `Binding<String>`（`@Binding`） | 输入框绑定 |
| 2 | `focus` | `FocusState<Bool>.Binding?`（`Sg`） | **17 B** |
| 3 | **`onEdit`** | **`ySSc`** | **唯一闭包字段；`(String) -> Void`**（`SS` = String 参数，`c` = function type，无返回） |

**（e）宿主 fn 构造的视图基类型 = `BookSearchDraftField`（记录 `0x100987db8`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b5064..5070` | `adrp x21,0x100b78000; add x21,#0x8d8` / `adrp x22,0x100987000; add x22,#0xdb8` | 缓存槽 `0x100b788d8` + mangled 记录 `0x100987db8` |
| `1002b507c` | `bl 0x1000260c8` | 解得 `ModifiedContent<ModifiedContent<BookSearchDraftField, _EnvironmentKeyWritingModifier<Font?>>, _ForegroundStyleModifier<Color>>`（`r388c_mn.py 100987db8`：`…ModifiedContent…yAAy<DIRECT 0x1009da460><GOT _EnvironmentKeyWritingModifier Mn>y<Font Mn>SgGG<GOT _ForegroundStyleModifier Mn>y<Color Mn>GG`） |
| `1002b50a8` | `bl 0x100973e08` | `.textInputAutocapitalization(…)`（`1002b503c bl 0x1009738a4` = `TextInputAutocapitalization.never`） |
| `1002b5158` | `bl 0x100973d90` | `.disableAutocorrection(…)`（记录 `0x100987d98` 仍是同一条 `ModifiedContent…<DIRECT 0x1009da460>` 链） |
| `1002b51d0` | `bl 0x100973c4c` | `.submitLabel(.search)`（`1002b5180 bl 0x100972ee4`） |
| `1002b52d0` | `bl 0x100973f70` | `.onSubmit(of: .text, …)`（补证34 §2-2(c) 已定） |
| `1002b5368` | `bl 0x100973dc0` | `.accessibilityIdentifier(…)` |
| `1002b54a0` | `bl 0x10097412c` | `Button(action:label:)`（清空按钮，补证34 §2-2(e) 已定） |

其余 6 条同族记录（`0x100987d90 / d98 / ee8 / ef0 / ef8`）的 walk 串里全部带 `<DIRECT 0x1009da460>`，即 `BookTextSearchView` 的搜索栏**根视图是 `BookSearchDraftField(...)`** + 一串修饰符。

**（f）闭包体 `0x1002c6574`（逐指令）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002c6574..6580` | `stp x22,x21,[sp,#-0x30]!` / `stp x20,x19,[sp,#0x10]` / `stp x29,x30,[sp,#0x20]` / `add x29,sp,#0x20` | 闭包序言（**x20 = Swift 闭包 context 寄存器，入口带入，不动**） |
| `1002c6584` / `1002c6588` | `mov x19, x1` / `mov x21, x0` | **形参 = 两字 = `String`**（x0/x1） |
| `1002c658c..65a4` | `mov x0,#0x0` / `bl 0x1002acb1c` / `ldur x8,[x0,#-0x8]` / `ldrb w8,[x8,#0x50]` / `add x9,x8,#0x10` / `bic x8,x9,x8` / `add x20, x20, x8` | 由 context 重算 self：`0x1002acb1c` = `BookTextSearchView` 元数据访问器（desc `0x1009da400`）；`[VWT,#0x50]`=flags → alignUp(0x10) → `self = ctx + alignUp(0x10)` |
| `1002c65a8..65b0` | `mov x0,x21` / `mov x1,x19` / `bl 0x1002b58bc` | `0x1002b58bc(newText, self)` = §2-2 的 resetSearch |
| `1002c65b4..65c0` | 恢复 callee-saved | — |
| **`1002c65c4`** | **`b 0x1002c62e4`** | 尾调：`0x1002c62e4` 重算 self（`ldrb w8,[VWT,#0x50]`+`add x0,x20,x8`）后 `bl 0x1002b6b54` = `.onSubmit(of:.text)` 的提交动作（补证34 §2-2(a) 已定，`markSubmitted = true`） |

**（g）结论（闭合）**

```swift
BookSearchDraftField(
    title: <本地化串>,
    value: $draft.text,                          // Binding(get:set:) @0x1002b4df8：get=0x1002c64b8 / set=0x1002c6514
    focus: _searchFocused.projectedValue,        // FocusState.projectedValue @0x1002b4e68
    onEdit: { newText in                         // ← 闭包 0x1002c6574（ctx 只捕获 self）
        self.resetSearch(newText)                // 0x1002b58bc：清空 _results/_searchedQuery/_editMessage/_userSubmittedSearch/_isSearching + cancel 任务 + 置 _queryIsEmpty
        self.submitDraft()                       // 0x1002c62e4 → 0x1002b6b54 → 0x1002b5c40(draft.text, markSubmitted:true)
    })
    .font(.system(size: 18))                     // Font.system @0x1002b4f20（记录 0x100987db8 的 _EnvironmentKeyWritingModifier<Font?>）
    .foregroundStyle(…)                          // _ForegroundStyleModifier<Color>（Color.opacity @0x1002b4ca0）
    .textInputAutocapitalization(.never)
    .disableAutocorrection(true)
    .submitLabel(.search)
    .onSubmit(of: .text) { … }                   // 0x1002b6b54
    .accessibilityIdentifier(…)
}
```

**为什么没有 `bl`**：`BookSearchDraftField` 与 `BookTextSearchView` 同模块（同镜像），struct 布局编译期已知，memberwise init 被完全内联 —— 四个字段分别是 `Binding(get:set:)`（`0x1002b4df8 bl 0x100974204`）、`FocusState.projectedValue`（`0x1002b4e68 bl 0x100972ddc`）、以及本闭包（`0x1002b5024 stp`），全部用普通 store 落进栈上视图值缓冲；随后该缓冲经 `0x1002b50c0 / 0x1002b5108 bl 0x100029a38`（outlined **destroy**，不是调用闭包）与 `0x1002b5224 bl 0x100029670`（outlined initializeWithCopy）在修饰符链里搬来搬去。全函数 `bl` 清单见 `r369_blprof.py 1002b4660 1002b58bc`（52 个目标，无任何以「字符串闭包」为实参的 SwiftUI API —— `Binding(get:set:)`、`Button(action:label:)`、`onSubmit(of:_:)` 的闭包地址分别为 `0x1002c64b8/0x1002c6514`、`0x1002c65c8/0x1002c65dc`、`0x1002c65c4`，与本闭包 `0x1002c6574` 互不重合）。

**（h）旁证：`BookSearchDraftField.body` = fn `0x1002ace64`（`0x1002ace64..0x1002ad40c`，0x5a8 B）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ad0ac` / `1002ad2f8` | `bl 0x100974204` | 两条分支各造一个 `Binding(get:set:)`（带/不带 `focus`） |
| `1002ad0fc` / `1002ad348` | `bl 0x1009743cc` | `_$s7SwiftUI9TextFieldVA2A0C0VRszrlE_4text16onEditingChanged0F6CommitACyAEGqd___AA7BindingVySSGySbcyyctcSyRd__lufC` = **`TextField.init(_:text:onEditingChanged:onCommit:)`**（`Label == Text` 特化） |
| `1002ad158` | `bl 0x100973ee0` | `.focused(FocusState<Bool>.Binding)` |
| `1002ad1cc` | `bl 0x100973628` | `_ConditionalContent(storage:)`（`focus != nil` 与否两条分支） |
| `1002ad170` / `1002ad188` | `blr x8` | 两处间接调用（一处 2 参、一处 3 参）—— `onEdit` 应在此二者之一被调起，**未逐指令坐实**（见 §四-4） |

⇒ `BookSearchDraftField.body` 才是真正持有 `TextField` 的函数；`0x1002b4660`（`BookTextSearchView` 侧）只负责**构造该 struct 并传 `onEdit`**。

### 2-2 点名项 2：`0x1002b58bc` 的 13 个 State 站点逐条展开（闭合）

**（a）函数骨架（`r326_dump.py 1002b58bc 1002b5c40` → `/tmp/txtr/r396b_dump_b58bc.txt`，225 行 / 900 B）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002b58dc` | `mov x19, x20` | **self ← x20**（Swift context 约定） |
| `1002b58e0` / `1002b58e4` | `mov x20, x1` / `mov x21, x0` | 形参 = 两字 **`String`** |
| `1002b5920` | `stp x21, x20, [x29, #-0x70]` | 入参 String 落栈 |
| `1002b58e8..58ec` | `mov x0,#0x0` / `bl 0x100971f18` | `CharacterSet.Ma` |
| `1002b5904..5908` | `ldr x16,[x16,#0xf28]` / `blr x16` | `CharacterSet` 值见证（出栈缓冲 size 计算） |
| `1002b5928` | `bl 0x100971eac` | `CharacterSet.whitespacesAndNewlines` |
| `1002b592c` | `bl 0x1000282d0` | 见证表小助手 |
| `1002b5944` | `bl 0x100975638` | `String.trimmingCharacters(in:)` → (x0,x1) = trim 后串 |
| `1002b5948..594c` | `mov x20, x0` / `mov x21, x1` | trim 结果存 x20/x21 |
| `1002b5968..597c` | `ubfx x8,x21,#56,#4` / `and x9,x20,#0xffffffffffff` / `tst x21,#0x2000000000000000` / `csel x23,x9,x8,eq` / `cmp x23,#0x0` / `cset w26,eq` | `x23 = trimmed.count`（小串/大串两支），**`w26 = trimmed.isEmpty`** |
| `1002b5984` | `bl 0x1002acb1c` | `BookTextSearchView` 元数据（`mov x22, x0`） |

**（b）13 站点统一形态**（编译器内联 State 访问的惯用形）：

```
ldrsw x8, [md, #off]      ; FOV 下标（off-0x10)/4
add   x8, self, x8        ; &self.<field>（State<T> 值，尺寸 9/16/24 B）
ldrb/ldp/ldr …            ; 拷一份到 [x29,#-0x70]
bl 0x1009740e4            ; State.wrappedValue.getter（x8 = 结果缓冲 [x29,#-0x80]，x20 = &State 副本，x0 = md）
… cmp / cbz …             ; 条件
sturb/stp … [x29,#-0x80]  ; 新值
bl 0x1009740f0            ; State.wrappedValue.setter（x0 = &新值，x1 = md，x20 = &State 副本）
```

**（c）13 站点表（地址 + off + idx + 字段 + 类型 md 记录 + 值）**

| # | 访问器站点 | 读/写 | `ldrsw` 站点 | off | idx | 字段名（desc 0x1009da400） | State 元数据记录 | 写入值 / 条件 |
|---|---|---|---|---|---|---|---|---|
| 1 | `1002b59c4` | GET | `1002b598c` | 0x3c | **11** | `_queryIsEmpty` | `0x10097be70` = `State<Bool>` | 读出 → `cmp w26,w8`（w26 = `trimmed.isEmpty`） |
| 2 | `1002b59f0` | SET | 同上 | 0x3c | **11** | `_queryIsEmpty` | 复用 x21 = `0x10097be70` | `1002b59dc cset w8,eq`（`cmp x23,#0`）→ 写 `trimmed.isEmpty`；仅当与原值不同（`1002b59d0 b.eq 0x1002b59f4`） |
| 3 | `1002b5a14` | GET | `1002b59f4` | 0x4c | **15** | `_isSearching` | `0x10097be70` | 读出 → `1002b5a1c cmp w8,#0x1` / `b.ne 0x1002b5a9c` ⇒ **`if _isSearching { … }`** |
| 4 | `1002b5a48` | GET | `1002b5a24` | 0x54 | **17** | `_searchTask` | `0x10097be80` = `State<Task<(),Never>?>` | `1002b5a28 ldr q0,[x19,x8]`（16 B copy）→ `1002b5a4c ldur x20,[x29,#-0x80]`；`cbz x20,0x1002b5a80` 非 nil 则 **`1002b5a74 bl 0x1009750bc` = `Task.cancel()`**，随后 `1002b5a7c swift_release` |
| 5 | `1002b5a98` | SET | 同 #3 | 0x4c | **15** | `_isSearching` | 复用 x21 | `1002b5a88 sturb wzr,[x29,#-0x80]` ⇒ **写 false**（仅在 `_isSearching == true` 分支内） |
| 6 | `1002b5ad0` | GET | `1002b5a9c` | 0x50 | **16** | `_editMessage` | `0x10097db80` = **`State<String?>`**（`r388c_mn.py 10097db80` = `<GOT 0x100b1c068 _$s7SwiftUI5StateVMn>ySSSgG`；24 B：`ldp x24,x25` + `ldr x26`） | 读出 → `1002b5ad4 ldur x0,[x29,#-0x78]`；`cbz x0,0x1002b5af8` ⇒ **`if _editMessage != nil`**，非 nil 时 `1002b5adc bl 0x100976d00`（`swift_bridgeObjectRelease` 释放旧串） |
| 7 | `1002b5af4` | SET | 同 #6 | 0x50 | **16** | `_editMessage` | 复用 x23 = `0x10097db80` | `1002b5ae8 stp xzr,xzr,[x29,#-0x80]` ⇒ **写 nil** |
| 8 | `1002b5b24` | GET | `1002b5af8` | 0x40 | **12** | `_results` | `0x100987c38` = `State<[BookTextSearchResult]>` | 读出 → `1002b5b28 ldur x0,[x29,#-0x80]` / `1002b5b2c ldr x20,[x0,#0x10]`（数组 count，`_ContiguousArrayBuffer+0x10`）；`cbz x20,0x1002b5b58` ⇒ **`if !_results.isEmpty`** |
| 9 | `1002b5b54` | SET | 同 #8 | 0x40 | **12** | `_results` | 复用 x23 = `0x100987c38` | `1002b5b40 ldr x8,[x8,#0x970]`（GOT `0x100b1d970`，全局空数组单例）/ `1002b5b44 stur x8,[x29,#-0x80]` ⇒ **写 `[]`** |
| 10 | `1002b5b90` | GET | `1002b5b58` | 0x5c | **19** | `_searchedQuery` | `0x10097bf50` = `State<String>`（24 B） | 读出 → `1002b5b94 ldp x27,x20,[x29,#-0x80]`；`1002b5ba0..5bac` 算串长 → `1002b5bb0 cbz x8,0x1002b5bd4` ⇒ **`if !_searchedQuery.isEmpty`** |
| 11 | `1002b5bd0` | SET | 同 #10 | 0x5c | **19** | `_searchedQuery` | 复用 x23 = `0x10097bf50` | `1002b5bbc mov x8,#-0x2000000000000000`（= 0xE000000000000000 空内联串）+ `1002b5bc0 stp xzr,x8,[x29,#-0x80]` ⇒ **写 `""`** |
| 12 | `1002b5bf8` | GET | `1002b5bd4` | 0x60 | **20** | `_userSubmittedSearch` | 复用 x21 = `0x10097be70` | 读出 → `1002b5c00 cmp w8,#0x1` / `b.ne 0x1002b5c20` ⇒ **`if _userSubmittedSearch`** |
| 13 | `1002b5c1c` | SET | 同 #12 | 0x60 | **20** | `_userSubmittedSearch` | 复用 x21 | `1002b5c10 sturb wzr,[x29,#-0x80]` ⇒ **写 false** |

**汇总**：**13 站点 = 7 getter（#1/3/4/6/8/10/12）+ 6 setter（#2/5/7/9/11/13）**，触及 **7 个字段**：idx 11、15、17、16、12、19、20。与补证34 §2-2(f)「7 读 / 6 写 + 1 次 `Task.cancel()`」数字一致，本轮补齐了每个站点的字段归属。

**（d）伪代码（可直接实现）**

```swift
// BookTextSearchView 的方法；0x1002b58bc(self, newText)
func resetSearchForNewText(_ newText: String) {                 // 被 onEdit(0x1002c6574) 与清空按钮(0x1002b60bc) 调用
    let t = newText.trimmingCharacters(in: .whitespacesAndNewlines)
    let empty = t.isEmpty
    if _queryIsEmpty != empty { _queryIsEmpty = empty }          // idx 11  (get@1002b59c4 / set@1002b59f0)
    if _isSearching {                                            // idx 15  (get@1002b5a14)
        if let task = _searchTask { task.cancel() }               // idx 17  (get@1002b5a48 → Task.cancel @1002b5a74)
        _isSearching = false                                      // idx 15  (set@1002b5a98)
    }
    if _editMessage != nil { _editMessage = nil }                // idx 16  (get@1002b5ad0 / set@1002b5af4)
    if !_results.isEmpty { _results = [] }                       // idx 12  (get@1002b5b24 / set@1002b5b54)
    if !_searchedQuery.isEmpty { _searchedQuery = "" }           // idx 19  (get@1002b5b90 / set@1002b5bd0)
    if _userSubmittedSearch { _userSubmittedSearch = false }     // idx 20  (get@1002b5bf8 / set@1002b5c1c)
}
```

**（e）与 `0x1002b5c40`（applyQuery）的对照 —— 两者不是同一件事**

| | `0x1002b5c40` applyQuery（补证34 §2-4） | `0x1002b58bc` resetSearchForNewText（本轮） |
|---|---|---|
| 触及 State | 5 字段 / 8 访问点（1 读 + 7 写） | 7 字段 / 13 访问点（7 读 + 6 写） |
| `_inputDraft`(idx10) | 不碰（由调用方取 `draft.text`） | **不碰** |
| `_searchedQuery`(idx19) | 写 **trim 后的查询串** | 写 **`""`** |
| `_userSubmittedSearch`(idx20) | 由 `w2` 门控写 **true** / 空串路写 false | 只写 **false** |
| `_isSearching`(idx15) | 写 true（起 Task）/ 空串路写 false | 只写 **false** |
| `_results`(idx12) | 只在空串路写 `[]` | 非空就写 `[]` |
| `_searchTask`(idx17) | 读 + `Task.cancel()`，随后 **写新 Task** | 读 + `Task.cancel()`，**不写回** |
| `_queryIsEmpty`(idx11) | **不碰** | 写 `trimmed.isEmpty`（**唯一由文本驱动的新状态**） |
| `_editMessage`(idx16) | 不碰 | 非 nil → nil |

⇒ `0x1002b58bc` = **「草稿文本变了 ⇒ 作废上一次检索的全部痕迹（结果/查询串/编辑提示/提交标记/进行中标志 + 取消 Task）」**，唯一的正向写入是 `_queryIsEmpty`。这与它被「清空按钮（`""`）」和「`onEdit`（新文本）」两处调用的用法完全吻合。

### 2-3 点名项 3：`onChange` 调用点的寄存器映射（x0..x8 全表；闭合 + 1 条强推断）

**（a）调用前后逐指令（`r326_dump.py 1002ae7c0 1002ae890`，函数 = body `0x1002ada84`）**

| 地址 | 指令原文 | 解释 |
|---|---|---|
| `1002ae800..804` | `adrp x1,0x100b1b000` / `ldr x1,[x1,#0xd98]` | 第 1 元数据实参源（GOT `0x100b1bd98`） |
| `1002ae808..810` | `sub x0,x29,#0xb0` / `mov w2,#0x1` / `bl 0x100976ed4` | `swift_getOpaqueTypeConformance2` → `1002ae814 mov x22,x0` |
| `1002ae818..824` | `adrp x0,0x100b6e000` / `add x0,x0,#0x340` / `adrp x2,0x100b19000` / `ldr x2,[x2,#0x750]` | 缓存槽 `0x100b6e340`；x2 = GOT `0x100b19750` = `_$s10Foundation4UUIDVSQAAMc`（UUID: Equatable 一致性描述符） |
| `1002ae828..830` | `mov x1,x21` / `bl 0x100026200` / **`mov x7, x0`** | **x7 = UUID : Equatable 见证表** |
| `1002ae834..838` | `adrp x2,0x1002c2000` / **`add x2,x2,#0x6b0`** | **x2 = 0x1002c26b0（action 闭包 fn；7 条指令，只做 `bl 0x1002acb1c` + `add x20,x20,x8` + `bl 0x1002b0c20`，不读 (old,new)）** |
| **`1002ae83c`** | **`add x0, x23, x28`** | **x0 = self + FOV[5] = `&self.initialQueryID`**（x23 = 外层 self，来自 `1002ae748 ldp x8,x23,[x29,#-0xc0]`；x28 = `1002ae74c ldrsw x28,[x8,#0x24]` = FOV 下标 (0x24−0x10)/4 = 5） |
| **`1002ae840`** | **`ldur x8, [x29, #-0xe0]`** | **x8 = 间接结果缓冲指针**（该槽唯一写点 = `1002adaa8 stur x8,[x29,#-0xe0]`，即把函数入参 x8 保存下来） |
| **`1002ae844`** | **`mov w1, #0x0`** | **x1 = `initial: false`** |
| **`1002ae848`** | **`mov x3, x19`** | **x3 = action 闭包 context（x19）** |
| `1002ae84c..850` | `ldur x21,[x29,#-0xf8]` / `mov x4,x21` | **x4 = body 返回类型（巨型 `some View`）元数据**（`[x29,#-0xf8]` 唯一写点 = `1002ade98 stp x8,x0,[x29,#-0x100]`，x0 = `1002ade90 bl 0x1000260c8(0x100b78748, 0x100987b98)`） |
| `1002ae854` | `mov x5, x20` | **x5 = `Foundation.UUID` 元数据**（`1002ae79c/a0 mov x0,#0; bl 0x100972824` → GOT `0x100b19730` = `_$s10Foundation4UUIDVMa`，`1002ae7a4 mov x20,x0`） |
| `1002ae858` | `mov x6, x22` | **x6 = `swift_getOpaqueTypeConformance2` 结果**（不透明返回类型的见证） |
| `1002ae85c` | `mov x20, x27` | 还原被调用者保存寄存器（与本次调用无关） |
| **`1002ae860`** | **`bl 0x100973f64`** | `_$s7SwiftUI4ViewPAAE8onChange2of7initial_Qrqd___Sbyqd___qd__tctSQRd__lF` = **`View.onChange(of:initial:_:)`** |
| `1002ae864..868` | `mov x0,x19` / `bl 0x100977030` | 调用后释放闭包 context（`swift_release`） |
| `1002ae86c..87c` | `ldur x8,[x29,#-0x100]` / `ldr x8,[x8,#0x8]` / `mov x0,x27` / `mov x1,x21` / `blr x8` | `[x29,#-0x100]` = VWT，`VWT[+0x8] = destroy(value, md)` → 销毁旧的结果缓冲值 |

**（b）寄存器映射表（结论）**

| 寄存器 | 实参含义 | 依据 |
|---|---|---|
| **x0** | **`&self.initialQueryID`（`of:` 观察值，按地址借用外层 self 的字段存储）** | `1002ae83c add x0,x23,x28`（x23=self、x28=FOV[5]） |
| **x1 (w1)** | **`initial: Bool = false`** | `1002ae844 mov w1,#0x0` |
| **x2** | **action 闭包 fn = `0x1002c26b0`** | `1002ae834/838 adrp+add #0x6b0` |
| **x3** | **action 闭包 context（捕获 self）** | `1002ae848 mov x3,x19`；闭包体 `1002c26b0…1002c26d4 add x20,x20,x8` 用 x20=ctx → 调 `0x1002acb1c`（`BookTextSearchView.Ma`） |
| **x4** | **body 返回类型元数据（`some View` 的具体类型）** | `1002ae84c/850`，源 = `1002ade98 stp` 的 x0 = `0x1000260c8(0x100987b98)` |
| **x5** | **`Foundation.UUID` 类型元数据** | `1002ae854 mov x5,x20`；x20 ← `0x100972824` → `_$s10Foundation4UUIDVMa` |
| **x6** | **不透明返回类型的见证表（`swift_getOpaqueTypeConformance2` 结果）** | `1002ae858 mov x6,x22`；`1002ae810 bl 0x100976ed4` |
| **x7** | **`UUID : Equatable` 见证表** | `1002ae830 mov x7,x0`；`0x100026200(0x100b6e340, x21=UUID.Ma, 0x100b19750=…SQAAMc)` |
| **x8** | **间接结果缓冲（sret）** | `1002ae840 ldur x8,[x29,#-0xe0]` |

**（c）`self` 在哪：强推断 = 与 x8 结果缓冲合一（Swift 的 self-returning / 「self 就地」约定）**

1. x0..x7 **全部已被占满**：`of:` 值地址(1) + `initial`(1) + 闭包对(2) + 元数据/见证(4) = 8 个寄存器位，**没有任何空位留给 receiver（被 `.onChange` 修饰的那个巨型视图值）**。
2. x8 指向的槽 `[x29,#-0xe0]` 在函数入口 6 条指令内就被写入（`1002adaa8 stur x8,[x29,#-0xe0]`，保存函数入参 x8），并在调用点前原样取回 —— 正是「receiver 与该缓冲同一地址」的形态：receiver 的值就是缓冲里那份巨型 `ModifiedContent` 链，返回值写回同一地址。
3. 同一 body 里其它协议扩展调用（如 `.onAppear` 的 `_AppearanceActionModifier` 写入 `1002ae3b8 stp x9,x20,[x8]`）同样不显式传 receiver ⇒ 一致。
4. 因此补证34 §四-3 的猜测方向正确：**self 不占 x0..x7，走 x8 缓冲就地（相当于隐式 inout / consumed self）**。这属于**强推断**：镜像内没有 SwiftUI 的 ABI 声明，无法用符号直接证明 x8 双关（结果 + self）。

**（d）与补证34 §2-1 的一致性核对**：x4 = 返回类型元数据、x5 = UUID 元数据、x7 = Equatable 见证表、x0 = `&self.initialQueryID` 四条均与补证34 §2-1(b)(c)(d)(e) 完全一致；本轮补齐了 **x1 = initial:false**、**x2/x3 = action 闭包对**、**x6 = opaque conformance** 三个槽位。

### 2-4 点名项 4：`BookTextSearchView`（desc `0x1009da400`）25 字段全表（闭合）

```
$ python3 r377_tbl.py 1009da400
# desc 0x1009da400 "BookTextSearchView" kind=17 NumFields(desc)=25 FOVOff=2 | FD@0x100aa7314 RecSize=12 NumFields=25
# TALLY {'普通存储/闭包': 9, '@Environment': 1, '@State': 15} total=25
```

| idx | 字段名 | 类别 | 类型 token（`r377_tbl` 原文） | 中文类型 |
|---|---|---|---|---|
| 0 | `book` | 普通存储 | `<sym02:Book(struct)>` | `Book` |
| 1 | `textBlocks` | 普通存储 | `Say<sym02:TextBlock(struct)>G` | `[TextBlock]` |
| 2 | `settings` | 普通存储 | `<sym02:ReaderSettings(struct)>` | `ReaderSettings` |
| 3 | `currentReadingOffset` | 普通存储 | `<sym02:_$ss6UInt64VMn>Sg` | `UInt64?` |
| 4 | `initialQuery` | 普通存储 | `SS` | `String` |
| **5** | **`initialQueryID`** | 普通存储 | `<sym02:_$s10Foundation4UUIDVMn>` | **`Foundation.UUID`（= onChange 观察值）** |
| 6 | `onSelectResult` | 普通存储 | `y<sym02:BookTextSearchResult(struct)>c` | `(BookTextSearchResult) -> Void` |
| 7 | `onEditResult` | 普通存储 | `y<sym02:TextEditResult(struct)>Kc` | `(TextEditResult) throws -> Void`（token `c` = 函数、`K` 推测 = throws） |
| 8 | `_dismiss` | **@Environment** | `Environment<DismissAction>` | `@Environment(\.dismiss)` |
| **9** | **`_searchFocused`** | @State | `FocusState<Bool>`（**注意：无 `State<…>` 包装**） | `@FocusState var isSearchFocused` |
| **10** | **`_inputDraft`** | @State | `State<BookSearchInputDraft>`（`<sym01:BookSearchInputDraft(class)>`） | `@State var inputDraft: BookSearchInputDraft`（class / @Observable） |
| 11 | `_queryIsEmpty` | @State | `State<Bool>` | `@State` |
| **12** | **`_results`** | @State | `State<[BookTextSearchResult]>` | `@State` |
| 13 | `_workingBook` | @State | `State<Book?>` | `@State` |
| 14 | `_workingTextBlocks` | @State | `State<[TextBlock]?>` | `@State` |
| **15** | **`_isSearching`** | @State | `State<Bool>` | `@State` |
| 16 | `_editMessage` | @State | `State<String?>` | `@State` |
| **17** | **`_searchTask`** | @State | `State<Task<(),Never>?>` | `@State`（`ScTyyt NeverO G Sg`） |
| 18 | `_appliedInitialQueryID` | @State | `State<UUID?>` | `@State` |
| **19** | **`_searchedQuery`** | @State | `State<String>` | `@State` |
| **20** | **`_userSubmittedSearch`** | @State | `State<Bool>` | `@State` |
| 21 | `_pendingEdit` | @State | `State<PendingTXTEdit?>` | `@State` |
| 22 | `_editPreviewTask` | @State | `State<Task<(),Never>?>` | `@State` |
| 23 | `_isApplyingEdit` | @State | `State<Bool>` | `@State` |
| **24** | **`_searchViewIsVisible`** | @State | `State<Bool>` | `@State` |

**核对结论**：旧报告引用的 8 个 idx（9 `_searchFocused`、10 `_inputDraft`、12 `_results`、15 `_isSearching`、17 `_searchTask`、19 `_searchedQuery`、20 `_userSubmittedSearch`、24 `_searchViewIsVisible`）与 `r377_tbl.py 1009da400` 输出**逐条一致，无需更正**。TALLY 复核：@Environment 1（idx 8）、普通存储/闭包 9（idx 0–7 与 9：其中 idx 9 `_searchFocused` 的 token 是 `FocusState<Bool>`，**不是** `State<…>`，故归到「普通存储/闭包」而非 `@State`）、@State 15（idx 10–24）= 25 ✔。

**附：`BookSearchDraftField`（desc `0x1009da460`）4 字段表（本轮新增，§2-1(d) 已列）**：`title: String` / `_value: @Binding Binding<String>` / `focus: FocusState<Bool>.Binding?` / **`onEdit: (String) -> Void`**。

## 三、更正

1. **补证34 §2-2(f) 对 `0x1002b58bc` 的定性需修正**：原文写「语义 = 按给定文本更新草稿/查询状态并重置检索」，指向 `0x1002b5c40` 同族。本轮逐站点展开（§2-2(c)）证明它**不写 `_inputDraft`、不写 `_searchedQuery = trim(text)`、不写 `_userSubmittedSearch = true`、不写 `_searchTask`**；唯一由文本驱动的是 `_queryIsEmpty = text.trimmed.isEmpty`，其余 6 个字段一律是「清空/取消」。正确语义 = **「草稿文本变化 ⇒ 作废上一次检索痕迹」**（`resetSearchForNewText`），与 `0x1002b5c40`（`applyQuery`：写查询串/置提交标记/起新 Task）严格分工。
2. **补证34 §四-2（未证实 2）已闭合**：二参闭包 `0x1002c6574` **不是** SwiftUI 的 `Binding.set` / `TextField.onEditingChanged`，而是本 App 自家视图 `BookSearchDraftField` 的 `onEdit: (String) -> Void` 字段（desc `0x1009da460`，字段 3）。补证34 列的候选里 `Binding(get:set:)` 的 setter 另有其人 —— 是 **`0x1002c6514`**（`1002b4dd4/4de0 adrp+add #0x4b8 / #0x514` 把 `x0=0x1002c64b8`（get）、`x2=0x1002c6514`（set）交给 `1002b4df8 bl 0x100974204`），set 闭包体内走 `1002c6560 bl 0x1002ad9f8`（写 `_inputDraft` 的文本属性），与 `0x1002c6574` 是两枚不同闭包。
3. **补证34 §四-3（未证实 3）已闭合（含 1 条强推断）**：见 §2-3 的寄存器表 —— `x1=initial:false`、`x2/x3 = action 闭包对`、`x6 = opaque conformance`，`self` 走 x8 结果缓冲（强推断）。
4. **补证34 §四-4（未证实 4）已闭合**：`0x1002b58bc` 的 13 个 State 站点全部定字段（§2-2(c)），共 7 字段：idx 11/15/17/16/12/19/20。
5. **`_queryIsEmpty`(idx 11) 的语义**：由补证34 未提及 → 本轮定为「`inputDraft.text.trimmed.isEmpty` 的镜像」（写点仅 `0x1002b59f0`，读点仅 `0x1002b59c4`；`0x1002b5c40` 不碰它）。
6. **补证34 §2-1(e) 字段表未提 idx 6/7 的 token**：本轮补 `onSelectResult = y…c`、`onEditResult = y…Kc`（后者 token 带 `K`，推测 = `throws`）。

## 四、未证实

1. **`BookSearchDraftField` 字段的内存偏移未逐字段闭合**（不影响归属结论）：本轮只证明「17 B 的 `focus` Optional（tag 在 +0x10）之后紧跟 16 B 闭包（偏移 0x18 = 24）」这一排列（`1002b5020 sturb w9,[x29,#-0x100]` / `1002b5024 stp x8,x20,[x29,#-0xf8]`）。要逐个字段定偏移，需要该 struct 的运行时 FOV，但镜像里**没有该类型的元数据访问器**（`r388c_adrp2.py 1009da460` = 0 命中；`r371_who.py 1009da460` 只有 1 个 rebase 槽 `0x100b2b768`；`r388c_adrp3.py 100b2b768` = 0 命中）—— 类型元数据只经 mangled 记录里的 `<DIRECT 0x1009da460>` 由 `swift_getTypeByMangledNameInContext` 惰性实例化，静态拿不到 FOV。判据：在 `0x1002ace64`（`BookSearchDraftField.body`）里找 `ldrsw [md,#off]` 的读点，按 (off−0x10)/4 反推各字段 idx（该 body 已定位，本轮预算不足未跑）。
2. **`onEdit` 在 `BookSearchDraftField.body` 内的确切调起点**：`0x1002ace64` 里有两处间接调用 —— `1002ad170 blr x8`（`1002ad160 ldur x8,[x8,#-0x100]` → `1002ad164 ldr x8,[x8,#0x8]`，x8 来自 `[x29,#-0x108]` 所存对象/表的 **+0x8 槽**，形似**协议见证调用**；实参 `x0=x25`、`x1=x21`）与 `1002ad188 blr x8`（`1002ad174 ldr x8,[x22,#0x10]`，从**厚闭包对象 `x22` 的 +0x10 取 fn 槽**，形似**闭包调用**；实参 `x0=x20`、`x1=x27`、`x2=x23`，且 `1002ad154 mov x20,x25` 已把 context 放进 x20）。按传参形态，**`0x1002ad188` 更像 `onEdit(string)`**（`0x1002ad174 ldr x8,[x22,#0x10]` = 取闭包 fn），但 `x22` 的赋值点在更早处（`0x1002acf40` 之前）未追，故**未坐实**。判据：读 `0x1002ad174` 之前 x22 的定值点（`r391b_slot.py`/`r396b_seq.py 1002ace64 1002ad180`）。
3. **第 3 条中的「self 走 x8 结果缓冲」仍是强推断**：SwiftUI 的 `View.onChange` ABI 没有可读声明（swiftinterface 404），本镜像只有 stub 名。旁证只有「x0..x7 无空位 + x8 在入口即被保存并原样取回 + 其他协议扩展调用同样不显式传 receiver」。判据：找 `View` 协议的 witness table 里 `onChange` 的实现体（在 SwiftUI.framework，本镜像不含）或 SwiftUI 的 `.swiftinterface`。
4. **State 元数据记录 `0x10097db80`（idx 16 `_editMessage` 用）已完成展开**（原列为未证实，本轮已闭合）：`r388c_mn.py 10097db80` = `<GOT 0x100b1c068 _$s7SwiftUI5StateVMn>ySSSgG` ⇒ `State<String?>`，与 24 B 栈副本一致。
5. **`onEditResult : (TextEditResult) throws -> Void` 的 `throws`**，依据仅 mangled token 里的 `K`（未做 token 表核对）。

## 五、脚本清单（本轮新增，前缀 `r396b_`，均在 `/tmp/txtr/`）

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| **`r396b_seq.py <lo> <hi> [--only-bl]`**（新增） | 线性 dump 某区间并把每条 `bl/b/b.cond` 的目标就地解析为 `r368_stubmap.json` 的导入符号名（或 `LOCAL fn <fstart>`），用于「顺着指令流看某个值交给谁」 | `1002b4df8 bl 0x100974204 ; STUB _$s7SwiftUI7BindingV3get3setACyxGxyc_yxctcfC`；`1002b5014 add x8,x8,#0x574`；`1002ad0fc bl 0x1009743cc ; STUB …TextFieldV…_4text16onEditingChanged0F6Commit…` |
| `r396b_seq_f4660.txt`（产物） | fn `0x1002b4660` 全量带符号标注 dump（1175 指令） | 用于 §2-1(b)(e) |
| `r396b_tbl_da400.txt`（产物） | `r377_tbl.py 1009da400` 输出（25 字段全表） | §2-4 |
| `r396b_dump_b58bc.txt`（产物） | `0x1002b58bc..0x1002b5c40` 反汇编（225 行） | §2-2 |

**复用（本轮用到）**：`r326_dump.py`（区间 dump）、`r377_tbl.py`（描述符字段表）、`r380b_states.py`（State 访问器站点）、`r369_blprof.py`（bl 目标语义）、`r388c_adrp2.py` / `r388c_adrp3.py` / `r371_who.py`（地址物化点）、`r388c_mn.py`（mangled 记录解码）、`r391b_slot.py`（x29 槽位读写点）、`r368_stubmap.json`（stub 符号名）、`r176_fstarts.json`（函数边界）。

**本轮复现命令**：

```sh
cd /tmp/txtr
python3 r388c_adrp2.py 1002c6574                 # 唯一物化点 0x1002b5014（fn 0x1002b4660）
python3 r371_who.py   1002c6574
python3 r396b_seq.py  1002b4e90 1002b5100        # 闭包 context 分配 + {fn,ctx} 落栈 + focus 落位
python3 r377_tbl.py   1009da460                  # BookSearchDraftField 4 字段（onEdit = ySSc）
python3 r377_tbl.py   1009da400                  # BookTextSearchView 25 字段全表
python3 r388c_mn.py   100987db8 100987d90 100987ee0 10097df90   # 视图链基类型 <DIRECT 0x1009da460>
python3 r396b_seq.py  1002b4660 1002b58bc --only-bl             # 宿主 fn 52 个 bl 目标（无消费该闭包的 API）
python3 r326_dump.py  1002c6540 1002c6600        # 闭包体 0x1002c6574 / Binding set 0x1002c6514
python3 r369_blprof.py 1002ace64 1002ad40c       # BookSearchDraftField.body（TextField/_ConditionalContent）
python3 r326_dump.py  1002ad100 1002ad1a0        # body 内两处 blr（onEdit 候选）
python3 r326_dump.py  1002b58bc 1002b5c40 > r396b_dump_b58bc.txt
python3 r380b_states.py r396b_dump_b58bc.txt --n 5
python3 r326_dump.py  1002ae7c0 1002ae890        # onChange 实参装配（x0..x8）
python3 r391b_slot.py 1002ada84 -0xe0 -0xd8 -0xc0 -0xb8
```
