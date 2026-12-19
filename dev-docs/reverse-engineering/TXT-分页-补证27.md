# TXT 分页 补证 27：303 遗留 U-303-1..7 逐条攻坚

（草稿已落盘，以下各节随结论即时补写）

## 〇、进度看板

- 状态：定稿（第 314 轮 60m 预算用尽，收尾被截；§六/七/八 由窗口按正文实测补写，未新增结论）
- 本轮脚本前缀 `r314_`，均在 `/tmp/txtr/`

## 一、U-303-1 闭合：`pattern +0x00` = 该 keypath 的「共享实例缓存槽（keypath_once）」——落在 `__DATA,__bss`，静态全零，不是字符串

### 1-1 结论

`swift_getKeyPath(pattern)` 的第一个字段 `+0x00`（int32，相对本字段地址的 rel32）**指向一个 8 字节的零初始化全局变量**，Swift IRGen 里就叫 **`keypath_once`**（`PrivateLinkage` 的 `llvm::GlobalVariable`，类型 `swift_once_t`，初值 0，对齐 = 指针对齐）。它的语义是**「该 pattern 的共享实例缓存槽」**：

- `swift_getKeyPathImpl` 用 `atomicload_acquire_Word` 读它；
- 读到非 0 → 直接把那个指针当成已实例化的 `AnyKeyPath` 返回（retain 后返回），**不再重建**；
- 读到 0 → 按 pattern 实例化一个，再用 `cmpxchg_release_monotonic_Word(槽, 0, 实例指针)` 抢写；抢赢则它是唯一共享实例，抢输则丢弃自己的、用别人的。
- 也就是说：**同一个 `swift_getKeyPath(pattern)` 站点恒返回同一个 KeyPath 对象**，这个槽就是那条「单例化」通路。

⇒ 它**不是** keypath 的 root/leaf 类型载体，**不是**字符串，**不是** conformance 符号表。补证 26 §1-4 记的「`+0x00` 落在一段 conformance 符号文本区、静态有内容（`tyAAMc\0_$s9SwiftData6SchemaC9Att…`）」**是错读**（见 §六 更正 1）。

### 1-2 Swift ABI 权威依据（两段原文）

**（a）布局与运行时用法**：`swiftlang/swift` `main` 分支 `stdlib/public/core/KeyPath.swift`，`@_cdecl("swift_getKeyPathImpl") _swift_getKeyPath(pattern:arguments:)`（本机已下载为 `/tmp/txtr/r314_KeyPath.swift`）：

```swift
  // - The pattern begins with a field that's either zero, for a pattern that
  //   depends on instantiation arguments, or that's a relative reference to
  //   a global mutable pointer variable, which can be initialized to a single
  //   shared instantiation of this pattern.
  let oncePtrPtr = unsafe pattern
  let patternPtr = unsafe pattern.advanced(by: 4)
  let bufferHeader = unsafe patternPtr.load(fromByteOffset: keyPathPatternHeaderSize,
                                     as: KeyPathBuffer.Header.self)
  // If the first word is nonzero, it relative-references a cache variable
  // we can use to reference a single shared instantiation of this key path.
  let oncePtrOffset = unsafe oncePtrPtr.load(as: Int32.self)
  if oncePtrOffset != 0 {
    let theOncePtr = unsafe _resolveRelativeAddress(oncePtrPtr, oncePtrOffset)
    ... let existingInstance = UnsafeRawPointer(
      bitPattern: UInt(Builtin.atomicload_acquire_Word(theOncePtr._rawValue)))
    if let existingInstance = ... { return unsafe existingInstance }   // 复用
  } ...
  // If we can cache this instance as a shared instance, do so.
  if let oncePtr = unsafe oncePtr {
    let (oldValue, won) = unsafe Builtin.cmpxchg_release_monotonic_Word(
        oncePtr._rawValue, 0._builtinWordValue, UInt(bitPattern: instancePtr...))
```

同时 `internal var keyPathPatternHeaderSize: Int { return 16 }` ⇒ buffer header 在 `pattern+4+0x10 = pattern+0x14`，与实测 `+0x14 u32 = 0x80000010` 完全对齐。

**（b）编译器发射**：`lib/IRGen/GenKeyPath.cpp` `IRGenModule::getAddrOfKeyPathPattern`（已下载 `/tmp/txtr/r314_GenKeyPath.cpp`）：

```cpp
  bool isInstantiableOnce = pattern->getNumOperands() == 0
    && !pattern->getGenericSignature();
  // If the pattern has no parameterization, add a pointer to a cache variable
  // that can be used for the one-time initialization of the key path.
  if (isInstantiableOnce) {
    auto onceVar = new llvm::GlobalVariable(Module, OnceTy, /*constant*/ false,
        llvm::GlobalValue::PrivateLinkage,
        llvm::ConstantInt::get(OnceTy, 0), "keypath_once");
    onceVar->setAlignment(llvm::MaybeAlign(getPointerAlignment().getValue()));
    fields.addRelativeAddress(onceVar);
  } else {
    fields.addInt32(0);
  }
```

⇒ **`OnceTy` = `swift_once_t` = 8 字节、初值 0、PrivateLinkage ⇒ 落 `__DATA,__bss`（ZEROFILL）**。这就是为什么 4 条样本全在 `__DATA,__bss`。

### 1-3 由此定稿的 pattern 记录布局（32 bit 粒度，全部字段名有出处）

```text
+0x00 int32  rel32 -> keypath_once 缓存槽（8B, __bss）；不可一次性实例化时为 0
+0x04 int32  rel32 -> genericEnvironment（无泛型签名时为 0）
+0x08 int32  rel|1 -> root 元数据引用（bit0=1 表示经 accessor 函数间接取）
+0x0c int32  rel|1 -> leaf 元数据引用
+0x10 int32  rel32 -> ObjC KVC 兼容串（没有则 0）
+0x14 uint32       -> KeyPathBufferHeader：低 16 位 = 组件数据区字节数；
                      bit31 = trivial/instantiableInPlace；bit30 = hasReferencePrefix；
                      bit29 = isSingleComponent（KeyPath.swift Header.* 常量）
+0x18 ...          -> 组件区（KeyPathComponentHeader 起）
```

