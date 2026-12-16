# TXT 分页补证 8：缓存文件名、Task entry、Coordinator 更新与 pager 归属

**对象**：`/tmp/txtr/Payload/txt-reader.app/txt-reader`，arm64，image base `0x100000000`。以下地址均为 vaddr；只把指令可直接证明的内容列为事实。

## 一、三签名与 Coordinator：本轮闭合的更新门，未找到 String.== witness

### 1. `0x1003a5a70` 仍只是 aggregate 三 pair 的所有权复制，首次构造未证实

**事实。**

```asm
0x1003a5a94  mov x22,x20
...
0x1003a5ba0  ldp x25,x26,[x22,#0x120]
0x1003a5ba4  ldp x27,x28,[x22,#0x130]
0x1003a5ba8  ldp x23,x22,[x22,#0x140]
...
0x1003a5cb8  stp x25,x26,[x19,#0x120]
0x1003a5cbc  stp x27,x28,[x19,#0x130]
0x1003a5cc0  stp x23,x22,[x19,#0x140]
```

**解释。** `x20` 经 `mov x22,x20` 成为源；三组 Swift 16-byte 值在 helper 所作所有权处理后按原位复制到返回 aggregate（`x8→x19`）。没有 `String.append`、插值、Hasher 或由新计算结果产生的首个 store。因此它不是三签名首次构造点。

**未证实。** 本轮未获得可复核的 `x20` direct caller 链，也未取得 `+0x120/+0x130/+0x140` 的首条非复制 `stp`；三签名文字格式、输入字段、分隔符及是否 Hash 均未证实。

### 2. Coordinator 更新有一个“对象指针变化”门；该门不是 String.==

```asm
0x1003a20d8  ldr x24,[x21,#0x110]
0x1003a20e0  ldr x8,[x8,#0x6b8]
0x1003a20e4  ldr x25,[x0,x8]
0x1003a20e8  str x24,[x0,x8]
0x1003a20f4  cmp x24,x25
0x1003a20f8  b.eq 0x1003a2100
0x1003a20fc  bl 0x1003538a0
```

**解释。** dynamic cast 成功后，snapshot `+0x110` 被写入 coordinator 的一个 metadata-offset field。旧、新值作裸指针 `cmp`；不同才调用 `0x1003538a0`。这只能闭合“引用身份变更触发该函数”，不能把它说成 String 内容相等比较。

接着，snapshot 另一个对象字段被无条件替换：

```asm
0x1003a2100  ldr x0,[x21,#0x118]
0x1003a2108  ldr x8,[x8,#0x6b0]
0x1003a210c  ldr x24,[x20,x8]
0x1003a2110  str x0,[x20,x8]
0x1003a2114  bl swift_bridgeObjectRetain
0x1003a2118  mov x0,x24
0x1003a211c  bl swift_bridgeObjectRelease
```

随后是 copy-on-write snapshot 安装与两个已见 signature pair：

```asm
0x1003a2138  add x0,x0,#0x10
0x1003a213c  mov x1,x21
0x1003a2140  mov w2,#0x150
0x1003a2144  bl memcpy
...
0x1003a217c  ldp x0,x1,[x21,#0x130]
0x1003a2188  add x8,x20,x8       ; metadata field offset +0x6c8
0x1003a2190  stp x0,x1,[x8]
...
0x1003a21a4  ldp x0,x1,[x21,#0x140]
0x1003a21b0  add x8,x20,x8       ; metadata field offset +0x6d0
0x1003a21b8  stp x0,x1,[x8]
0x1003a21cc  bl 0x1003a1f34
```

**解释。** 这精确证明 `+0x130/+0x140` 两 pair 被写入 coordinator 的两个动态 field offset，并在每个新值后做 retain helper、对旧值调 `0x10009ce30`。但 field 的真实 byte offset 取决于 metadata，不能以 `+0x28/+0x38/+0x48` 断言。

**String.== 结论。** 在该 Coordinator 更新函数中未见 Swift `String.==` witness 或 `_stringCompareWithSmolCheck` 后接决定性 branch。故“三签名以 String.== 抑制更新”**未证实**。

### 3. 更新后的 UI 链存在，但未证实 setNeedsDisplay / attributed 重建 / 重分页

```asm
0x1003a21cc  bl 0x1003a1f34
...
0x1003a2214  bl 0x1003a234c
0x1003a2220  mov x1,x22
0x1003a2224  bl swift_dynamicCastClass
0x1003a223c  bl 0x10039d74c
```

**解释。** signature 安装后确实进入 `0x1003a1f34`，又经过 dynamic cast 后调用 `0x10039d74c`。本轮未解析出相应 ObjC selector 为 `setNeedsDisplay`，且此函数无 `bl 0x100245ddc`；不得称其重建 attributed string 或重新分页。

