# PDF 与 Markdown 补证 28（第 287 轮）

> 轮次：287。承接 `PDF与Markdown-补证27.md`（第 277 轮）§3「未证实 / 待验证」前两条。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；只能推断的写「推断」并给依据；矛盾单列 §2；未证实单列 §3。
> 成稿（45 KB+，含 §1 闭合项 5、§2 更正 5、§3 未证实 7）。

## 0. 结论速览

> 主攻：补证 27 §3「未证实」清单前两条（§3.1 Duration 字序、§3.2 AFP 记录与尺寸来源）。两条都已闭合；§3 清单较短，故顺带把 §3.3（三个未读被调）、§3.4（槽 0x9c 字段名）也做掉。

1. **（闭合 27 §3.1）`Duration` 寄存器字序 = `x0 = attoseconds(_low)`、`x1 = seconds(_high)`**。证据：常数站点 `0x10005b768..0x10005b77c` 精确给出 `0x06f05b59d3b20000 = 5e17 = 0.5 s`（余数 0），且被调方 `0x1000ed234` 开头实测把 `x0/x1` 落到 `ctx[0x28]` 并在恢复体里交给 `InstantProtocol.advanced(by:)`，把 `x2/x3/x4` 落到 `ctx[0x10..0x20]` 交给 `Clock.sleep(until:tolerance:)` 的 `tolerance`（`w4=1` ⇒ nil）。
2. **（闭合 27 §3.2）`0x1000f6018` 的 3 条 AFP 记录**：3 条都是 8 字节 `{rel32, ctxSize=0x20}`，被 **4 个 `swift_task_create` 站点**引用（`0x1000c853c` / `0x1000c85a0` / `0x1000ccfc0` / `0x10020e918`）；其中 `0x10097d350` 被**两个不同函数**共用 ⇒ 记录是「按闭包定义、取地址共享」，3 条 = 3 个闭包定义被合并到同一函数体（推断）。而 `0x1000f6018` 读 `0x10097d348` **不是自我引用**：那是被调方 `0x1000ed128` 的记录，`[rec+4]` 喂 `swift_task_alloc`、`rec+rel32` 喂 `br x3`。
3. **（闭合 27 §3.3）`0x100049a6c` 内部三层全部定性**：
   - `0x100017b38` = 把 0x60 字节的 `EbookReadingState` 用 `JSONEncoder` 编码，写到 `<URL 父目录>/printCompatibilityVersion`（`Data.write(options: 1=atomic)`）；
   - `0x10019c810` = 本地化选择器：语言是 `zh-Hans` → 直接返回中文串，否则 `NSBundle.localizedStringForKey:value:table:` + `"Localizable"`（实参就是「阅读位置保存失败，请检查设备存储空间。」与它的英文，长度 57/64 逐字节对上）；
   - `0x100030164` = **当前阅读进度计算器（Double, 0…1）**：`book.format.rawValue == "PDF"` → `min(1,(state.+0x10 + 1)/sections.count)`；非 PDF → `min(1,max(0,(state.+0x10 + state.+0x18)/sections.count))`。
4. **（闭合 27 §3.4）槽 `0x9c` = `_markedFinished`（`State<Bool>`）**；并补齐 `0x100049a6c` 全部 5 处槽读（11 `_publication` / 15 `_state` / 18 `_errorMessage` / 2 `onProgressChange` / 35 `_markedFinished`）。
5. **（附带）`Book.format` 7 值枚举 rawValue 首次读全**：`TXT / PDF / EPUB / MOBI / MD / AZW / AZW3`（tag 0..6，`MD` 在 tag 4）。
6. **（附带）明确槽向量换算法**：`字段 i 的偏移 = *(int32*)(metadata + 0x10 + 4*i)`；据此更正 `r264_fields.py` 的 `vec@md+0x8` 注解。
7. **（附带）`EbookReaderView.book` 在 offset 0 新增一条静态直证**（Book 元数据的槽 19 偏移直接加在 `self` 上，无基址位移）。
8. 更正 5 条（§2）；未证实 7 条（§3）。

---

## 1. 闭合项

### 1.1 【补证 27 §3.1】`Duration` 的寄存器字序：**word0 = attoseconds(`_low`)，word1 = seconds(`_high`)**

**问题回顾**：补证 27 §3.1 记「`0x10005b778` 传 `x0 = 0x06f05b59d3b20000（5e17）`、`x1 = 0`。判为 `(attoseconds=5e17, seconds=0) = 0.5 秒`，依据只有『值域合理性』……静态不可直证」。

本轮把这条从「值域合理性」升级为「**常数精确性 + 参数位次实测**」，并给出可复算的完整数据流。

#### 1.1.1 常数原文字节（可复算）

`0x10005b768..0x10005b77c`（源：`/tmp/txtr/r277_5b71c.txt`，由 `r260_dump.py 0x10005b71c 0x10005bc00` 生成）：

```
10005b768 mov     x8, #0xd3b20000          ; x8 = 0x00000000d3b20000
10005b76c movk    x8, #0x5b59, lsl #32     ; x8 = 0x00005b59d3b20000
10005b770 movk    x8, #0x6f0,  lsl #48     ; x8 = 0x06f05b59d3b20000
10005b774 mov     x22, x0
10005b778 mov     x0, x8                   ; x0 = 0x06f05b59d3b20000
10005b77c mov     x1, #0x0                 ; x1 = 0
10005b780 mov     x2, #0x0
10005b784 mov     x3, #0x0
10005b788 mov     w4, #0x1
10005b78c ldr     x5, [sp]
10005b790 ldp     x29, x30, [sp, #0x10]
10005b794 and     x29, x29, #0xefffffffffffffff
10005b798 add     sp, sp, #0x20
10005b79c br      x5                        ; 尾调用 async 函数 0x1000ed234
```

算术核对：`0x06f05b59d3b20000 = 500000000000000000 = 5×10^17`。
- 若 word0 是 **attoseconds**：`5e17 × 10^-18 s = 0.5 s`，且**余数恰为 0**（seconds 字正是 `x1 = 0`）——两个寄存器与「0.5 秒」这一常见重试/轮询等待值**同时严丝合缝**。
- 若 word0 是 **seconds**：`5e17 s ≈ 1.58×10^10 年`，`x1 = 0`（attoseconds=0）——无意义。

⇒ **推断（依据极强）**：本镜像里 `Duration` 的内存/寄存器布局为 `[+0x00] = attoseconds`、`[+0x08] = seconds`。

#### 1.1.2 参数位次实测（哪两个寄存器是 Duration、哪个是 tolerance）

被调方不是 `Duration.seconds(_:)`，而是**特化的 `Task.sleep(for:tolerance:clock:)`**（见 §1.1.3）。调用方 4 个整型寄存器 + 1 个 tag 字节的落位由被调方开头**实测**确认：

`0x1000ed234`（`r176_fstarts.json`：起点 0x1000ed234，size `0xa0`，下一函数起点 0x1000ed2d4）：