（`_walkKeyPathPattern` 用 `pattern+4` 为基址读 `[0]genericEnvironment / [4]root / [8]leaf / [12]kvcString`，换回绝对偏移即上表 `+0x04/+0x08/+0x0c/+0x10`，与本镜像 193 条样本实测一致。）

4 条样本实测（`r314_bytes.py`）：

| pattern | +0x00 → 落点 | +0x04 | +0x08 root | +0x0c leaf | +0x10 kvc | +0x14 buffer header |
|---|---|---|---|---|---|---|
| `0x100987bf8` | `0x100bbcb10` `__bss` | 0 | `0x100a29842` `{BookSearchInputDraft}` | `0x1009ea5de` `SS` | 0 | `0x80000010`（size 16, bit31=1） |
| `0x10097b918` | `0x100bb2470` `__bss` | 0 | EnvironmentValues | DismissAction | 0 | `0x80000014`（size 20, bit31=1） |
| `0x10097c7a0` | `0x100bb28a8` `__bss` | 0 | EnvironmentValues | LayoutDirection | 0 | `0x80000018`（size 24, bit31=1） |
| `0x10097c5d8` | `0x100bb2898` `__bss` | 0 | EnvironmentValues | `SiSg`(Int?) | 0 | `0x80000018`（size 24, bit31=1） |

⇒ 4 条样本的 `+0x00` 落点都是 **`keypath_once` 槽**，830（=191）条同族一致。补证 26 观察到的「4 个地址各不相同且同一片区域」正是「每个 pattern 一个私有 once 变量、由 IRGen 顺序铺在 `__bss`」的表现。

### 1-4 全量实测（`r314_kpstat.py`，可复算）

```text
bl 0x100976e98 站点: 868   回溯解析出 x0: 833   去重后 distinct pattern: 193
+0x00 != 0 : 191      +0x00 == 0 : 2
+0x04 (genericEnvironment) != 0 : 2
交叉表 (once!=0, genEnv!=0): {(True,False): 191, (False,True): 2}   ← 完全互斥，无一例外
once 落点 section: {'__DATA.__bss(ZEROFILL)': 191}
once 落点 mod 8 : {0: 191}
distinct once 落点: 191  共享(2 pattern 同槽): 0
once 落点地址范围: 0x100bb1fe0 .. 0x100bd2690  (span 0x206b0)
buffer header 直方图: 0x80000018 ×82, 0x80000010 ×72, 0x80000004 ×14, 0x80000000 ×9,
                      0x80000014 ×6, 0x80000008 ×5, 0x8000000c ×2, 0x18 ×2, 0x8000001c ×1
```

两条内部一致性校验（等于把 ABI 规则在镜像上复核了一遍）：

1. **`once != 0` 与 `genericEnvironment != 0` 严格互斥**（191 / 2 / 0 交叉）——正是 `isInstantiableOnce = getNumOperands()==0 && !getGenericSignature()` 的判据；
2. **`once != 0` ⟺ buffer header bit31 = 1**：bit31 置位的 191 条（82+72+14+9+6+5+2+1）与 `once!=0` 的 191 条一一吻合，仅有的 2 条 `hdr = 0x18`（bit31=0）就是那 2 条 `once==0` —— 正是 `KeyPathBufferHeader header(componentSize, isInstantiableOnce, false)` 的第 2 参。

那 2 条「不可一次性实例化」的 pattern（`r303_kpdec.py` 解码）：

```text
0x10098e138 (site 0x1003af5e8)      +0x00=0 +0x04=0xebe24  root `x`(泛型)  leaf `2ID<_$ss12IdentifiableMp>Qz`
0x10099aa58 (sites 0x100598728/0x100599dcc) +0x00=0 +0x04=0xf36f4 root `x`(泛型) leaf `{JSONValue@1009e0418}`
```

### 1-5 交叉引用：191 个槽，本镜像代码 0 命中

`r314_xref2.py`（流式 adrp+add，页基折叠，与 `r306_xref.py` 同规则）扫全 `full.asm`：

```text
targets: 191  xref hits (adrp+add): 0
```

⇒ 这 191 个 `__bss` 槽**没有任何一条 app 侧指令引用**，读写者只可能是 `libswiftCore`（在 dyld shared cache 里）。这与「槽只被 `swift_getKeyPathImpl` 的原子读 / cmpxchg 触碰」吻合（见 §七 不可证说明）。

## 二、U-303-5 闭合：`1002b5f88 mov x2, x23` 的 x23 = 栈上 `Optional<TaskPriority>` 缓冲，内容在 `1002b5ed0` 被写成 `.none` ⇒ 本次 `Task` 优先级 = **nil**

### 2-1 结论

`0x1002b5c40` 里 `x23` 是**一个栈上临时量（动态 alloca）**，类型 = `Optional<TaskPriority>`（mangled `ScPSg`），首址由 `___chkstk_darwin` 探针后算出；它在 `0x1002b5ec4..0x1002b5ed0` 被 `storeEnumTagSinglePayload(slot, 1, 1, md)` 写成**空 case（`.none`）**，全函数再无第二次写 `[x23]`。随后 `1002b5f88 mov x2, x23` 把这个 `.none` 的地址交给 `bl 0x1000c8334`（内联的 `swift_task_create_common`），后者按 303 §7-2 的路径 `getEnumTagSinglePayload == 1` 走 **nil 分支**（`1000c840c` 销毁副本、flags = `0x1c00`，不带优先级位）。