## 二、jobs → Task：closure entry 常量已精确，尚不能闭合到真分页 caller

### 1. `0x100230a34` 的 closure descriptor 为 `0x1009845c8`

```asm
0x100230a1c  adrp x3,0x100984000
0x100230a20  add  x3,x3,#0x5c8       ; x3=0x1009845c8
0x100230a24  mov x0,#0
0x100230a28  mov x1,#0
0x100230a2c  mov x2,x27
0x100230a30  mov x4,x22
0x100230a34  bl  0x1000c8334
```

`0x1000c8334` 保存 `x3` 为 `x23`（`0x1000c8358`），随后构造 capture：

```asm
0x1000c84a4  stp x23,x19,[x0,#0x10]
...
0x1000c8538  adrp x3,0x10097d000
0x1000c853c  add  x3,x3,#0x378
0x1000c8550  bl swift_task_create
...
0x1000c859c  adrp x3,0x10097d000
0x1000c85a0  add  x3,x3,#0x370
0x1000c85ac  bl swift_task_create
```

**解释。** 调用者把 `0x1009845c8` 作为 capture 的首字段；真正传给 `swift_task_create` 的 async entry 描述符是 `0x10097d378` 或 `0x10097d370`，由 wrapper 内分支决定。此前将前者直接称为 closure function pointer 不精确；它是 capture 内保存的调用者提供值。

**未证实。** 本轮没有完成 Swift async function descriptor 到 resume/invoke code pointer 的解码，因此不能证明这两个 task entry 最终会到 `0x1002236a0` 或 `0x10035e508`（这两个才是现有 direct `bl 0x100245ddc` 的真分页 caller）。并发上限也未从 `swift_task_create` 推得。

### 2. jobs key 的 UUID 构造与 actor 入队仍成立

```asm
0x100230aec  mov x0,#0
0x100230af0  bl Foundation.UUID...VMa
...
0x10022ff40  mov x8,x24
0x10022ff44  bl Foundation.UUID...VACycfC
...
0x100230a90  ldp x2,x3,[x22,#0x28]
0x100230a94  ldp x0,x1,[x22,#0x18]
0x100230a9c  mov w4,#1
0x100230aa0  bl 0x100230ab8
```

**解释。** 可复核路径中有 `UUID()` 构造，恢复函数把两对字与 `w4=1` 交给 `0x100230ab8`。这证明 task/job 路径使用新 UUID；UUID 的业务含义、是否等于磁盘文件 UUID、去重与最大并发数均未证实。

## 三、磁盘缓存：unknown component 闭合为“规范化输入字符串”，不是 bookId/style 的已证事实

### 1. 文件名形状和调用输入

写入链已见：

```asm
0x100220340  bl CustomStringConvertible.description
0x10022034c  bl String.append
0x100220358  mov w0,#0x2d              ; '-'
0x100220360  bl String.append
0x100220364  ldp x0,x1,[x29,#-0x98]
0x100220368  bl 0x100243d70
0x100220370  bl String.append
0x10022037c..388  构造并 append ".json"
```

**闭合结果：** `0x100243d70` 的输入正是 `x0/x1=[x29-0x98]` 的 Swift String pair；其返回值再 append 到 `v9-<UUID>-` 后。因此文件名为：

```swift
"v9-\(uuid.description)-\(sanitize(inputString)).json"
```

这里 `inputString` 的业务来源（bookId、样式、路径或其他）仍未证实；不得改称某一特定字段。

### 2. `0x100243d70` 是确定的 filename sanitizer

```asm
0x100243d8c  mov w8,#0x2e               ; '.'
0x100243d98  mov w23,#0x5f              ; '_'
...
0x100243de8  mov w8,#0x2d               ; '-'
...
0x100243e38  mov w8,#0x78               ; 'x'
...
0x100243eb8  mov x0,x21; mov x1,x19
0x100243ec0  bl isLetter
0x100243ec4  tbnz w0,#0,0x100243ee8
0x100243ec8  bl isNumber
0x100243ed4  tbnz w0,#0,0x100243ee8
0x100243ed8  cmp x21,#0x5f              ; '_'
0x100243edc  b.ne 0x100243f18
...
0x100243ef4  bl append
```

若字符不是字母、数字或 `_`，它进入分隔符判定：

```asm
0x100243f20  mov w2,#0x5f               ; 比较 '_'
0x100243f2c  bl _stringCompareWithSmolCheck
0x100243f30  cmp x21,#0x78              ; 'x'
0x100243f3c  tbnz w0,#0,0x100243ee8
0x100243f44  mov w2,#0x78               ; 比较 'x'
0x100243f58  bl _stringCompareWithSmolCheck
0x100243f5c  tbnz w0,#0,0x100243ee8
```

**解释。** 输出初值为 `