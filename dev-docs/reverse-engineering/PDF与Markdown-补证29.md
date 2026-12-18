# PDF 与 Markdown 补证 29（第 289 轮）

> 轮次：289。承接 `PDF与Markdown-补证28.md`（第 287 轮）§4.4「下一轮建议」①（`0x1000251e0` 补完非 PDF 早返算式）与 ②（`EbookReadingState` 字段表），并顺带做 ③（`0x100049a6c` 闭包落点）④（`0x10018aafc` 未读体）。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；只能推断的写「推断」并给依据；矛盾单列 §2；未证实单列 §3。
> 成稿：闭合 **7** 条、更正 **6** 条、未证实 **6** 条（详见 §2 / §3）。

---

## 0. 结论速览

1. **（闭合 28 §3.3 主条）`0x1000251e0` 全解**：签名 = `(EbookLocation, Optional<EbookPublication>) -> (x0 = Double 位模式, w1 = isNil 位)`，语义是「**EPUB 打印源（printSources）线性映射进度**」：

   ```swift
   func printSourceProgress(_ loc: EbookLocation, _ pub: EbookPublication?) -> Double? {
     let sources = pub?.printSources                       // ← 关键：读的是 printSources（@0x88），不是 sections
     guard let sources, !sources.isEmpty else { return nil }   // 0x10002520c / 0x100025214
     let pos = clamp01(loc.chapterFraction ?? loc.fraction)    // 0x10002521c..0x10002525c
     let hit = sources.filter { $0.section == loc.section }    // 0x100025278..0x10002533c
                    .sorted { $0.member < $1.member }          // 0x100025374 → 0x100018508
     guard let el = hit.last(where: { $0.start <= pos }) ?? hit.first else { return nil }  // 0x10002539c..0x1000253d4
     return (Double(el.originalSection) + clamp01((pos - el.start) / el.length)) / Double(sources.count)
   }
   ```
   7 条依据（§1.1）：入参实为 **`&EbookLocation`**（不是整个 state，§2-1）、元素类型 = **`EPUBPrintSource`**（8 字段，size 0x50）、filter 比较字 = `EPUBPrintSource.section`、排序键 = `.member`、倒扫键 = `.start`、除数 = `.length`、基数 = `Double(.originalSection)`。
2. **（闭合 28 §3.3 附带）`0x100028350` / `0x1000283a8` 定性**：前者 = **`EbookLocation.initializeWithCopy`（0x41 B 逐字段拷贝 + retain fragment）**，后者 = **只释放 `fragment._object`（+0x28）的局部 destroy**；二者在 0x100030164 里成对出现（retain → … → release），不是「进度算式」的一部分。
3. **（闭合 28 §3.5 = 27 §3.5）`0x100029538` 的「spare bits 来源字段」**：该 0x18 B 助手的 6 条指令与 **`EbookPublication` VWT 的 `getEnumTagSinglePayload`（`0x10002669c`）头部逐指令同形**，读的字是 **`[x0, #0x08]`**；对 `Optional<EbookPublication>` 来说 +0x08 = **`title._object`**（title@0 是 String，object 在 +8）。⇒ 「返回 1 ⇒ nil」保留，来源字段 = **title 的 `_object` 字**。
4. **（闭合 28 §3.4 = 主攻 ②）`EbookReadingState` 字段表全解（3 字段 + 运行期偏移 + VWT）**：
   `printCompatibilityVersion: Int?` @0x00（payload@0、tag@0x08）、`location: EbookLocation` @0x10、`bookmarks: [EbookBookmark]` @0x58；**sizeof = stride = 0x60**（VWT 直读）；md = 0x100b1f2c0，VWT = 0x100b1f258。全字段类型/名字来自 FieldDescriptor 0x100aa2464，偏移来自 md+0x10 的槽向量（唯一模式 `[0, 0x10, 0x58]`）。
5. **（附带）同一轮把四个相关类型的描述符/元数据/偏移一次取全**：`EbookLocation`（5 字段，size 0x41 / stride 0x48）、`EbookPublication`（12 字段，size 0x90）、`EbookSection`（2 字段，size 0x20）、`EPUBPrintSource`（8 字段，size 0x50）、`EbookBookmark`（4 字段）。
6. **（附带）`Optional<EbookPublication>` = 0x90 B 不靠 tag 字节**：`EbookPublication` VWT 的 `extraInhabitants = 0x7fffffff`（指针富余位），所以 Optional 与 payload 同尺寸；`State<Optional<EbookPublication>>` 槽 = 0x98 = 0x90 + 8 ✓。
7. **（更正 6 条，§2）** 其中最关键两条：28 §1.3.3 把 `0x1000251e0` 的入参写成 `(state, &publication)` 应为 `(&location, &publication)`；28 §1.3.3 把 `state+0x58` 说成 String 应为 `[EbookBookmark]` 数组。

---

## 1. 闭合项

### 1.1 【闭合 28 §3.3】`0x1000251e0`（0x288 B）= EPUB 打印源进度映射器

边界（`r176_fstarts.json` 唯一可信）：起点 `0x1000251e0`，下一函数 `0x100025468`，size **0x288**。全量反汇编落盘 `/tmp/txtr/r289_251e0.txt`（`python3 r260_dump.py 0x1000251e0 0x100025468`，161 条指令）。

#### 1.1.1 两个调用点与实参

| 调用点 | 所在函数（r176） | 实参 |
|---|---|---|
| `0x100030444` | `0x100030164`（size 0x430，当前进度计算器） | `x0 = x29-0x90`、`x1 = sp+0x190` |
| `0x10020fb34` | `0x10020f45c`（size 0x7d0） | `x0 = x29-0xa0`、`x1 = x19+0xa0` |

第二个调用点（`/tmp/txtr/r289_20fb34.txt`）读得最清楚：

```
10020fb2c sub     x0, x29, #0xa0        ; &EbookLocation 临时
10020fb30 add     x1, x19, #0xa0        ; &Optional<EbookPublication>（同一对象的 +0xa0 处）
10020fb34 bl      0x1000251e0
10020fb38 tbz     w1, #0x0, 0x10020fbd8 ; x1 bit0 == 0 ⇒ 采用 x0（有效）
10020fb3c ldr     x8, [x19, #0xc0]      ; 失效路径：0xa0+0x20 = sections
10020fb40 ldr     x20, [x8, #0x10]      ; sections.count
10020fb44 add     x0, x19, #0xa0
10020fb48 bl      0x100028094           ; Optional 的 destroy/置 nil
```

- `x19+0xc0` = publication + **0x20** = `sections`（见 §1.4 的 FOV），`ldr x20,[x8,#0x10]` = Swift Array 缓冲区的 **count@+0x10** ⇒ 这里证实「`sections` 是 Array，count 在 buffer+0x10」。
- 返回值约定：**`x0` = Double 的位模式（`fmov x0, d0`）、`w1` bit0 = 1 表示 nil**（`10002541c mov x0,#0 ; mov w1,#1`）。

#### 1.1.2 第一个调用点的实参纠正（关键，见 §2-1）

`0x100030164` 的 prologue 决定了 x29 = 最终 sp + 0x3e0（`stp d9,d8,[sp,#-0x50]!` + `add x29, sp, #0x40` + `sub sp, sp, #0x3a0`），因此：

```
100030410 ldp q0,q1,[sp,#0x160] ; stp q0,q1,[x29,#-0x70]   ; → sp+0x370
100030418 ldrb w8,[sp,#0x180]   ; sturb w8,[x29,#-0x50]    ; → sp+0x390
100030420 ldp q1,q0,[sp,#0x140] ; stp q1,q0,[x29,#-0x90]   ; → sp+0x350
```

`_state.wrappedValue` 落在 **sp+0x130**（`100030400 add x23,sp,#0x130`，`100030404 add x8,sp,#0x130` 是 `State.wrappedValue` 的间接返回槽）。所以被搬走的区间是 `wrappedValue + 0x10 .. +0x50`（0x41 B = `EbookLocation`），目的地 **sp+0x350**；随后：

```
10003043c sub     x0, x29, #0x90     ; = sp+0x350（EbookLocation 的副本）
100030440 add     x1, sp, #0x190     ; Optional<EbookPublication>
100030444 bl      0x1000251e0
```

⇒ **arg0 = `&EbookLocation`（state 的 +0x10 字段），不是 `&EbookReadingState`**。

#### 1.1.3 逐段反汇编（带注释）

**(a) 守卫：printSources 非空**

```
100025208 ldr     x8, [x1, #0x88]      ; ★ Optional<EbookPublication>+0x88 = printSources（Array 缓冲指针）
10002520c cbz     x8, 0x10002541c      ; 0 ⇒ 返回 (0.0, nil)
100025210 ldr     x22, [x8, #0x10]     ; ★ buffer+0x10 = count（Swift Array 布局）
100025214 cbz     x22, 0x10002541c     ; 空数组 ⇒ 返回 nil
100025218 mov     x19, x0              ; x19 = &EbookLocation
```

**(b) 起点归一化：`clamp01(chapterFraction ?? fraction)`**