⇒ 上游来源问句的答案：**x2 的来源是「本函数自己新建的一个栈临时量，值是 `.none`」**，不是调用方传进来的入参。也就是源码级 `Task(priority: nil) { … }`（或不写 priority 的 `Task { … }`）。

### 2-2 指令级证据（`r314_fn_1002b5c40.txt`，函数 0x1002b5c40..0x1002b60bc，size 0x47c）

**step 1：按类型尺寸做栈分配，x23 = 该缓冲首址**

```text
1002b5cb0  adrp x0, 0x100b6e000 / 1002b5cb4 add x0,x0,#0x2f0   ; x0 = 0x100b6e2f0  ← 元数据缓存槽
1002b5cb8  adrp x1, 0x10097b000 / 1002b5cbc add x1,x1,#0x470   ; x1 = 0x10097b470  ← typeref 记录
1002b5cc0  bl   0x1000260c8                                    ; lazyGetMeta(cache, typeref) → x0 = md(Optional<TaskPriority>)
1002b5cc4  ldur x8, [x0, #-0x8]                                ; x8 = VWT
1002b5cc8  ldr  x9, [x8, #0x40]                                ; x9 = VWT+0x40 = Size
1002b5ccc  add  x8, x9, #0xf
1002b5cd0  and  x8, x8, #0xfffffffffffffff0                    ; alignUp(Size,16)
1002b5cd4  adrp x16,0x100b19000 / 1002b5cd8 ldr x16,[x16,#0xf28]  ; = 0x100b19f28 = ___chkstk_darwin (GOT bind #617) 栈探针
1002b5cdc  blr  x16                                            ; ___chkstk_darwin(x8)
1002b5ce0  mov  x9, sp
1002b5ce4  sub  x23, x9, x8                                    ; ★ x23 = sp - alignUp(size,16)
1002b5ce8  mov  sp, x23                                        ; ★ 栈顶下调
```

**step 2：typeref `0x10097b470` 的字节原文 → 类型名**

```text
r314_bytes.py 10097b470 16 →
  +00  0006f9c6   ; rel32（基址 = 本字段地址）→ 0x10097b470 + 0x6f9c6 = 0x1009eae36
  +04  00000005   ; 名字长度 5
  +08  ff702734 / +0c 00000030
@0x1009eae36 字节: 53 63 50 53 67 00  =  "ScPSg"  ⇒  Swift.Optional<Swift.TaskPriority>
```

**step 3：把 `[x23]` 写成 `.none`（唯一一次写入）**

```text
1002b5eb0  mov  x0, #0x0
1002b5eb4  bl   0x10097508c        ; stub → GOT 0x100b1e000 = bind #2692 = _$sScPMa（TaskPriority 元数据访问器）
1002b5eb8  mov  x3, x0             ; x3 = md
1002b5ebc  ldur x8, [x0, #-0x8]    ; VWT
1002b5ec0  ldr  x8, [x8, #0x38]    ; ★ VWT+0x38 = storeEnumTagSinglePayload
1002b5ec4  mov  x0, x23            ; dst = 那个栈缓冲
1002b5ec8  mov  w1, #0x1           ; whichCase = 1  （第 1 个「空 case」）
1002b5ecc  mov  w2, #0x1           ; numEmptyCases = 1
1002b5ed0  blr  x8                 ; ★ 写入 Optional<TaskPriority>.none
```

**step 4：交给 task 创建**

```text
1002b5f80  mov  x0, #0x0
1002b5f84  mov  x1, #0x0           ; x0:x1 = 空任务名（两个 0 字 = 空 String，见 §三 注）
1002b5f88  mov  x2, x23            ; ★ x2 = &Optional<TaskPriority>.none
1002b5f8c  mov  x4, x24            ; x4 = 刚 allocObject 的闭包上下文（含 x20/x19 = Task<Never,Never> md + Actor 见证）
1002b5f90  bl   0x1000c8334        ; swift_task_create_common（内联）
```

**「只写一次」核验**（`rg 'x23' r314_fn_1002b5c40.txt`，全函数 286 条指令）：

```text
1002b5c48  stp x24, x23, [sp, #0x20]   ; 序言保存（与本题无关）
1002b5ce4  sub x23, x9, x8             ; ① 定义：栈缓冲首址
1002b5ce8  mov sp, x23                 ; ② 栈顶下调
1002b5ec4  mov x0, x23                 ; ③ 传给 storeEnumTagSinglePayload
1002b5f88  mov x2, x23                 ; ④ 传给 task 创建
1002b60ac  ldp x24, x23, [sp, #0x20]   ; 尾声恢复
```

除 ①②③④ 外无任何 `[x23]` 写指令 ⇒ 缓冲里恒为 `.none`。

### 2-3 为什么 md 传的是 `TaskPriority` 而不是 `Optional<TaskPriority>`

`storeEnumTagSinglePayload(value, whichCase, numEmptyCases, self)` 的语义：`whichCase > 0` 表示写「第 (whichCase-1) 个空 case」。`Optional<TaskPriority>` 只有 1 个空 case（`.none`），所以 `w1=1 / w2=1`；而无载荷枚举的 `Optional` 走「spare bits」编码，`storeEnumTagSinglePayload` 直接取 **payload 类型（TaskPriority）** 的 VWT 函数（其 spare-bit 布局信息在 `TaskPriority` 的元数据里）。判据：GOT 槽 `0x100b1e000` 的 bind 名就是 `_$sScPMa`（硬数据，`r310_bind.py @0x100b1e000 → bind #2692 _$sScPMa`），不是 `ScPSgMa`（全 import 表无此符号）。

### 2-4 与 303 §七 的衔接

303 §7-2 已证被调方 `0x1000c8334` 里 `x2` 是「源值指针」：