```
1000ed250 mov     x19, x4                  ; x19 = w4 = Optional tag
1000ed254 mov     x21, x3
1000ed258 mov     x23, x2
1000ed25c mov     x24, x1
1000ed260 mov     x25, x0
...
1000ed29c stp     x25, x24, [x22, #0x28]   ; ctx[0x28] = x0, ctx[0x30] = x1
1000ed2a0 stp     x23, x21, [x22, #0x10]   ; ctx[0x10] = x2, ctx[0x18] = x3
1000ed2a4 and     w8, w19, #0x1
1000ed2a8 strb    w8, [x22, #0x20]         ; ctx[0x20] = tag & 1
```

恢复体（`0x1000ed2d4`，size `0x108`）把这两组按**协议语义**用掉：

```
1000ed35c add     x0, x22, #0x28           ; &ctx[0x28] → 交给 Instant.advanced(by:)
1000ed36c bl      0x100975a88              ; IMPORT $ss15InstantProtocolP8advanced2byx8DurationQz_tFTj
...
1000ed3ac add     x1, x22, #0x10           ; &ctx[0x10] → 交给 Clock.sleep(until:tolerance:) 的 tolerance
1000ed3b4 mov     x0, x8                   ; ctx[0x58] = advanced(by:) 的结果 Instant（until:）
1000ed3d8 b       0x100975f98              ; IMPORT $ss5ClockP5sleep5until9tolerancey7InstantQz_8DurationQzSgtYaKFTj
```

- `ctx[0x10..0x20]`（= 调用方 `x2,x3,x4`）被作为 **`tolerance:`（`Duration?`，3 字 = 2 字 payload + 1 字节 tag）**传出 ⇒ `w4 = 1` = **`.none`（nil）**。
- `ctx[0x28..0x38]`（= 调用方 `x0,x1`）被作为 **`advanced(by:)` 的 `Duration`** 传出 ⇒ **`x0,x1` 就是 `for:` 的 Duration**。

⇒ 因此 §1.1.1 的 `(5e17, 0)` **确实**是「for: 的 Duration 两字」，word0 只能是 attoseconds。

#### 1.1.3 被调方身份：`0x1000ed234` = 特化的 `Clock.sleep(for:tolerance:)`（不是 `Duration.seconds(_:)`）

补证 27 §1.1 把这条链记到「`Clock.sleep(for:tolerance:)` 的内联形态」，本轮补出**职责划分**：

| 角色 | 地址 | 证据 |
|---|---|---|
| 构造 `for:` 的 Duration | 调用方 0x10005b768（常数）/ 0x10005b964（`Double`） | 见 §1.1.1、§1.1.4 |
| 真正被 await 的 async 函数 | `0x1000ed234`（size `0xa0`） | AFP 记录 `0x10097d418`：`rel32=0xff76fe1c → 0x1000ed234`，ctx `0x80` |
| 该函数内部做的事 | `Clock.now` → `InstantProtocol.advanced(by:)` → `Clock.sleep(until:tolerance:)` | 0x1000ed338 / 0x1000ed36c / 0x1000ed3d8 |

即 `0x1000ed234` 的语义等价于 stdlib 的

```swift
// Swift.Clock 扩展（@inlinable，被特化进本镜像）
extension Clock {
  public func sleep(for duration: Duration, tolerance: Duration? = nil) async throws {
    let now = self.now
    let deadline = now.advanced(by: duration)      // ← 用 ctx[0x28] 的 Duration
    try await self.sleep(until: deadline, tolerance: tolerance)  // ← 用 ctx[0x10] 的 Optional<Duration>
  }
}
```

调用方则等价于 `try await Task.sleep(for: .seconds(0.5))`（默认 `clock: = .continuous` 由 `0x10005b734 bl $ss5ClockPss010ContinuousA0VRszrlE10continuousADvgZ` 物化；`tolerance` 显式传 nil，`w4 = 1`）。

#### 1.1.4 同族第二个调用点（1.15 秒）——交叉核对

`0x10005b958..0x10005b9c4`（同一函数 0x10005b71c 的更后面一段）：

```
10005b954 ldr     x20, [x22, #0x28]
10005b958 mov     x8, #0x6666666666666666
10005b95c movk    x8, #0x3ff2, lsl #48      ; x8 = 0x3ff2666666666666 = Double 1.15
10005b960 fmov    d0, x8
10005b964 bl      0x100976130               ; IMPORT $ss8DurationV7secondsyABSdFZ  → Duration(x0,x1)
10005b968 mov     x19, x0
10005b96c mov     x21, x1                   ; 结果两字暂存 x19/x21
10005b974 bl      0x100975fa4               ; IMPORT $ss5ClockPss010ContinuousA0VRszrlE10continuousADvgZ
10005b978 adrp    x8, 0x10097d000
10005b97c add     x8, x8, #0x418            ; 同一个 AFP 记录 0x10097d418
10005b980 ldp     w9, w0, [x8]              ; w0 = ctxSize = 0x80
10005b990 bl      0x1009770c0               ; swift_task_alloc
10005b9ac mov     x0, x19
10005b9b0 mov     x1, x21
10005b9b4 mov     x2, #0x0
10005b9b8 mov     x3, #0x0
10005b9bc mov     w4, #0x1                  ; tolerance = nil
10005b9c0 ldr     x5, [sp]
10005b9c4 ...     br x5 → 0x1000ed234
```

⇒ 两个站点走**同一条 AFP 记录 / 同一个 async 体**，只是 `for:` 的 Duration 来源不同（一处编译期常数、一处 `Duration.seconds(Double)`）。这与「同一函数内两处 `Task.sleep(for:)`」完全吻合，也反证 §1.1.1 的字序结论：若 word0 是 seconds，则 1.15 秒那一处必须出现 `x0 = 1` —— 而这一处 x0 来自 `Duration.seconds` 的返回值，静态看不到具体值，但**常数站点**（0.5 s）已经把字序钉死。

---

### 1.2 【补证 27 §3.2】`0x1000f6018` 的 3 条 AFP 记录、以及它「用 0x10097d348 当自己尺寸来源」的真相

#### 1.2.1 先说结论

- **"用 0x10097d348 当尺寸来源" 不是用它自己的记录，而是用「被调方」`0x1000ed128` 的记录**——这是 Swift async 调用序列的标准形态：`ctxSize = [record+4]` 喂 `swift_task_alloc`，`target = record + rel32` 落进 `x3` 后 `br x3`。所以 0x10097d348 与 0x1000f6018 之间没有"自我引用"的玄机。
- **3 条记录指向同一入口 = 3 个闭包定义被合并成同一个函数体**（编译器合并等价闭包），记录各自保留（因为每条都被 `swift_task_create` 取地址），rel32 因记录自身地址不同而不同。

#### 1.2.2 代码原文（`0x1000f6018`，size `0x70`，`/tmp/txtr/r277_f6018.txt`）

