# EPUB 完整实现 · 补证 16 —— EPUB → ReaderProgressWriter 抵达链

> 样本：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，image base = 0x100000000；VA = 0x100000000 + fileoff）。
> 反汇编：`/tmp/txtr/full.asm`（2,477,276 行，格式 `100422cf8:<TAB>mnemonic<TAB>operands`，地址无 0x 前缀）。
> 函数边界：`/tmp/txtr/rabin_syms.txt` 的 `func.*`（30,460 个 LC_FUNCTION_STARTS 条目）。
> 导入名：`/tmp/txtr/stubmap.json`（本轮核对 `0x1009768d4=memcpy`、`0x100976964=objc_msgSend`、`0x100977030=swift_release`、`0x100977048=swift_retain`、`0x100976cf4=swift_beginAccess`、`0x100976e08=swift_endAccess`）。
> 本轮所有扫描均为 python 读 `full.asm`（未用 r2 批量命令）。

## 0. 结论先行

1. **Coordinator 的 `onCommitPreparedPage` closure 对不是 Coordinator 自己造的**：构造函数 `0x1004229a0` 用 `memcpy(x19+slot(0x100b7f730), x20, 0x3b8)`（`0x100422cfc`）把**入参 x20 指向的整份 PageCurlReaderView 值**拷进 `Coordinator+8`；`+0x3b0/+0x3b8` 就是这份拷贝的末 16 字节（字段 index 25）。**新的闭合点**：该函数的**唯一**调用者是 `0x10042a4bc`（函数 `0x10042a474`），而 `0x10042a474` 是一个「**从 closure context 里把 PageCurlReaderView 整块 memcpy 出来再往下传**」的 thunk。
2. **`0x10042a474` 的引用全集只有一条**：`__TEXT,__const` 的**相对指针表**条目 `0x10098f898`（4 字节相对偏移 `0xffa9abdc`，`0x10098f898 - 0x565424 = 0x10042a474`）。全文件 4 字节对齐的相对偏移扫描**唯一命中**该处；8 字节对齐的「绝对/chained 指针」扫描 **0 命中**；`bl`/`b` 直指 **0 命中**；`adrp 0x10042a000 + add #0x474` **0 命中**。→ 该 thunk **只能**通过 Swift 相对 witness/相对函数指针表被调用。
3. 该相对表是 `PageCurlReaderView`（元数据 `0x1009dc408`，补证 15 已录）的一个**协议一致性（conformance）记录**的一部分：表前 `0x10098f854` 的相对偏移 `0x4cbb4` 正好解析到 `0x1009dc408`；且 `__swift5_proto` 的 `0x100ac3cd0` 有一条相对指针指向该块首 `0x10098f850`。四连同族 thunk `0x10042a38c / 0x10042a3d4 / 0x10042a424 / 0x10042a474` 依次对应四个协议要求（详下）。**但表项就是 thunk 自身，不是 onCommitPreparedPage 的闭包体**——闭包体仍未定位。
4. **EPUB 两段代码（0x1000b0000–0x10010ffff、0x100400000–0x100460000）对 Writer 的直连为 0**：本轮对 28,406 条 `bl` 全量分类，命中 Writer 四个高阶层入口（`0x1001a5d4c/0x1001a66d4/0x1001a696c/0x100150fbc`）**0 条**、命中 Writer 工作入口（`0x1001b5118/0x1001b57e4/0x1001b5b60/0x1001b5990/0x1001b6518/0x1001b6570/0x1001b98b0/0x1001b99fc`）**0 条**、命中「已知会调 Writer 的 10 个函数」**0 条**。→ **第二条 EPUB 进度提交路径在 direct-call 层不存在**（否定证明边界见第 5 节）。
5. 「EPUB → Writer」的边只可能落在 Swift 闭包 `blr` / SwiftUI witness 间接层。本轮把这条边**收敛到 1 个具体 thunk（`0x10042a474`）+ 1 张具体相对表（`0x10098f850` 起）**，但**仍未静态绑定到 Writer 写入口**，故第 1 条任务（闭包体 → Writer）仍为**未证实**。