```text
1000c83ac  mov x0, x22   ; 1000c83a4 处 x22 = 入参 x2
1000c83b0  mov x1, x20   ; 目的 = 自己的栈缓冲
1000c83bc  bl  0x100029c5c    ; VWT initializeWithCopy(源, 目的, cache, accessor)
1000c83d0  ldr x8, [x27, #0x30]   ; getEnumTagSinglePayload
1000c83f0  cmp w26, #1
1000c83f4  b.ne 0x1000c8418       ; != 1 → 有优先级，读 rawValue
1000c840c  bl  0x100029a38        ; == 1（nil）→ 销毁副本
```

本轮把源端补上了：**源值就是 `.none`，所以这里恒走 `1000c840c` 销毁分支**，`1000c8434 bfxil x24, x26, #0, #8` 永不执行 ⇒ task flags 恒为 `0x1c00`（无优先级低 8 位）。

---

（注：`x0:x1` 在 `1002b5f80/1002b5f84` 被显式置 0 两个 64 位字 —— 与 303 §7-1「x0:x1 = 任务名 String」一致：空 String 表示不传任务名。）

## 三、U-303-6 闭合：`br x3` 的 x3 = **0x1002ad848**，由 `0x1002c64b8` 那一句自己塞进 x0（不是调用方传的）

### 3-1 结论

`Binding.init(get:set:)` 拿到的是**厚闭包两字**：`x0 = 0x1002c64b8`（get 函数）、`x1 = x24`（get 上下文盒）；`x2 = 0x1002c6514`、`x3 = x25`（set 侧）。跑到 get 时：

```text
1002c64b8  adrp x0, 0x1002ad000
1002c64bc  add  x0, x0, #0x848          ; ★ x0 = 0x1002ad848  ← 真读取函数，硬编码在此
1002c64c0  b    0x1002c64c4             ; 跳到转接本体
1002c64c4  ...（转接本体）
1002c64d4  str  x0, [sp, #0x8]          ; ★ 把 0x1002ad848 暂存栈槽
   ...（算上下文、结果缓冲）
1002c6500  ldr  x3, [sp, #0x8]          ; ★ 取回 = 0x1002ad848
1002c6510  br   x3                      ; ★ 尾调 0x1002ad848
```

⇒ 问题的答案是「**`0x1002c64b8` 的 `adrp/add` 自己**把 `0x1002ad848` 塞进 x0，转接体把它搬到 x3」。**没有别的调用方**往这里塞函数。

而 `0x1002ad848`（fn `0x1002ad848..0x1002ad920`，size 0xd8）就是「读 `_inputDraft.wrappedValue.query`」的真身（§3-3）⇒ 补证 26 记的「仍是推断」升为**闭合**。

### 3-2 转接体 `0x1002c64c4`（fn size 0x50）逐段

```text
1002c64c4  sub sp,sp,#0x30 / 存 x20,x19,x29,x30
1002c64d4  str x0, [sp, #0x8]        ; x0 = 0x1002ad848
1002c64d8  mov x19, x8               ; ★ x8 = 结果缓冲（swiftcc 的 sret 寄存器）
1002c64dc  mov x0, #0x0
1002c64e0  bl  0x1002acb1c           ; md(BookTextSearchView)
1002c64e4  ldur x8, [x0, #-0x8]      ; VWT
1002c64e8  ldrb w8, [x8, #0x50]      ; VWT+0x50 = Flags 低字节 = 对齐掩码
1002c64ec  add x9, x8, #0x20
1002c64f0  bic x8, x9, x8            ; ★ x8 = alignUp(0x20, align)（闭包捕获区起点）
1002c64f4  ldp x0, x1, [x20, #0x10]  ; ★ 捕获 #1（16 B）→ x0,x1
1002c64f8  add x2, x20, x8           ; ★ x2 = 上下文盒 + alignUp(0x20,align) = 捕获 #2 的地址
1002c64fc  mov x8, x19               ; 结果缓冲原样转交
1002c6500  ldr x3, [sp, #0x8]        ; x3 = 0x1002ad848
1002c6510  br  x3
```

- x20 = **闭包上下文盒**（`swiftself` 寄存器，转接体自己不赋值 ⇒ 由调用方 = Binding 的 get 调用点传入）。
- `0x1002c64b8`（3 条指令）与 `0x1002c64c4`（20 条）在 `r176_fstarts.json` 里是**两个独立函数边界**（size 0xc / 0x50）—— 这就是 303 记的「转接 thunk」。

### 3-3 真身 `0x1002ad848`：`_inputDraft.wrappedValue.query`

