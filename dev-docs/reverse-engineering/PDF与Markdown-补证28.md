# PDF 与 Markdown 补证 28（第 287 轮）

> 轮次：287。承接 `PDF与Markdown-补证27.md`（第 277 轮）§3「未证实 / 待验证」前两条。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；只能推断的写「推断」并给依据；矛盾单列 §2；未证实单列 §3。
> 本文为**进行中**草稿，每有结论即追加。

## 0. 结论速览（进行中）

（占位，收尾时回填）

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

（草稿继续追加中）