---

## 一、起点复核：`0x1004264b8 blr x21`（承接补证 15，不重复展开）

```asm
100426494:  ldr  x8, [x22, #0x730]     ; adrp 0x100b7f000 → 槽 0x100b7f730（Coordinator 内嵌 PageCurlReaderView 的偏移）
100426498:  add  x8, x19, x8           ; x8 = Coordinator + 8
10042649c:  ldr  x21, [x8, #0x3a8]     ; Coordinator+0x3b0 = 拷贝块 +0x3a8 = onCommitPreparedPage.invoke
1004264a0:  cbz  x21, 0x1004264cc
1004264a4:  ldr  x20, [x8, #0x3b0]     ; Coordinator+0x3b8 = closure.context
1004264a8:  mov  x0, x20
1004264ac:  bl   swift_retain
1004264b0:  mov  x0, x28
1004264b4:  mov  x1, x27
1004264b8:  blr  x21
```

本轮要回答的是：`x21`（invoke）与 `x20`（context）这对值**是谁写进 PageCurlReaderView 的第 26 个字段**的。

---

## 二、闭合点 1：Coordinator 构造链（本轮新证）

### 2.1 构造函数 `0x1004229a0`：整块 memcpy 0x3b8 字节

```asm
100422c2c:  adrp x8, 0x100b7f000
100422c30:  ldr  x8, [x8, #0x840]      ; 字段偏移槽
100422c34:  add  x8, x19, x8
100422c38:  stp  xzr, xzr, [x8]
...
100422ce8:  adrp x8, 0x100b7f000
100422cec:  ldr  x8, [x8, #0x730]      ; 槽 0x100b7f730 = 0x8（Coordinator 内嵌块的起始偏移）
100422cf0:  add  x0, x19, x8           ; dst = Coordinator + 8
100422cf4:  mov  x1, x20               ; src = 入参 x20（PageCurlReaderView 值指针）
100422cf8:  mov  w2, #0x3b8            ; =952
100422cfc:  bl   memcpy                ; 0x1009768d4
```

紧接着的两条 store 就是补证 15 记录的 `displayedPageID` 初始化（`0x100422d24`）等。**结论（事实）**：`Coordinator+0x3b0/+0x3b8`（= 块内 `+0x3a8/+0x3b0`）的值 100% 来自入参 `x20` 指向的那份 PageCurlReaderView，构造函数自己不产生任何闭包指针（本函数内无 `adrp` 计算 __TEXT 函数地址的序列，也没有 `blr` 写回该区）。

### 2.2 唯一调用者 `0x10042a4bc`（函数 `0x10042a474`）—— 一个「从 closure context 取 PageCurlReaderView」的 thunk

```asm
10042a474:  stp  x28, x27, [sp, #-0x30]!
10042a478:  stp  x20, x19, [sp, #0x10]
10042a47c:  stp  x29, x30, [sp, #0x20]
10042a480:  add  x29, sp, #0x20
10042a484:  sub  sp, sp, #0x770
10042a488:  mov  x1, x20               ; ★ x20 = 这个 thunk 的 closure context（PageCurlReaderView 值）
10042a48c:  mov  x19, x8               ; x8 = Swift 大返回值缓冲（indirect return）
10042a490:  add  x0, sp, #0x3b8        ; 本地临时 0x3b8 字节
10042a494:  mov  w2, #0x3b8
10042a498:  bl   memcpy                ; 临时 ← context 里的 PageCurlReaderView
10042a49c:  mov  x0, #0x0
10042a4a0:  bl   0x10042a134           ; （元数据/类型取值）
10042a4a4:  bl   0x10097691c           ; objc_/swift_ 分配类 stub（见下）
10042a4a8:  mov  x20, x0
10042a4ac:  add  x0, sp, #0x3b8
10042a4b0:  mov  x1, sp
10042a4b4:  bl   0x10042d80c           ; (dst=sp, src=sp+0x3b8) → 内部 0x10042c248，按位拷贝+retain 闭包
10042a4b8:  add  x0, sp, #0x3b8
10042a4bc:  bl   0x1004229a0           ; ★ Coordinator 构造（x0 = 被拷过一遍的 PageCurlReaderView）
10042a4c0:  str  x0, [x19]
10042a4c4:  add  sp, sp, #0x770
10042a4c8:  ldp  x29, x30, [sp, #0x20]
...
10042a4d4:  ret
```