```text
1002ad848  ...序言
1002ad85c  mov x20, x2              ; ★ x2 = 上面的捕获 #2 = 视图值指针
1002ad860  mov x19, x8              ; x19 = 结果缓冲
1002ad864  mov x0, #0x0
1002ad868  bl  0x1002acb1c          ; md(BookTextSearchView)
1002ad86c  ldrsw x8, [x0, #0x38]    ; ★ 字段槽：0x38 = 0x10 + 4*10 ⇒ 字段 #10 = _inputDraft
1002ad870  add x8, x20, x8
1002ad874  ldp x9, x8, [x8]         ; 取该字段 16 B = State<BookSearchInputDraft>{_value,_location}
1002ad878  stp x9, x8, [sp, #0x10]
1002ad87c  adrp x0,0x100b78000 / add x0,x0,#0x7c0   ; 元数据缓存槽 0x100b787c0
1002ad884  adrp x1,0x100987000 / add x1,x1,#0xbf0   ; typeref 0x100987bf0
1002ad88c  bl  0x1000260c8          ; lazyGetMeta → md(State<BookSearchInputDraft>)
1002ad890  add x8, sp, #0x8         ; 结果缓冲（8 B = 对象指针）
1002ad894  add x20, sp, #0x10       ; self = &State 副本   （x20 = self，与 303 §三 一致）
1002ad898  bl  0x1009740e4          ; SwiftUI.State.wrappedValue.getter
1002ad89c  ldr x21, [sp, #0x8]      ; x21 = BookSearchInputDraft 对象
1002ad8a0  adrp x0,0x100987000 / add x0,x0,#0xbf8   ; pattern 0x100987bf8
1002ad8a8  bl  0x100976e98          ; swift_getKeyPath → x22（keypath 对象）
1002ad8b0  adrp x8,0x100b77000 / ldr x20,[x8,#0xbb0] ; x20 = [0x100b77bb0] = _$observationRegistrar 偏移（运行期 0x20）
1002ad8b8  str x21, [sp, #0x10]
1002ad8bc..1002ad8d4: lazyWitnessTable(cache 0x100b787c8, accessor 0x10029f244, conformance 0x100986ed0)
1002ad8dc  add x0, sp, #0x10        ; &subject
1002ad8e0  add x20, x21, x20        ; ★ x20 = &object._$observationRegistrar（access 的 self）
1002ad8e4  mov x1, x22              ; keyPath
1002ad8e8  bl  0x100972b48          ; ObservationRegistrar.access(_:keyPath:)
1002ad8ec  mov x0, x22 / 1002ad8f0  bl 0x100977030   ; swift_release(keypath)
1002ad8f4  ldp x22, x20, [x21, #0x10]   ; ★ 读 object._query（String，16 B @+0x10）
1002ad8f8  mov x0, x20 / bl 0x100976d18 ; swift_bridgeObjectRetain
1002ad900  mov x0, x21 / bl 0x100977030 ; swift_release(object)
1002ad908  stp x22, x20, [x19]          ; ★ 写入结果缓冲 → 返回值
```

⇒ get 半边 = `_inputDraft.wrappedValue.query`（并做了一次 `ObservationRegistrar.access` 观测登记）。字段号 10 由 `0x38 = 0x10 + 4*10` 反推，与补证 26 §1-5「`_inputDraft` 是字段 #10」互证。

同一函数里还有孪生的 `0x1002ad920`（fn size 0xd8）：结构一模一样，只把 pattern 换成 `0x100987c70`、读 `[x21, #0x20]`（= `_replacement`）⇒ 两个兄弟 getter 分别对应 `BookSearchInputDraft.query` / `.replacement`。

### 3-4 set 半边（同批取证，供对照）

```text
Binding.init 实参（1002b4dd4..1002b4df8）：
  x0 = 0x1002c64b8（get fn）  x1 = x24（get ctx 盒，+0x10 = (Task<Never,Never>.shared, wt(Task:Actor))，+alignUp(0x20,align) = 视图副本）
  x2 = 0x1002c6514（set fn）  x3 = x25（set ctx 盒，同形）
  x4 = [0x100b1c938] = _$sSSN（String 元数据）     x8 = x29-0xd0（sret：Binding<String>）
  bl 0x100974204  $s7SwiftUI7BindingV3get3setACyxGxyc_yxctcfC

1002c6514  adrp x1,0x10029e000 / add x1,x1,#0xe74    ; x1 = 0x10029ee74（@Observable 写体闭包）
1002c651c  b 0x1002c6520
1002c6520  ...（同形转接）x21 = x0(新值) / x19 = x1(0x10029ee74)
1002c6550  ldp x1, x2, [x20, #0x10]                  ; 捕获#1（两个死参）
1002c6554  add x3, x20, x8                           ; 捕获#2 = 视图指针
1002c6560  bl  0x1002ad9f8                           ; 转接体

1002ad9f8  ldp x21, x22, [x0]        ; 新 String 两字
1002ada0c  mov x19, x4               ; x4 = 0x10029ee74
1002ada10  mov x20, x3               ; 视图指针
1002ada20  ldrsw x8, [md, #0x38]     ; 字段 #10 _inputDraft
1002ada4c  bl 0x1009740e4            ; State.wrappedValue.getter → x20 = 对象
1002ada5c  mov x0,x21 / mov x1,x22
1002ada64  blr x19                   ; ★ 调 0x10029ee74(object @x20, newValue @x0:x1)
1002ada68  mov x0,x20 / bl 0x100977030 ; swift_release(object)
```

(set 路径里 x1/x2 那两个 `Task.shared`/wt 是**死参**：`0x1002ad9f8` 全函数不读 x1、x2。)

## 四、U-303-7 闭合：`add x20, x20, x21` 算出的 x20 **被读走了** —— 它是 `ObservationRegistrar` 方法的隐式 `self`（`swiftself` 寄存器 x20）

### 4-1 结论

`0x10029ef58 add x20, x20, x21`（`x21 = [0x100b77bb0]` = `_$observationRegistrar` 的 ivar 偏移槽，运行期值 0x20）之后的 x20 **不是死值**：紧接着的 `bl 0x100972b3c` 是 `Observation.ObservationRegistrar.withMutation` 的**实例方法**，它的 `self` 不在操作数列表里，而是走 Swift 的 **`swiftself` 寄存器 = x20**（arm64）。同一函数族里 `ObservationRegistrar.access`（`bl 0x100972b48`）用的是完全相同的写法（3 处现场）。

⇒ 补证 26 U-303-7 的「非标准寄存器」猜测方向正确，本轮坐实：**x20 = &self._$observationRegistrar，被 withMutation / access 的 swiftself 读走**。

### 4-2 被调方身份（mangled 名，硬数据）

`stubmap.json`：

```text
0x100972b48  $s11Observation0A9RegistrarV6access_7keyPathyx_s03KeyE0Cyxq_GtAA10ObservableRzr0_lF
             = Observation.ObservationRegistrar.access<A: Observable>(_:keyPath:)
0x100972b3c  $s11Observation0A9RegistrarV12withMutation2of7keyPath_q0_x_s03KeyG0Cyxq_Gq0_yKXEtKAA10ObservableRzr1_lF
             = Observation.ObservationRegistrar.withMutation<A: Observable, B, C>(of:keyPath:_:)
```