```
10002521c ldrb    w9, [x0, #0x18]      ; ★ location+0x18 = chapterFraction 的 Optional tag
100025220 cmp     w9, #0x1
100025224 b.ne    0x100025230          ; tag != 1（= .some）→ 取 payload
100025228 ldr     x9, [x19, #0x8]      ; .none → 回退 location.fraction（Double @0x08）
10002522c b       0x100025234
100025230 ldr     x9, [x19, #0x10]     ; chapterFraction payload（Double @0x10）
100025234 mov     x10, #0x7ff0000000000000   ; 指数掩码
100025238 fmov    d8, xzr              ; 默认 0.0
10002523c bics    xzr, x10, x9         ; x10 & ~x9 == 0 ⇒ 指数位全 1（Inf/NaN）
100025240 b.eq    0x100025260          ; ⇒ 直接取 0.0
100025244 fmov    d0, x9
100025248 fmov    d1, xzr
10002524c fmov    d2, #1.00000000
100025250 fcmp    d0, d2
100025254 fcsel   d2, d2, d0, gt       ; min(1, ·)
100025258 fcmp    d0, #0.0
10002525c fcsel   d8, d1, d2, ls       ; max(0, ·) → d8
```

⇒ `d8 = (NaN/±Inf ⇒ 0.0) else clamp01(chapterFraction ?? fraction)`。这一段同时**直接印证**了 `EbookLocation` 的布局（判定 tag 在 loc+0x18、payload 在 loc+0x10、fraction 在 loc+0x08），与 §1.3 的 FOV `[0, 8, 0x10, 0x20, 0x30]` 完全咬合。

**(c) 过滤：`filter { $0.section == loc.section }`（元素 stride 0x50）**

```
100025260 mov     x26, #0x0            ; 起始下标
100025264 add     x23, sp, #0x60       ; 元素临时槽（0x50 B）
100025268 add     x24, x8, #0x20       ; ★ 元素数据基址 = buffer+0x20
10002526c adrp    x20, 0x100b1d000
100025270 ldr     x20, [x20, #0x970]   ; x20 = __swiftEmptyArrayStorage
100025274 mov     w25, #0x50           ; ★ stride = 0x50
100025278 madd    x8, x26, x25, x24    ; x8 = &src[i]
10002527c mov     x9, x26              ; j = i
100025280 cmp     x9, x22
100025284 b.hs    0x10002544c          ; 越界 → brk #1
100025288 ldr     q0, [x8]
10002528c str     q0, [sp, #0x60]
100025290 ldp     q0, q1, [x8, #0x10]
100025294 ldp     q2, q3, [x8, #0x30]
100025298 stp     q2, q3, [x23, #0x30]
10002529c stp     q0, q1, [sp, #0x70]  ; 整元素拷入临时槽
1000252a0 adds    x26, x9, #0x1
1000252a4 b.vs    0x100025450          ; 溢出 → brk #1
1000252a8 ldr     x10, [sp, #0x78]     ; ★ 元素 +0x18 = EPUBPrintSource.section
1000252ac ldr     x11, [x19]           ; ★ location +0x00 = EbookLocation.section
1000252b0 cmp     x10, x11
1000252b4 b.eq    0x1000252cc          ; 命中 → 追加
1000252b8 add     x9, x9, #0x1         ; j++
1000252bc add     x8, x8, #0x50
1000252c0 cmp     x26, x22
1000252c4 b.ne    0x100025280
1000252c8 b       0x100025360          ; 扫描完 → 退出
```

命中后的「追加」块：

```
1000252cc add     x0, sp, #0x60
1000252d0 add     x1, sp, #0x10
1000252d4 bl      0x1000298f8          ; = 0x10002883c(dst=sp+0x10, src=&tmp, md=0x100b1edc8)
1000252d8 mov     x0, x20
1000252dc bl      0x100977000          ; swift_isUniquelyReferenced_nonNull_native
1000252e0 stur    x20, [x29, #-0x78]
1000252e4 tbnz    w0, #0x0, 0x100025304
1000252e8 ldr     x8, [x20, #0x10]
1000252ec add     x1, x8, #0x1
1000252f0 sub     x20, x29, #0x78
1000252f4 mov     w0, #0x0
1000252f8 mov     w2, #0x1
1000252fc bl      0x100197ee4          ; Array 扩容（_reserveCapacityAssumingUniqueBuffer 路）
100025300 ldur    x20, [x29, #-0x78]
100025304 ldp     x27, x8, [x20, #0x10]   ; x27 = count, x8 = capacity
100025308 add     x21, x27, #0x1
10002530c cmp     x27, x8, lsr #1
100025310 b.hs    0x100025340
100025314 str     x21, [x20, #0x10]    ; count += 1
100025318 madd    x8, x27, x25, x20
10002531c ldr     q0, [sp, #0x60]
100025320 str     q0, [x8, #0x20]      ; ★ 目的元素 = array+0x20+count*0x50（再次印证 +0x20 数据区）
100025324 ldp     q0, q1, [sp, #0x70]
100025328 ldp     q2, q3, [x23, #0x30]
10002532c stp     q2, q3, [x8, #0x50]
100025330 stp     q0, q1, [x8, #0x30]
```

⇒ 因为「命中就追加、之后继续扫到末尾」，这是 **`filter`**（不是 find-first）。

**(d) 排序：`sorted { $0.member < $1.member }`**

```
100025360 str     x20, [sp, #0x60]
100025364 mov     x0, x20
100025368 bl      0x100977048          ; swift_retain
10002536c add     x0, sp, #0x60        ; ★ inout 数组
100025370 mov     x21, #0x0            ; 错误寄存器预置 0
100025374 bl      0x100018508          ; Array.sort(by:) 特化（0x17c B）
100025378 cbnz    x21, 0x100025454     ; 有错误 → swift_errorRelease + release + brk #1
10002537c mov     x0, x20
100025380 bl      0x100977030          ; swift_release
```

`0x100018508` 的身份判据（`/tmp/txtr/r289_18508.txt`）：

```
100018528 ldr     x22, [x0]                       ; 数组缓冲
100018530 bl      swift_isUniquelyReferenced_nonNull_native
100018554 bl      $ss22_minimumMergeRunLengthyS2iF  ; ★ stdlib _minimumMergeRunLength ⇒ Swift 稳定排序
100018584 add     x8, x22, #0x70                  ; element[1] 基址（0x20 + 0x50）
100018598 add     x8, x8, #0x50                   ; stride 0x50
1000185b0 ldr     x13, [x12, #0x20]               ; ★ element[i]  +0x20 = member
1000185b4 ldur    x14, [x12, #-0x30]              ; ★ element[i-1]+0x20 = member
1000185b8 cmp     x13, x14
1000185bc b.ge    0x100018594                     ; 升序：a >= b 就不动
```

⇒ **按 `EPUBPrintSource.member` 升序**（不是按 start、也不是按 section）。

**(e) 倒扫 + 公式**

```
100025384 ldr     x0, [sp, #0x60]      ; 排序后的数组
100025388 ldr     x8, [x0, #0x10]      ; count
10002538c mov     w9, #0x50
100025390 madd    x9, x8, x9, x0       ; array + count*0x50
100025394 add     x11, x9, #0x68       ; ★ = element[count-1] + 0x98 = element[count] + 0x48
100025398 add     x10, x8, #0x1
10002539c subs    x10, x10, #0x1       ; 倒扫计数器
1000253a0 b.eq    0x1000253c0          ; 走完 → 用 element[0]
1000253a4 sub     x9, x11, #0x50       ; x9 = &element[k] + 0x48
1000253a8 ldur    d9, [x11, #-0x58]    ; ★ d9 = element[k] + 0x40 = .start
1000253ac fcmp    d9, d8
1000253b0 mov     x11, x9
1000253b4 b.hi    0x10002539c          ; start > pos → 继续往前找
1000253b8 sub     x8, x9, #0x38        ; ★ x8 = &element[k] + 0x10 = &originalSection
1000253bc b       0x1000253d0
1000253c0 cbz     x8, 0x100025418      ; 空数组（退化）→ release + nil
1000253c4 add     x8, x0, #0x30        ; element[0] + 0x10
1000253c8 ldr     d9, [x0, #0x60]      ; ★ element[0] + 0x40 = .start
1000253cc add     x9, x0, #0x68        ; element[0] + 0x48
1000253d0 ldr     d10, [x9]            ; ★ d10 = +0x48 = .length
1000253d4 ldr     d11, [x8]            ; ★ d11 = +0x10 = .originalSection（整型）
1000253d8 bl      0x100977030          ; swift_release
1000253dc mov     w1, #0x0             ; ★ valid
1000253e0 fsub    d0, d8, d9           ; pos - start
1000253e4 fdiv    d0, d0, d10          ; / length
1000253e8 fmov    d1, #1.00000000
1000253ec fcmp    d0, d1
1000253f0 fcsel   d1, d1, d0, gt       ; min(1, ·)
1000253f4 fcmp    d0, #0.0
1000253f8 fmov    d0, xzr
1000253fc fcsel   d0, d0, d1, ls       ; max(0, ·)
100025400 scvtf   d1, d11              ; Double(originalSection)
100025404 fadd    d0, d0, d1
100025408 ucvtf   d1, x22              ; ★ Double(printSources.count)（x22 是过滤前的原始计数）
10002540c fdiv    d0, d0, d1
100025410 fmov    x0, d0
100025414 b       0x100025424
100025418 bl      0x100977030          ; swift_release
10002541c mov     x0, #0x0
100025420 mov     w1, #0x1             ; ★ nil
100025424 ldp/ldp/… add sp, sp, #0x140 ; 尾声
10002544c brk     #0x1                 ; filter 越界
100025450 brk     #0x1                 ; 下标溢出
100025454 mov     x0, x21
100025458 bl      0x100976e14          ; swift_errorRelease
10002545c ldr     x0, [sp, #0x60]
100025460 bl      0x100977030          ; swift_release
100025464 brk     #0x1
```