（`0x10097691c` 在 stubmap 中为 Swift 运行时 stub；`0x10042d80c` 本体是 `mov x19,x1; mov x1,x0; ... bl 0x10042c248` 的 2 行搬运器。）

**结论（事实）**：`x21`（onCommitPreparedPage.invoke）与 `x20` 指针的最终来源是 **thunk `0x10042a474` 的 closure context**（一个 0x3b8 字节的 PageCurlReaderView 值）。**没有第三条路**：`bl 0x1004229a0` 全文件只有 `0x10042a4bc` 一处（`rg '\tbl\t0x100422'` 的 25 条命中里唯一落点）。

### 2.3 同族四 thunk：一个「协议要求 → thunk」的组

| thunk | 体（首条 callee） | 说明（推断依据：形参搬运方式一致，均为 `memcpy(栈, x20, 0x3b8)` 后转调） |
|---|---|---|
| `0x10042a38c` | `bl 0x10041c4a4` | 取 1 参 + context，转调 PageCurl 视图创建类函数 |
| `0x10042a3d4` | `bl 0x10041df34` | 取 2 参（x0=self，x1=arg）+ context，转调更新类函数 |
| `0x10042a424` | `bl 0x100420810`，随后 `objc_msgSend([x19+0x6c0], …)` | 取 1 参 + 读 x1 指向对象，含 ObjC 消息发送 → 拆卸/清理类 |
| `0x10042a474` | `bl 0x1004229a0` | 无显式实参 + context → 造 Coordinator（makeCoordinator 位） |

中文解释：这四条的形态完全一致（都是「把 context 里 0x3b8 字节的 PageCurlReaderView 拷到栈上，再调真正的实现」），说明它们是 **PageCurlReaderView 与某个 SwiftUI 协议一致性（conformance）的四个 witness 条目**，而不是 onCommitPreparedPage 的闭包体。

---

## 三、闭合点 2：`0x10042a474` 的引用全集（唯一一条，在 `__TEXT,__const` 相对指针表）

### 3.1 四种寻址方式的穷举结果

| 寻址方式 | 扫描范围 | 命中 |
|---|---|---|
| `bl/b 0x10042a474`（正则 `^addr:\s+(bl|b)\t0x10042a474`） | 全 `full.asm` | **0** |
| `adrp <页> + add #0x474`（页必须为 0x10042a000） | 全文件 7 条 `adrp xN,0x10042a000` 全部 `add #0x318` | **0** |
| 绝对 8 字节指针（含 chained fixup：低 51 位/低 36 位掩码） | 整文件每 8 字节 | **0** |
| **Swift 相对偏移（4 字节 int32，`p + val == target`）** | 0x4000 … 0xbae9e0，4 字节对齐 | **1 条：`0x10098f898`** |

命中处原始字节（`__TEXT,__const`）：

```text
0x10098f898: dc ab a9 ff  95 2a 1a 00
```

`0xffa9abdc` 作为有符号 32 位 = `-0x565424`；`0x10098f898 - 0x565424 = 0x10042a474` ✔。高 4 字节 `0x001a2a95` 在整张表里重复出现（用于标记符），不是地址。

### 3.2 这张表的上下文（判定它属于 PageCurlReaderView 的一致性记录）