```
1000f6018 orr     x29, x29, #0x1000000000000000
1000f601c str     x23, [sp, #-0x30]!
1000f6020 stp     x21, x19, [sp, #0x8]
1000f6024 stp     x29, x30, [sp, #0x20]
1000f6028 str     x22, [sp, #0x18]
1000f6030 mov     x19, x0                        ; 保存入参 x0
1000f6034 ldp     x21, x20, [x20, #0x10]         ; ★闭包捕获盒（swiftself=x20）取 2 个字
1000f6038 adrp    x23, 0x10097d000
1000f603c add     x23, x23, #0x348               ; ★x23 = 0x10097d348（0x1000ed128 的 AFP 记录）
1000f6040 ldr     w0, [x23, #0x4]                ; ★ctxSize = 0x20  ← 喂 swift_task_alloc
1000f6044 bl      0x1009770c0                    ; swift_task_alloc
1000f6048 mov     x8, x0
1000f604c str     x0, [x22, #0x10]               ; 自己的 ctx[0x10] = 子 ctx
1000f6050 adrp    x9, 0x1000c6000
1000f6054 add     x9, x9, #0x3ac                 ; 恢复点 = 0x1000c63ac
1000f6058 stp     x22, x9, [x0]                  ; 子 ctx[0]=parent, [8]=resume
1000f605c ldrsw   x9, [x23]                      ; ★rel32
1000f6060 add     x3, x9, x23                    ; ★x3 = 0x1000ed128 ← 喂 br
1000f6064 mov     x0, x19                        ; 转发 入参
1000f6068 mov     x22, x8                        ; x22 = 子 ctx（swiftasync）
1000f606c mov     x1, x21                        ; 转发 捕获字 #1
1000f6070 mov     x2, x20                        ; 转发 捕获字 #2
1000f6074 ldp     x29, x30, [sp, #0x20]
1000f6078 ldp     x21, x19, [sp, #0x8]
1000f607c ldr     x23, [sp], #0x30
1000f6080 and     x29, x29, #0xefffffffffffffff
1000f6084 br      x3                             ; 尾调用 0x1000ed128
```

关键点：本函数**不读任何"自己的" AFP 记录**；它读的 `0x10097d348` 是它的**被调方** `0x1000ed128` 的记录（`0x10097d348: e0fd76ff 20000000` → rel32 `0xff76fde0`，+0x10097d348 = `0x1000ed128`，ctx `0x20`）。这与 `0x10005b738`／`0x10005b978` 处 `ldp w9, w0, [x8]` 的手法是同一套（只是那边把两字一起 ldp，这边分了 `ldr w0,[x23,#4]` + `ldrsw x9,[x23]` 两次）。

另一方面，`0x1000f6018` 自己的 ctxSize 由别处的记录声明（3 条记录都写 `0x20`），由 `swift_task_create` 的**运行时**来分配。

#### 1.2.3 3 条记录的字节原文

| 记录地址 | 8 字节原文 | rel32 | 目标 | ctxSize |
|---|---|---|---|---|
| `0x10097d350` | `c88c77ff 20000000` | −8942392 | `0x1000f6018` | `0x20` |
| `0x10097d370` | `a88c77ff 20000000` | −8942424 | `0x1000f6018` | `0x20` |
| `0x10097d378` | `a08c77ff 20000000` | −8942432 | `0x1000f6018` | `0x20` |

相邻的同类（同族）：`0x10097d340` / `0x10097d380` 都指向 `0x1000f5f44`（ctx `0x20`）——**"一条函数对应多条记录"在本镜像里是常态**，0x1000f5f44 也是 2 条。

#### 1.2.4 谁在引用这 3 条记录（`adrp_index.txt` 反查）

| 代码地址 | 所在函数（r176_fstarts） | 引用记录 | 该处指令 |
|---|---|---|---|
| `0x1000c853c` | `0x1000c8334`（size 0x29c） | `0x10097d378` | `add x3, x3, #0x378` → `bl swift_task_create`（0x1000c8550） |
| `0x1000c85a0` | `0x1000c8334` | `0x10097d370` | 同函数内第二个 `swift_task_create` 站点 |
| `0x1000ccfc0` | `0x1000cca88`（size 0x948） | `0x10097d350` | `add x3, x3, #0x350` → `bl swift_task_create`（0x1000ccfc4） |
| `0x10020e918` | `0x10020e6e8`（size 0x25c） | `0x10097d350` | `add x3, x3, #0x350` → `bl swift_task_create`（0x10020e924） |

- **4 个 spawn 站点 → 3 条记录 → 1 个函数体**。其中 `0x10097d350` 一条记录被**两个不同函数**共用 ⇒ 记录不是「每个代码站点一条」，而是「每个闭包函数（定义）一条，取地址处共享」。
- 两处记录目标相同但 rel32 不同（`0xff778cc8` / `0xff778ca8` / `0xff778ca0`），差值与地址差完全吻合（0x350→0x370 差 0x20，rel32 差 −0x20），说明 **rel32 是链接期按记录自身地址算的**，不是复制粘贴。

#### 1.2.5 为什么能合并：捕获盒布局完全一致

同一函数 `0x1000c8334` 内两个站点各自 `swift_allocObject` 出的捕获盒：

```
1000c84ec adrp    x0, 0x100b22000
1000c84f0 add     x0, x0, #0x770                 ; box metadata 0x100b220770
1000c84f4 mov     w1, #0x20                      ; size = 0x20
1000c84f8 mov     w2, #0x7                       ; flags
1000c84fc bl      0x100976ca0                    ; swift_allocObject
1000c8500 mov     x4, x0                         ; → x4 = initialContext
1000c8504 stp     x23, x19, [x0, #0x10]          ; 捕获 2 个字，落在 +0x10/+0x18
...
1000c8550 bl      0x1009770cc                    ; swift_task_create(..., x3=AFP 记录, x4=box)
```

（另一站点见补证 27 §1.2：box metadata `0x100220798`，同样 size 0x20、同样 2 个捕获字。）

而 `0x1000f6018` 只做 `ldp x21, x20, [x20, #0x10]` —— 把捕获盒的 `+0x10`/`+0x18` 当**两个不透明机器字**转发，不做任何类型化访问。⇒ 不同名义类型的盒（`0x100220798` / `0x100b220770`）可以共用一个入口函数体；**推断**：3 个闭包定义因函数体等价而被合并（LLVM `MergeFunctions` 或 Swift 的闭包去重），记录作为「被取地址的数据」各自留了下来。**推断依据**：① 4 站点→3 记录→1 入口的多对一映射；② 一条记录被两个函数共用；③ 入口对捕获内容完全不透明，合并语义安全。

---

### 1.3 【补证 27 §3.3】`0x100049a6c` 内部三层被调函数：全部定性

三个被调方的边界（`r176_fstarts.json`）：`0x100017b38` size `0x184`、`0x10019c810` size `0x2f8`、`0x100030164` size `0x430`，三者都是**函数起点**。调用点（`/tmp/txtr/r277_49a6c.txt`）：

```
100049c84 bl 0x100017b38     ; ①
100049ccc bl 0x10019c810     ; ②
100049d94 bl 0x100030164     ; ③
```

#### 1.3.0 先立一条通用规则：本镜像的「字段槽号」怎么读

本镜像大量用**运行期元数据取字段偏移**（resilient/非冻结布局）：
`ldrsw x8, [<metadata>, #N]` → `add x9, self, x8`。字段槽向量在 **metadata + 0x10** 起，每槽 4 字节（

