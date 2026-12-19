# 静页阅读反汇编取证 · PDF 与 Markdown 补证35（第 381 轮）

> 轮次：381。承接 `PDF与Markdown-补证34.md`（365）§四「未证实」1–5 中的 4 条（§四.3 UUID/Date VWT 需 lldb，本轮不碰）。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 函数边界只用 `r176_fstarts.json`；dump 用 `r326_dump.py <lo> <hi> [out]`；反查用 `r371_who.py` / `r373_adrldr.py` / `r369_callgraph.py` / `r370_adrpx.json`。
> 口径：每条结论「地址 + 指令/字节原文 + 中文解释」；分「闭合 / 强推断 / 未证实」；旧报告修正进「更正」节。
> 本轮点名 4 条：①`Set<T>`/0x78B Hashable 结构 T 的类型名；②`0x1000083b0` 的 x0 语义；③`0x10019cb94` withMutation 调用方链；④`0x10018a6a4` 语言本族语名映射器全表。

---

## 〇、方法（开工记录，正文随后逐节 file_edit 追加）

1. **素材与规则**：先读 `PDF与Markdown-补证34.md`（§四 未证实 1–5、§五 脚本）与 `任务书-下一会话续跑.md`「关键 ABI / 解码规则」「379 起新增/更正规则」。取用的既有规则：
   - `__swift5_typeref`：`0x01`=Context/Direct（rel32 → 本镜像描述符）、`0x02`=Context/Indirect（rel32 → GOT 槽）、`0x07`=关联一致性访问函数、`0x09`=metadata 访问函数、`0xFF`=对齐填充；rel32 基准 = **该 rel32 字段自身地址**。
   - FieldRecord 12 B 起于 `fd+16` = `[flags u32][MangledTypeName rel32][FieldName rel32]`；`FieldRecordFlags`：`0x1` IsIndirectCase、`0x2` IsVar、`0x4` IsArtificial。
   - 小字符串（smol）：判别半字节 `0xE`=ASCII / `0xA`=非 ASCII（高字节低半字节 = 字节计数）；内容 = LE8(w0) 接 LE7(w1)。
   - `swift_getTypeByMangledNameInContext2` 记录 8 B = `[i32 rel][u32 len]`，rel 基准 = rec 自身。
   - VWT 布局：`+0x40` size / `+0x48` stride / `+0x50` flags u32 / `+0x54` extraInhabitants。
2. **禁用工具**：r261 / r197_dump2 / r214_fast / r251_typeref（本机 OOM 或卡死），本轮未使用。
3. **落盘纪律**：本文件在开工 5 分钟内落标题+方法，随后每节结论即时 `file_edit` 追加。

---

## 一、结论汇总

（待填）

---

## 二、逐条证据

### 2.2（点名 2 / 补证34 §四-2）`0x1000083b0` 的 x0 = **书文件 URL**（闭合）

**结论：x0 是书**文件** URL（regular file），不是目录 URL。** 三条互不依赖的静态证据：

#### (a) 入参落栈 → 传给「常规文件校验器」：`URLResourceValues.isRegularFile` + `.fileSize`

```
1000083d8  mov  x28, x1                ; x1 = 格式字节（0=TXT 1=PDF 2=EPUB 3=MD 4=MOBI 5=AZW3，见 (c)）
1000083dc  mov  x23, x0                ; ★ 入参 URL 存 x23
...
100008510  str  x23, [x19, #0xb8]      ; ★ 入参 URL 落栈帧 0xb8（x19 = sp）
...
100008620  ldr  x24, [x19, #0xb8]      ; ★ 取回入参 URL
100008624  mov  x0, x24
100008628  mov  x1, x28                ; 格式字节
100008630  bl   0x10001be70            ; ★ 校验器（0x4e0 B）
```

`0x10001be70`（`r369_blprof.py 0x10001be70`）内部：

```
10001bfbc  bl   0x10097238c            ; Foundation.URL.resourceValues(forKeys:)（throws）
10001bffc  bl   0x1009721f4            ; URLResourceValues.isRegularFile  → Bool? 于 w0
10001c000  and  w8, w0, #0xff
10001c004  cmp  w8, #0x2               ; 2 = Optional.none（Swift 里 Bool? 的 0/1/2 打包）
10001c00c  b.eq 0x10001c020            ; nil → 走 error 分支
10001c010  tbz  w0, #0x0, 0x10001c020  ; ★ false → 走 error 分支（0x10001c038 swift_allocError）
10001c018  bl   0x100972224            ; URLResourceValues.fileSize → Int? 于 x0/w1
10001c01c  tbz  w1, #0x0, 0x10001c098
10001c09c  cmp  x0, #0x1               ; fileSize >= 1 才继续
10001c0a4  b.lt 0x10001c110            ; <1 → error
```