```text
0x10098f84c  0x002314f4 -> 0x100bc0d40
0x10098f850  0x001a2aa1 -> 0x100b322f1
0x10098f854  0x0004cbb4 -> 0x1009dc408   ★ = PageCurlReaderView 元数据（补证 15 已录）
0x10098f858  0x00000000
0x10098f85c  0x00030000 -> 0x1009bf85c
0x10098f860  0x0000000a
0x10098f864  0x001a2a95 | 0x10098f868 0x000fb749 -> 0x100a8afb1
0x10098f86c  0x001a2a95 | 0x10098f870 0x000fb5ed -> 0x100a8ae5d
0x10098f874  0x001a2a95 | 0x10098f878 0x000fb60f -> 0x100a8ae87
0x10098f87c  0x001a2a95 | 0x10098f880 0xffa9ab0c -> 0x10042a38c   ← thunk 1
0x10098f884  0x001a2a95 | 0x10098f888 0xffa9ab4c -> 0x10042a3d4   ← thunk 2
0x10098f88c  0x001a2a95 | 0x10098f890 0xffa9ab94 -> 0x10042a424   ← thunk 3
0x10098f894  0x001a2a95 | 0x10098f898 0xffa9abdc -> 0x10042a474   ← thunk 4（makeCoordinator 位）
0x10098f89c  0x001a2a95 | 0x10098f8a0 0xff80e6c0 -> 0x10019df60
0x10098f8a4  0x001a2a95 | 0x10098f8a8 0xff7479b4 -> 0x1000d725c
0x10098f8ac  0x001a2a95 | 0x10098f8b0 0xff7479b0 -> 0x1000d7260
```

反向引用（对 0x10098f840–0x10098f8c0 区间做全文件 4 字节相对扫描）只有 5 条，其中唯一的「外部」引用是：

```text
0x100ac3cd0  0xffecbb80 -> 0x10098f850        （位于 __swift5_proto：0x100ac33d8..0x100ac5118）
```

同一条记录（`0x100ac3cd0`）的 4 个 4 字节字段：`0xffecbb80→0x10098f850`、`0xffecbcc0→0x10098f994`、`0xffecbe9c→0x10098fb74`、`0xffecbec4→0x10098fba0`。

**结论（事实）**：
- `0x10042a474` 只被一张 Swift 相对指针表引用，这张表与 `PageCurlReaderView` 的元数据（`0x1009dc408`）绑定，并被 `__swift5_proto` 里的一条 conformance 记录指到。
- 因此，**「谁构造了 PageCurlReaderView 的 onCommitPreparedPage 闭包」这件事，无法从代码的 `bl`/`adrp` 引用面上直接读到**——它的 invoke 值是运行期由 SwiftUI 视图树构造闭包时写入的（第 4 节给出唯一还差的一步）。

**推断（标注推断依据）**：这四条 thunk 分别对应 `UIViewRepresentable` 家族协议里「创建 / 更新 / 拆卸 / makeCoordinator」四个要求——依据：四个 thunk 的转调目标 `0x10041c4a4`（1 参+context）、`0x10041df34`（2 参+context）、`0x100420810`+`objc_msgSend`（带消息发送）、`0x1004229a0`（Coordinator 构造）在形参个数、是否发 ObjC 消息、返回对象三类特征上分别吻合；且唯一引用它的记录挂在 PageCurlReaderView 的 conformance 上。**未严格证明**：协议名（未读到协议描述符里的 mangled name），故标为推断。

---

## 四、EPUB → Writer：第二条提交路径的否定证明（本轮全量扫描）

### 4.1 `bl` 全量分类（EPUB 两段代码）

范围：`0x1000b0000–0x10010ffff`（EPUB 页控制器段）与 `0x100400000–0x100460000`（PageCurl 段）。
方法：正则 `^([0-9a-f]{9}):\s+(bl|b)\t0x([0-9a-f]+)` 逐行解析 `full.asm`，按调用点地址落在上述两段内筛选。