**可直接实现的伪代码（Swift）**：

```swift
extension EbookLocation {
  /// 0x1000251e0：EPUB 打印源线性映射的阅读进度，落在 0…1（除 0 除法由 length 保证）
  func printSourceProgress(publication pub: EbookPublication?) -> Double? {
    guard let pub, let sources = pub.printSources, !sources.isEmpty else { return nil }
    let pos = (loc.chapterFraction ?? loc.fraction)   // 再经 clamp01，NaN/Inf ⇒ 0
    let posClamped: Double = {
      let v = loc.chapterFraction ?? loc.fraction
      if !v.isFinite { return 0 }
      return min(1, max(0, v))
    }()
    let hit = sources.filter { $0.section == loc.section }
                     .sorted { $0.member < $1.member }
    guard let el = hit.last(where: { $0.start <= posClamped }) ?? hit.first else { return nil }
    let inner = min(1, max(0, (posClamped - el.start) / el.length))
    return (Double(el.originalSection) + inner) / Double(sources.count)
  }
}
```

#### 1.1.4 元素类型 = `EPUBPrintSource`（8 字段，0x50 B）

判据链（三条独立咬合）：

1. `0x1000298f8` 把第 3 个参数写成 `adrp x2, 0x100b1e000 ; add x2, x2, #0xdc8` → **0x100b1edc8**，而 0x100b1edc8 正是 `md[-8] = 0x100000000b1ed60`（VWT 0x100b1ed60）+ kind=0x200 的元数据，追到描述符 **0x1009d7620 = `EPUBPrintSource`**（`r289_meta.py` / `r264_fields.py`）。
2. EPUBPrintSource 的 `initializeWithCopy`（VWT+0x10 = `0x10002883c`）retain 的两个字在 `+0x08` 和 `+0x38`（`0x10002886c` / `0x100028874`），与「`path: String @0`（object@+8）、`readingPath: String @0x30`（object@+0x38）」完全对上。
3. 该 VWT 的 SIZE/STRIDE = **0x50 / 0x50**（`0x100b1ed60+0x40/0x48`），与 0x1000251e0 里 `mov w25,#0x50`、`add x8,x8,#0x50` 一致。

| # | 字段名 | 类型（mangled） | 偏移（FOV = `[0,0x10,0x18,0x20,0x28,0x30,0x40,0x48]`） | 本函数用法 |
|---|---|---|---|---|
| 0 | `path` | `SS` = String | 0x00（object@0x08） | — |
| 1 | `originalSection` | `Si` = Int | **0x10** | `ldr d11,[x8]` → `scvtf`（积分基数） |
| 2 | `section` | `Si` = Int | **0x18** | `filter` 比较字（对 `location.section`） |
| 3 | `member` | `Si` = Int | **0x20** | `sort(by:)` 比较字 |
| 4 | `count` | `Si` = Int | 0x28 | —（本函数未用） |
| 5 | `readingPath` | `SS` = String | 0x30（object@0x38） | — |
| 6 | `start` | `Sd` = Double | **0x40** | 倒扫键 `fcmp d9,d8` |
| 7 | `length` | `Sd` = Double | **0x48** | 除法分母 |

元数据：desc 0x1009d7620（flags 0x51 = Struct，NumFields 8，FOVOff 2，Fields 0x100aa21a4）、md **0x100b1edc8**、VWT **0x100b1ed60**（destroy 0x100028814、initWithCopy 0x10002883c、SIZE/STRIDE 0x50、flags 0x02030007、extraInhabitants 0x7fffffff）。

#### 1.1.5 三个被调辅助的定性

| 地址 | 大小 | 身份 | 依据 |
|---|---|---|---|
| `0x1000298f8` | 0x34 | **EPUBPrintSource 拷贝包装**：`0x10002883c(x0 = dst, x1 = src, x2 = md 0x100b1edc8)` 后返回 dst | `r289_298f8.txt` 全 11 条 |
| `0x10002883c` | 0x4c | **EPUBPrintSource.initializeWithCopy**（VWT+0x10 = 0x2883c） | VWT `0x100b1ed60+0x10`，且 retain 目标 = +0x08/+0x38 |
| `0x100018508` | 0x17c | **Array.sort(by:) 特化**（`_minimumMergeRunLength` + 插入排序前缀 + 归并），升序键 = 元素 +0x20 | 见 §1.1.3(d) |
| `0x100197ee4` | 0x24 | **Array 扩容/唯一化**（`_reserveCapacityAssumingUniqueBuffer` 路，x3 = 旧缓冲，x4 = `_swift_release`） | `r289_197ee4.txt`：`ldr x3,[x20]; ldr x4,[x4,#0xbe0] (=_swift_release); bl 0x100198d94; str x0,[x20]` |

#### 1.1.6 与 `0x100030164` 非 PDF 分支的关系（28 §1.3.3 的算式补齐）

把 28 §1.3.3 的伪代码替换成（**唯一改动**：早返路径的表达式已确定）：

```swift
extension EbookReaderView {
  /// 0x100030164
  func currentProgress() -> Double {
    let n = self._publication.wrappedValue?.sections.count ?? 0     // 0x10002fe8c（§1.1.7）
    if n < 1 { return 0.0 }                                        // 0x100030190
    if self.book.format.rawValue == "PDF" {                         // 槽 19；tag==1 折叠为恒真
      let st = self._state.wrappedValue
      let i = st.location.section          // ← 见 §2-3：这里读的其实是 location.section（0x10 偏移）
      if i < 1 { return 0.0 }
      return min(1.0, Double(i + 1) / Double(n))
    }
    if 0x100029538(&self._publication.wrappedValue) == 1 {          // 0x100030390（= nil，§1.5）
      goto fallback
    }
    let st = self._state.wrappedValue
    if let p = st.location.printSourceProgress(publication: self._publication.wrappedValue) {
      return p                                                      // 0x100030470 → 0x100030588，不再夹取
    }
  fallback:
    let st = self._state.wrappedValue
    var acc = Double(st.location.section)                           // 0x1000304e0（scvtf，整数）
    acc += Double(st.location.fraction)                             // 0x100030538
    return min(1.0, max(0.0, acc / Double(n)))                      // 0x100030548..0x100030564
  }
}
```

> 说明：`st.location.section` / `st.location.fraction` 与 28 里的「`st.field0x10` / `st.field0x18`」是同一批槽（state+0x10 起就是 `EbookLocation`），本轮只是补上了**字段名**（§1.3）。

#### 1.1.7 旁证：`0x10002fe8c` 的 `sections.count` 现在能落到字段名

`0x10002fe8c`（size 0x2d8）在 `0x100030004 mov x8, sp` 处把 `State.wrappedValue` 的**间接返回槽设为 sp+0x00**，因此后面：

```
100030064 ldr     x19, [sp, #0x20]      ; ★ publication.sections（FOV[2] = 0x20，Array 缓冲指针）
100030068 ldr     x8, [sp, #0x88]       ; ★ publication.printSources（FOV[11] = 0x88）
10003011c mov     x0, x19
100030120 bl      swift_bridgeObjectRetain
…
10003013c ldr     x20, [x19, #0x10]     ; ★ buffer+0x10 = count
100030144 bl      swift_bridgeObjectRelease
100030148 mov     x0, x20               ; 返回 count
```

⇒ 28 §1.3.3 里「非 PDF 分支 = `_publication?.sections.count ?? 0`」**从推断升级为直证**，且第一次给出了 `sections` = **EbookPublication 第 2 字段 @0x20**。

---

### 1.2 【闭合 28 §3.3 附带】`0x100028350`（0x58 B）= `EbookLocation.initializeWithCopy`；`0x1000283a8`（0x28 B）= 只释放 `fragment` 的局部 destroy

全量反汇编 `/tmp/txtr/r289_28350.txt`（30 条，两函数连号）：