> **更正**：`r264_fields.py` 打印的 `FieldOffsetVectorOffset=2 (vec@md+0x8)` 把「2 个字」误当「2×4 字节」；实测向量基址是 `md+0x10`（`FieldOffsetVectorOffset * 8`）。
> 反证（两条互相咬合）：① 0x10003019c `ldrsw x8,[BookMd,#0x5c]` → (0x5c−0x10)/4 = **19** = `Book[19] = format`，随后 `ldrb` 读 1 字节枚举 tag；② 0x100049d4c `ldrsw x8,[ViewMd,#0x9c]` → (0x9c−0x10)/4 = **35** = `EbookReaderView[35] = _markedFinished`（`State<Bool>`）。若按 md+0x8 算，两者会落在 `contentPath`(21) 与 `_isVisible`(37) 上，与指令形态矛盾。

**元数据来源**（`0x1001bf3b0` / `0x1000a1a40` 两个 0x14 字节的 stub → `0x10002aad8`）：

```
1001bf3b0 adrp x1, 0x100b73000 ; add x1, x1, #0x880   ; 缓存单元 0x100b730880
1001bf3b8 adrp x2, 0x1009d8000 ; add x2, x2, #0xf2c   ; 描述符 0x1009d8f2c
1001bf3c0 b 0x10002aad8
1000a1a40 adrp x1, 0x100b6e000 ; add x1, x1, #0x7b8   ; 缓存单元 0x100b6e07b8
1000a1a48 adrp x2, 0x1009d7000 ; add x2, x2, #0xd74   ; 描述符 0x1009d7d74
1000a1a50 b 0x10002aad8
10002aad8 mov x8, x0 ; ldr x0,[x1] ; cbz x0, … ; … bl 0x100976eec (swift_getSingletonMetadata)
```

（`swift_getSingletonMetadata` = 单例元数据懒缓存；`r264_fields.py` 在 `0x1009d8f2c` 读出 27 字段 = **Book**，在 `0x1009d7d74` 读出 70 字段 = **EbookReaderView**。）

#### 1.3.1 ① `0x100017b38` = 「把 `EbookReadingState` 用 `JSONEncoder` 编码，写到 `<目录>/printCompatibilityVersion`」

参数（入口 0x100017b38..0x100017b64）：`x0 → x24`、`x20(swiftself) → x26`、`x21 → x25`（x21 被当「已失败标志」反复搬运）。

```
100017b58 mov x25, x21
100017b5c mov x26, x20                 ; swiftself
100017b60 mov x24, x0
100017b64 mov x0, #0x0 ; bl Foundation.URL.Ma        ; URL 元数据
100017b70 ldur x28, [x0, #-0x8]        ; x28 = URL 的 VWT
100017b74 ldr x8, [x28, #0x40]         ; VWT[0x40] = size
100017b78..100017bb4 (两次 __chkstk_darwin 动态栈分配 → x23 / x22 两个 URL 临时槽)
100017bb8 mov x0, #0x0 ; bl Foundation.JSONEncoderCMa ; 类元数据
100017bc0 ldr w1,[x0,#0x30] ; ldrh w2,[x0,#0x34] ; bl swift_allocObject ; bl JSONEncoder.init()
100017bd4 mov x20, x0                  ; x20 = encoder
100017bd8..100017bec 从 [x26+0x20]/[x26+0x40]/[x26+0x00] 拷 0x60 字节到 x29-0xb0
100017bf0 bl 0x10002ab3c               ; → Encodable 见证表(witness table)
100017c08 bl JSONEncoder.encode<A:Encodable>(_:)   ; $s10Foundation11JSONEncoderC6encodeyAA4DataVxKSERzlFTj
100017c1c bl swift_release             ; 释放 encoder
100017c20 cbnz x25, 0x100017c98        ; x25 != 0 → 直接返回（不写文件）
100017c2c bl URL.deletingLastPathComponent()        ; 取父目录 → x23
100017c30 adrp x8, 0x1009aa000 ; add x8, x8, #0x590 ; sub x8, x8, #0x20  → 0x1009aa570
100017c3c orr x1, x8, #0x8000000000000000
100017c44 mov x0, #0x1b ; movk x0, #0xd000, lsl #48 ; → 0xD00000000000001B（长度 0x1B = 27）
100017c50 bl URL.appendingPathComponent(_:)         ; 目录 + "printCompatibilityVersion" → x22
100017c64 mov x0, x22 ; mov w1, #0x1                ; options = .atomic(1)
100017c78 bl Foundation.Data.write(to:options:)     ; ★落盘
100017c94 bl 0x1000283d0                            ; 释放 Data 临时
```

- 字面量实读：`0x1009aa570` = `"printCompatibilityVersion"`（25 字符）+ 2 个 NUL，共 **27 字节 = 0x1B** ⇒ 长度字段对得上（`0xD000000000000000 | 字节数`，指针 `|0x8000000000000000` 是 Swift 永生字符串的 `_object` 标记位，且该指针比文本起点小 **0x20**，两处同形）。
- 载荷是 `x26` 的 **0x60 字节**结构体（`0x100017bd8` 起 6 条 `ldp/stp` 拷贝 0x60）——与 `EbookReadingState` 的 0x60 尺寸吻合。
- `0x10002ab3c`（0x40 B）= `swift_getWitnessTable` 懒缓存（`adrp x0,0x10097a610; x1=0x100b1f2c0; bl swift_getWitnessTable`）。
- **中文定性**：把阅读状态序列化成一个叫 `printCompatibilityVersion` 的旁路文件，写在传入 URL 所在目录下。**推断**（依据：文件名 + 载荷是整套 state + `Data.write(atomic)`）：这是「阅读状态快照/兼容性打印」的调试或迁移用途，而不是正常进度落盘（正常进度落盘见"进度写入"系列笔记）。

#### 1.3.2 ② `0x10019c810` = 「本地化文案选择器」：`zh-Hans` 直接返中文，否则走 `NSBundle.localizedStringForKey:value:table:`

参数 3 对（入口 0x10019c810..0x10019c840）：`x0/x1` → `x24/x25`（串 A）、`x2/x3` → `x19` / `[sp+0x10]`（串 B）、`x4/x5` → `[sp]`（串 C，可空）。返回 `x0/x1`（串）。

调用方实参（`0x100049c94..0x100049cc8`）：

```
100049c94 adrp x8,0x1009b2000 ; add x8,x8,#0x9d0 ; sub x8,x8,#0x20   ; → 0x1009b29b0
100049ca0 adrp x9,0x1009b2000 ; add x9,x9,#0xa10 ; sub x9,x9,#0x20   ; → 0x1009b29f0
100049cac orr x1, x8, #0x8000000000000000
100049cb0 orr x3, x9, #0x8000000000000000
100049cb4 mov x0,#0x39 ; movk x0,#0x1000,lsl #48      ; 长度 0x39 = 57
100049cbc mov x2,#0x40 ; movk x2,#0xd000,lsl #48      ; 长度 0x40 = 64
100049cc4 mov x4,#0x0 ; mov x5,#0x0                   ; 串 C = 缺省
100049ccc bl 0x10019c810
```

长度与原文**逐字节对上**（本轮实读）：

| 实参 | 长度字 | 文本起点 | 实测字节 |
|---|---|---|---|
| 串 A | `0x39` = 57 | `0x1009b29b0+0x20 = 0x1009b29d0` | `阅读位置保存失败，请检查设备存储空间。`（57 B） |
| 串 B | `0x40` = 64 | `0x1009b29f0+0x20 = 0x1009b2a10` | `Unable to save reading position. Check available device storage.`（64 B） |