```text
EPUB 两段内 bl/b 总数：28406
→ 命中 Writer 四高阶层入口 0x1001a5d4c / 0x1001a66d4 / 0x1001a696c / 0x100150fbc ： 0
→ 命中 Writer 工作入口     0x1001b5118 / 0x1001b57e4 / 0x1001b5b60 / 0x1001b5990 /
                          0x1001b6518 / 0x1001b6570 / 0x1001b98b0 / 0x1001b99fc ： 0
→ 命中「已知会调 Writer 的 10 个函数」0x10013e794 / 0x10013ed5c / 0x10013f044 /
   0x10013fc10 / 0x100155c20 / 0x100158d7c / 0x10015b42c / 0x10014784c /
   0x10014bb34 / 0x100175e94 ： 0
```

（后一组 10 个函数的地址由 补证 15 的 Writer 调用点逐条反查函数边界得到：`0x10013ecb0→0x10013e794`、`0x10013ef94→0x10013ed5c`、`0x10013f91c→0x10013f044`、`0x10013ff6c→0x10013fc10`、`0x100155cdc→0x100155c20`、`0x10015934c→0x100158d7c`、`0x10015bcd0→0x10015b42c`、`0x1001a6aec→0x1001a696c`（Writer 自身）、`0x100147940→0x10014784c`、`0x10014c5c0→0x10014bb34`、`0x100151c18→0x100150fbc`（Writer 自身）、`0x100175eec→0x100175e94`。函数边界取自 `rabin_syms.txt` 的 `func.*` 列表，非「最近 ret」估算。）

### 4.2 只有两条「出 EPUB 到公共层」的边，且都不是 Writer

把 EPUB 两段的 `bl` 目标按 0x10000 分桶后，只有两条落在阅读器公共层的 0x10013/0x10015 区：

```text
0x100433d20  bl 0x100136d94     ; 0x100136d94: x1=x0; x2=0x100b23f08 → bl 0x100126a90 → 返回 x19
0x1004398c8  bl 0x10015eaec     ; 0x10015eaec 首条即 bl 0x1000260c8（swift_getWitnessTable）
```

两个被调函数都**不是进度函数**：

- `0x100136d94`（大小 0x34，`func.*` 边界）：`mov x19,x1 / mov x1,x0 / adrp+add x2=0x100b23f08 / mov x0,x19 / bl 0x100126a90 / mov x0,x19 / ret` —— 形如「按 witness table 取值」的转换器（`0x100126a90` 是泛型取值/派发助手），不碰 Writer；
- `0x10015eaec`：入口 `adrp x0,0x100b71000+0xbe8` 后直接 `bl 0x1000260c8`（swift_getWitnessTable），是协议见证取表函数。

两者都**不含** `adrp/ldr` 对 Writer 单例 `0x100bd8cf8` 的引用（补证 15 已证：全二进制对 `0x100bd8cf8` 的引用只有 6 条，地址为 `0x100151f60 / 0x1001a5f14 / 0x1001a6790 / 0x1001a6aa8 / 0x1001b6570 / 0x1001b99fc`，无一在 EPUB / PageCurl 两段）。

### 4.3 结论（事实）：EPUB 侧没有第二条 direct 提交路径

- EPUB 页控制器段、PageCurl 段对 Writer 的四个高阶层入口、八个工作入口、以及「会调 Writer 的 10 个函数」的 `bl` 数**均为 0**；
- EPUB 两段对 Writer 单例槽 `0x100bd8cf8` 的引用为 **0**（补证 15）；
- 唯一两个「可能通向公共层」的 `bl`（`0x100136d94`、`0x10015eaec`）经反汇编确认是 witness-table 取值器，不是进度写入；
- PageCurl 提交函数 `0x100425ee4` 自身在 `0x1004264b8` 之后无任何 Writer 调用（补证 15）。

因此：**EPUB 的进度提交（若存在）只能经由 `onCommitPreparedPage` 闭包体这条 Swift 闭包间接边**，即第 2 节定位的 `0x10042a474` thunk → Coordinator `+0x3b0/+0x3b8` → `0x1004264b8 blr x21`。**第二条路径否证完毕。**