中文解释：`0x10001be70(url, format)` 是一个「文件必须先是一个**常规文件**、且 `fileSize >= 1`」的守卫。目录 URL 的 `isRegularFile` 为 false（`0x10001c010` 直接跳 error），因此 **x0 必为文件 URL**。

#### (b) PDF 分支把同一个 x0 直接喂给 `PDFDocument initWithURL:`

```
1000086a0  adrp x8, 0x100b6b000
1000086a4  ldrb w8, [x8, #0x1d9]       ; ★ 全局格式字节 0x100b6c1d9
1000086a8  cmp  w8, #0x2
1000086ac  b.le 0x1000086e4            ; ≤2 → 走 0/1/2 分支（含 PDF 分支）
1000086e4  cbz  w8, 0x1000088d8        ; 0 → TXT 分支
1000086e8  cmp  w8, #0x1
1000086ec  b.ne 0x1000088e8
1000086d8  mov  x0, #-0x1d00000000000000   ; 0xE300000000000000（3 字符小串）→ release
1000086dc  bl   0x100976d00            ; swift_bridgeObjectRelease
1000086e0  b    0x100008794            ; ★ 格式 == 1(PDF) 直接落到 PDF 元数据读取
...
100008794  mov  x0, x24                ; x24 = 入参 URL（(a) 的 0x100008620）
10000879c  bl   0x10001c350            ; ★ PDF 元数据读取
```

`0x10001c350`（0x13c B）里的 ObjC 证据（`r171_fixups.pkl` 解 GOT/selref）：

| 站点 | 槽 | 解出 |
|---|---|---|
| `10001c374 adrp x8,0x100b65000 / 10001c378 ldr x0,[x8,#0xf58]` | `0x100b65f58` | bind `_OBJC_CLASS_$_PDFDocument` |
| `10001c390 ldr x1,[x8,#0x588]` → `10001c39c objc_msgSend` | `0x100b64588` | sel `initWithURL:`（靠 `10001c384 bl 0x1009723c8 URL._bridgeToObjectiveC` 的 NSURL 作 x2） |
| `10001c3b0 ldr x1,[x8,#0x590]` | `0x100b64590` | sel `isEncrypted` |
| `10001c424 ldr x1,[x8,#0x598]` | `0x100b64598` | sel `pageCount`（`10001c430 cmp x0,#0x1 ; b.lt` 判页数 ≥1） |

⇒ 该分支调用 `[[PDFDocument alloc] initWithURL: <x0 as NSURL>]`。`PDFDocument` 只接受**文件** URL。同类判定在 `0x100008790`（`tbz w23,#0x0,0x100008800`）另有一份：把格式名与 `"PDF"` 比，相等则同样落 `0x100008794`。

#### (c) 路径字面量：目录名 `publication-v1`（smol 立即数）+ 文件名 `publication.json`（常量串）

```
100008804  mov  x20, x24               ; 保存 URL
100008808  bl   0x100972434            ; URL.deletingLastPathComponent()  → 父目录
10000880c  mov  x0, #0x7570            ; 0x74616369626c7570 → 字节 LE "publicat"
100008810  movk x0, #0x6c62, lsl #16   ; "bl"
100008814  movk x0, #0x6369, lsl #32   ; "ic"
100008818  movk x0, #0x7461, lsl #48   ; "at"
10000881c  mov  x1, #0x6f69            ; 0xee0031762d6e6f69 → 低 7 字节 "ion-v1"，高字节 0xEE = 小串 ASCII flag|len 14
100008820  movk x1, #0x2d6e, lsl #16   ; "n-"
100008824  movk x1, #0x3176, lsl #32   ; "v1"
100008828  movk x1, #0xee00, lsl #48   ; len 14
100008834  mov  w2, #0x1               ; isDirectory = true
10000883c  bl   0x1009723ec            ; appendingPathComponent("publication-v1", isDirectory:true)
...
100008858  adrp x8, 0x1009a9000
10000885c  add  x8, x8, #0x8c0         ; 0x1009a98c0 = "publication.json"（16 B，cstring 表命中）
100008860  sub  x8, x8, #0x20          ; → 字符串对象 0x1009a98a0，正文在对象 +0x20（377 规则）
10000886c  mov  x0, #0x10 ; movk x0,#0xd000,lsl #48   ; 大串头：len 0x10 = 16
100008878  bl   0x1009723f8            ; appendingPathComponent("publication.json")
```