（`0x1009b29b0` 本身是同一串池里的另一条字面量 `"reader.epub.autoScrollSpeed"`（缺省值 key，旁边 0x1009b2990 是 `"reader.epub.autoReadingInterval"`）；两个 `-0x20` 偏移同形，属编译器指针对 `_object` 的固定偏置，**偏置本身的 ABI 由来未证实**，但「指针+0x20 = 文本起点」由两处长度精确吻合佐证。）

函数体骨架：

```
10019c844 adrp x8,0x100b6a000 ; ldr x8,[x8,#0x930] ; cmn x8,#0x1 ; b.ne 懒初始化(swift_once 0x10018af4)
10019c854 mov x27,#0x687a ; movk #0x482d,lsl16 ; movk #0x6e61,lsl32 ; movk #0x73,lsl48
             → x27 = 0x00736e61482d687a = "zh-Hans"  ★
10019c874 bl swift_getKeyPath(0x10097fda8) ; bl Observation.ObservationRegistrar.access(&x23, kp)
10019c8c4 ldrb w26,[x23,#0x10]         ; @Observable 属性 #1（Bool，位于 +0x10）
10019c8d0 bl swift_getKeyPath(0x10097fdd0) ; access(...) ; 10019c8f8 ldr x21,[x23,#0x18]  ; 属性 #2（String，+0x18）
10019c908 bl 0x10018aafc               ; (x1 = 该 Bool) → 返回一个 String（x0/x1）
10019c91c cmp x20,x27 ; ccmp x26,x8,#0 ; b.eq 0x10019c948    ; 与该串逐字比较（smol 判别式 -0x1900000000000000 = 长度 7）
10019c940 bl _stringCompareWithSmolCheck(_:expecting:)       ; 比 "zh-Hans"
10019c944 tbz w0,#0x0, 0x10019c980     ; 不是 zh-Hans → 查表
10019c948 mov x0,x25 ; bl swift_bridgeObjectRetain
10019c958 mov x0,x24 ; mov x1,x25 ; … ret  ; ★返回串 A（中文）
10019c980 (非中文路径) 懒初始化全局 0x100b6a938 → x24 = [0x100b72a70]（一个类/字典实例）
10019c998 ldr x8,[x24,#0x10] ; cbz x8, …            ; 空则退回
10019c9a8 bl swift_bridgeObjectRetain
10019c9c8 bl 0x10018c6c0              ; Dictionary.index(forKey:)（含 _stringHash 调用）
10019c9d0 ldr x8,[x24,#0x38] ; ldr x8,[x8,x0,lsl #3]  ; 取到命中的 NSString
10019c9f0 ldp x22,x21,[sp]            ; 串 C
10019c9f8 cbnz x21, …                 ; 串 C 非空用 C，否则用串 B（x19/x25）
10019ca1c bl String._bridgeToObjectiveC()   (×2)
10019ca3c mov x0,#0x6f4c ; movk #0x6163,lsl16 ; movk #0x696c,lsl32 ; movk #0x617a,lsl48
10019ca4c mov x1,#0x6c62 ; movk #0x65,lsl16 ; movk #0xeb00,lsl48
             → 小串 "Localiza"+"ble" = "Localizable"（table 名）★
10019ca78 bl objc_msgSend(recv, sel, keyNSString, valueNSString, @"Localizable")
10019ca80 bl objc_retainAutoreleasedReturnValue
10019ca9c bl String._unconditionallyBridgeFromObjectiveC(_:)  ; 回转 Swift String
10019caac b 0x10019c958               ; 统一出口：返回 (x24, x25)
```

- `x1 = [0x100b64ee8]` → 选择器字符串实读 = **`localizedStringForKey:value:table:`**。
- ⇒ **定性**：`0x10019c810(zh: String, en: String, override: String?) -> String`。语义：当前语言是 `zh-Hans` 就返回 `zh`；否则先用一个字典（键由 `@Observable` 的「语言/方言」属性经 `0x10018aafc` 映射而来）查一遍，再落到 `NSBundle.localizedStringForKey:value:table:`，`value = override ?? en`、`table = "Localizable"`。
- 这同时解释了补证 27 §3.3 里那句「疑为本地化/插值字符串构造」——**是本地化，不是插值**；实参 `x0 = 0x1000000000000039` / `x2 = 0xD000000000000040` 不是整数，是 Swift 大字符串的「长度|标志」字。

#### 1.3.3 ③ `0x100030164` = 「当前阅读进度（Double, 0…1）」：PDF 与非 PDF 两条算式

输出在 `d0`；`self` 在 `x20`（入口 `0x100030180 mov x19, x20`）。全函数只有 `self` 一个输入（**没有形参**，见 §2 更正）。

**(a) 前置守卫 + 文档格式判别（0x100030184..0x100030258）**

```
100030184 bl 0x10002fe8c          ; = _publication.wrappedValue?.sections.count ?? 0（补证 27 §1.4）
100030188 fmov d8, xzr            ; 初值 0.0
10003018c cmp x0,#0x1 ; b.lt 0x100030568        ; 章节数为 0 → 直接 return 0.0
100030194 mov x0,#0x0 ; bl 0x1001bf3b0          ; Book 元数据
10003019c ldrsw x8,[x0,#0x5c]     ; = 槽 19 = Book.format 的运行期偏移
1000301a0 ldrb w8,[x19, x8]       ; 取 1 字节枚举 tag
1000301a4..100030230 分派：tag → rawValue 字符串
100030248 bl _stringCompareWithSmolCheck(_:expecting:)  ; 与 "PDF" 比较
100030258 tbz w21,#0x0, 0x100030300             ; 不等 → 非 PDF 分支
```

tag → rawValue 实读（立即数拼 ASCII，`w0` 小端）：

| tag | 立即数拼串 | 字符串 | 长度字 |
|---|---|---|---|
| 0 | `0x00545854` | `"TXT"` | `-0x1d00…`（3） |
| 1 | —（**直接跳 0x10003025c**，比较被常量折叠为真） | `"PDF"` | — |
| 2 | `0x42555045` | `"EPUB"` | `-0x1c00…`（4） |
| 3 | `0x49424f4d` | `"MOBI"` | `-0x1c00…`（4） |
| 4 | `0x0000444d` | `"MD"` | `-0x1e00…`（2） |
| 5 | `0x00575a41` | `"AZW"` | `-0x1d00…`（3） |
| else | `0x33575a41` | `"AZW3"` | `-0x1c00…`（4） |

（长度字规律实测：`0x20 − 字符数` 置于最高字节，例：`"MD"`→`0x1e`、`"TXT"`→`0x1d`、`"EPUB"`→`0x1c`。）
⇒ **`Book.format` 是 7 值字符串枚举，rawValue 依次 `TXT / PDF / EPUB / MOBI / MD / AZW / AZW3`**（`MD` 在 tag 4；与「PDF 与 Markdown」主题直接相关）。

**(b) PDF 分支（0x10003025c..0x1000302fc）**