```
100028350 stp/…/add x29,sp,#0x10
10002835c mov     x19, x1
100028360 ldr     q0, [x0]            ; src+0x00 16B  = section + fraction
100028364 str     q0, [x1]
100028368 ldr     x8, [x0, #0x10]     ; chapterFraction payload
10002836c ldrb    w9, [x0, #0x18]     ; chapterFraction tag
100028370 strb    w9, [x1, #0x18]
100028374 str     x8, [x1, #0x10]
100028378 ldp     x9, x8, [x0, #0x20] ; fragment String（x9=count/flags，x8=_object）
10002837c stp     x9, x8, [x1, #0x20]
100028380 ldr     q0, [x0, #0x30]     ; pdfPoint CGPoint（16B）
100028384 ldrb    w9, [x0, #0x40]     ; pdfPoint tag
100028388 strb    w9, [x1, #0x40]
10002838c str     q0, [x1, #0x30]
100028390 mov     x0, x8
100028394 bl      swift_bridgeObjectRetain   ; ★ retain [src+0x28] = fragment._object
100028398 mov     x0, x19             ; 返回 dst
10002839c ldp x29,x30 / ldp x20,x19 / ret
1000283a8 stp x20,x19 / stp x29,x30 / add x29,sp,#0x10
1000283b4 mov     x19, x0
1000283b8 ldr     x0, [x0, #0x28]     ; ★ 只取 +0x28
1000283bc bl      swift_bridgeObjectRelease
1000283c0 mov     x0, x19 ; ret（传回原指针）
```

- 逐字段拷贝的偏移序列 `0x00(16) / 0x10(8) / 0x18(1) / 0x20(16) / 0x30(16) / 0x40(1)` = **0x41 字节 5 字段**，与 `EbookLocation` 的 FOV `[0, 8, 0x10, 0x20, 0x30]` 及 VWT SIZE=**0x41**/STRIDE=**0x48** 三重吻合（`/tmp/txtr/…`：`EbookLocation` md 0x100b1e7f8 / VWT 0x100b1e790，见 §1.3 表）。
- 注意 `EbookLocation` 没有 VWT 级别的独立 `initializeWithCopy` 调用点被用到——调用方直接调了特化体 `0x100028350`（VWT+0x10 = `0x1000267d4` 是另一个通用体）。
- 调用点配对（证明是 retain/release 平衡对）：

```
100030428 add x0, x23, #0x10   ; = &wrappedValue+0x10 = &location
10003042c add x1, sp, #0x60    ; dst 临时
100030430 bl  0x100028350      ; retain fragment
100030434 add x0, sp, #0x130
100030438 bl  0x10002aa54      ; 原 state 副本的 destroy（release +0x38/+0x58）
…
100030468 add x0, x23, #0x10
10003046c bl  0x1000283a8      ; ★ 对应 release（同一 +0x28 字）
```

`0x100028350` 在镜像里还有 **55** 个其他调用点（`rg -c 'bl\s+0x100028350\b' full.asm` = 56，含本处），前 10 条：`0x10001740c / 0x100017dd4 / 0x10002501c / 0x100025028 / 0x1000250a0 / 0x10002517c / 0x1000258a8 / 0x10002ef40 / 0x100030430 / 0x100032a28`，全部是「拷一份 EbookLocation」的语义（与之配对的 `0x1000283a8` 有 **62** 处，`rg -c`）。

---

### 1.3 【闭合 28 §3.4 / 主攻 ②】`EbookReadingState` 字段表（3 字段，0x60 B，全解）

#### 1.3.1 描述符定位

`r289_findtype.py`（新脚本，4 字节相对指针反查）在 0x10097a420 处找到字符串 `"EbookReadingState"`，其唯一合法引用者：

```
nameField@0x1009d7730  -> desc 0x1009d7728  flags=0x51 kind=0x11
   Fields=0x100aa2464 NumFields=3 FOVOff=2
```

（另一处 `desc 0x10097a40c flags=0xc` 是 __swift5_typeref 区里的垃圾命中，`r264_fields.py` 会打印出 `NumFields=1869570629` 这类无意义值 ⇒ 已排除。）

`r264_fields.py 0x1009d7728`：

```
[ 0] flags=0x2  name=printCompatibilityVersion  typeptr=0x100a5cf2c raw="53 69 53 67 00 00"  = "SiSg" ⇒ Int?
[ 1] flags=0x2  name=location                   typeptr=0x1009ea5f4 raw="01 87 cd fe ff"     = relptr → 0x1009d737c (EbookLocation)
[ 2] flags=0x2  name=bookmarks                  typeptr=0x1009eaa26 raw="53 61 79 01 06 ce fe ff 47 53 67" = "Say"(Array) + relptr → 0x1009d7830 + "G" + "Sg"
```

- **关键读法**：`53 69 53 67` 不是 `Si`（Int），而是 **`SiSg` = `Optional<Int>`**（`Sg` = Optional 后缀）。这解释了 16 字节宽：`{payload@0, tag@8}`。
- `bookmarks` 的类型串 `Say<relptr>G Sg` = **`Optional<Array<EbookBookmark>>`**，元素描述符 **0x1009d7830 = `EbookBookmark`**（4 字段 `id / location / label / createdAt`，见 §1.4.4；它是 `Optional<Array>`，同样 8 字节靠 extra inhabitants）。

#### 1.3.2 元数据与偏移槽（FOV）

`r289_meta.py` / 直接按 u32 反查（描述符地址 − 0x100000000 作为 32 位字搜索，命中处 md = 命中地址 − 8，且 md[0] == 0x200）：

| 项 | 值 |
|---|---|
| 描述符 | **0x1009d7728**（flags 0x51，Fields 0x100aa2464，NumFields 3，FOVOff 2） |
| 元数据 md | **0x100b1f2c0**（`md[0] = 0x200` = Struct） |
| 槽向量基址 | **md + 0x10 = 0x100b1f2d0**（FOVOff × 8） |
| 槽向量内容 | `[0x0, 0x10, 0x58]` |
| 交叉验证 | 该 12 字节模式 `00000000 10000000 58000000` 在整个镜像里**唯一**命中 0x100b1f2d0（`r289` 内联扫描，见 §4.2） |
| VWT | **0x100b1f258**（`md[-8] = 0x20000000b1f258`） |

#### 1.3.3 字段表

| # | 字段名 | 类型 | 运行期偏移 | 证据 |
|---|---|---|---|---|
| 0 | `printCompatibilityVersion` | `Int?`（16 B：payload@+0, tag@+8） | **+0x00** | FOV[0]；`0x10002a048` 拷 `ldr x8,[x1]` + `ldrb w8,[x1,#8]`（字节 tag 单独拷） |
| 1 | `location` | `EbookLocation`（0x41 B，stride 0x48） | **+0x10** | FOV[1]；`0x100028350` 从 state+0x10 起逐字段拷 0x41 B；`0x1000283a8` 释放 state+0x38 = loc+0x28 = `fragment._object` |
| 2 | `bookmarks` | `[EbookBookmark]?`（8 B，Array 靠 extra inhabitants 表达 nil） | **+0x58** | FOV[2]；`0x10002a098 ldr x20,[x1,#0x58]` + `swift_bridgeObjectRetain`；destroy 里 `ldr x0,[x19,#0x58]; bl swift_bridgeObjectRelease` |

内嵌 `EbookLocation` 的二级偏移（由 `0x10002a048` 的拷贝序直接读出）：

| 绝对偏移（state 内） | EbookLocation 内偏移 | 字段 | 指令证据（0x10002a048） |
|---|---|---|---|
| +0x10 | 0x00 | `section` (Int) | `ldr q0,[x1,#0x10]; str q0,[x0,#0x10]`（与 fraction 一起 16B） |
| +0x18 | 0x08 | `fraction` (Double) | 同上 |
| +0x20 | 0x10 | `chapterFraction` payload (Double) | `ldr x8,[x1,#0x20]; str x8,[x0,#0x20]` |
| +0x28 | 0x18 | `chapterFraction` tag (UInt8) | `ldrb w8,[x1,#0x28]; strb w8,[x0,#0x28]` |
| +0x30 | 0x20 | `fragment` (String?，16 B) | `ldp x8,x0,[x1,#0x30]` + `retain x0`(= +0x38) |
| +0x40 | 0x30 | `pdfPoint` (CGPoint) | `ldr q0,[x1,#0x40]; str q0,[x19,#0x40]` |
| +0x50 | 0x40 | `pdfPoint` tag (UInt8) | `ldrb w8,[x1,#0x50]; strb w8,[x19,#0x50]` |
| +0x58 | — | `bookmarks` | `ldr x20,[x1,#0x58]; str x20,[x19,#0x58]; retain` |

#### 1.3.4 尺寸与 destroy 证据

VWT 0x100b1f258 直读（`r289` 内联 u64 扫描）：

```
+0x00 0x001000000002b868  initializeBufferWithCopyOfBuffer
+0x08 0x001000000002a020  destroy
+0x10 0x001000000002a048  initializeWithCopy
+0x18 0x001000000002a0bc  assignWithCopy
+0x20 0x001000000002a160  initializeWithTake
+0x28 0x001000000002a17c  assignWithTake
+0x30 0x001000000002a200  getEnumTagSinglePayload
+0x38 0x005000000002a248  storeEnumTagSinglePayload
+0x40 0x0000000000000060  ★ SIZE  = 0x60
+0x48 0x0000000000000060  ★ STRIDE= 0x60
+0x50 0x7fffffff02030007  flags=0x02030007, extraInhabitants=0x7fffffff
```

destroy 两处（**同一对偏移**，二次确认 +0x38 / +0x58）：