两者都是 `struct ObservationRegistrar` 的**方法**（`…RegistrarV…`），有隐式 `self`。

### 4-3 `withMutation` 现场（fn `0x10029ee74..0x10029ef98`，size 0x124，即 @Observable 的写体闭包）

```text
10029ee8c  mov x19, x1              ; x19 = 新值低字      （x0:x1 = 新 String）
10029ee90  mov x21, x0              ; x21 = 新值高字
10029ee94  ldp x0, x22, [x20, #0x10]; ★ x20 = self（对象），读 _query 旧值
10029ee98  cmp x0, x21 / 10029ee9c ccmp x22, x1, #0, eq
10029eea0  b.eq 0x10029eebc         ; 旧值 == 新值 → 直接写回（跳过 withMutation：去重！）
10029eea4..10029eeb4  bl 0x100975ea8 ; _stringCompareWithSmolCheck（smol 快路）
10029eeb8  tbz w0, #0, 0x10029eedc  ; 不相等 → 走 withMutation
10029eebc  stp x21, x19, [x20, #0x10]        ; ★ 相等路径：直接覆盖 _query，不登记观察
10029eec0  mov x0, x22 / ... / 10029eed8 b 0x100976d00   ; 尾调 swift_bridgeObjectRelease(旧值)
─────────────────────────────────────────────────────────────
10029eedc  adrp x0,0x100987000 / add x0,x0,#0xbf8   ; pattern 0x100987bf8
10029eee4  bl 0x100976e98           ; swift_getKeyPath → x22 = keypath
10029eeec  mov x24, sp
10029eef0  mov w9, #0x28
10029eef4..10029eefc  ___chkstk_darwin（0x100b19f28）+ blr x16   ; 分配 0x30 B 闭包上下文
10029ef00  mov x8, sp / 10029ef04 sub x23, x8, #0x30 / mov sp, x23
10029ef0c  stp x20, x21, [x8, #-0x20]      ; 上下文捕获 self(对象) 与 新值
10029ef10  stur x19, [x8, #-0x10]
10029ef14  adrp x8,0x100b77000 / 10029ef18 ldr x21,[x8,#0xbb0]  ; x21 = [0x100b77bb0] = registrar 偏移
10029ef1c  stur x20, [x29, #-0x38]         ; 另存一份对象（给 withMutation 的 of: 用，间接传参）
10029ef20..10029ef38  lazyWitnessTable(cache 0x100b787c8, accessor 0x10029f244, conformance 0x100986ed0) → x0 = wt(BookSearchInputDraft: Observable)
10029ef3c  mov x5, x0                      ; x5 = wt
10029ef40  adrp x8,0x100b1d000 / 10029ef44 ldr x8,[x8,#0x958]  ; x8 = GOT 0x100b1d958 → bind #2479 = _$sytN (Void 类型描述符)
10029ef48  adrp x2,0x100136000 / 10029ef4c add x2,x2,#0xdfc  ; x2 = 0x100136dfc（mutation 闭包的重抽象 thunk）
10029ef50  sub x0, x29, #0x38              ; x0 = &subject（of: 形参，间接）
10029ef54  add x4, x8, #0x8                ; x4 = _$sytN + 8（泛型实参元数据，Void/MutationResult）
10029ef58  add x20, x20, x21               ; ★★ x20 = self + registrarOffset = &self._$observationRegistrar
10029ef5c  mov x1, x22                     ; keyPath
10029ef60  mov x3, x23                     ; 闭包上下文
10029ef64  mov x21, #0x0
10029ef68  bl  0x100972b3c                 ; ★ ObservationRegistrar.withMutation（x20 作 self 被读走）
10029ef6c  mov x0, x22 / 10029ef70 bl 0x100977030   ; swift_release(keypath)
10029ef74  mov x0, x19 / 10029ef78 bl 0x100976d00   ; swift_bridgeObjectRelease(旧值)
10029ef7c  mov sp, x24 / 10029ef80 sub sp, x29, #0x30
10029ef84  ldp x29, x30, [sp, #0x30]       ; 尾声：x20 从栈恢复（此后再无读）
```

`bl 0x100972b3c` 的实参列：`x0 = &subject`、`x1 = keyPath`、`x2 = 闭包 fn`、`x3 = 闭包 ctx`、`x4 = Void 元数据`、`x5 = Observable 见证表` —— **x0..x5 全被占满，`self` 无处可放，只能走 swiftself（x20）**。

### 4-4 三处同形现场（互证 x20 = self）

| # | 计算 x20 的指令 | 紧随的调用 | 被调方法（mangled） |
|---|---|---|---|
| 1 | `10029eda8 add x20, x19, x20` | `10029edb0 bl 0x100972b48` | `ObservationRegistrar.access` |
| 2 | `10029ee40 add x20, x22, x20` | `10029ee48 bl 0x100972b48` | `ObservationRegistrar.access` |
| 3 | `10029ef58 add x20, x20, x21` | `10029ef68 bl 0x100972b3c` | `ObservationRegistrar.withMutation` |

三处都是「算完 x20 就 `bl`，之后本函数不再读 x20」，且被调方都是 `ObservationRegistrar` 的实例方法 ⇒ 若 x20 不是 self 寄存器，这三条 `add` 全是死代码，不合理。

### 4-5 第二个独立证人：闭包自身也把 `self` 从 x20 读出来

`0x10029ee74` 一进来就是 `10029ee94 ldp x0, x22, [x20, #0x10]`（读 `self._query`），而它的 `x20` 正是 `0x10029ef0c stp x20, x21, [x8, #-0x20]` 存进闭包上下文的那个对象 —— 即 **Swift 的闭包上下文同样走 x20**。这与补证 26 §三「State/Binding 访问器 x20 = self（1632/395/57 站点）」是同一条 ABI 事实的不同侧面。