```
100030260 bl 0x1000a1a40                      ; EbookReaderView 元数据
100030264 ldrsw x8,[x0,#0x4c] ; add x8,x19,x8 ; 槽 15 = _state（0x68 B 结构）
10003026c..100030288 拷 0x68 字节到 sp+0x190
10003028c bl 0x1000260c8(0x100b6eca0, 0x10097bed0)   ; 取泛型实参类型
1000302a8 bl SwiftUI.State.wrappedValue(x8=sp+0x230, self=x20=sp+0x190)  ; → EbookReadingState（0x60 B）
1000302cc ldr x21,[sp,#0x2d0]                 ; = wrappedValue + 0x10（Int64）
1000302d4 bl 0x10002fe8c                      ; 再取 sections.count
1000302e0 cmp x21,#0x1 ; b.lt 0x100030568     ; index < 1 → return 0.0
1000302e8 adds x8,x21,#0x1 ; b.vs 0x100030590 ; 溢出 → brk #1（陷阱）
1000302f0 ucvtf d0,x8 ; ucvtf d1,x0 ; fdiv d0,d0,d1    ; (index+1)/count
1000302fc b 0x10003055c                       ; 去夹取
```

**(c) 非 PDF 分支（0x100030300..0x100030470）+ 汇合段（0x100030474..0x100030568）**

```
100030304 bl 0x1000a1a40 ; 10003030c ldrsw x8,[x0,#0x3c] ; 槽 11 = _publication（0x98 B 结构）
100030314..100030340 拷 0x98 字节到 sp+0x190
100030344..100030354 bl 0x1000260c8(0x100b6ec98, 0x10097bec8)
100030360 bl State.wrappedValue               ; → Optional<EbookPublication>（0x90 B）
100030390 bl 0x100029538                      ; 补证 27 §1.4.1 的 Optional 判空（返回 1 = nil）
100030394 cmp w0,#0x1 ; b.eq 0x100030474      ; nil → 跳到汇合段
1000303c4 ldrsw x8,[x21,#0x4c] ; …            ; 再取 _state → wrappedValue → 拷到 x29-0x90
100030428 bl 0x100028350(state+0x10, &_state) ; （0x58 B，未读）
100030438 bl 0x10002aa54                      ; = 0x60 字节 state 的 destroy（释放 +0x38/+0x58 两个 String）
100030444 bl 0x1000251e0(state, &publication) ; （0x288 B，未读）→ 返回 (x0, x1)
100030448 mov x20,x0 ; mov x22,x1
100030464 bl 0x100029a38(sp+0x230, 0x100b790680, 0x100988b70)
100030470 tbz w22,#0x0, 0x100030588           ; x1 最低位 == 0 → 提前返回 fmov d8,x20（不夹取）
100030474 (汇合) ldrsw x8,[x21,#0x4c] ; … _state → wrappedValue → 两份拷贝
1000304e0 ldr d0,[sp,#0xe0] ; scvtf d8,d0     ; d8 = Double(state+0x10)   ← 按整数位模式装载再 scvtf
100030538 ldr d0,[sp,#0x148] ; fadd d8,d0,d8  ; d8 += Double(state+0x18)
100030544 bl 0x10002fe8c                      ; sections.count
100030548 scvtf d0,x0 ; 10003054c fdiv d0,d8,d0            ; 和 / count
100030550 fcmp d0,#0.0 ; fmov d1,xzr ; fcsel d0,d1,d0,ls  ; max(0, ·)
10003055c fmov d1,#1.0 ; fcmp d0,d1 ; fcsel d8,d1,d0,gt   ; min(1, ·)
100030568 fmov d0,d8 ; 恢复现场 ; ret
100030590 brk #0x1                            ; 整数溢出陷阱（x21+1）
```

**可直接实现的伪代码**：

```swift
extension EbookReaderView {
  /// 0x100030164：当前阅读进度，落在 0…1
  func currentProgress() -> Double {
    let sectionCount = self._publication.wrappedValue?.sections.count ?? 0   // 0x10002fe8c
    if sectionCount < 1 { return 0.0 }                                       // 0x100030190

    if self.book.format.rawValue == "PDF" {                                  // 槽 19；tag==1 折为恒真
      let st = self._state.wrappedValue                                      // 槽 15，EbookReadingState(0x60)
      let i = st.field0x10                                                   // Int64
      if i < 1 { return 0.0 }
      return min(1.0, Double(i + 1) / Double(sectionCount))                  // 0x1000302f0 + 0x10003055c
    } else {
      if self._publication.wrappedValue != nil {                             // 槽 11 + 0x100029538
        // 0x100028350 / 0x1000251e0 / 0x1000283a8 三处未读；返回 (Double 位模式, valid 位)
        if let p = earlyPath() { return p }                                  // 0x100030470 → 0x100030588（不夹取）
      }
      let st = self._state.wrappedValue
      var acc = Double(st.field0x10)                                         // 0x1000304e0
      acc += Double(st.field0x18)                                            // 0x100030538
      return min(1.0, max(0.0, acc / Double(sectionCount)))                   // 0x100030548..0x100030564
    }
  }
}
```

**旁证 / 交叉验证**：
- `0x10002aa54` 不是 getter 而是 **destroy**：`ldr x0,[x0,#0x38]; bl swift_bridgeObjectRelease; ldr x0,[x19,#0x58]; bl swift_bridgeObjectRelease; ret x19` ⇒ `EbookReadingState` 在 **+0x38、+0x58** 各有一个 `String`（与 0x60 尺寸、与「+0x50 处有 1 字节」并存的布局相容）。
- `State<Value>` 在本镜像里的体积 = `sizeof(Value) + 8`（`_publication` 槽 0x98 = 0x90+8；`_state` 槽 0x68 = 0x60+8）⇒ **`EbookReadingState` 实测 0x60 字节**、`Optional<EbookPublication>` 为 0x90 字节，与任务书「EbookReadingState 0x60」一致。
- 调用点把 `fmov d0, #1.0` 放在**条件跳转之前**（见 §2 更正 1），说明 `1.0` 是「另一条路径的返回值」，语义正是「已完成 ⇒ 进度置满」。

---

### 1.4 【补证 27 §3.4】槽 `0x9c`（index 35）= `_markedFinished`（`State<Bool>`），并补齐 `0x100049a6c` 的 5 处槽读

`0x100049a6c` 里 `x25` 装的是 **EbookReaderView 元数据**（由 `0x1000a1a40` 取），因此每一条 `ldrsw x8,[x25,#N]` 都是「取第 (N−0x10)/4 个字段的偏移」。5 处全表：

| 指令 | N | 槽号 (N−0x10)/4 | 字段名 | 类型 |
|---|---|---|---|---|
| `100049b88 ldrsw x8,[x25,#0x3c]` | 0x3c | 11 | `_publication` | `State<Optional<EbookPublication>>`（0x98 槽） |
| `100049c30 ldrsw x8,[x25,#0x4c]` | 0x4c | 15 | `_state` | `State<EbookReadingState>`（0x68 槽） |
| `100049cd0 ldrsw x8,[x25,#0x58]` | 0x58 | 18 | `_errorMessage` | `String`（随后 `stp x0,x1,[x19,#0x8]` 写入 0x10019c810 的返回值） |
| `100049d40 ldrsw x8,[x25,#0x18]` | 0x18 | 2 | `onProgressChange` | 闭包（`x24` 保存其上下文） |
| `100049d4c ldrsw x8,[x25,#0x9c]` | 0x9c | **35** | **`_markedFinished`** | `State<Bool>` |