```
10002a020 mov x19,x0
10002a030 ldr x0,[x0,#0x38] ; bl swift_bridgeObjectRelease
10002a038 ldr x0,[x19,#0x58]
10002a044 b   0x100976d00                        ; 尾调 swift_bridgeObjectRelease
```
```
10002aa54 mov x19,x0
10002aa64 ldr x0,[x0,#0x38] ; bl swift_bridgeObjectRelease   ; ← 28 §1.3.3 引用的那一个
10002aa6c ldr x0,[x19,#0x58] ; bl swift_bridgeObjectRelease
10002aa74 mov x0,x19 ; ret                               ; 返回原指针（in-place destroy）
```

- 第二处 `+0x58` 的 `swift_bridgeObjectRelease` 对 **Array 同样成立**（Swift Array 的缓冲对象就是靠它释放）——所以 28 把它当「第二个 String」是**只看指令形态的误判**，见 §2-2。
- `State<EbookReadingState>` 槽 = 0x68 = 0x60 + 8 ✓（28 已证），本轮由 SIZE=0x60 直证闭合。


---

### 1.4 【附带】同一批取全的 5 张类型表（描述符 / 元数据 / VWT / FOV / 字段名）

定位方法（本轮新脚本 `r289_findtype.py` + `r289_meta.py`，见 §4）：
1. 在二进制里找类型名字符串（`EbookReadingState` 0x10097a420、`EbookLocation` 0x100979365、`EbookPublication` 0x100979330、`EbookSection` 0x1009797a4）；
2. 扫 4 字节相对指针 `A + s32(A) == 名字串` ⇒ `desc = A - 8`（TypeContextDescriptor 的 `Name` 在 +0x08）；
3. 再扫 **32 位**（不是 64 位！本镜像的元数据里描述符指针写成低 32 位，高 32 位是 fixup 元数据）`0x1009xxxx` 的出现位置，取 `md = 命中地址 - 8`，要求 `md[0] ∈ {0x200,0x201,0x202}`（kind）；槽向量 = `md + FOVOff*8`。

#### 1.4.1 `EbookLocation`（desc 0x1009d737c）

| 项 | 值 |
|---|---|
| desc | 0x1009d737c（flags 0x51，NumFields 5，FOVOff 2，Fields 0x100aa1f30） |
| md / VWT | **0x100b1e7f8** / **0x100b1e790** |
| SIZE / STRIDE | **0x41 / 0x48**（VWT+0x40/+0x48） |
| flags / extra | 0x02030007 / 0x7ffffffe |
| FOV | `[0x0, 0x8, 0x10, 0x20, 0x30]` |

| # | 名字 | 类型 | 偏移 |
|---|---|---|---|
| 0 | `section` | `Si` = Int | 0x00 |
| 1 | `fraction` | `Sd` = Double | 0x08 |
| 2 | `chapterFraction` | `SdSg` = `Double?` | 0x10（tag@0x18） |
| 3 | `fragment` | `SSSg` = `String?` | 0x20（object@0x28，16 B 靠 extra inhabitants 表 nil） |
| 4 | `pdfPoint` | `So7CoreF…` = `CGPoint?` | 0x30（tag@0x40） |

- VWT witnesses：destroy 0x1000267cc、initWithCopy 0x1000267d4、assignWithCopy 0x100026828、initWithTake 0x1000268a4、assignWithTake 0x1000268c8、getEnumTagSinglePayload 0x10002692c、storeEnumTagSinglePayload 0x100026988。
- 与 26/27 轮「`EbookLocation` 0x41B 5 字段：section@0 / fraction@8 / chapterFraction@0x10 / fragment@0x20 / pdfPoint@0x30」**完全一致**（本轮补上 md/VWT/SIZE 直读）。

#### 1.4.2 `EbookPublication`（desc 0x1009d7320，12 字段）

| 项 | 值 |
|---|---|
| md / VWT | **0x100b1e6a8** / **0x100b1e640** |
| SIZE / STRIDE | **0x90 / 0x90** |
| extraInhabitants | **0x7fffffff** ⇒ `Optional<EbookPublication>` 与 payload 同尺寸 0x90（无 tag 字节） |
| FOV | `[0x0, 0x10, 0x20, 0x28, 0x29, 0x30, 0x40, 0x50, 0x58, 0x68, 0x78, 0x88]` |

| # | 名字 | 类型（mangled 首字节） | 偏移 |
|---|---|---|---|
| 0 | `title` | `SS` = String | 0x00（object@0x08） |
| 1 | `author` | `SS` = String | 0x10 |
| 2 | `sections` | `Say…G` = `[EbookSection]` | **0x20** |
| 3 | `fixedLayout` | `Sb` = Bool | 0x28 |
| 4 | `rightToLeft` | `Sb` = Bool | 0x29 |
| 5 | `readerStyleVersion` | `SiSg` = `Int?` | 0x30（16 B） |
| 6 | `navigationVersion` | `SiSg` = `Int?` | 0x40（16 B） |
| 7 | `navigation` | `Say…G`（Array） | 0x50 |
| 8 | `coverPath` | `SS` = String | 0x58（16 B） |
| 9 | `coverVersion` | `SiSg` = `Int?` | 0x68（16 B） |
| 10 | `printCompatibilityVersion` | `SiSg` = `Int?` | 0x78（16 B） |
| 11 | `printSources` | `Say…GSg` = `[EPUBPrintSource]?` | **0x88**（8 B，靠 extra inhabitants 表 nil） |

- 「`Optional<EbookPublication>` = 0x90 B」的三个来源互相印证：① VWT SIZE 0x90；② 0x100030164 从 `sp+0x230` 搬 0x90 B 到 `sp+0x2c0`（`0x100030364..0x100030388` 五条 16/32 B 拷贝覆盖 0x230..0x2bf）；③ `State<Optional<EbookPublication>>` 槽 = 0x98 = 0x90 + 8。
- **`0x1000251e0` 里 `ldr x8,[x1,#0x88]` 现在有了名字：`publication.printSources`**（不是 Optional 的 tag，见 §2-3）。

#### 1.4.3 `EPUBPrintSource`（desc 0x1009d7620，8 字段，size 0x50）

见 §1.1.4 的表。md 0x100b1edc8 / VWT 0x100b1ed60 / FOV `[0,0x10,0x18,0x20,0x28,0x30,0x40,0x48]` / SIZE=STRIDE=0x50 / extra 0x7fffffff / flags 0x02030007 / destroy 0x100028814。

#### 1.4.4 其余两个小类型

| 类型 | desc | md | VWT | SIZE/STRIDE | 字段 |
|---|---|---|---|---|---|
| `EbookSection` | 0x1009d7658 | **0x100b1eee8** | 0x100b1ee80 | **0x20 / 0x20** | `path: String@0`、`title: String@0x10` |
| `EbookBookmark` | 0x1009d7830 | （见下，未填模板） | — | — | `id: UUID@?`、`location: EbookLocation@?`、`label: String@?`、`createdAt: Date@?` |

`EbookBookmark` 的 md 候选 0x100b6d8f8 的槽向量读出来是 `[0,0,0,0]`（**未填**的模板 ⇒ 该结构含外部 resilient 字段（UUID / Date / EbookLocation），偏移由运行期 `swift_initStructMetadata` 填），因此**字段偏移本轮未取**（列入 §3）。它的描述符 flags = 0x10051（比普通 struct 的 0x51 多 `0x10000` 位），字段名来自 FieldDescriptor 0x100aa25c0。

---

### 1.5 【闭合 27 §3.5 → 28 §3.5】`0x100029538`：读的字在 **+0x08**，且与 VWT `getEnumTagSinglePayload` 头部逐指令同形

`0x100029538`（size 0x18，`r289` 直接 dump，full.asm 漏掉 `ret`）全文 6 条 + ret：

```
100029538 ldr     x8, [x0, #0x8]        ; ★ 取 8 字节字
10002953c mov     w9, #-0x1
100029540 cmp     x8, x9
100029544 csel    x8, x8, x9, lo        ; 夹到 ≤ 0xffffffffffffffff（实际不改变量）
100029548 add     w0, w8, #0x1          ; ★ w0 = (u32)(word + 1)
10002954c ret
```

与 **`EbookPublication` VWT+0x30 = 0x10002669c（`getEnumTagSinglePayload`）** 的头部对比（`r289_2669c.txt`）：

```
10002669c cbz     w1, 0x1000266bc
1000266a0 tbnz    w1, #0x1f, 0x1000266c8
1000266a4 ldr     x8, [x0, #0x8]        ; ★ 同一句
1000266a8 mov     w9, #-0x1              ; ★ 同一句
1000266ac cmp     x8, x9                 ; ★ 同一句
1000266b0 csel    x8, x8, x9, lo         ; ★ 同一句
1000266b4 add     w0, w8, #0x1           ; ★ 同一句
1000266bc mov     w8, #-0x1 ; add w0,w8,#0x1   ; numEmptyCases == 0 ⇒ 0
```

⇒ **结论（闭合 27 §3.5 的「spare-bits 来源字段」）**：`0x100029538` 是「取枚举 spare-bits tag」的专用化（VWT 见证的半内联版），它读的是 **`[值 + 0x08]`** 这个 8 字节字。