⇒ 缓存路径 = **`<x0 的父目录>/publication-v1/publication.json`**；随后 `0x100008b14 bl 0x100972518 Data(contentsOf:)` 读、3 次 `0x1009725fc Data.write(to:)`（`0x10000999c / 0x100009cc0 / 0x10000a0f4`）写、`JSONDecoder/JSONEncoder`（`0x100008c54/c68/c94`、`0x10000982c/9840/988c`）编解码。

#### (d) 与补证34 的差异（定性不变，强度升级）

- 补证34 §2.2 的「强推断」依据只是「先 `deletingLastPathComponent` 再建目录」的反证法。本轮拿到**直接证据**：x0 被送进 `isRegularFile`+`fileSize` 守卫（(a)）并被送进 `PDFDocument initWithURL:`（(b)）⇒ **闭合为「书文件 URL」**。
- 缓存目录名 `publication-v1` **不是** cstring 表里的串（`B.find(b'publication-v1')` 无命中），是 `movz/movk` 拼出来的 14 字符小串（(c) 的立即数逐字可验）；`publication.json` 则是常量串 `0x1009a98c0`。
- 补证34 §四-2 的残线（设备侧样本）不再是必需项（降级为「可选旁证」，见 §四）。

### 2.3（点名 3 / 补证34 §四-5）`0x10019cb94` 的 withMutation 调用方链：闭包唯一被 `adrp+add` 取址，改的是 `AppLanguageStore+0x10`（`selection` 字节）—— 闭合

#### (a) `0x10019cb94` 全文（r176 边界 `0x10019cb94..0x10019cbb0`，0x1c B，字节原文 `fd7bbfa9 fd030091 800a40f9 81624039 37baff97 fd7bc1a8 c0035fd6`）

```
10019cb94  stp  x29, x30, [sp, #-0x10]!
10019cb98  mov  x29, sp
10019cb9c  ldr  x0, [x20, #0x10]        ; ★ 闭包箱 +0x10 = 捕获的 self（AppLanguageStore）
10019cba0  ldrb w1, [x20, #0x18]        ; ★ 闭包箱 +0x18 = 捕获的新枚举字节
10019cba4  bl   0x10018b480             ; ★ 唯一 bl 调用者（见 (b)）
10019cba8  ldp  x29, x30, [sp], #0x10
10019cbac  ret                          ; raw c0 03 5f d6（full.asm 漏行，按字节回补）
```

```
$ python3 r369_callgraph.py callers 0x10019cb94   → 0 条（它不是被 bl 调用的普通函数）
$ python3 r371_who.py 0x10019cb94
  == 0x10019cb94
    数据槽(rebase→本地址): 0
      code 0x10018348 ... → 实为 0x10018b348 add 直接   fn 0x10018b264
$ python3 r373_adrldr.py 0x10019cb94              → hits=0（无 adrp+ldr 取址）
$ python3 r369_callgraph.py callers 0x10018b480   → 1 条：0x10019cba4 in fn 0x10019cb94
```

⇒ **`0x10019cb94` 在全世界只有一个引用点**：`0x10018b348 adrp x2,0x10019c000 / 0x10018b34c add x2,x2,#0xb94`（在 `selection` setter `0x10018b264` 内），作为 **thick closure 的 fn 指针**（x2）传给 `0x10018b368 bl 0x100972b3c`。没有任何其它代码或数据槽引用它；`0x10018b480` 也只被这个闭包体调用。

#### (b) 调用方 = `selection` setter `0x10018b264`（0x21c B），闭包上下文在 `0x10018b30c/0x10018b310` 构造