`_markedFinished` 的类型指针 `0x1009eb240` 与 `_showMarks`(19)/`_showBookmarks`(21)/`_showContents`(22)/`_readerReady`(25)/`_isVisible`(34)/`_finishAnimationVisible`(36) **同一 `typeptr`**，即同一 `State<Bool>` 类型参数 —— 这就是补证 27 看到的「`State<Bool>` getter」两字读法的来源。

⇒ **补证 27 §3.4 闭合**：槽 0x9c = `_markedFinished`。

---

### 1.5 【附带】`EbookReaderView.book` 在 `self+0`：一条新的静态直证（闭合 26 §3.2 的一半）

`0x100030194..0x1000301a0` 用 **Book** 元数据的槽 19 偏移直接加在 `self`（`x19`）上，中间**没有**任何 `add x19, #K` 位移：

```
100030194 mov x0,#0x0 ; bl 0x1001bf3b0       ; Book 元数据
10003019c ldrsw x8,[x0,#0x5c]                ; Book.format 偏移
1000301a0 ldrb w8,[x19, x8]                  ; self[Book.format 偏移]
```

同一函数后面又用 **EbookReaderView** 元数据的槽 15 偏移加在**同一个 `x19`** 上（0x100030264）。同一基址既能吃 Book 的字段偏移、又能吃 View 的字段偏移，唯一自洽解释是 **`book` 是 View 的第 0 个存储字段（offset 0）**；`r264_fields.py 0x1009d7d74` 也把 `book` 列在 `[ 0]`。

⇒ 26 轮 §3.2 从「强推断」升级为「**编译器没有插入基址位移** ⇒ offset 0（静态直证；运行期直证仍需设备侧）」。

---

## 2. 更正

1. **更正补证 27 §3.3 对 `0x100030164` 形参的判断**（原文：「吃 `d0 = 1.0` + `x20 = self`，疑为进度置满」）。
   实测：`0x100030164` 函数体**从未读入参 `d0`**（首条相关指令是 `0x100030188 fmov d8, xzr`；其后所有 `d0` 都是先写后读）。调用点 `0x100049d88 fmov d0, #1.0` 位于条件跳转之前：

   ```
   100049d84 ldrb    w8, [x19, #0x8]              ; 某个 Bool / Optional tag
   100049d88 fmov    d0, #1.00000000              ; ← 为“跳过调用”的那条路径预置返回值
   100049d8c tbnz    w8, #0x0, 0x100049d98        ; tag != 0 → 跳过
   100049d90 mov     x20, x24
   100049d94 bl      0x100030164                  ; 只有 tag == 0 才算进度
   100049d98 …（后续）
   ```
   ⇒ 语义应为 **`let p = flag ? 1.0 : view.currentProgress()`**（编译器把 1.0 提前放进 `d0` 供分支用）。「进度置满」的结论成立，但**不是形参**，是调用方的三目常量。
2. **更正 `r264_fields.py` 的槽向量注解**（该脚本输出 `FieldOffsetVectorOffset=2 (vec@md+0x8)`）：字段槽向量基址应为 **`md+0x10`**（`FieldOffsetVectorOffset` 单位是 8 字节字）。反证见 §1.3.0（Book 槽 19 = `format`、View 槽 35 = `_markedFinished`，两条独立咬合）。
3. **更正补证 27 §3.3 对 `0x10019c810` 的定性**（原文：「疑为本地化/插值字符串构造」）：是**本地化**（`localizedStringForKey:value:table:` + `"Localizable"` 表 + `zh-Hans` 短路），**无字符串插值**；实参 `x0 = 0x1000000000000039` / `x2 = 0xD000000000000040` 不是数量而是 Swift 大字符串的「长度|标志」字（0x39 = 57 = 中文串字节数，0x40 = 64 = 英文串字节数，均已逐字节核对）。
4. **补正补证 27 §3.1 的证据等级**：由「值域合理性（推断）」升级为「**常数精确性 + 参数位次实测**」——§1.1.1/§1.1.2。结论方向与 27 一致（attoseconds 在 word0）。
5. **补正补证 27 §3.2 的提问前提**：`0x1000f6018` **没有**用「自己的」AFP 记录取尺寸；它读的 `0x10097d348` 是被调方 `0x1000ed128` 的记录（§1.2.2）。「取尺寸来源」一问因此不成立（不是自我引用，是普通 async 调用序列）。

---

## 3. 未证实 / 待验证

**本轮新增（7 条）**

1. **`Duration` 字序的「stdlib 侧」确认**：本镜像不含 libswiftCore，`$ss8DurationV7secondsyABSdFZ` 是 chained-fixup bind（导入，无实现）。本轮结论建立在「常数 5e17 = 0.5 s 的精确性 + `for:`/`tolerance` 参数位次实测」上，**若设备上 libswiftCore 的 `Duration` 布局与此相反，则说明该站点源码写的是 `Duration(seconds: 5e17)`**（物理上不可能）。⇒ 仍需动态或换机器读 libswiftCore 直证。
2. **大字符串 `_object` 指针「文本起点 − 0x20」的 ABI 由来**：两处字面量同形（0x1009b29b0→文本 0x1009b29d0；0x1009b29f0→文本 0x1009b2a10），长度字与文本字节数精确吻合，但「为什么减 0x20」未证。**未证实**（不影响 §1.3.2 的文本认定）。
3. **`0x100030164` 非 PDF 分支的三个被调未读体**：`0x100028350`（0x58 B，入参 `(state+0x10, &_state)`）、`0x1000251e0`（0x288 B，入参 `(state, &Optional<EbookPublication>)`，返回 `(x0 = Double 位模式, x1 含 valid 位)`）、`0x1000283a8`（0x28 B）。⇒ 非 PDF 早期返回路径（`0x100030470 tbz` → `0x100030588 fmov d8,x20`）的算式未定。**未证实**。
4. **`0x10018aafc`（0x1e0 B）未读体**：`0x10019c810` 用它把 `@Observable` 的某个 `Bool`（对象 `+0x10`）映射成一个语言串（随后与 `"zh-Hans"` 比较）。猜测是「是否简体中文/界面语言」映射表，但**未读体**。
5. **`EbookReadingState` 字段表**：本轮只从代码读出「+0x10 Int64、+0x18 Int64、+0x38 String、+0x58 String、+0x50 有 1 字节、总长 0x60」——字段名未取（需对该类型上下文描述符跑 `r264_fields.py`）。
6. **§1.2 的「3 个闭包被合并」是推断**（依据：4 站点→3 记录→1 入口、记录被两个函数共用、入口对捕获完全不透明）。未从编译器选项/符号表取得直接证据。
7. **`0x100017b38` 的入参语义**：`x0`（→`x24`）被交给 `URL.deletingLastPathComponent()` 的链路，判为「输入 URL」；`x21`（→`x25`）非 0 时跳过写盘，判为「失败/错误标志」。二者均为**推断**（依据调用序与 `cbnz`），未见形参名。