### 4-6 附带闭合：`_query` 写路径的「相等短路」

`10029ee98..10029eea0`：先比较新旧 String（字比较 + `_stringCompareWithSmolCheck` 快路），**相等就直接 `stp x21,x19,[x20,#0x10]` 写回并不调 withMutation**（不触发观察通知）。这是 @Observable 的标准去重优化，也解释了为何某些赋值不会引起 `ObservationRegistrar` 变动。

## 五、U-303-2 / U-303-3 / U-303-4 逐条

### 5-1 U-303-2（`State`/`Binding` 访问器**被调方内部**）：**不可证（需 dyld shared cache）**，负结果

- 事实：`0x1009740e4`（`State.wrappedValue.getter`）、`0x1009740f0`（setter）、`0x1009740fc`（projectedValue）、`0x100974204`（`Binding.init(get:set:)`）、`0x100972b48`（`ObservationRegistrar.access`）、`0x100972b3c`（`.withMutation`）全部是 **`__stubs` 里的 3 条指令桩**（`adrp x16 / ldr x16,[GOT] / br x16`），真体在 `libswiftSwiftUI` / `libswiftObservation`（dyld shared cache 内，本镜像无函数体）。
- 因此「被调方内部怎么用 x20 / x8」只能停在 **call-site 级**（补证 26 §三：1632/395/57 站点 100% 一致）。本轮**不能再进一步**：本机没有 dyld shared cache 的 arm64e 共享缓存文件，也没有 `dyld_shared_cache_arm64e` / `libswiftSwiftUI.dylib` 的独立副本。
- 本轮能加的**旁证**（都在 app 自己的代码里，属 call-site 级新增）：SwiftUI 存进 `Binding` 的那两个闭包的 ABI 现在有字节级依据 ——
  - get 闭包：上下文在 **x20**、结果走 **x8**（`1002c64d8 mov x19, x8` + 末尾 `stp x22,x20,[x19]`，见 §三）；
  - set 闭包：新值走 **x0:x1**（`1002c651c` 转接体把 `x0` 直接转给 `0x1002ad9f8` → `ldp x21,x22,[x0]`，见 §3-4）。
  这与补证 26 §三 的「x20 = self/ctx、x8 = 结果缓冲」是同一套 ABI 事实的第三次独立落地。
- **不可证项（明确列出，不猜）**：`State.wrappedValue.getter` 内部如何从 `_location`/`_value` 取地址（我们只看到 app 侧传了 `x20 = &State`、`x8 = 结果缓冲`、`x0 = 元数据`）；`Binding.init(get:set:)` 内部把两字闭包存到 `Binding` 的哪个偏移（本镜像只能看到 sret 在 `x29-0xd0`，被 16 B 两次 `stur` 搬走，见 `1002b4dfc..1002b4e0c`）。

### 5-2 U-303-3（V6-U6 其余）：3 支中 **1 支闭合**（`TextBlock` #3/#4 名），2 支**负结果**（函数源码名无载体）

**（a）闭合：`TextBlock` 字段 #3 = `startOffset`、#4 = `endOffset`**

描述符 `0x1009d8ecc`（kind 17 = Struct，`flags 0x10051`，`NumFields = 9`，`FOVOffset = 2` ⇒ 字段槽 = `md+0x10+4*i`），FieldDescriptor `0x100aa5114`（recSize 12）：

```text
#0 flags=0 type 0x1009eaae4  name=id                    （UUID，见补证 26 §二）
#1 flags=0 type 0x1009eaae4  name=bookId                （UUID）
#2 flags=0 type 0x1009ea5de  name=title                 （SS = String）
#3 flags=0 type 0x1009ea59c  name=startOffset           （Si = Int）   ★
#4 flags=0 type 0x1009ea59c  name=endOffset             （Si = Int）   ★
#5 flags=0 type 0x1009ea59c  name=index                 （Int）
#6 flags=0 type 0x100a14584  name=type                  （typeref 01 …，待解）
#7 flags=2 type 0x100a5cf2c  name=chapterStartOffset    （SiSg = Int?）
#8 flags=2 type 0x100a5ce28  name=continuesParagraph    （SbSg = Bool?）
```

⇒ 补证 22 §八-1 里「`TextBlock.字段#3 <= loc < 字段#4`」的判据，现在可以写成源码名：**`startOffset <= loc < endOffset`**。

**（b）负结果：`0x1002b1cd4` / `0x1002b1bb0` / `0x10020dd28` 的源码名 —— 无载体，不可恢复**

```text
全镜像 4 字节相对指针扫描（r314 / 每个 4 字节对齐偏移都试）：rel32 指向
  0x1002b1cd4 → 0 条
  0x1002b1bb0 → 0 条
  0x10020dd28 → 0 条
  0x1002b5c40 → 0 条（对照组，与补证 21 §八-3 的 r256_rel32.py 结果一致）
```

- 这意味着三者都**不被任何 method descriptor / vtable / witness table / async 函数记录引用**（那些表里的函数引用都是 rel32），只被代码里的 `bl` 直调 ⇒ 二进制里**没有它们的名字载体**（Swift 的 `__swift5_*` 只记类型名、字段名、方法描述符里的 *方法名*；无描述符 = 无名字）。
- 宿主类型 `BookTextSearchView` 本身是 **struct**（描述符 `0x1009da400`，kind 17，`NumFields = 25`，`FOVOffset = 2`）⇒ 结构体方法不进军表，名字同样无载体。
- 结论：**同补证 26 V2，属「不存在」而非「未找到」**，不再重试。

**（c）附带产出：`BookTextSearchView` 字段全表（25 条，本轮定稿）**

`0x1002acb1c` = 它的元数据访问器（`x1 = 0x100b77e78` 缓存槽，`x2 = 0x1009da400` 描述符，`b 0x10002aad8`）；描述符 `0x1009da400`（name `BookTextSearchView`，FD `0x100aa7314`，recSize 12，25 字段）：