对 `Optional<EbookPublication>` 而言 +0x08 = **`title._object`**（title 是 8 字节对齐的第 0 字段，Swift String = `{_countAndFlagsBits@0, _object@8}`；object 在 +8 由 `0x10002883c` 的 retain 目标 `[x1+8]`/`[x1+0x38]` 直证）。于是：

- 27 §1.4.1 / 28 §1.3.3 的「`0x100029538` 返回 1 ⇒ Optional 为 nil」**保留**；
- 但「spare bits 来自哪个字段」现在有答案 = **`title._object`（不是末字段 printSources@0x88）**；
- 相应地 `0x1000251e0` 的 `ldr x8,[x1,#0x88]; cbz` 是**读字段**（`printSources`）而不是 nil 判定（§2-3）。

调用面：`bl 0x100029538` 在全镜像 **87** 处（`rg -c 'bl\s+0x100029538\b' full.asm` = 87；`rg -n` 前 20 条：0x100008afc / 0x10002fdac / 0x100030080 / 0x100030390 / 0x100030894 / 0x1000320f0 / 0x10003a124 / 0x10003b1cc / 0x100040858 / 0x1000466a0 / 0x10004858c / 0x1000493bc / 0x100049c0c / 0x10004d414 / 0x100051c30 / 0x100052618 / 0x10005290c / 0x100052f1c / 0x100054f2c / 0x100055090 …），实参各不相同（有的是 `Optional<EbookPublication>`、有的是 0x60 字节的 `EbookReadingState` 副本 —— 见 §1.5.1），所以它是**跨类型的通用 tag 取法**，不是「专给 EbookPublication 的判空」。

#### 1.5.1 一个旁证：同一助手也被用在 `EbookReadingState` 副本上

`0x1000083b0`（size 0x2044）里：

```
100008ac4 ldr q0,[x19,#0x500] ; ldr q1,[x19,#0x510] ; str q0,[x19,#0x7d0] ; str q1,[x19,#0x7e0]
100008ad8 ldr q0,[x19,#0x530] ; ldr q1,[x19,#0x520] ; str q0,[x19,#0x800] ; str q1,[x19,#0x7f0]
100008ae8 ldr q0,[x19,#0x4f0] ; ldr q1,[x19,#0x4e0] ; str q0,[x19,#0x7c0] ; str q1,[x19,#0x7b0]
100008af8 add x0, x19, #0x7b0      ; 0x60 字节（0x4e0..0x53f → 0x7b0..0x80f）= 一份 EbookReadingState 副本
100008afc bl  0x100029538
100008b00 cmp w0, #0x1
100008b04 b.ne 0x100008b30
```

这里 `[x0+8]` = `printCompatibilityVersion: Int?` 的 **tag 字节@0x08**（§1.3.3），两种类型共用同一句「读 +0x08」的指令形态 ⇒ 支持「0x100029538 是**同形合并**（同一段 6 条指令被多个类型的 tag 取法共享）」的推断（与 28 §1.2 的 AFC 记录合并现象同类）。

---

### 1.6 【次级】`0x100049a6c` 里两处间接调用的落点定了 1 处、另一处定了「VWT 见证」

全量 dump `/tmp/txtr/r289_49d20.txt`（0x100049d20..0x100049dd8）：

```
100049d40 ldrsw   x8, [x25, #0x18]     ; 槽 2 = onProgressChange（EbookReaderView 第 2 字段）
100049d44 add     x8, x24, x8
100049d48 ldp     x27, x21, [x8]       ; ★ x27 = 闭包函数指针, x21 = 闭包上下文
100049d4c ldrsw   x8, [x25, #0x9c]     ; 槽 35 = _markedFinished（State<Bool>）
100049d50 add     x8, x24, x8
100049d54 ldrb    w9, [x8]             ; State<Bool>._value（1 字节）
100049d58 ldr     x8, [x8, #0x8]       ; State<Bool>._location（8 字节）
100049d5c strb    w9, [x19, #0x20]     ; 复制到栈上的 State 槽
100049d60 str     x8, [x19, #0x28]
100049d64 adrp    x0,0x100b71000 ; add x0,x0,#0xf0     ; State<Bool> 元数据缓存槽 0x100b710f0
100049d6c adrp    x1,0x10097b000 ; add x1,x1,#0xe70    ; typeref 0x10097be70
100049d74 bl      0x1000260c8          ; 实例化 State<Bool>
100049d78 add     x8, x19, #0x8        ; 返回槽
100049d7c add     x20, x19, #0x20      ; self = 刚拷的 State<Bool>
100049d80 bl      0x1009740e4          ; SwiftUI.State.wrappedValue
100049d84 ldrb    w8, [x19, #0x8]      ; marked = _markedFinished.wrappedValue
100049d88 fmov    d0, #1.00000000      ; 预置 1.0
100049d8c tbnz    w8, #0x0, 0x100049d98 ; marked → 不调（d0 = 1.0）
100049d90 mov     x20, x24
100049d94 bl      0x100030164          ; 否则 d0 = currentProgress()
100049d98 mov     x0, #0x0             ; ★ 实参 0
100049d9c mov     w1, #0x1             ; ★ 实参 1
100049da0 mov     x20, x21             ; swiftself/上下文 = 闭包上下文
100049da4 blr     x27                  ; ★ onProgressChange(x0=0, x1=1, d0=进度)
100049da8 ldr     x8, [x26, #0x8]      ; ★ x26 = Foundation.URL 的 VWT（见下）
100049dac mov     x0, x23              ; &URL（栈槽）
100049db0 mov     x1, x22              ; URL 元数据
100049db4 blr     x8                   ; ★ URL 的 destroy 见证
```

- `blr x27` = **`onProgressChange` 闭包**（thick closure：fn@x27、ctx@x21→x20；实参 **`x0 = 0`、`w1 = 1`、`d0 = 进度`（或 1.0）**）。这与 28 §2-1 的「`flag ? 1.0 : view.currentProgress()`」是同一处三目，本轮补上「调用点实参 = (0, 1) + d0」。
- `blr x8` 的 `x26` 来源在函数头（`/tmp/txtr/r289_49a6c_head.txt`）：

```
100049ad0 mov x0,#0x0 ; bl 0x1009724e8      ; $s10Foundation3URLVMa = Foundation.URL 元数据访问器
100049ad8 mov x22, x0                        ; x22 = URL 元数据
100049adc ldur x26, [x0, #-0x8]              ; ★ x26 = URL 的 VWT（md[-8]）
…（两次 __chkstk_darwin 动态栈分配：x21 = 0x100b6d5e0 类型大小的对象、x23 = URL 栈槽）
```

`x8 = [VWT+0x08]` = **VWT 的 destroy 见证**，实参 `(x0 = 值指针, x1 = 元数据)` 正是 Swift VWT `destroy` 的签名 ⇒ **`0x100049db4 blr x8` = `URL.destroy(&url, URL.self)`（释放 URL 内部缓冲）**，不是业务闭包。⇒ 28 §4.4 建议③的两个落点：**一个 = `onProgressChange` 闭包，一个 = URL 的 VWT destroy**.

---

### 1.7 【次级】`0x10018aafc`（size 0x1e0）读完 = 「当前语言代码解析器」，默认返回 `"en"`

`/tmp/txtr/r289_18aafc.txt`（119 条）：

```
10018ab18 mov x19, x0                      ; x19 = 入参对象（含 count@+0x10、元素@+0x28）
10018ab1c mov x20,#0x7973 ; movk #0x7473,lsl#16 ; movk #0x6d65,lsl#32   ; ★ "system"（LE 8 字节）
10018ab28 mov x0, x1
10018ab2c bl  0x10018a4b0                  ; ★ 0x1f4 B，把入参映射成一个串（本轮未读体）
10018ab30 cmp x0, x20                      ; 与该串逐字比较
10018ab34 b.ne 0x10018ab50
10018ab38 mov x8,#-0x1a00000000000000      ; 0xE600000000000000 ⇒ 小字符串 长度 6 / ASCII
10018ab3c cmp x1, x8
10018ab40 b.ne 0x10018ab50
10018ab44 bl  swift_bridgeObjectRelease ; b 0x10018ab80   ; == "system" ⇒ 走收集路
10018ab50 … bl 0x100975ea8                 ; _stringCompareWithSmolCheck（再比一次）
10018ab7c tbz w20,#0x0,0x10018acb8         ; 不等 ⇒ 直接返回（见下）
10018ab84 ldr x25,[x19,#0x10]              ; ★ 元素数
10018ab88 add x26,x19,#0x28                ; ★ 元素基址（stride 0x10：ldp x23,x24,[x20,#-8]）
10018ab90 ldr x19,[__swiftEmptyArrayStorage]
10018ab9c add x20,x26,x28,lsl #4           ; &元素[i]
10018aba8 cmp x28,x25 ; b.hs 0x10018acd4   ; 越界 → brk #1
10018abb8 ldp x23,x24,[x20,#-0x8]          ; 取一对（String：x23 = 指针/标记，x24 = object）
10018abc0 bl  swift_bridgeObjectRetain
10018abcc bl  0x10019b728                  ; ★ 0x10e8 B（本轮未读体）
10018abd4 and w21, w0, #0xff               ; ★ 只取返回值的低字节
10018abe8 cmp w21, #0x24                   ; ★ == 0x24 ('$')
10018abec b.eq 0x10018aba0                 ; 不等就继续
10018abf0..10018ac14 …Array.append(byte)   ; 收集 w23（0x100199f68 是 Array 扩容路）
10018ac88 ldr x8,[x19,#0x10] ; cbz x8,0x10018aca8   ; 收完
10018ac90 ldrb w20,[x19,#0x20]             ; ★ 取收集到的第 1 个字节
10018ac9c mov x0,x20 ; bl 0x10018a4b0      ; ★ 用字节换语言串
10018aca4 b 0x10018acb8
10018aca8 … bl swift_bridgeObjectRelease
10018acb0 mov x1,#-0x1e00000000000000      ; 0xE200000000000000 ⇒ 小字符串 长度 2 / ASCII
10018acb4 mov w0,#0x6e65                   ; ★ LE "en"
10018acb8 … epilogue（返回 (x0,x1) 串）
```

