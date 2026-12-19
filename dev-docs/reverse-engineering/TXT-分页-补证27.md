# TXT 分页 补证 27：303 遗留 U-303-1..7 逐条攻坚

（草稿已落盘，以下各节随结论即时补写）

## 〇、进度看板

- 状态：进行中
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

## 二、U-303-5

（待写）

## 三、U-303-6

（待写）

## 四、U-303-7

（待写）

## 五、U-303-2..4

（待写）

## 六、更正

（待写）

## 七、未证实 / 待验证

（待写）

## 八、脚本清单

（待写）