```
10018b264  stp x24,x23,[sp,#-0x40]! …
10018b27c  mov  x19, x20                ; x19 = self（swiftself）；x20 兼作自省寄存器
10018b280  mov  x20, x0                 ; x20 = 新值（AppLanguage 枚举字节）
10018b284  ldrb w0, [x19, #0x10]        ; 旧字节
10018b288  bl   0x10018a4b0             ; 旧 raw → 语言码小串
10018b294  mov  x0, x20
10018b298  bl   0x10018a4b0             ; 新 raw → 语言码小串
10018b2a8  cmp  x0, x2
10018b2ac  ccmp x22, x1, #0x0, eq
10018b2b0  b.eq 0x10018b37c             ; 两个字相同 ⇒ 视为等
10018b2c0  bl   0x100975ea8             ; _stringCompareWithSmolCheck(lhs,rhs,expecting:0=.equal)
10018b2c4  mov  x23, x0                 ; w23 = (新旧语言码字符串相等)
...
10018b2d8  tbnz w23, #0x0, 0x10018b38c  ; ★ 相等 → 直接写 + 持久化（不走 withMutation）
10018b2dc  …                             ; ★ 不相等 → withMutation 路线
10018b2e4  bl   0x100976e98             ; swift_getKeyPath(0x10097fda8) = \AppLanguageStore.selection
10018b2f0  mov  w9, #0x19
10018b2f8  ldr  x16, [x16] ; 10018b2fc blr x16   ; __chkstk_darwin（GOT 0x100b19f28）
10018b304  sub  x21, x8, #0x20          ; ★ 只开 0x20 B 闭包箱（[hdr 0x10][self 8][byte 1]）
10018b30c  stur x19, [x8, #-0x10]       ; ★ box+0x10 = self
10018b310  sturb w20, [x8, #-0x8]       ; ★ box+0x18 = 新值字节
10018b338  bl   0x100026200             ; swift_getWitnessTable(cache 0x100b7f1a0, Ma 0x10018baf4, Mc 0x10097fd88)
10018b348  adrp x2, 0x10019c000
10018b34c  add  x2, x2, #0xb94          ; ★ x2 = 闭包 fn = 0x10019cb94
10018b350  sub  x0, x29, #0x38          ; x0 = &self 临时
10018b354  add  x4, x8, #0x8            ; （静态 keypath 的 type metadata）
10018b358  add  x20, x19, x20           ; &self._$observationRegistrar（ivar 偏移槽 0x100b72a78）
10018b35c  mov  x1, x22                 ; x1 = keyPath
10018b360  mov  x3, x21                 ; x3 = 闭包上下文（上面那个 0x20 B 箱）
10018b368  bl   0x100972b3c             ; ★ Observation.ObservationRegistrar.withMutation(of:keyPath:_:)
10018b370  bl   0x100977030             ; swift_release(keyPath)
10018b378  b    0x10018b468             ; 收尾
```

`0x100972b3c` 符号（`r368_stubmap.json`）：
`_$s11Observation0A9RegistrarV12withMutation2of7keyPath_q0_x_s03KeyG0Cyxq_Gq0_yKXEtKAA10ObservableRzr1_lF`
= `Observation.ObservationRegistrar.withMutation<A: Observable, B>(of: A, keyPath: KeyPath<A,B>, _: () throws -> ()) rethrows`。

#### (c) 闭包体 `0x10018b480`（r176 边界 `0x10018b480..0x10018b590`，0x110 B）= 真正落盘的 mutate

```
10018b494  mov  x19, x21                ; x21 = 闭包自省（未用）
10018b498  mov  x23, x0                 ; x0 = self（闭包 0x10019cb9c 传进来）
10018b49c  strb w1, [x0, #0x10]         ; ★ W3：写 AppLanguageStore+0x10 = 新枚举字节
10018b4a4/4b4   objc_opt_self + objc_msgSend([NSUserDefaults …], sel 0x100b648f0)
                                        ; ★ sel 0x100b648f0 → "standardUserDefaults"
10018b4c4  add  x0, x0, #0xda8          ; 0x10097fda8 = \AppLanguageStore.selection 的 KeyPath 常量
10018b4cc  bl   0x100976e98             ; swift_getKeyPath
10018b4f8  bl   0x100026200             ; 同 (b) 的 Observable witness table
10018b50c  bl   0x100972b48             ; ★ Observation.ObservationRegistrar.access(_:keyPath:)
                                        ;   （stubmap: _$s11Observation0A9RegistrarV6access_7keyPath…）
10018b518  ldrb w0, [x23, #0x10]        ; 读回刚写的字节
10018b51c  bl   0x10018a4b0             ; → 语言码小串（"zh-Hans"/"en"…）
10018b524  bl   0x100974948             ; String._bridgeToObjectiveC → NSString
10018b534  adrp x8, 0x1009b9000
10018b538  add  x8, x8, #0x630          ; 0x1009b9630 = "app.interfaceLanguage"（21 B）
10018b53c  sub  x8, x8, #0x20           ; 字符串对象 0x1009b9610，正文在 +0x20
10018b544  mov  x0, #0x15 ; movk x0,#0xd000,lsl #48   ; 大串头 len 21
10018b54c  bl   0x100974948             ; → NSString 键
10018b558  ldr  x1, [x8, #0xf00]        ; 0x100b64f00 → sel "setObject:forKey:"
10018b568  bl   0x100976964             ; ★ [[NSUserDefaults standardUserDefaults] setObject:<lang> forKey:@"app.interfaceLanguage"]
```