### 4.4 附带观察（事实，供后续轮次参考）

Writer 侧那 10 个「会调 Writer 的函数」里有几个小体量函数（`0x100175e94` 0x6c、`0x10014784c` 0x13c、`0x100155c20` 0x1e8、`0x10013ed5c` 0x2e8）呈现 SwiftUI 动态属性取值的形态：

- 均有 `bl 0x100164fb0`（同一处 stub 被反复调用：取属性元数据）、`bl 0x1000260c8`（`swift_getWitnessTable`，参数为 `0x100b71000+0xbe8`、`0x100b72000+0x90`、`0x100b71000+0xfe8` 等页内槽）、`bl 0x1009740e4`（动态转换类 stub）三件套；
- `0x10014784c` 还带 `bl 0x10043a764`（在 0x10043xxxx 内，PageCurl 段之外的一个函数）后才 `bl 0x1001a5d4c`（Writer 入口）。

推断（标注依据）：Writer 的调用者属于 **SwiftUI 视图/属性包装层（@Environment / @State 取值后写进度）**，不是 EPUB 页控制器。这一点与「EPUB 两段直连 Writer 为 0」互相印证，但**不构成**「EPUB 进度只能走闭包」之外的额外结论。

---

## 五、仍未证实的一步（本轮的最后一道缝）

**要闭的边**：`PageCurlReaderView.onCommitPreparedPage` 的 **invoke 函数体**（`x21` 的真实值）→ 是否最终落到 `ReaderProgressWriter`。

**为什么还差**：
- `x21` 的值只在运行时由「构造 PageCurlReaderView 值」的那段 SwiftUI 视图代码写入（第 26 字段，偏移 0x3a8/0x3b0）；
- 本轮已把「构造 Coordinator 时读这块内存」的路径完全确定（`0x10042a474` → `0x1004229a0` → memcpy 0x3b8 → `Coordinator+0x3b0/+0x3b8`），但**「构造 PageCurlReaderView 值时写这 16 字节」的代码点仍未定位**；
- 直接寻址的所有入口（`bl`、`adrp+add`、绝对指针、chained 指针）对 `0x10042a474` 都 0 命中，说明这条链走在 Swift 相对指针表 / witness 表上（第 3 节）。

**下一轮唯一值得做的动作（建议）**：
1. 在 `__swift5_capture`（`0x100abca00..0x100ac33d8`，27KB）里按「capture descriptor」逐条解码，找 **捕获类型为 PageCurlReaderView（元数据 0x1009dc408）的闭包描述符**；其 `instantiationFunction` 字段就是「造这个闭包上下文的 thunk」，其 `invoke` 就是 `x21`。
2. 或者：解码 `0x100ac3cd0` 那条 conformance 记录指向的 protocol descriptor（4 个相对字段已读出：`0x10098f850 / 0x10098f994 / 0x10098fb74 / 0x10098fba0`），拿到协议名，再回到 SwiftUI 视图树的 `body`（用类型元数据反查 `body` 的函数）。
3. 或者：反向查 `ReaderProgressWriter` 六个入口里那三个「无 direct caller」的（`0x1001b6570` 等）看是否有 closure 型调用者（本轮已确认 `0x1001b6570` 无 `bl`，疑似 vtable/闭包间接）。

---

## 本轮闭合