```text
#0  book                     #1  textBlocks               #2  settings
#3  currentReadingOffset     #4  initialQuery             #5  initialQueryID
#6  onSelectResult           #7  onEditResult             #8  _dismiss
#9  _searchFocused           #10 _inputDraft              #11 _queryIsEmpty
#12 _results                 #13 _workingBook             #14 _workingTextBlocks
#15 _isSearching             #16 _editMessage             #17 _searchTask
#18 _appliedInitialQueryID   #19 _searchedQuery           #20 _userSubmittedSearch
#21 _pendingEdit             #22 _editPreviewTask         #23 _isApplyingEdit
#24 _searchViewIsVisible
```

（`FOVOffset = 2` ⇒ 字段槽 = `md+0x10+4*i`，与补证 24/26 用的「#12→0x40 / #20→0x60 / #10→0x38」全部吻合；顺手坐实 `0x1002b5d24 ldrsw x8,[x21,#0x54]` = 字段 #17 `_searchTask` → 紧跟 `bl 0x1009750bc` `Task.cancel`。）

### 5-3 U-303-4（V6-U9）：C 已在 303 闭合（本轮复核），D 负结果，E 本轮闭合

| 项 | 状态 | 依据 |
|---|---|---|
| C：`alignUp(0x20, align)` 与数组头字节数 | 补证 26 §5-1 已用 `VWT+0x50` 对齐掩码算通；本轮在 3 处再复现同一算式（`1002c64e8..64f0`、`1002b4d50..d58`、`1002b5f2c..5f34`：`ldrb wflags,[VWT,#0x50]; add x8,flags,#0x20; bic x= x8, flags`） | 闭合 |
| D：`0x10020dd28` 源码名 | 同 §5-2（b）负结果（0 条 rel32 引用） | 负结果 |
| E：`TextBlock` #3/#4 名 | `startOffset` / `endOffset` | 闭合（本题） |

## 六、更正

1. **更正 补证 26 §1-4**（「pattern `+0x00` 落在 `__DATA` 符号串区、静态有内容」）：`+0x00` 是该 keypath 的**共享实例缓存槽 `keypath_once`**（`swift_once_t`，8 B 零初始化全局，`__DATA,__bss`）。静态映像里该槽为 0；此前读到 `tyAAMc\0_$s9SwiftData6SchemaC9Att…` 是把相邻文本误认（见 §1-1）。
2. **更正 补证 26 §3-1 / §九 U-303-6**（「get 半边读的是 `_inputDraft.wrappedValue.query` 仍属推断」→ 闭合）：转接体 `0x1002c64c4` 末句 `br x3` 的 `x3` = `0x1002ad848`，由 `0x1002c64b8` 自带 `x0` 装入；`0x1002ad848` 本体即读 `_inputDraft.wrappedValue.query`（见 §3-1、§3-3）。
3. **更正 补证 26 §1-5 / §七 未证实 5**（「`0x1002b5c40` 调用点 `x2 = x23` 上游来源未核」→ 闭合）：`x23` = 栈上 `Optional<TaskPriority>` 缓冲，内容在 `0x1002b5ed0` 写 `.none`；`x2` 类型为 `Optional<TaskPriority>`，本次 Task 优先级 = nil（见 §2-1、§2-2）。
4. **更正 补证 26 §七 未证实 7**（「`0x10029ef58` 后 x20 死值，是否被 withMutation 读走待验证」→ 闭合）：`x20` 就是本 App 的 `swiftself` 寄存器；`add x20, x20, x21` 后由被调方 `ObservationRegistrar.withMutation`（mangled 名见 §4-2）作为隐式 self 读取，三处同形现场互证（§4-3、§4-4）。
5. **补正 补证 26 §五（U-294-5 半闭合）**：`TextBlock` 字段 #3 = `startOffset`、#4 = `endOffset`（§5-2(a)，闭合）。
6. **负结果范围限定**：`0x1002b1cd4` / `0x1002b1bb0` / `0x10020dd28` 的源码名不可恢复——`r314` 实测 rel32 引用 0 条、符号表已 strip，属「无载体」而非「未找到」（§5-2(b)）。

## 七、未证实 / 待验证

1. **`State` / `Binding` 访问器被调方内部**（`libswiftSwiftUI`，位于 dyld shared cache）：本镜像无函数体 ⇒ **不可静态证**；call-site 级已在补证 26 闭合（x20=&self、x8=结果缓冲、x0=元数据）。
2. **`0x1002b1cd4` / `0x1002b1bb0` / `0x10020dd28` 源码名**：0 条 rel32 引用、无符号表 ⇒ 无载体，不可恢复。
3. **191 个 `keypath_once` 槽的读者**：代码区 adrp+add 0 命中 —— 读取发生在 `swift_getKeyPathImpl`（libswiftCore，dyld shared cache）内部，本镜像静态不可证。
4. 补证 26 及其上游仍挂账项（`0x1002b5c40` 的 V2 符号名等）沿用，不再重开。

## 八、脚本清单（`/tmp/txtr/`，前缀 `r314_`）

- `r314_bytes.py <va> <len>`：低内存按 vaddr 读原始字节（本轮用于 `0x100bbcb10`、`0x10097b470` 等）。
- `r314_kpstat.py`：全镜像 keypath pattern 首字段统计（191 个 `keypath_once` 槽）。
- `r314_xref2.py`：流式 `adrp+add`（页基折叠，同 `r306_xref.py` 规则）交叉引用扫描。
- `r314_fn_1002b5c40.txt`：`0x1002b5c40..0x1002b60bc`（size 0x47c，286 条）全指令 dump。
- `r314_KeyPath.swift` / `r314_GenKeyPath.cpp`：swift main 分支 stdlib / IRGen 源码（用于定名 `keypath_once`）。