等值分支 `0x10018b38c`（`tbnz w23,#0x0` 落点 / `b.eq 0x10018b37c` 也落到它）是上面这段的**内联副本**：

```
10018b38c  strb w20, [x19, #0x10]       ; ★ W2：同一个字节
10018b398/3a4/3ac  [NSUserDefaults standardUserDefaults] → Swift String（旧值读出，未使用）
10018b3f8/3fc  keyPath + access(_:keyPath:)   ; 同 0x10018b50c
10018b408  ldrb w0, [x19, #0x10] → 0x10018a4b0 → 0x100974948
10018b43c  bl 0x100974948（"app.interfaceLanguage"）
10018b458  bl 0x100976964               ; setObject:forKey:
```

#### (d) 结论：改的是哪个状态字段 / withMutation 的真实语义

| 问题 | 答案 | 证据 |
|---|---|---|
| 改哪个字段 | `AppLanguageStore` 的存储字节 **`+0x10`**（`AppLanguage` 枚举 rawValue，唯一实例槽 `0x100bd8c48`）。与补证34 §2.3 的 W2(`0x10018b38c`)/W3(`0x10018b49c`) 是同一个字节 | `0x10019cb9c ldr x0,[x20,#0x10]` → `0x10018b49c strb w1,[x0,#0x10]` |
| withMutation 语义 | Swift **Observation 框架的写事务包装**：`ObservationRegistrar.withMutation(of:keyPath:_:)` 在闭包前后发 `willSet`/`didSet` 变更通知（`Observable` 观察者、SwiftUI 依赖 `\.selection` 的视图）。闭包内部才是真正的「写字节 + `access(_:keyPath:)`（读侧追踪）+ 持久化 UserDefaults」。**不是**「批量写入/事务回滚」，也**不**改任何别的字段 | `0x100972b3c` 的 mangled 名 = `ObservationRegistrar.withMutation(of:keyPath:_:)`；闭包 0x10019cb94 → 0x10018b480 只有 `strb +0x10` 一个写点 |
| 何时走它 | **新旧语言码字符串不相等**时才走 `withMutation`（`0x10018b2d8 tbnz w23,#0x0,0x10018b38c`：相等跳到内联直写；`b.eq 0x10018b37c` 的「字面相等」也落到直写）。相等时虽然仍写字节 + `access` + `setObject`，但**不**经 withMutation（不通知观察者） | (b)(c) 的控制流 |
| 调用方链 | `selection` setter `0x10018b264` →(adrp+add 取闭包 fn)→ `0x100972b3c withMutation` →(回调)→ 闭包 `0x10019cb94` → `0x10018b480`。setter 的 3 个 `bl` 调用方不变：`0x10018b254`(fn 0x10018b240)、`0x10019cb20`(fn 0x10019cb0c)、`0x100337b14`(fn 0x100337a88) | `r369_callgraph.py callers 0x10018b264` = 3 条 |

（`0x10019cb94` 的闭包箱 0x20 B 与「box+0x10 首个捕获」规则一致：`0x10018b30c stur x19,[x8,#-0x10]` / `0x10018b310 sturb w20,[x8,#-0x8]`，x8 = sp，box = sp-0x20。）

---

## 三、更正前轮

（待填）

---

## 四、未证实

（待填）

---

## 五、本轮新脚本清单（前缀 `r381a_`，均 `/tmp/txtr/`）

（待填）