⇒ **定性（闭合 28 §3.4 第 4 条的一半）**：`0x10018aafc` 是「语言/本地化代码解析」：入参先经 `0x10018a4b0` 映射成串，与 `"system"` 比较；命中则遍历 `[x0+0x10]`（数）/`[x0+0x28]`（stride 0x10 的成对元素），逐个丢给 `0x10019b728` 判定（返回值低字节 == 0x24 才算命中），把命中项的一个字节收进数组；最后用数组第 1 个字节再调 `0x10018a4b0` 得到语言串，若收集为空则返回 **`"en"`**。这与 28 §1.3.2 的「随后与 `"zh-Hans"` 比较」正好拼成一条链：**`0x10018aafc` → 语言串（缺省 `"en"`）→ 与 `"zh-Hans"` 比较 → 决定用中文串还是 `NSBundle` 查表**。
（`0x10018a4b0` 与 `0x10019b728` 的体内本轮**未读**，列入 §3。）

---

## 2. 更正

1. **更正 28 §1.3.3 关于 `0x1000251e0` 入参的表述**（原文：「`bl 0x1000251e0(state, &publication)`」）。
   实测：arg0 = **`&EbookLocation`**（state 的 +0x10 字段的副本，sp+0x350，0x41 B），不是整个 `EbookReadingState`。依据：§1.1.2 的 x29 基准换算（`sub sp,#0x3a0` + `add x29,sp,#0x40` + `stp …,[sp,#-0x50]!` ⇒ **x29 = sp+0x3e0**），以及被搬区间正好是 `wrappedValue+0x10..+0x50`。同一结论由 `0x1000251e0` 体内读 +0x00 / +0x08 / +0x10 / +0x18 四个字全部落在 `EbookLocation` 范围内（section / fraction / chapterFraction payload / tag）反向印证。
2. **更正 28 §1.3.3 的「`0x10002aa54` 释放 +0x38/+0x58 两个 String」**：**+0x58 是 `[EbookBookmark]?`（Array）**，不是 String。依据：§1.3.3/§1.3.4 —— `0x10002a048`(initWithCopy) 在 +0x58 处 `swift_bridgeObjectRetain`，destroy 在 +0x58 处 `swift_bridgeObjectRelease`（Swift Array 缓冲同样走这个符号），且 `EbookReadingState` 第 3 字段名就是 `bookmarks`、类型串 `Say…GSg`。
3. **更正 28 §1.3.3 的「`0x1000251e0` 会做 Optional 判空」**：0x1000251e0 的 `ldr x8,[x1,#0x88]; cbz` 读的是 **`EbookPublication.printSources`** 字段（FOV[11] = 0x88，类型 `[EPUBPrintSource]?`），只是「printSources 为空/nil」的守卫；Optional 自身的 nil 判定在调用方用 `0x100029538` 做（§1.5）。语义后果：该函数把「publication 存在但 printSources 为空」与「publication 不存在」合并成同一个 nil 返回值。
4. **补正 28 §1.3.3 对 `0x100029538` 的定性范围**：它读的是 **+0x08**，与 `EbookPublication` VWT 的 `getEnumTagSinglePayload`（0x10002669c）头部逐指令同形，并被 87 处调用（既吃 `Optional<EbookPublication>` 也吃 `EbookReadingState` 副本）⇒ 是「通用 spare-bits tag 取法 / 同形合并体」，不是专给 Optional 判空的函数；「返回 1 ⇒ nil」在 `Optional<EbookPublication>` 上仍成立，来源字 = `title._object`。
5. **更正 26 轮（任务书）「`EbookReadingState` 3 字段：location@0 + 其他」**：偏移为 `printCompatibilityVersion@0x00`（`Int?`，16 B）、**`location@0x10`**、`bookmarks@0x58`；sizeof=stride=0x60（VWT 直读）。
6. **细化小字符串长度字规律**（28 §1.3.3 表注「长度字 = 0x20 − 字符数，置于最高字节」）：实际是 **最高字节 = `0xE0 | 长度`**（0xE = 小 ASCII 判别半字节，低半字节 = 长度）。证据：本章 `"system"` = `0xE600000000000000`（6）、`"en"` = `0xE200000000000000`（2）、`"zh-Hans"` = `0xE700000000000000`（7）、`"TXT"` = 0xE3（3）、`"EPUB"` = 0xE4（4）、`"MD"` = 0xE2（2）。原表里写作 `0x1d / 0x1c / 0x1e` 是同一个 64 位值的**补码十进制写法**（`-0x1d00000000000000 ≡ 0xE300000000000000`），不是「0x20 − n」的独立规律。

---

## 3. 未证实 / 待验证

1. **`EPUBPrintSource.length` 为 0 的除零保护**：`0x1000253e4 fdiv d0, d0, d10` 之前没有任何 `d10 == 0` 的守卫（本函数内无 `fcmp` 针对 d10）。⇒ 0.0 时得 ±Inf，随后 `fcmp d0,#1; fcsel gt → 1.0`，`fcmp d0,#0` 对 +Inf 走 `ls` 分支？——`fcmp d0, #0.0` 后 `fcsel d0, d0(zero), d1, ls`：`ls` = (Z==1 或 N!=V)；对 +Inf：C=GT ⇒ 不取 0，返回 d1 = 1.0。对 NaN（0/0）则结果未定。**未证实**（需要在设备上确认 printSources 是否保证 length > 0，或上游是否已过滤）。
2. **`0x1000251e0` 在 `hit.isEmpty` 时的返回路径**：代码在 `0x1000253c0 cbz x8, 0x100025418`（x8 = 排序后数组 count）只处理「数组为空」，但 `hit` 为空时 `x8` 也是 0 ✓（该分支存在）。然而「count != 0 但所有 `start > pos`」时走 element[0]（§1.1.3(e) 的 `b.eq 0x1000253c0` 路径）；两种「找不到」语义不同（前者 nil、后者取 element[0]）——**这是代码事实**，但是否为源码本意（而非优化副作用）**未证实**。
3. **`0x10018a4b0`（0x1f4 B）与 `0x10019b728`（0x10e8 B）未读体**：前者被 `0x10018aafc` 两次调用（入参分别是一个串 / 一个字节），后者在语言收集循环里逐元素调用、只判返回值低字节 == 0x24。⇒ 「`"system"` 与 0x24 是什么语义」**未证实**。
4. **`EbookBookmark` 的字段偏移**：md 候选 0x100b6d8f8 的槽向量为 `[0,0,0,0]`（未填模板），需要运行期 `swift_initStructMetadata` 的 TypeLayout 常量才能算出 4 个偏移（`id: UUID` / `location: EbookLocation` / `label: String` / `createdAt: Date`）。**未证实**（可从 `swift_initStructMetadata` 站点或 TypeLayout 表反推，本轮未做）。
5. **`Optional<EbookPublication>` 的 nil 编码具体位型**：§1.5 证明了「tag 取法读 +0x08」，但**没有**静态证据给出 nil 到底是 `0x0000000000000000` 还是某个「富余位全 1」的模式（`extraInhabitants = 0x7fffffff` 意味着有 2^31−1 个 spare 模式）。本轮只能依赖 27 §1.4.1 的「返回 1 ⇒ nil」+ 本章 `== 1 ⟺ [+8] == 0` 的算术。**未证实**（需设备侧内存快照）。
6. **`0x100018508` 的错误通道**：`0x100025370 mov x21,#0` → `bl 0x100018508` → `0x100025378 cbnz x21` ⇒ 该排序特化把错误写在 x21 而非 x0/x1；这与 Swift 常规「throw 用 x0」不同，**原因未证实**（可能是「不抛异常、由调用方传错误槽」的优化形态，或 x21 只是被排序体内层闭包写入）。不影响主结论（正常路径不触发）。

---

## 4. 脚本与复算清单

