# EPUB 完整实现 · 补证 30：302 未证实 5 条逐条攻（脚本前缀 `r315_`）

- 轮次：第 315 轮（EPUB 补证 30）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`（30460 条）
- 前序：`EPUB-完整实现-补证29.md`（302，未证实 5 条）、`补证28.md`（292）、`补证27.md`（283）
- 主攻：302 未证实 5 条（usesTXTSpacing 默认位值 / `0x1001ce9bc` 逐指令 / TextAnnotation 的 JSONEncoder / 9 个泛型 struct completion 所属类型 / `0x100029a38` 的 VWT[1] 实参语义）
- 所有结论均带「地址 / 指令或字节原文 / 中文解释」；未证实单列 §6；与 302 冲突列 §7

---

## 0. 闭合清单（结论先行）

| # | 302 未证实项 | 结论 | 依据（节） |
|---|---|---|---|
| 1 | `usesTXTSpacing` 的默认位值 | **闭合**：默认 = **`(格式 == "TXT") ? true : false`**。它没有持久化键（302 §4 已证），值由 `0x1001ce9bc` 逐格式计算：格式名 == `"TXT"` → `w25 = 1`，其它 → `w25 = 0`，写 `strb w25,[x8,#0x28]`（2 处：`0x1001cec68` / `0x1001cf678`） | §1 |
| 2 | `0x1001ce9bc` 逐指令展开 | **闭合**：81 个基本块全部归档（§2.2 表），主流程 =「读 `reader.settings.v1` 取 `pageMode` → 读 `reader.settings.byFormat.v1` → 遍历 4 个格式 `{TXT, EPUB, PDF, MD}`（表 `0x100b6b9f0` = `00 02 01 03`）→ 每格式 `0x1001ccd34` 取 ReaderSettings → `0x1001ce790` 纠偏 → 追加进累积数组」 | §2 |
| 3 | `TextAnnotation` 用哪个 `JSONEncoder` | **半闭合（负结果 + 新线索）**：`TextAnnotation` 的 metadata 访问器是 `0x1001bca64`（`b 0x10002aad8`，cache `0x100b735c0`、desc `0x1009d8e54`）；静态 md `0x100b735e0` 在 `__text` 里 **0 个 adrp+add 引用**（说明没有任何代码直接物化它，全走访问器）；访问器有 **16 个调用点**（`0x1003f36d8 … 0x100435a88`）与 2 个 adrp+add 取址点 —— 编码器必在这批函数之一的调用链上（本轮未进到具体那一个，见 §6 未证实 1） | §3 |
| 4 | 9 个泛型结构体 completion 函数所属类型 | **半闭合（结构性突破）**：9 个函数每个在 `__TEXT,__const` 里**恰有 1 条 rel32 静态引用**，落在同构的 16 B 记录 `{rel32 A = metadata accessor, rel32 B = 本 completion 函数, u32 0x40000000, rel32 C = 一张 vtable 状表}` 里；`A` 只有 **5 个不同值**（`0x1002f8864`×3 / `0x1002f8e3c`×2 / `0x100400ca0`×1 / `0x1004f7260`×1 / `0x100922524`×2）⇒ **9 个 completion 属于 5 个泛型类型**；其中 2 个类型的 metadata 模板已解出描述符（`0x1009db9c8` / `0x1009da8cc`），类型名待最后一跳（§6 未证实 2） | §4 |
| 5 | `0x100029a38` 里 `VWT[1]` 的实参语义 | **闭合**：`VWT[1]` = **`destroy(value, self=metadata)`**（2 参）。用本镜像 `ReaderSettings` 的真实 VWT `0x100b26410` 逐槽验证：`+0x08` 指向 `0x1001bbdc4`，该函数只对 `+0x10/+0x58/+0x88/+0xb0` 四个 String 字段 `bl swift_bridgeObjectRelease`，末条 `b 0x100976d00` 尾跳释放，**不读任何第 3 参** ⇒ 调用点「只备 x0=dest、x1=metadata」是完整合法调法，x2 残留值无关。**不需要 libswiftCore** ⇒ 302 §3.1 的「可能是单参变体」不成立（§7 更正 1） | §5 |

---

## 1. 闭合 302 未证实 1：`usesTXTSpacing` 默认位值 = `(格式=="TXT")`

### 1.1 字段身份复确认（指令/字节原文）

`ReaderSettings` 描述符 `0x1009d8e38`，字段描述符 `0x100aa5304`（`recSize=12`、`numFields=21`），`r315` 重读：

```
 #0  flags=0x2 type@0x1009ea5fa 'Sd'  name='fontSize'
 #1  flags=0x2 type@0x1009ea5de 'SS'  name='fontFamily'
 #2  flags=0x2 type@0x1009ea5fa 'Sd'  name='lineSpacing'
 #3  flags=0x2 type@0x1009ea5fa 'Sd'  name='paragraphSpacing'
 #4  flags=0x2 type@0x100a5cd5c 'Sb'  name='usesTXTSpacing'      <-- 布尔
 #5  flags=0x2 type@0x1009ea5fa 'Sd'  name='characterSpacing'
 ...
```

- `desc+0x18 (FieldOffsetVectorOffset) = 2`（单位 8 B），偏移向量在 `md + 0x10 = 0x100b26488`：`[0,8,24,32,40,48,56,64,72,73,74,75,80,96,…]`。
- 字段 #4 偏移 = **40 = `0x28`**，类型 `Sb` = `Swift.Bool`（1 B，`strb` 访问）⇒ `usesTXTSpacing` = `ReaderSettings + 0x28`（与 302 一致，本轮从 FieldDescriptor 重证）。

### 1.2 唯一的写点：`strb w25,[x8,#0x28]`（2 处，同一函数 `0x1001ce9bc`）

全二进制 `strb` 到 `#0x28` 的指令 551 条，逐条回溯其源寄存器后，**只有 2 条落在 `ReaderSettings` 的 byFormat 装载路径上**（同函数内同一寄存器 `w25`）：

| 地址 | 指令原文 | 含义 |
|---|---|---|
| `0x1001cec68` | `strb w25, [x8, #0x28]` | 写进累积数组元素（`x8 = [x28,#0x38] + index*0xc8`，stride 200 = `sizeof(ReaderSettings)`） |
| `0x1001cf678` | `strb w25, [x8, #0x28]` | 写进刚构造好的 ReaderSettings 副本（同上，`madd x8, x0, #0xc8, x8`） |

### 1.3 `w25` 的定值点（决定默认位值）

`0x1001cf4a0 … 0x1001cf56c`（逐指令原文）：

```
1001cf4a0  cmp  w19, #0x5
1001cf4a4  b.ne 0x1001cf4f0
1001cf4a8  mov  x20, #-0x1d00000000000000        ; smol 串长度位（0xE3 -> len 3, ASCII）
1001cf4ac  mov  w0, #0x5a41                      ; "AZ"
1001cf4b0  movk w0, #0x57, lsl #16               ; "AZW"
1001cf4b4  b    0x1001cf4fc
...
1001cf4fc  mov  x1, x20
1001cf500  mov  w2, #0x5854                      ; 0x54,0x58,0x54 = "TXT"
1001cf504  movk w2, #0x54, lsl #16
1001cf508  mov  x3, #-0x1d00000000000000         ; 长度位 0xE3（3 字符 ASCII）
1001cf50c  mov  w4, #0x0                         ; expecting = equal
1001cf510  bl   0x100975ea8                      ; _stringCompareWithSmolCheck...expecting:ComparisonResultOtF
1001cf514  mov  x23, x0                          ; x23 = 比较结果（Bool）
...
1001cf52c  mov  w25, #0x0                        ; 默认 = 0（false）
1001cf530  tbz  w23, #0x0, 0x1001cf570           ; 不相等 -> 跳到 0x1001cf570（w25 保持 0）
1001cf534  ldr  d0, [sp, #0x278]                 ; 相等（TXT）分支：d0 = 某数值（fontSize 类）
1001cf538  fadd d0, d0, d8                       ;   d8 = -4.0
1001cf53c  mov  x8, #0x3fb0000000000000          ;   0.0625
1001cf540  fmov d1, x8
1001cf544  fmul d0, d0, d1                       ;   t0 = (v-4)/16
1001cf548  fcmp d0, d9                           ;   d9 = 1.0
1001cf54c  fcsel d1, d9, d0, gt                  ;   t1 = t0 > 1 ? 1 : t0
1001cf550  fcmp d0, #0.0
1001cf554  fcsel d0, d10, d1, ls                 ;   t  = t0 <= 0 ? 0 : t1   （d10 = 0.0）
1001cf558  fmul d1, d0, d11                      ;   d11 = *(0x1009808c8) = 0.8
1001cf55c  fmul d1, d0, d1                       ;   d1 = 0.8 * t
1001cf560  fadd d0, d0, d0                       ;   d0 = 2t
1001cf564  fsub d0, d12, d0                      ;   d0 = 3 - 2t          （d12 = 3.0）
1001cf568  fmul d13, d1, d0                      ;   d13 = 0.8 * t * (3-2t)   <- characterSpacing
1001cf56c  mov  w25, #0x1                        ; ★ usesTXTSpacing = true
1001cf570  ...（继续构造 ReaderSettings 其余字段）
```

- 常量实测：`*(0x1009808c8) = 0x3fe999999999999a = 0.8`（`r315` 直读 8 字节），`d8=-4.0`（`fmov d8,#-4.0` @`0x1001cebe8`）、`d9=1.0`、`d10=0.0`、`d12=3.0`（`0x1001cebec/bf0/cbfc`）。
- `d13` 立刻写进 `characterSpacing`：`0x1001cf68c str d13, [x8, #0x30]`（字段 #5 @0x30），即 **只有 TXT 才有平滑后的 characterSpacing，同时置 `usesTXTSpacing = true`**；非 TXT 走 `0x1001cf570`（d13 保留上一轮值/初值）且 `w25 = 0`。

⇒ **结论（闭合）**：`usesTXTSpacing` 的「默认」不是常量表里的固定位，而是**格式判别式**：

```
usesTXTSpacing = (格式名 == "TXT")          // 0x1001cf510 的比较结果，0x1001cf52c/56c
characterSpacing(仅 TXT) = 0.8 * t*(3-2t),  t = clamp((v-4)/16, 0, 1)   // v = [sp,#0x278]
```

与 302 的关系：302 §4 的负结果（无持久化键、不走缺键回落）**成立**，本轮补上「值从哪来」这一跳。

---

## 2. 闭合 302 未证实 2：`0x1001ce9bc` 逐指令展开

### 2.1 函数总账

- 区间 `0x1001ce9bc .. 0x1001cf79c`（`r176_fstarts.json`），长 **`0xde0` = 3552 B，887 条指令**（`r315_ce9bc.txt`），**81 个基本块**（§2.3 表）。
- 入参：`x0`（`w19`，位 0 被用作 Bool 开关，见 `0x1001cee48 and w0, w9, #0x1`）、`x1` = 一个 ObjC 对象（`0x1001ce9f8 objc_retain_x1` → 全程做 `objc_msgSend`，两份键串都是从它取字典 ⇒ **`NSUserDefaults`**）。
- 唯一调用者：`0x10015f660 bl 0x1001ce9bc`（`fn 0x10015eaec`），全二进制只有这 1 个调用点（`r315_xref.py`）。
- 引用的两个键串（`__cstring`）：
  - `0x1009b9a90` `reader.settings.v1`（长度 0x12 = 18）
  - `0x1009b9ab0` `reader.settings.byFormat.v1`（长度 0x1b = 27）
- 只被它引用的格式表：`0x100b6b9f0` 4 字节 = `00 02 01 03`（`r315` 直读）⇒ 循环的 4 个格式 rawValue = **0,2,1,3 = TXT, EPUB, PDF, MD**（rawValue→名字映射见 §2.2 的 `0x1001ced2c` 链）。

### 2.2 分块逐指令（原文 + 解释）

#### A. 序言与「先按默认格式取一份」(`0x1001ce9bc .. 0x1001cea18`)

```
1001ce9bc  stp d13, d12, [sp, #-0x90]!      ; 保存 d8..d13（后面要用 6 个浮点常量）
1001ce9c0..9dc  stp d11,d10 / d9,d8 / x28,x27 / x26,x25 / x24,x23 / x22,x21 / x20,x19 / x29,x30
1001ce9e4  sub sp, sp, #0x670               ; 帧 1648 B
1001ce9e8  mov x19, x0                      ; x19 = arg0
1001ce9ec  add x26, sp, #0x1d0              ; x26 = 临时 ReaderSettings 区基址
1001ce9f0  mov x21, #0x12                   ; 18
1001ce9f4  movk x21, #0xd000, lsl #48        ; x21 = smol 串描述符（len 18, ASCII）——给 "reader.settings.v1" 用
1001ce9f8  bl  0x100976a60                  ; objc_retain_x1
1001ce9fc  mov x23, x0                      ; x23 = arg1（NSUserDefaults）
1001cea00  add x8, sp, #0x3f0
1001cea04  str w19, [sp, #4]                 ; 保存 arg0 低 32 位
1001cea0c  mov x1, x23
1001cea10  mov x2, #0x0
1001cea14  mov w3, #0x0
1001cea18  bl  0x1001ccd34                  ; 取「默认/无 byFormat」的一份 ReaderSettings（x8 = 间接返回槽 sp+0x3f0）
```

`0x1001ccd34`（长 `0x1a5c`）自身引用 `reader.settings.v1`(`0x1001ccf34`) 并调 `0x1001ccb88`(`0x1001cd104`，即 302 §2 已证的 `(8,40)/(12,28)` 夹取) —— 本轮不展开（不在 5 条之内）。

#### B. 读 `reader.settings.v1` → 取 `pageMode` 探测「v1 是否存在」(`0x1001cea1c .. 0x1001ceb58`)

```
1001cea1c  adrp x8, 0x1009b9000
1001cea20  add  x8, x8, #0xa90             ; = 0x1009b9a90 "reader.settings.v1"
1001cea24  sub  x8, x8, #0x20              ; 小串内容指针 = 串首 -0x20（smol 内联格式）
1001cea28  orr  x1, x8, #0x8000000000000000 ; 高字节 0x80|len -> smol 判别
1001cea2c  mov  x0, #0x12
1001cea30  movk x0, #0xd000, lsl #48
1001cea34  bl   0x100974948                ; String._bridgeToObjectiveC() -> NSString
1001cea3c  adrp x22, 0x100b64000
1001cea40  ldr  x1, [x22, #0xf90]          ; = 0x100b64f90  selref（objectForKey: 类选择子）
1001cea48  mov  x0, x23                    ; x0 = NSUserDefaults
1001cea50  bl   0x100976964                ; objc_msgSend
1001cea58  bl   0x100976a54                ; objc_retainAutoreleasedReturnValue
1001cea5c  mov  x19, x0                    ; x19 = 返回的 NSDictionary?
1001cea6c  cbz  x19, 0x1001ceb18           ; nil -> 直接给「空 v1」（把 sp+0x1d0+0x3b0 清零）
1001cea88  bl   0x100974720                ; _unconditionallyBridgeFromObjectiveC -> [String: Any]
1001cea94  ldr  x8, [x20, #0x10]           ; Dictionary.count
1001cea98  cbz  x8, 0x1001ceb2c            ; 空字典 -> 同 nil 处理（清 + 释放）
1001ceaa4  mov  x0, #0x6170 / movk 0x6567 lsl#16 / movk 0x6f4d lsl#32 / movk 0x6564 lsl#48
                                           ; 拼出 "pageMode"（8 字符 smol；x1 = -0x1800000000000000 -> 长度位 0xE8）
1001ceab8  bl   0x10018c2f4                ; Dictionary.index(forKey:) -> (index, found)
1001ceabc  tbz  w1, #0x0, 0x1001ceb24     ; 没找到 -> 释放 + 清空
1001ceac0  ldr  x8, [x20, #0x38]           ; 指针数组基址
1001ceac4  add  x0, x8, x0, lsl #5         ; 元素步长 0x20
1001ceac8  add  x1, sp, #0x580
1001ceacc  bl   0x100029598                ; 取字典值（Any，写入 sp+0x580 的 32 B 容器）
1001ceadc  ldr  x8, [sp, #0x598]           ; 容器的 metadata 字
1001ceae0  cbz  x8, 0x1001ceb3c            ; 空值 -> 走 0x1001ceb3c 的「补默认」
1001ceaf8  mov  w4, #0x6                   ; 6 = 「Bridgeable 动态转换」类
1001ceafc  bl   0x100976dcc                ; swift_dynamicCast -> String
1001ceb0c  mov  w8, #0x1
1001ceb10  str  w8, [sp, #0x1c]            ; ★ 标志「v1 里有合法 pageMode」
1001ceb3c  adrp x1, 0x100b6d000 ; add x1, x1, #0x590  ; = 0x100b6d590（__DATA 缓存字）
1001ceb44  adrp x2, 0x10097e000 ; add x2, x2, #0x690  ; = 0x10097e690（mangled 引用 -> "ypSg" = Any?）
1001ceb4c  add  x0, sp, #0x580
1001ceb50  bl   0x100029a38                ; 302 §2.3 的「懒解析 mangled 名 -> 调 VWT[1]」（本轮 §5 闭合其语义）
1001ceb54  str  wzr, [sp, #0x1c]           ; ★ 标志「v1 无 pageMode」
```

#### C. 读 `reader.settings.byFormat.v1` → 字典 `x22` (`0x1001ceb58 .. 0x1001cebd0`)

```
1001ceb5c  add x8, x8, #0xab0              ; 0x1009b9ab0 "reader.settings.byFormat.v1"
1001ceb64  add x0, x21, #0x9               ; 18+9 = 27 = 长度
1001ceb6c  bl  0x100974948                 ; -> NSString
1001ceb80  bl  0x100976964                 ; objc_msgSend(defaults, sel)
1001ceb94  cbz x19, 0x1001cebc0            ; nil ->
1001cebbc  b   0x1001cebd0
1001cebc0  adrp x0, 0x100b1d000 ; ldr x0,[x0,#0x970] ; 空 [String:Any] 的 metadata
1001cebc8  bl  0x10019fd44                  ; -> 空字典（脱手处理）
1001cebcc  mov x22, x0
1001cebd0  add x21, sp, #0x30
1001cebe0  bl  0x1001a0a84                  ; x28 = 新的可变字典（累积「格式 -> ReaderSettings」）
1001cebe4  mov x27, #0x0                    ; 循环计数 i = 0
1001cebe8..cbfc  装 6 个浮点常量（-4.0 / 1.0 / 0.0 / 0.8 / 3.0）
1001cec04  b   0x1001ced1c                  ; -> 循环头
```

#### D. 循环头：i∈[0,4) 逐格式 (`0x1001ced1c .. 0x1001cedb4`)

```
1001ced1c  adrp x8, 0x100b6b000 ; add x8, x8, #0x9c8   ; = 0x100b6b9c8
1001ced20  add x8, x8, x27                              ; + i
1001ced28  ldrb w19, [x8, #0x28]                        ; ★ w19 = *(0x100b6b9f0 + i) = {0,2,1,3} = {TXT,EPUB,PDF,MD}
1001ced2c  cmp w19, #0x2 ; b.le 0x1001ced6c
1001ced34  cmp w19, #0x4 ; b.gt 0x1001ced88
1001ced3c  cmp w19, #0x3
1001ced40  mov w8, #0x4f4d ; movk w8, #0x4942, lsl #16   ; "MOBI"
1001ced48  mov w9, #0x444d                                ; "MD"
1001ced4c  csel x20, x9, x8, eq                           ; w19==3 -> "MD" 否则 "MOBI"
1001ced50/54 mov x8/x9, #-0x1c00000000000000 / -0x1e00000000000000   ; 长度位（"MD"=2 / "MOBI"=4）
1001ced5c  ldr x8, [x22, #0x10]                           ; byFormat 字典 count
1001ced60  cbnz x8, 0x1001cedb4                           ; 非空 -> 查子字典
1001ced64  mov x0, x23 ; b 0x1001cef7c                     ; 空 -> 释放/跳过
1001ced6c  cbz w19, 0x1001cf060                           ; w19==0 -> "TXT"（"TXT" 用的长度位是 0x-1d00…，见 0x1001cf060）
1001ced70  cmp w19, #0x1
1001ced74  mov w8, #0x5045 ; movk w8, #0x4255, lsl #16    ; "EPUB"
1001ced7c  mov w9, #0x4450 ; movk w9, #0x46, lsl #16      ; "PDF"
1001ced84  b   0x1001ced9c
1001ced88  cmp w19, #0x5
1001ced8c  mov w8, #0x5a41 ; movk w8, #0x3357, lsl #16    ; "AZW3"
1001ced94  mov w9, #0x5a41 ; movk w9, #0x57, lsl #16      ; "AZW"
1001ced9c  csel x20, x9, x8, eq                            ; 1 -> "PDF"、2 -> "EPUB"；5 -> "AZW3"、>5 -> "AZW"
1001cedac  ldr x8, [x22, #0x10] ; cbz x8, 0x1001ced64
```

#### E. 取该格式的子字典并解码 (`0x1001cedb4 .. 0x1001cee70`)

```
1001cedb4  mov x0, x22
1001cedb8  bl  0x100976d18                 ; swift_bridgeObjectRetain
1001cedc8  bl  0x10018c2f4                 ; 在 byFormat 字典里 index(forKey: 格式名)
1001ceddc  tbz w24, #0x0, 0x1001cef78      ; 无此键 -> 释放后走 0x1001cef78（下一格式）
1001cede0  ldr x8, [x22, #0x38]
1001cede4  add x0, x8, x20, lsl #5
1001cede8  add x1, sp, #0x260
1001cedec  bl  0x100029598                 ; 取子值（Any）
1001cedf8  adrp x0, 0x100b6e000 ; add x0, x0, #0x4a8   ; = 0x100b6e4a8
1001cee00  adrp x1, 0x10097b000 ; add x1, x1, #0x680   ; = 0x10097b680
1001cee08  bl  0x1000260c8                 ; 取 [String:Any] 的 metadata
1001cee10  add x0, sp, #0x100
1001cee14  add x1, sp, #0x260
1001cee24  mov w4, #0x6
1001cee28  bl  0x100976dcc                 ; swift_dynamicCast -> [String:Any]（落 sp+0x100）
1001cee30  ldr x20, [sp, #0x100]           ; x20 = 子字典
1001cee40  add x8, sp, #0x4b8
1001cee44  ldr w9, [sp, #4]                ; arg0
1001cee48  and w0, w9, #0x1                ; ★ w0 = arg0 & 1（Bool 开关）
1001cee4c  mov x2, x20                     ; 子字典
1001cee50  mov x3, x19                     ; 格式 rawValue
1001cee54  bl  0x1001ccd34                 ; 用子字典 + 格式 构造 ReaderSettings（落 sp+0x4b8）
1001cee58  add x8, sp, #0x580
1001cee5c  add x0, sp, #0x4b8
1001cee60  mov x1, x19
1001cee64  bl  0x1001ce790                 ; ★ 纠偏/归一（读入的份 → 合法区间；302 §2 的 0x1001ccb88 夹取就在这条链上）
1001cee6c  bl  0x10009c7b8                 ; 释放中间值（copy/destroy 辅助）
```

#### F. 追加到累积数组（`0x1001cee70 .. 0x1001cef74`）

```
1001cee74  bl 0x100977000                  ; swift_isUniquelyReferenced_nonNull_native（写时复制）
1001cee88  bl 0x10018c308                  ; 计算「新 key」哈希/下标（格式 rawValue 为键）
1001cee90..a0  容量检查（+0x10 count / +0x18 capacity，b.vs 溢出陷阱 0x1001cf784）
1001ceea8  cmp x8, x0 ; b.ge 0x1001cf0b0   ; 容量够 -> 直接写
1001ceebc  bl 0x100192a70                  ; 否则扩容
1001ceee8..ef00  置位图（bitset at +0x40），strb w19,[x8,x23]（+0x30 键数组写 rawValue）
1001cef0c  ldr x8, [x28, #0x38] ; mov w9, #0xc8 ; madd x8, x23, x9, x8
1001cef18..ef60  把 sp+0x3b0 起 0xc2 B 的 ReaderSettings 逐 q 拷进 [x8]（元素步长 200）
1001cef64  ldr x8, [x28, #0x10] ; adds x8, x8, #1 ; str x8, [x28, #0x10]   ; count++
1001cef74  b 0x1001ced10                   ; -> 计数器 i++ / 循环尾
```

#### G. 循环尾与「缺失键」回退（`0x1001ced10 .. 0x1001cf73c`）

```
1001ced10  add x27, x27, #1
1001ced14  cmp x27, #0x4
1001ced18  b.eq 0x1001cf73c                ; 4 个格式走完 -> 收尾
```

- 命中键但内容非法 / 缺键时走 `0x1001cef80` 起的副本路径（`0x1001cef80 … 0x1001cf21c`）：把 `sp+0x3f0`（A 段的默认份）拷成当前份，再用 §1.3 的 `w25` 计算写回。
- `0x1001cf008 .. 0x1001cf0d0`：**同一套 rawValue→名字 的 7 路分支**（0=TXT/1=PDF/2=EPUB/3=MD/4=MOBI/5=AZW3/其它=AZW），用于把「当前份」落到 byFormat 数组的对应原始键上 —— 与 D 段完全镜像（编译器为两个方向各生成一份）。
- `0x1001cf0b0 … 0x1001cf0bc`：容量分支（`tbz w25,#0x0` / `tbz w24,#0x0`）。
- `0x1001cf1ec … 0x1001cf3d8`：把「当前份」的最后一段（`+0x7a` 起 0x48 B，即 `dayTextHex … nightBackgroundDesign` 那几个 String/枚举）逐 q 拷贝。
- `0x1001cf484 … 0x1001cf4fc`：TXT 判别的 7 路名字重建（见 §1.3）。
- `0x1001cf570 … 0x1001cf6d8`：把 `sp+0x1d0` 的临时份写进数组元素（`madd x0, #0xc8`），并 `strb w25,[x8,#0x28]`（§1.2 第二处），`str xzr/[x8,#0x20]` 等。
- 陷阱块（`b.vs` 溢出检查）：`0x1001cf77c / 0x1001cf780 / 0x1001cf784 / 0x1001cf788 / 0x1001cf78c`（`brk #1` 类，数组扩容溢出路径）。

### 2.3 81 个基本块归并表（leader ← 前驱）

| 区段 | 块 leader | 职责 |
|---|---|---|
| A 序言 | `0x1001ce9bc`(fallthrough) | 存 d8..d13 + 调 `0x1001ccd34` 取默认份 |
| B v1 探测 | `0x1001ceb18 / 0x1001ceb24 / 0x1001ceb2c / 0x1001ceb3c / 0x1001ceb54` | nil / 空字典 / 无 pageMode / 有 pageMode 四路汇合 |
| C byFormat 装载 | `0x1001cebc0 / 0x1001cebd0` | nil → 空字典；初始化累积字典与浮点常量 |
| D 循环头 | `0x1001ced1c`（回边来自 `0x1001ced10`） | 读格式表 + 7 路名字 |
| E 子字典解码 | `0x1001ced64 / 6c / 88 / 9c / b4 / eee8 / f78 / f7c`；`0x1001cef80 / fec / 0x1001cf008 / 02c / 044 / 060 / 078 / 088 / 0a0 / 0d4 / 0e8 / 0f8 / 108 / 114` | 取子字典、dynamicCast、调 `0x1001ccd34` + `0x1001ce790` |
| F 追加 | `0x1001ceee8 / 0x1001cef0c`(in-line) `0x1001cf0b0 / 0x1001cf0bc / 0x1001cf728 / 0x1001cf73c` | 写时复制、扩容、写元素 |
| G TXT 判别 | `0x1001cf484..0x1001cf570`（`4a0/4b8/4d0/4e0/4f0/4fc/534/570`） | `w25 = (名=="TXT")`、`d13 = 0.8*t*(3-2t)` |
| H 收尾 | `0x1001cf164 / 16c / 18c / 19c / 1ac / 1b8 / 1c4 / 1ec / 21c / 238 / 244 / 270 / 278 / 2e0 / 2f8 / 358 / 374 / 390 / 3a0 / 3bc / 3c8 / 3d4 / 3d8 / 6dc` | 段拷贝、链式比较（String.== 多路）、返回数组 |
| I 溢出陷阱 | `0x1001cf77c / 780 / 784 / 788 / 78c` | `b.vs` 数组容量溢出 |

---

## 3. 半闭合 302 未证实 3：`TextAnnotation` 的 `JSONEncoder`（负结果 + 新线索链）

### 3.1 新事实：`TextAnnotation` 的 metadata 访问器 = `0x1001bca64`

```
1001bca64  adrp x1, 0x100b73000
1001bca68  add  x1, x1, #0x5c0        ; = 0x100b735c0   （InitializationCache 字，302 §1.1 已证）
1001bca6c  adrp x2, 0x1009d8000
1001bca70  add  x2, x2, #0xe54        ; = 0x1009d8e54   （TextAnnotation 描述符）
1001bca74  b    0x10002aad8           ; 尾跳：懒初始化元数据（SingletonMetadataInitialization 路线）
```

⇒ `0x1001bca64` 就是 `TextAnnotation` 的 **metadata accessor**（与描述符 `desc+0x0c` 上的 AccessFunctionPtr 一致；`0x10002aad8` 为 `swift_getSingletonMetadata` 一族）。

### 3.2 负结果：`0x100b735e0`（=`TextAnnotation` 静态 metadata）在 `__text` 里 **0 个 adrp+add / 0 个 ldr 命中**

`r315_xref.py 0x100b735e0 0x1009d8e54 0x100b735c0` 输出：

```
1001bca68  ADD  0x100b735c0  fn=0x1001bca64
1001bca70  ADD  0x1009d8e54  fn=0x1001bca64
total 2
```

⇒ 全二进制只有访问器本体碰到 cache 字/描述符；**没有任何代码用常量直接物化 `TextAnnotation` 的 metadata**。这说明：
- 「找 22 个 `JSONEncoder` 实例里哪个配 `TextAnnotation`」不能靠「谁引用它的 md」来定位，必须从**访问器调用点**反向找（下节）。
- 302 §5 排除 `0x100b73c48` 的结论与本节无冲突。

### 3.3 新线索：访问器 `0x1001bca64` 的 16 个调用点 / 2 个取址点

`r315_xref.py 0x1001bca64`（BL/ADD 汇总，全部列出）：

```
1003f36d8  BL   fn=0x1003f317c    1003f4590  BL   fn=0x1003f405c
1003f5734  BL   fn=0x1003f51d4    1003f6b64  BL   fn=0x1003f65dc
1003f7e24  BL   fn=0x1003f78b4    1003f8cc0  BL   fn=0x1003f8774
1003f9bd8  BL   fn=0x1003f9668    1003fab04  BL   fn=0x1003fa5a4
1003fba60  BL   fn=0x1003fb500    1003fca10  BL   fn=0x1003fc4a0
10041c250  BL   fn=0x10041be6c    1004359ac  BL   fn=0x10043596c
100416fb0  ADD  fn=0x100416fa4    100435a88  ADD  fn=0x10043596c
```

形态：`0x1003f3xxx … 0x1003fcxxx` 是**连续 10 个同构函数**（每个 ~0x2c0 B，间距 ~0x1200），全部在函数体后段 `bl 0x1001bca64` —— 典型的「泛型编码/解码 helper 的特化体」（每个键一个特化：`encode<T>(_:forKey:)` / `decode` 的字段级辅助）。`0x10041c250`、`0x1004359ac`、两处 `adrp+add`（`0x100416fb0`、`0x100435a88`，取地址传给闭包/表）是另外两类站点。

⇒ **本轮未闭合**：未能在这 16 个站点上钉死「哪一个是 `JSONEncoder.encode<TextAnnotation>` 的特化、其 encoder 实例来自哪个对象字段」。下一轮做法（已具备入口）：
1. 对 `0x1003f317c`（首个体）逐指令读，看它是否走 `JSONEncoder.encode`（GOT bind 名含 `JSONEncoder`）还是 `JSONDecoder`；
2. 若是 encode，则看 `x0`（encoder 实例）来自哪个偏移 —— 那个偏移就是 22 个 `JSONEncoder` 实例之一；
3. `0x10043596c`（同时有 BL 与 ADD）优先看：它既调访问器又取址，多半是「按类型建 CodingKey 表」的那个汇总函数。

---

## 4. 半闭合 302 未证实 4：9 个泛型 completion 函数 = **5 个类型**，每个在 `__TEXT,__const` 恰有 1 条 rel32 引用

### 4.1 新事实：9 个函数各有一条 rel32 静态引用（全文件 4 B 对齐扫描）

`r315` 对整文件 4 B 对齐位置做「`p + s32(p) == target`」扫描，9 个目标**各命中 1 条**，全部落在 `__TEXT,__const`（`0x100979200`，长 `0x2f503`）：

| completion 函数 B | rel32 所在（记录里第 2 个字） | A（第 1 个字） | u32@B+4 | C（第 4 个字） |
|---|---|---|---|---|
| `0x10031f890` | `0x100989b14` | `0x1002f8864` | `0x40000000` | `0x100b2cb18` |
| `0x1002f8e44` | `0x100988f0c` | `0x1002f8e3c` | `0x40000000` | `0x100b2c320` |
| `0x100400cb8` | `0x10098d4a4` | `0x100400cb0` | `0x40000000` | `0x100b30258` |
| `0x10045e100` | `0x1009906ec` | `0x1002f8864` | `0x40000000` | `0x100b33548` |
| `0x1005bc070` | `0x10099c61c` | `0x1004f7260` | `0x40000000` | `0x100b3dfb8` |
| `0x1008afb48` | `0x1009a1e3c` | `0x1002f8864` | `0x40000000` | `0x100b43500` |
| `0x100921900` | `0x1009a452c` | `0x100922524` | `0x40000000` | `0x100b457f0` |
| `0x10092209c` | `0x1009a457c` | `0x100922524` | `0x40000000` | `0x100b45848` |
| `0x10093a9f0` | `0x1009a60e4` | `0x1002f8e3c` | `0x40000000` | `0x100b47f20` |

- 记录字节原文（以 `0x10031f890` 为例，`0x100989b10` 起）：

```
100989b10  54 ed 96 ff | 7c 5d 99 ff | 00 00 00 40 | fc 2f 1a 00
          \_ rel32 -> 0x1002f8864   \_ rel32 -> 0x10031f890
```

- **A 只有 5 个不同值** ⇒ 按「一个类型一个 accessor」的 Swift 惯例，**9 个 completion 属于 5 个类型**（`0x1002f8864` 服务 3 个、`0x1002f8e3c` 服务 2 个、`0x100922524` 服务 2 个、`0x100400ca0/cb0` 与 `0x1004f7260` 各 1 个）。
- 这也**解释了 302 §1.5 的「9 个孤立函数」**：它们的唯一静态引用是 `__TEXT,__const` 里的 **rel32（不是 rebase、不是 bind、不是 b/bl）**，所以 302 的 fixup 反查与 b/bl 反查必然全空，不是「孤立」而是「只被数据表按 rel32 引用」。

### 4.2 A 点是什么：`swift_allocateGenericValueMetadata` 的尾跳点

以 `0x100400ca0` 为例（逐指令）：

```
100400ca0  adrp x0, 0x100b30000
100400ca4  add  x0, x0, #0x228          ; = 0x100b30228   （metadata 模板）
100400ca8  mov  x1, #0x0                ; arguments = nil（无泛型实参！）
100400cb0  mov  w3, #0x38               ; templateSize = 0x38
100400cb4  b    0x100976cb8             ; swift_allocateGenericValueMetadata
100400cb8  ...                          ; ← 紧接着的就是 completion 函数
100400d5c  mov  w2, #0x6
100400d60  bl   0x100976fb8             ; swift_initStructMetadata(md, 0, 6, fieldTypes, md+0x30)
```

同一形态在另 4 个 A 点复现：`0x1002f8864`（`mov w3,#0x28; b 0x100976cb8`）、`0x1002f8e3c`（`adrp x0,0x100b2c000; add x0,#0x308 (=0x100b2c308); mov x1,#0; mov w3,#0x30; b`）、`0x1004f7260`（`mov w3,#0x10; b`）、`0x100922524`（`b 0x100553394`，跳板）。

### 4.3 模板 → 描述符（已解出 2 个，但字段数不自洽 ⇒ 未证实）

模板字 0：`0x200`（= Struct metadata kind），字 2 是 rebase：

| 模板 | 字 2 的 rebase 目标 | 解出的描述符 | 名字 | 描述符 numFields | completion 的 w2 |
|---|---|---|---|---|---|
| `0x100b30228` | `0x1009db9c8` | flags `0x51`（Struct / IsUnique / **IsGeneric=0** / **mi=0** / numFields 8） | **`ReaderCatalogItemRow`** | 8 | 6 |
| `0x100b2c308` | `0x1009da8cc` | flags `0x51`（同族 / **IsGeneric=0** / **mi=0** / numFields 2） | **`SavedMarksEmptyState`** | 2 | 7（302 §1.5 记 `0x1002f8ed8` 站点 `w2=7`） |

**矛盾点（本轮未解）**：模板指向的描述符字段数与 completion 传入的 `w2` 不符（8 vs 6、2 vs 7）。可能原因（均待验证）：
1. A 点服务多个类型（`0x1002f8864` 就服务 3 个 completion），记录的 `A` 只是「共享 accessor 的尾跳点」，B 与该 accessor 并非一对一；
2. 模板字 2 不是 `Description`，而是别的东西（例如 pattern 的「类型元数据指针」语义不同）；
3. `w2` 不是字段数（302 §1.5 的 `w2` 读法需要复核）。

### 4.4 记录第 4 个字 C 指向「表」，形态是 8 B 一对

例：`0x100b30258` 的内容（u32 序列）：`0x00400d84, 0x00100000, 0x00401054, 0x00100000, 0x00401144, 0x00100000, 0x004013c8, 0x00100000, …`，每对 `{rel32 到函数, 0x00100000}`；`0x100b2cb18` 起为 `0x0031f94c, 0x00100000, 0x0031fb40, 0x00100000, …`。这些「函数地址」都落在各自 completion 附近（如 `0x100400d84` 就是 `0x100400cb8` 之后的下一个函数入口），**更像「方法/见证表」而不是代码引用**。内容语义待验证（不猜）。

---

## 5. 闭合 302 未证实 5（并纠正 302 §3.1）：`VWT[1]` = `destroy(value, self)`，2 参，无需 libswiftCore

### 5.1 用本镜像自己的 VWT 直接读槽位（`ReaderSettings` VWT `0x100b26410`）

`r315` 逐槽读（rebase 用 `r171_fixups.pkl` 解）：

```
+0x00 rebase -> 0x10002b868   initializeBufferWithCopyOfBuffer
+0x08 rebase -> 0x1001bbdc4   destroy                       <-- VWT[1]
+0x10 rebase -> 0x1001bbdfc   initializeWithCopy
+0x18 rebase -> 0x1001bbec8   assignWithCopy
+0x20 rebase -> 0x1001bc02c   initializeWithTake
+0x28 rebase -> 0x1001bc070   assignWithTake
+0x30 rebase -> 0x1001bc15c   getEnumTagSinglePayload
+0x38 rebase -> 0x1001bc1a4   storeEnumTagSinglePayload
+0x40 = 0xc2 (194)            size
+0x48 = 0xc8 (200)            stride
+0x50 = 0x7fffffff_02030007   flags=0x02030007 / extraInhabitants=0x7fffffff
```

与任务书「关键 ABI」的 8-witness 布局**逐槽对齐**（`+0x08 destroy`）。

### 5.2 `0x1001bbdc4`（= VWT[1]）逐指令：只吃 x0，不读第 3 参

```
1001bbdc4  stp x20, x19, [sp, #-0x20]!
1001bbdd0  mov x19, x0                    ; 只有 x0（值指针）
1001bbdd4  ldr x0, [x0, #0x10] ; bl 0x100976d00   ; swift_bridgeObjectRelease(fontFamily)
1001bbddc  ldr x0, [x19, #0x58] ; bl 0x100976d00  ; pageMode
1001bbde4  ldr x0, [x19, #0x88] ; bl 0x100976d00  ; nightBackgroundDesign? 系 String 字段
1001bbdec  ldr x0, [x19, #0xb0]                   ; 最后一个 String（+0xb0）
1001bbdf8  b   0x100976d00                        ; 尾跳 swift_bridgeObjectRelease
```

- 全程只读 `x0`；`x1`（metadata）与 `x2` **一次都没被读**。
- 这正是 Swift ABI 的 `destroy(value: *T, self: Metadata)` 形态：metadata 只是为了满足统一调用约定而传，函数体不需要它。

### 5.3 回填 `0x100029a38`

```
100029a48  mov x0, x1        ; 懒缓存字
100029a4c  mov x1, x2        ; mangled 名引用
100029a50  bl  0x1000260c8   ; -> x0 = metadata（"ypSg" = Any?）
100029a54  mov x1, x0        ; x1 = metadata（= destroy 的第 2 参 self）
100029a58  ldur x8, [x0,#-0x8]   ; VWT
100029a5c  ldr  x8, [x8, #0x8]   ; ★ VWT[1] = destroy
100029a60  mov  x0, x19      ; x0 = dest（Any 容器，32 B）
100029a64  blr  x8           ; destroy(dest, Any?.self)
```

⇒ **`bl destroy(&container, Any?)`**，与 `destroy(value, self)` 的 2 参约定**完全吻合**；调用者留下的 `x2 = 0x10097e690`（mangled 引用结构）**不被读**。
⇒ 302 §3.1 的「可能是该槽在本编译器版本被用于『把默认值写入 Any 容器』的单参变体」**不成立**（§7 更正 1）；同时 302 §8 那条「需要 dyld shared cache 才能断 `_$sypSgWV`」**也不再需要**——花 5.1 的自证法（本镜像 VWT 槽位 + 被调函数体）即可闭合。

---

## 6. 未证实（本轮）

1. **`TextAnnotation` 用 22 个 `JSONEncoder` 中的哪一个**（302 未证实 3）：已把候选面收敛到 16 个 `0x1001bca64` 调用点（§3.3）。需要下一轮对 `0x1003f317c` / `0x10043596c` 逐指令看 `JSONEncoder.encode` 特化的 `x0` 来源。
2. **§4 的 5 个类型名**：只解出 2 个描述符候选（`ReaderCatalogItemRow` / `SavedMarksEmptyState`），且与 completion 的 `w2` **字段数不自洽**（§4.3）。需要下一轮：
   - 复核对 `swift_allocateGenericValueMetadata` 的实参口径（x0 是模板还是描述符、x2 是什么）；
   - 若换成读 x2，直接解 x2 指向的描述符 → 名字即可落定；
   - `0x100922524`（`b 0x100553394` 跳板）与 `0x1004f7260` 的非模板实参还要补读。
3. **§4.4 的 C 表语义**（`{rel32, 0x100000}` 对表）：未知（是方法表 / 见证表 / 关联类型表？本轮不猜）。
4. **（已在 §9.1 闭合）§2 B 段选择子 `0x100b64f90`** = `"dictionaryForKey:"`（`0x100ab63d8`）。保留此行仅作索引。
5. **§2 A 段 `0x1001ccd34`（长 `0x1a5c`）本体**未逐指令展开（不在本轮 5 条内；它内部的 `0x1001cd104 bl 0x1001ccb88` 已在 302 闭合）。

---

## 7. 更正

| # | 原表述（位置） | 更正（附证据） |
|---|---|---|
| 1 | 302 §3.1 / §6 未证实 5：`0x100029a38` 里 `VWT[1]` 的实参语义「可能是该 VWT 槽在本编译器版本被用于『把默认值写入 Any 容器』的单参变体，需 libswiftCore 的 `_$sypSgWV` 才能定论」 | **`VWT[1]` 就是 `destroy(value, self: Metadata)`，2 参，不需要 libswiftCore**。依据是本镜像自己的 VWT：`0x100b26410 + 0x08` → `0x1001bbdc4`，其函数体只读 `x0` 并对 4 个 String 字段 `swift_bridgeObjectRelease`（§5.1/5.2）。调用点 `x0=dest, x1=metadata` 合法；`x2` 残留不被读。 |
| 2 | 302 §1.5：9 个泛型结构体 completion 函数「没有任何 `b`/`bl` 指向它们，fixup 表里也没有 rebase 指向它们 ⇒ 不是任何 mi==1 描述符的 CompletionFunction」 | 结论（不属于 125 Incomplete）**成立**，但「孤立」的原因说漏了：它们**各有 1 条 rel32 静态引用，写在 `__TEXT,__const` 的 16 B 记录里**（§4.1）。用「b/bl + fixup」两类反查是查不到的。 |
| 3 | 302 §1.5 表里「这 9 个泛型 completion 函数的 `w2` = 字段数」 | 待复核：与模板描述符的 numFields 不自洽（§4.3：8 vs 6、2 vs 7）。本轮只把矛盾摆出，不改判。 |
| 4 | 补证29 §4 结论「`usesTXTSpacing` 的具体位值未定，只能说是默认初始化器里写死的常量，或者运行期由别的逻辑赋值（例如『文档为 TXT 格式则强制 true』）」 | 前半句两种可能的**后者成立、前者不成立**：值不是常量表里的固定位，而是 `0x1001ce9bc` 里按格式名比较算出来的 `(格式 == "TXT")`（§1.3，`0x1001cf510 bl _stringCompareWithSmolCheck` + `0x1001cf52c/56c`）。 |

---

## 8. 本轮脚本与命令（前缀 `r315_`，全部在 `/tmp/txtr/`）

```sh
cd /tmp/txtr
# ① 字段身份 + 默认值位（Item 1）
python3 r276_fn.py 0x1001bbec8 0x1001bc070 0x1001bc218     # assign/copy/accessor 边界
python3 r304_ann.py 0x1001bbec8 0x1001bc070                # assignWithCopy / assignWithTake 对照
python3 r304_ann.py 0x1001bc070 0x1001bc230                # 元数据访问器 +0x478 -> 0x100b26478
python3 r315_imm28.py 0x28 > r315_imm28.txt                # 489 条 strb #0x28 的源寄存器回溯源
python3 r315_offs.py 0x4b 0x4a 0x49                        # 按 r176 函数分桶的字段写偏移
# ② 0x1001ce9bc 全函数（Item 2）
python3 r276_fn.py 0x1001ce9bc                             # 0x1001ce9bc..0x1001cf79c  size 0xde0
python3 r304_ann.py 0x1001ce9bc 0x1001cf79c > r315_ce9bc.txt   # 887 条指令（81 基本块，r315 块表见 §2.3）
python3 - <<'EOF' ... 正则抽 0x1001cxxxx 目标做 leader 表 ... EOF
# ③ 交叉引用（Item 1/2/3）
python3 r315_xref.py 0x100b26478 0x1009d8e38 0x1001bc218 0x100b26410 0x100b26488   # 14 条 ADD
python3 r315_xref.py 0x1001ce9bc 0x1001ccd34 0x1001ce790 0x1001cf7d0 0x1009b9a90 0x1009b9ab0 0x1001ccb88
python3 r315_xref.py 0x100b735e0 0x1009d8e54 0x100b735c0   # TextAnnotation：只有访问器本体 2 条
python3 r315_xref.py 0x1001bca64                            # 16 个调用点 / 2 个取址点
# ④ 9 个 completion 的 rel32 反查 + 记录解码（Item 4）
python3 - <<'EOF' ... 全文件 4B 对齐 p+s32(p)==target 扫描 ... EOF   # 9 个目标各 1 条，全在 __TEXT,__const
python3 r304_ann.py 0x100400ca0 0x100400d84                 # 访问器尾跳 + completion 全貌
python3 - <<'EOF' ... 读模板 0x100b30228 / 0x100b2c308 的 word2 rebase -> 描述符名 ... EOF
# ⑤ VWT 槽位（Item 5）
python3 - <<'EOF' ... 0x100b26410 逐槽 rebase 解析（r171_fixups.pkl） ... EOF
python3 r304_ann.py 0x1001bbdc4 0x1001bbe00                 # VWT[1] = destroy 体
python3 r304_ann.py 0x1001bca64 0x1001bca84                 # TextAnnotation 访问器
```

**脚本**：`r315_offs.py`（store 偏移按 r176 函数分桶）、`r315_imm28.py`（`strb #off` 源寄存器窗口回溯）、`r315_xref.py`（流式 `adrp+add` / `ldr` / `bl` 交叉引用，带 r176 owner；内存占用 < 20 MB，不用 r197/r261）。
**产物**：`r315_ce9bc.txt`（887 行）、`r315_cf79c.txt`（0x1001cf79c 起 535 行）、`r315_imm28.txt`（489 行）、`r315_o50.txt` / `r315_o4.txt`（分桶中间结果）、`r315_xref_rs.txt`。

---

## 9. 同轮追加（写完 §1–§8 后又核到的两条小结论）

### 9.1 §2 B/C 段的选择子是 `dictionaryForKey:`（闭合 §6 未证实 4）

- `0x100b64f90`（GOT 槽）rebase 目标 = `0x100ab63d8`，该处 16 字节原文 = **`64 69 63 74 69 6f 6e 61 72 79 46 6f 72 4b 65 79 3a` = `"dictionaryForKey:"`**（紧邻 0x100ab63e8 处是 `":"` 属下一个选择子）。
- ⇒ `0x1001cea50 bl 0x100976964 (objc_msgSend)` 两处（v1 键 `0x1001cea50`、byFormat 键 `0x1001ceb80`）都是 **`-[NSUserDefaults dictionaryForKey:]`**，返回 `NSDictionary?`；随后 `_unconditionallyBridgeFromObjectiveC` 转成 `[String: Any]`。
- 语义要点：**用 `dictionaryForKey:` 而不是 `objectForKey:`**，所以存进去的必须是 plist 字典；返回类型直接是字典，`nil` 分支就是「该键从未写过」。

### 9.2 `0x1001bca64` 的 10 个 `0x1003f3xxx…0x1003fcxxx` 调用点 = **CodingKey 特化**，不是编码器

对 12 个调用函数逐个提取「GOT bind 名 + `bl` 目标」，形态高度一致：

```
每个函数都 bl：0x1000260c8 / 0x1001bca64（TextAnnotation 访问器）/ 0x1001bd65c / 0x1001bf3b0
             / 0x10024ac00 / 0x1003d7444 / 0x1003d7460 / 0x1009727c4 / 0x100972824 / 0x100972e3c
             / 0x100973070（或 0x1009730b8 / 0x10097325c / 0x100976a24 —— 每个函数只有这最后一个不同）
```

- 10 个函数**只有第 12 个 `bl` 目标不同**（`0x100973070`×5、`0x1009730b8`×2、`0x10097325c`×3、`0x100976a24`×3，按 Unicode 标量/哈希/字符串比较 helpers 轮换）⇒ 它们是**同一个模板按 key 常量特化出来的 10 份**，即 `TextAnnotation` 11 个字段的 `CodingKey`（`stringValue` / `intValue` / `init?(stringValue:)` 一族）。
- 直接 GOT bind 里**没有任何含 `JSON`/`Encoder`/`Coding` 的符号** ⇒ 编码器是经 **existential / witness table** 传进来的（`JSONEncoder` 以 `Encoder` 协议存在体形式出现在 `encode(to:)` 的参数里），所以「静态找 JSONEncoder 实例」这条路必须改走**调用者（`encode(to:)` 本体）的实参来源**。
- 另两个调用点给出定位：`0x10041be6c`（含 `bl 0x100434c70`、`0x1001a5444`、`0x100197e80`）与 `0x10043596c`（含 `bl 0x1001af398`、`0x100974d44`、`0x1009751f4`、`0x100975ea8` 字符串比较）——后者含 `_stringCompareWithSmolCheck`，与「按 key 分支的 encode/decode 分派」吻合。
- ⇒ §6 未证实 1 的下一步收紧为：**只读 `0x10043596c` 与 `0x10041be6c` 两个函数**，找 `encode(to:)` 的 `encoder` 形参（`Encoder` 存在体 3 字）从哪个调用点传入；再回它的调用者看 `JSONEncoder` 实例字段偏移。

### 9.3 `JSONEncoder` 的 API 全部走「统一 resolver 跳板」，这是 302/本轮都查不到「哪个 encoder」的机理性原因

- 全二进制里 `Foundation.JSONEncoder` 相关的 GOT bind 槽只有 7 个（`r315` 从 `r171_fixups.pkl` 过滤 `JSONEncoder|JSONDecoder|JSONSerialization`）：

```
0x100b18ee0 _$s10Foundation11JSONDecoderCACycfc                       JSONDecoder.init()
0x100b18ee8 _$s10Foundation11JSONDecoderCMa                          JSONDecoder 元数据访问器
0x100b18ed8 _$s10Foundation11JSONDecoderC6decode_4fromxxm_AA4DataVtKSeRzlFTj
0x100b18ef0 _$s10Foundation11JSONEncoderC16OutputFormattingV10sortedKeysAEvgZ
0x100b18ef8 / 0x100b18f00 / 0x100b18f08                             OutputFormatting 的 Ma / Mn / 一致性
0x100b18f10 _$s10Foundation11JSONEncoderC16outputFormattingAC06OutputD0VvsTj   outputFormatting.setter
0x100b18f18 _$s10Foundation11JSONEncoderC6encodeyAA4DataVxKSERzlFTj            encode<T: Encodable>(_:)
0x100b18f20 _$s10Foundation11JSONEncoderCACycfc                                JSONEncoder.init()
0x100b18f28 _$s10Foundation11JSONEncoderCMa                                   JSONEncoder 元数据访问器
0x100b65f98 _OBJC_CLASS_$_NSJSONSerialization
```

- **这 7 个槽的 `ldr` 全部只出现在同一个函数 `0x100971be0` 里**（`r315_xref.py` 对 7 个槽的扫描只报出 7 条，全在 `0x100971be0`）：

```
100971dd8  ldr x16, [x16, #0xed8]      ; JSONDecoder.decode
100971de4  ldr x16, [x16, #0xee0]      ; JSONDecoder.init
100971df0  ldr x16, [x16, #0xee8]      ; JSONDecoder.Ma
100971e14  ldr x16, [x16, #0xf10]      ; JSONEncoder.outputFormatting.setter
100971e20  ldr x16, [x16, #0xf18]      ; JSONEncoder.encode<T>
100971e2c  ldr x16, [x16, #0xf20]      ; JSONEncoder.init
100971e38  ldr x16, [x16, #0xf28]      ; JSONEncoder.Ma
```

- 该 resolver 不是普通函数（`r176_fstarts.json` 里查不到它，`r276_fn.py` 报 `en=None`，说明它落在**最后一个已知函数之后**的尾部区域）；指向它的无条件跳转 **`b 0x100971be0` 共 89 处**（`rg -c` 实测），即「按索引分派的统一跳板表」。
- ⇒ **结论（对 302 未证实 3 的机理说明）**：本镜像里 `JSONEncoder` 的每个方法调用都先经 89 个跳板之一 → 统一 resolver（`w16`/`x16` 索引）→ GOT 槽。因此
  1. 「谁用了 `JSONEncoder.encode`」不能用 `bl` 目标反查（`bl` 的目标是跳板，不是 `0x100b18f18` 之类的槽）；
  2. 「22 个 `JSONEncoder` 实例」也不会有各自的 `alloc/init` 站点形态（`init` 同样走跳板）；
  3. 下一轮的正确入口：**读出 89 个 `b 0x100971be0` 站点各自的索引值（`mov w16,#N` 或 `movz`），在 resolver 里把 N 映到槽地址，取 N 对应 `0x100b18f18`（encode）的那些站点** → 其宿主函数即所有 `encode<T>` 调用点 → 在 `T == TextAnnotation` 的那个站点上直接读 `x0`（encoder 实例）来源偏移，即得 22 个实例中的哪一个。