**27 轮 §3 遗留对账**

| 27 §3 编号 | 事项 | 本轮状态 |
|---|---|---|
| §3.1 | `Duration` 寄存器字序 | **本轮闭合**（§1.1，附 4 条证据；残留在未证实 1） |
| §3.2 | 3 条 AFP 记录 + 尺寸来源 | **本轮闭合**（§1.2；合并机制为推断，见未证实 6）；并更正前提（§2-5） |
| §3.3 | `0x100049a6c` 内部三层 | **本轮闭合**（§1.3：①落盘快照 ②本地化选择器 ③进度计算器；①的 URL/标志语义、③的三个小子函数残留，见未证实 3/7） |
| §3.4 | 槽 `0x9c` 字段名 | **本轮闭合** = `_markedFinished`（§1.4） |
| §3.5 | `0x100029538` spare bits 来源 | **未动** |
| 26 §3.2 | `book` offset 0 | **半闭合**：新增静态直证（§1.5），运行期仍缺 |
| 26 §3.5 | `0x1001a50d0` / `0x100038be0` | **未动** |
| 26 §3.6 / §3.7 | 编译器微观测 / Book 27 字段运行期偏移 | **部分**：本轮给出「槽向量 = md+0x10+4i」的换算规则（§1.3.0），可用来把任何 `ldrsw [md,#N]` 立刻翻成字段名 |

---

## 4. 附：脚本与复算清单

### 4.1 本轮落盘（`/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r287_30164.txt` | `0x100030164..0x100030594`（267 条）★ 进度计算器全量 |
| `r287_17b38.txt` | `0x100017b38..0x100017cbc`（96 条）★ JSON 快照落盘 |
| `r287_19c810.txt` | `0x10019c810..0x10019cb08`（189 条）★ 本地化选择器 |

（本轮无自定义 python 脚本；用 `r260_dump.py` / `r268_afp.py` / `r264_fields.py` / 内联 python 读原始字节 / `r176_fstarts.json` 边界 / `adrp_index.txt` 反查。）

### 4.2 复算命令

```
cd /tmp/txtr
python3 r268_afp.py 0x10097d330 0x10097d340 0x10097d348 0x10097d350 0x10097d370 0x10097d378 0x10097d380
python3 r260_dump.py 0x100030164 0x100030594      # 进度计算器
python3 r260_dump.py 0x100017b38 0x100017cbc      # JSON 快照落盘
python3 r260_dump.py 0x10019c810 0x10019cb08      # 本地化选择器
python3 r260_dump.py 0x10002aa54 0x10002aa84      # State destroy（+0x38/+0x58 两个 String）
python3 r260_dump.py 0x10002aad8 0x10002ab08      # 单例元数据懒缓存
python3 r260_dump.py 0x1000260c8 0x10002610c      # __swift_instantiateConcreteTypeFromMangledName
python3 r264_fields.py 0x1009d8f2c                # Book 27 字段（format = [19]）
python3 r264_fields.py 0x1009d7d74                # EbookReaderView 70 字段（book=[0] _publication=[11] _state=[15] _errorMessage=[18] _markedFinished=[35]）
rg -n 'ldrsw\s+x\d+, \[x(25|19|24|23|21|20|26), #0x[0-9a-f]+\]' r277_49a6c.txt   # 0x100049a6c 的 5 处槽读
rg -n '10097d3(48|50|70|78)|10097d418' adrp_index.txt                          # 4 站点引用 3 记录
python3 - <<'EOF'   # 字面量长度实测
B=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); base=0x100000000
for va in (0x1009b29d0,0x1009b2a10,0x100aa570):
    o=va-base; e=B.index(b'\x00',o); print(hex(va), e-o, B[o:e].decode('utf8','replace'))
EOF
python3 - <<'EOF'   # 函数边界（唯一可信 = r176_fstarts.json）
import json,bisect
fs=json.load(open('/tmp/txtr/r176_fstarts.json'))
for a in (0x100030164,0x100017b38,0x10019c810,0x1000f6018,0x1000ed234,0x1000ed2d4,0x10002aa54,0x10002aad8):
    i=bisect.bisect_right(fs,a)-1
    print(hex(a),hex(fs[i]),hex(fs[i+1]),hex(fs[i+1]-fs[i]),fs[i]==a)
EOF
```

### 4.3 关键字节证据（可复现）

```
0x10097d350: c88c77ff 20000000   → 0x1000f6018  ctx 0x20
0x10097d370: a88c77ff 20000000   → 0x1000f6018  ctx 0x20
0x10097d378: a08c77ff 20000000   → 0x1000f6018  ctx 0x20
0x10097d340: 048c77ff 20000000   → 0x1000f5f44  ctx 0x20（同族，2 条）
0x10097d348: e0fd76ff 20000000   → 0x1000ed128  ctx 0x20（0x1000f6018 的被调）
0x10097d418: 1cfe76ff 80000000   → 0x1000ed234  ctx 0x80（Clock.sleep(for:tolerance:) 特化）
0x1009aa570: "printCompatibilityVersion\0\0"   27 B = 0x1B
0x1009b29d0: "阅读位置保存失败，请检查设备存储空间。"  57 B = 0x39
0x1009b2a10: "Unable to save reading position. Check available device storage."  64 B = 0x40
0x100ab73fd: "localizedStringForKey:value:table:\0"
0x1009d8f2c  Book 27 字段，[19]=format；0x1009d7d74 EbookReaderView 70 字段，[0]=book [11]=_publication [15]=_state [18]=_errorMessage [35]=_markedFinished
```

### 4.4 收尾

- 成稿字节数：**45213 字节**（`wc -c /var/minis/shared/vreader-re/PDF与Markdown-补证28.md`，收尾实测）。
- 本轮闭合：**5 条**（27 §3.1 Duration 字序 / 27 §3.2 AFP 3 记录与尺寸来源 / 27 §3.3 三个被调函数定性 / 27 §3.4 槽 0x9c 字段名 / 26 §3.2 半条：book offset 0 静态直证）；
  **更正 5 条**；**未证实 7 条**（本轮新增，含 4 条不影响主结论的残留）。
- 下一轮建议（按性价比）：
  ① `0x1000251e0`（0x288 B，吃 `(state, Optional<EbookPublication>)` 返回 `(Double, valid)`）——把 `0x100030164` 非 PDF 分支的算式补完，直接服务「进度写入」主线；
  ② `EbookReadingState` 的 15 字段表（用 §1.3.0 的换算规则 + `r264_fields.py`，一次拿全：+0x10/+0x18/+0x38/+0x58/+0x50 分别叫什么）；
  ③ `0x100049a6c` 里 `0x100049d98 blr x27`（实参 `(0,1)`、`x20 = x21`）与 `0x100049db4 blr x8`（实参 `x0 = x23, x1 = x22`）两个闭包调用的落点（`onProgressChange` 就在槽 2，`0x100049d40` 读它）；
  ④ 26 §3.5 的 `0x1001a50d0` / `0x100038be0` 仍未读。

（全文完。所有结论均可由 §4.2 的命令在 `/tmp/txtr` 复算。）