### 4.1 本轮落盘（`/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r289_findtype.py` | ★ 新：按类型名字符串反查 TypeContextDescriptor（扫 4 字节相对指针） |
| `r289_findref.py` | ★ 新：扫 abs64 指针 / rel32 引用（找描述符、VWT 引用者） |
| `r289_meta.py` | ★ 新：desc → SingletonMetadata 模板 → 槽向量（打印 desc 原始字 + 候选模板） |
| `r289_251e0.txt` | `0x1000251e0..0x100025468`（161 条）★ 主攻①全量 |
| `r289_28350.txt` | `0x100028350..0x1000283d0`（30 条）★ `EbookLocation.initializeWithCopy` + 局部 destroy |
| `r289_30300.txt` | `0x100030300..0x100030594`（164 条）★ 非 PDF 分支 + 早返路径（实参重定） |
| `r289_2fe8c.txt` / `r289_2fffc.txt` / `r289_30000.txt` | `0x10002fe8c` 总页数 getter（**注意**：`r260_dump.py` 的公共前缀算法会把跨 `0x10002f→0x100030` 的行漏掉，必须分段！见 §4.3） |
| `r289_298f8.txt` / `r289_2883c.txt` / `r289_197ee4.txt` | 三个辅助：EPUBPrintSource 拷贝包装 / initWithCopy / Array 扩容 |
| `r289_18508.txt` | `0x100018508`（94 条）= `sort(by:)` 特化（`_minimumMergeRunLength`） |
| `r289_2669c.txt` | `0x10002669c..0x100026700` = `EbookPublication` VWT `getEnumTagSinglePayload`（与 0x100029538 同形） |
| `r289_2a020.txt` / `r289_2a048.txt` / `r289_2a094.txt` | `EbookReadingState` 的 VWT destroy / initWithCopy（+0x58 = Array retain 直证） |
| `r289_29538.txt` / `r289_2aa54.txt` | `0x100029538` tag 助手 / `0x10002aa54` state destroy |
| `r289_28094.txt` | `0x100028094`（0x2c）= `0x100026364(…, md 0x100b1e6a8 = EbookPublication)` → Optional 的 destroy/清空 |
| `r289_49c0c.txt` / `r289_49a6c_head.txt` / `r289_49d20.txt` | `0x100049a6c` 的 Optional 判定点、函数头（URL VWT）、尾部两处 `blr` |
| `r289_18aafc.txt` | `0x10018aafc..0x10018acdc`（119 条）★ 语言代码解析器 |
| `r289_20fb34.txt` | `0x10020fb34` 第二调用点（`&location`, `&publication`） |

### 4.2 复算命令

```
cd /tmp/txtr
# ① 类型描述符定位（名字串 → desc）
python3 r289_findtype.py 0x10097a420 0x100979365 0x100979330 0x1009797a4
python3 r264_fields.py  0x1009d7728 0x1009d737c 0x1009d7320 0x1009d7658 0x1009d7620 0x1009d7830
# ② 元数据 / 槽向量（md 靠 32 位描述符字反查；槽向量靠唯一模式）
python3 r289_meta.py 0x1009d7728 0x1009d737c 0x1009d7658
python3 - <<'EOF'
import struct
BIN=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb').read(); BASE=0x100000000
def u32(v): return struct.unpack_from('<I',BIN,v-BASE)[0]
def u64(v): return struct.unpack_from('<Q',BIN,v-BASE)[0]
for name,desc,nf in (('EbookReadingState',0x1009d7728,3),('EbookLocation',0x1009d737c,5),
                     ('EbookPublication',0x1009d7320,12),('EbookSection',0x1009d7658,2),
                     ('EPUBPrintSource',0x1009d7620,8)):
    pat=struct.pack('<I',desc-BASE); i=0
    while True:
        j=BIN.find(pat,i)
        if j<0: break
        md=BASE+j-8
        if md>=BASE and u32(md) in (0x200,0x201,0x202):
            print(name,'md=%#x'%md,[hex(u32(BASE+j+8+4*k)) for k in range(nf)])
        i=j+1
# 槽向量唯一性
pat=b''.join(struct.pack('<I',v) for v in (0,0x10,0x58))
print('FOV[EbookReadingState] 唯一命中:', hex(BASE+BIN.find(pat)))
# VWT 的 SIZE/STRIDE/extraInhabitants
for nm,vwt in (('EbookPublication',0x100b1e640),('EbookReadingState',0x100b1f258),
               ('EbookLocation',0x100b1e790),('EbookSection',0x100b1ee80),('EPUBPrintSource',0x100b1ed60)):
    print(nm,'destroy=%#x'%(u64(vwt+8)&0xffffffff),'SIZE=%#x STRIDE=%#x'%(u64(vwt+0x40),u64(vwt+0x48)),
          'flags=%#x extra=%#x'%(u64(vwt+0x50)&0xffffffff,(u64(vwt+0x50)>>32)&0xffffffff))
EOF
# ③ 反汇编落盘
python3 r260_dump.py 0x1000251e0 0x100025468      # 主攻①
python3 r260_dump.py 0x100028350 0x1000283d0      # 主攻①附带
python3 r260_dump.py 0x100029538 0x100029550      # tag 助手
python3 r260_dump.py 0x100018508 0x100018684      # sort(by:)
python3 r260_dump.py 0x100018aafc 0x10018acdc     # 语言解析
# ④ 调用面
rg -c 'bl\s+0x1000251e0\b' full.asm      # 2 处：0x100030444 / 0x10020fb34：0x100030444 / 0x10020fb34
rg -c 'bl\s+0x100028350\b' full.asm      # 56 处
rg -c 'bl\s+0x1000283a8\b' full.asm      # 62 处
rg -c 'bl\s+0x100029538\b' full.asm      # 87 处（通用 tag 取法）
# ⑤ 边界核对
python3 - <<'EOF'
import json,bisect
fs=json.load(open('/tmp/txtr/r176_fstarts.json'))
for a in (0x1000251e0,0x100028350,0x1000283a8,0x100029538,0x100018508,0x10002669c,0x1000266e4,0x10018aafc):
    i=bisect.bisect_right(fs,a)-1
    print(hex(a),hex(fs[i]),hex(fs[i+1]-fs[i]),fs[i]==a)
EOF
```

### 4.3 坑位提醒（本轮踩到，下一轮直接用）

- ⚠ **`r260_dump.py` 的公共前缀算法会静默漏行**：它取 `lo`/`hi` 十六进制串的公共前缀（至少 5 字符）作为 `rg '^prefix'` 的过滤条件。当区间跨 `0x10002ffff → 0x100030000` 这类「第 6 位进位」时，后半段地址不再以该前缀开头，**整段被丢掉且不报错**。本轮 `0x10002fe8c..0x100030164` 第一次 dump 只出到 `0x10002fffc`（93 条），必须拆成 `0x10002fe8c..0x100030000` 与 `0x100030000..0x100030164` 两段。**规则：每次 dump 前看 lo/hi 的第 5–6 位十六进制是否相同，不同就拆。**
- ⚠ **描述符指针在元数据里是 32 位**（高 32 位是 fixup 元数据）：用 `struct.pack('<Q', desc)` 搜 `md+8` 会**一个都找不到**（本轮第一次搜索全空），必须用 `desc - 0x100000000` 的 32 位字搜索，并校验 `md[0] ∈ {0x200,0x201,0x202}`。
- ⚠ **字段类型串要读到底**：`53 69`（`Si`）后面紧跟 `53 67`（`Sg`）时是 `Int?` 而不是 Int（`r264_fields.py` 只打 raw 字节，需要自己看）。
- ⚠ `adrp_index.txt` 对「经相对指针引用的描述符」是无效索引（EbookReadingState 的 desc 0x1009d7728 在 adrp_index 里 0 命中），必须走 `r289_findref.py` 的 rel32 扫描。

### 4.4 收尾

- 本轮闭合：**7 条**（① `0x1000251e0` 全解 ② `0x100028350`/`0x1000283a8` 定性 ③ 27 §3.5 的 spare-bits 来源 = `title._object` ④ `EbookReadingState` 3 字段表 + 0x60 尺寸 ⑤ `sections.count` 字段名直证 ⑥ `0x100049a6c` 两个 `blr` 落点 ⑦ `0x10018aafc` = 语言解析器/默认 `"en"`）。
- 更正：**6 条**（§2）。未证实：**6 条**（§3）。
- 下一轮建议（按性价比）：
  ① `0x1000251e0` 的 `length == 0` 与 `hit.isEmpty` 两条边界的**源语义**（可从 printSources 的构造点反查是否保证 `length > 0`；printSources 的写在 `0x100017b38` 的 JSON 编码里也出现过同名字段）；
  ② `0x100017b38`（JSON 快照）载荷 `EbookReadingState` 的 3 字段现在有名字了，可把 `printCompatibilityVersion` 文件的 JSON 键名与 `printCompatibilityVersion: Int?` 对上（这条能直接闭合 28 §3-7 的入参语义）；
  ③ `EbookBookmark` 4 字段偏移（`swift_initStructMetadata` 的 TypeLayout 常量）；
  ④ `0x10018a4b0` / `0x10019b728` 的体内（语言代码映射与 `0x24` 判定）；
  ⑤ 28 §3 其余遗留：`0x1001a50d0` / `0x100038be0`、26 §3.5。

（全文完。所有结论均可由 §4.2 的命令在 `/tmp/txtr` 复算。）