1. **Coordinator 的 closure 对来源闭合到 thunk `0x10042a474`**：`0x1004229a0`（Coordinator init）的唯一调用点是 `0x10042a4bc`；`0x100422cfc bl memcpy` 用 `mov w2,#0x3b8` 把入参 `x20` 的整份 PageCurlReaderView 拷到 `Coordinator+8`，故 `+0x3b0/+0x3b8` = 该拷贝的 `+0x3a8/+0x3b0` = 字段 index 25。指令原文与地址见第 2 节。
2. **thunk `0x10042a474` 的结构闭合**：`memcpy(sp+0x3b8, x20, 0x3b8)` → `bl 0x10042d80c`（→`0x10042c248`）→ `bl 0x1004229a0`；即「从 closure context 里取 PageCurlReaderView → 造 Coordinator」。`x20` 在 thunk 入口即 context。
3. **`0x10042a474` 的引用全集**：全文件 4 字节相对偏移扫描唯一命中 `0x10098f898`（`0xffa9abdc → 0x10042a474`）；`bl/b` 0 命中；`adrp 0x10042a000`（7 条）均 `add #0x318`；绝对/chained 指针 0 命中。
4. **该表与 PageCurlReaderView 绑定**：表内 `0x10098f854` 相对偏移 `0x4cbb4` → `0x1009dc408`（PageCurlReaderView 元数据）；表被 `__swift5_proto` 的 `0x1003cd0`…（准确为 `0x100ac3cd0`）→ `0x10098f850` 引用。同表四连同族 thunk：`0x10098f880/888/890/898 → 0x10042a38c/3d4/424/474`。
5. **EPUB 第二条提交路径否证（全量）**：EPUB 两段 28,406 条 `bl/b` 中，命中 Writer 4 个高阶入口 0 条、8 个工作入口 0 条、10 个 Writer-caller 函数 0 条；唯一两条通向 0x10013/0x10015 区的边（`0x100433d20 → 0x100136d94`、`0x1004398c8 → 0x10015eaec`）经反汇编确认是 witness-table 取值器，不碰 Writer 单例 `0x100bd8cf8`。
6. **Writer 调用者性质补充**：`0x100175e94 / 0x10014784c / 0x100155c20 / 0x10013ed5c` 等呈 SwiftUI 动态属性取值三件套（`0x100164fb0`、`swift_getWitnessTable` `0x1000260c8`、`0x1009740e4`），非 EPUB 页控制器代码。

## 本轮未证实及已查范围

1. **`x21` = onCommitPreparedPage 的 invoke 实现函数地址**：未证实。
   - 已查：`0x10042a474` 的 `bl/b`、`adrp+add`、绝对/chained 指针、Swift 相对指针（唯一命中 `0x10098f898`）；`0x1004229a0` 的调用者全集（仅 `0x10042a4bc`）；`0x10042a474` 四连同族 thunk 的体；表与 PageCurlReaderView 元数据的绑定；表被 `__swift5_proto` 的 `0x100ac3cd0` 引用。
   - 未查：`__swift5_capture`（0x100abca00..0x100ac33d8）逐条解码；capture descriptor 的 instantiate 函数；SwiftUI `body` 里构造 PageCurlReaderView 的代码点；协议描述符里的协议名（`0x10098f850/0x10098f994/0x10098fb74/0x10098fba0` 未解码成名字）。
2. **onCommitPreparedPage 闭包体 → ReaderProgressWriter 边**：未证实。
   - 已查：EPUB/PageCurl 两段对 Writer 全部入口、工作入口、Writer-caller 函数的 `bl` 为 0（28,406 条分类）；对 Writer 单例槽 `0x100bd8cf8` 的引用全集为 6 条，不在 EPUB/PageCurl 段（补证 15）；`0x100425ee4` 提交函数在 `0x1004264b8` 之后无 Writer 调用（补证 15）。
   - 未查：`blr` 间接调用（闭包/witness）；SwiftUI 视图 `body` 与 `Coordinator` 之间的状态回调边。
3. **四个 thunk 与 `UIViewRepresentable` 家族四个要求的对应关系**：**推断，未完全证实**（协议名未读出）。推断依据：形参形态（1 参/2 参/带 ObjC 消息/构造 Coordinator）、以及 `0x10098f854` 指向 PageCurlReaderView 元数据。
4. **重开第二路径的其它候选**：EPUB 侧的「离开页/退后台/退出阅读」钩子，本轮未逐一枚举 SwiftUI 生命周期回调（`onDisappear`、`scenePhase` 等）；但即使存在，也都必须走间接调用（direct 已否证），因此不改变结论。
