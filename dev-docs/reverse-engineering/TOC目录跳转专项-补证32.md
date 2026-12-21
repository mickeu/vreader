# TOC 目录跳转专项 · 补证32（第 433 轮 B 支）

> 承接 `TOC目录跳转专项-补证31.md` §四 未证实项 **U-31-B / U-31-C / U-31-D / U-31-F**（四条全点名；U-31-A 源级语法形式、U-31-E `SavedTextRow` 运行期偏移本轮不做，留档）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`（系统性漏 `ret` `0xd65f03c0`）；函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。
> 纪律：共享目录只用 `file_write` / `file_edit`；扫描全程 `rg`；新脚本前缀 `r433b_`，全部落 `/tmp/txtr/`；纯静态（不跑程序、不用 lldb）。

---

## 一、结论速览

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-31-B** `0x10018aafc` 语言匹配细则（含 `0x10018a4b0` 映射、`0x10019b728` 归一化、`w21==0x24` 判别） | **闭合**。`0x10018aafc(preferredLanguages: [String], selection: 1B tag) -> String` 三段：<br>① `0x10018a4b0(tag)` 把 `selection` 映射成语言串 `s`（**36 项跳转表 @`0x10097fbb0`**：tag 0→`"system"`、1→`"zh-Hans"`、2→`"en"`、3→`"zh-Hant"`、4..35→`es,pt-BR,hi,id,ja,ko,fr,de,ru,vi,th,it,nl,sv,da,nb,fi,pl,ar,he,cs,el,hu,ro,sk,hr,sl,tr,ms,uk,et,lv`）；<br>② `s != "system"` ⇒ **直接返回 `s`**（不读 `preferredLanguages`）；<br>③ `s == "system"` ⇒ 遍历 `preferredLanguages`，逐项 `0x10019b728(elem)` 得 1 字节 tag；`tag == 0x24` 跳过；否则 `append` 到 `[UInt8]` 累加器；**全遍历完后**取 `acc[0]` 回灌 `0x10018a4b0` 得语言串；`acc` 为空 ⇒ **硬回退 `"en"`**。<br>`0x10019b728` = 用 `Foundation.Locale(identifier:)` 解析：`languageCode == nil` → `0x24`；`"zh"`→ 看 `script`（`Hans`→1、`Hant`→3，其余/缺省看 `region`：`["TW","HK","MO"].contains{ $0 == region }` ? 3 : 1）；`"en"`→2；其余 33 个两字母码逐一比（含别名 **`in`→7(id)、`no`→19(nb)、`iw`→23(he)**）；未命中 → `0x24`。<br>**`0x24` = 36 不是 ASCII `'$'`**：36 = 36 个有效 tag(0..35) 之外的第一格空位（`Optional`/「未知」哨兵），`and w21,w0,#0xff; cmp w21,#0x24; b.eq 下一项` 就是 `compactMap` 的 nil 过滤。 | **闭合** |
| 2 | **U-31-C** `_selection` 的类型与取值集合 / `_preferredLanguages` 定型 | **闭合**。<br>· `_selection` 的 typeref `0x100a0a48e` = `02 91 db 10 00` + `\0` ⇒ **indirect symbolic reference**，rel32 → 槽 `0x100b18020`，`r171_fixups` 记 `('rebase', 0x1009d8c1c)` ⇒ 类型 = 描述符 `0x1009d8c1c` = **`txt_reader.AppLanguage`（Enum，36 cases，1 字节 tag，无载荷）**。<br>· 取值集合（字段记录顺序 = tag 序）：`0 system, 1 simplifiedChinese, 2 english, 3 traditionalChinese, 4 spanish, 5 brazilianPortuguese, 6 hindi, 7 indonesian, 8 japanese, 9 korean, 10 french, 11 german, 12 russian, 13 vietnamese, 14 thai, 15 italian, 16 dutch, 17 swedish, 18 danish, 19 norwegianBokmal, 20 finnish, 21 polish, 22 arabic, 23 hebrew, 24 czech, 25 greek, 26 hungarian, 27 romanian, 28 slovak, 29 croatian, 30 slovenian, 31 turkish, 32 malay, 33 ukrainian, 34 estonian, 35 latvian` —— 与 `0x10018a4b0` 的 36 项跳转表**逐项一一对应**（5→`pt-BR`、19→`nb`、23→`he` 全部吻合）。<br>· `_preferredLanguages` 的 typeref `0x100a5d1f4` 是**内联 mangled 类型** `53 61 79 53 53 47` = `Sa` `y` `SS` `G` = **`Array<String>`**（即 **`[String]`**），与 `0x10018aafc` 里 `[+0x10]=count / +0x20=元素` 的 `_ContiguousArrayStorage` 形态互证。<br>· 两个字段 `flags=0x2`（`var`）。**唯一未定**：`AppLanguage` 是否声明了 `String` 原始值（`0x10018a4b0` 既可能是 `rawValue` getter 也可能是计算属性），静态侧无 symbol/反射名可区分（见 §四 U-32-C1）。 | **闭合（类型/取值集）** |
| 3 | **U-31-F** 全局字典 `0x100b72a70`（`[String: Bundle]`）填充来源 | **闭合**。唯一写入者是 `0x10018bd98`（0x4cc B），由 `0x10019cb00 bl _swift_once(x0=0x100b6a938, x1=0x10018bd98)` 懒初始化（**全镜像唯一调用点**，且是「以函数指针传参」的 `_swift_once`，故普通 `bl` 扫描查不到）。函数体两段：<br>① **key 生成**：`i = 0..<36`（`cmp x22,#0x24`），`ldrb w26,[0x100b6af48 + i]`（36 字节表，实测 = **identity 0..35** = `AppLanguage` case 序号），经跳转表 `0x10018c264`（36×int32，基址 `0x10018be0c`）把 tag 译成语言码串（与 `0x10018a4b0` 的 36 项串表**逐项相同**；tag 0 走 `0x10018bde8` 直接跳过，tag 1 落进预置 `x24/x20`="zh-Hans"），再做 `== "system"` 比较（`0x10018bfc8` 字面量），不等则 `acc.append(tag)`（`strb w26,[x8,#0x20]` 到 `[UInt8]`）。⇒ **key 候选 = tag 1..35 共 35 个语言码**。<br>② **value 取 Bundle**：`x20 = &tags[0]` 逐字节 `ldrb w23,[x20],#1`：`objc_msgSend(NSBundle, @selector(mainBundle))`（GOT `0x100b64618`→`'mainBundle'`）→ `0x10018a4b0(tag)` 得语言码 → `String._bridgeToObjectiveC`（`0x100974948`）→ `objc_msgSend(mainBundle, @selector(pathForResource:ofType:), langCode, @"lproj")`（GOT `0x100b64ef0`→`'pathForResource:ofType:'`；`@"lproj"` = `0x10018c0dc..0x10018c0e8` 小串 5 字节 `6c 70 72 6f 6a`）→ `path != nil` 才 `[[NSBundle allocWithZone] initWithPath:path]`（GOT `0x100b64ef8`→`'initWithPath:'`）→ 得 `Bundle?`，非 nil 才把 24 B 元组 `(String 语言码, Bundle)` `stp x23,x24,[x8,#0x20]; str x25,[x8,#0x30]` 追加进 pairs 数组。<br>③ **成表**：`pairs.count` → `_DictionaryStorage.allocate(capacity:)`（`0x100975bd8`，metadata 走 `0x1000260c8(0x100b72b58, 0x10097fdf8)`）→ `bl 0x10019b2f4(x0=pairs, x1=1, x2=&dict)`（逐元素 `_StringGuts.hash(into:)`（GOT `0x100b1c7d0`）+ `0x10018c6c0` 哈希、`0x10018fe44` 扩容、重复键走 `fatalError`「Duplicate values for key」路径）→ `str x8,[0x100b72a70]`（`0x10018c220`）。<br>**闭合旁证**：`Payload/txt-reader.app/*.lproj` 实测 **35 个目录**，与 key 集合**逐项相等**（`zh-Hans, zh-Hant, en, es, pt-BR, hi, id, ja, ko, fr, de, ru, vi, th, it, nl, sv, da, nb, fi, pl, ar, he, cs, el, hu, ro, sk, hr, sl, tr, ms, uk, et, lv`），零差集。 | **闭合** |
| 4 | **U-31-D** 两个 identifier 的消费者语义 | （写作中） | — |

---

## 二、证据链

### 2.1 U-31-B：`0x10018aafc` 语言匹配细则（产物 `r433b_aafc.txt` / `r433b_a4b0.txt` / `r433b_b728.txt` / `r433b_langchain.out`）

#### (a) 函数边界与签名

`r176_fstarts.json`：`0x10018aafc` 是起点（idx 4742），下一起点 `0x10018acdc` ⇒ **size 0x1e0（480 B，120 条指令）**；唯一 `ret` @`0x10018acd0`（原始字 `0xd65f03c0`），`brk #1` 两个（`0x10018acd4` / `0x10018acd8`，越界陷阱，对应 `cmp x28,x25; b.hs` 与 `adds x27,x28,#1; b.vs`）。

形参（`0x10018ab18` 起）：
```
10018ab18: mov  x19, x0        ; ← x0 = 参数 #1 = preferredLanguages 的 Array 缓冲区指针
10018ab1c: mov  x20, #0x7973
10018ab20: movk x20, #0x7473, lsl #16
10018ab24: movk x20, #0x6d65, lsl #32   ; x20 = 0x006d_6574_7379_73 (LE 字节 73 79 73 74 65 6d) = "system" word0
10018ab28: mov  x0, x1         ; ← 参数 #2 = selection（1 字节 tag）转入 x0 去调 0x10018a4b0
10018ab2c: bl   0x10018a4b0    ; selection tag -> String（见 (b)）
```
- `x0` 是 **Swift `[String]` 的单个 8 字节缓冲区指针**：`0x10018ab84 ldr x25,[x19,#0x10]` 取 count、`0x10018ab88 add x26,x19,#0x28` + `0x10018ab9c add x20,x26,x28,lsl#4` + `0x10018abb8 ldp x23,x24,[x20,#-0x8]` ⇒ 元素 i 的 `(word0,word1)` 在 `array+0x20+16*i` / `+0x28+16*i`，**count@+0x10、countAndFlags@+0x18、元素@+0x20** = 该 Swift 版本 `_ContiguousArrayStorage`（`_ArrayBody{_count,_capacityAndFlags}` 16 B）布局。⇒ 参数 #1 确为 `[String]`。
- `x1` 只做 `w` 级使用（`0x10018ab2c` 传入 `0x10018a4b0`，后者 `and x8,x8,#0xff`）⇒ 参数 #2 是 **1 字节 tag**（见 U-31-C 的类型）。
- 返回：单个 `String`（`x0/x1`）。

#### (b) 段 1：`selection` tag → 语言串，以及 `== "system"` 判定

```
10018ab30: cmp  x0, x20                      ; word0 比 "system"
10018ab34: b.ne 0x10018ab50
10018ab38: mov  x8, #-0x1a00000000000000     ; x8 = 0xe600000000000000（0xE0|6 = 6 字节 ASCII 小串）
10018ab3c: cmp  x1, x8
10018ab40: b.ne 0x10018ab50                  ; word1 不等 ⇒ 走慢比较
10018ab44: mov  x0, x1
10018ab48: bl   0x100976d00  (_swift_bridgeObjectRelease)   ; 小串 release 是 no-op
10018ab4c: b    0x10018ab80                  ; ★ 命中 "system" ⇒ 进 preferredLanguages 循环
10018ab50: mov  x21, x0  / 10018ab54 mov x22, x1
10018ab58..64: mov x2,x20 (="system".word0) ; x3 = 0xe6… ; w4 = 0 ; bl 0x100975ea8
             （_$ss27_stringCompareWithSmolCheck__9expecting… , expecting: .equal）
10018ab68: mov  x20, x0
10018ab70: bl   0x100976d00                  ; release x22
10018ab74: mov  x0, x21 ; 10018ab78: mov x1, x22
10018ab7c: tbz  w20, #0x0, 0x10018acb8      ; ★ 不等 "system" ⇒ 直接 return (x0,x1)=s
10018ab80: ... 进循环
```
`0x10018acb8` 是公共出口（`ldp x20,x19,[sp,#0x40]… ret`），所以「`selection != system` ⇒ **原样返回 `s`**」是硬结论。

#### (c) 段 2：`preferredLanguages` 遍历 + `0x10019b728` 归一化 + `[UInt8]` 累加

```
10018ab80: mov  x28, #0x0                    ; i = 0
10018ab84: ldr  x25, [x19, #0x10]            ; n = array.count
10018ab88: add  x26, x19, #0x28
10018ab8c: adrp x19, 0x100b1d000
10018ab90: ldr  x19, [x19, #0x970]           ; ★ x19 := __swiftEmptyArrayStorage（累加器 = 空 [UInt8]）
10018ab94: adrp x22 ; add x22, x22, #0xe18    ; x22 = 0x10097fe18（typeref: [UInt8] 的 metadata）
10018ab9c: add  x20, x26, x28, lsl #4        ; 元素地址基 +16*i
10018aba0: cmp  x25, x28
10018aba4: b.eq 0x10018ac88                  ; ★ i == n ⇒ 出循环
10018aba8: cmp  x28, x25
10018abac: b.hs 0x10018acd4                  ; brk（不可达）
10018abb0: adds x27, x28, #0x1
10018abb4: b.vs 0x10018acd8                  ; brk
10018abb8: ldp  x23, x24, [x20, #-0x8]       ; x23/x24 = 元素 String 的 (word0, word1)
10018abbc: mov  x0, x24 ; bl 0x100976d18     ; _swift_bridgeObjectRetain(word1)
10018abc4: mov  x0, x23 ; 10018abc8 mov x1,x24
10018abcc: bl   0x10019b728                  ; ★ 归一化：整体语言串 -> 1 字节 tag（见 (d)）
10018abd0: mov  x23, x0
10018abd4: and  w21, w0, #0xff               ; 取低 8 位
10018abd8: mov  x0, x24 ; bl 0x100976d00     ; release
10018abe0: add  x28, x28, #0x1               ; i++
10018abe4: add  x20, x20, #0x10
10018abe8: cmp  w21, #0x24
10018abec: b.eq 0x10018aba0                  ; ★ tag == 0x24 ⇒ 跳过（不 append），继续下一项
10018abf0: mov  x0, x19 ; bl 0x100977000     ; _swift_isUniquelyReferenced_nonNull_native(acc)
10018abf8: tbz  w0, #0x0, 0x10018ac20        ; 非唯一 ⇒ 走 COW 复制
10018abfc: ldp  x20, x8, [x19, #0x10]        ; x20 = acc.count, x8 = capacityAndFlags
10018ac00: add  x24, x20, #0x1
10018ac04: cmp  x20, x8, lsr #1              ; count vs capacity(=flags>>1)
10018ac08: b.hs 0x10018ac54                  ; 满 ⇒ grow（bl 0x100199f68）
10018ac0c: str  x24, [x19, #0x10]            ; acc.count = count+1
10018ac10: add  x8, x19, x20
10018ac14: strb w23, [x8, #0x20]             ; ★ acc[count] = tag 低字节（元素@+0x20）
10018ac18: mov  x28, x27                     ; i = i+1
10018ac1c: b    0x10018ab9c                  ; ★ 继续循环（不 break —— compactMap 形态）
```
- `0x10018ac54..0x10018ac84` 与 `0x10018ac20..0x10018ac4c` 是两条同形 growth 调用（`bl 0x100199f68`，参数 `x0=0/x1=newCount/x2=1(minCapacity growForAppend)/x3=acc/x4=&0x100b72b70(≈type descriptor of [UInt8])/x5=0x10097fe18/x6=GOT _swift_bridgeObjectRelease`）——`_ArrayBuffer._consumeAndCreateNew(bufferIsUnique:minimumCapacity:growForAppend:)` 的两个特化。`0x10018ac54` 的第一条 `cmp x8,#1; cset w0,hi` 决定 `isUniquelyReferenced` 新 buffer 的 bool。

#### (d) 段 3：出口（`i == n`）

```
10018ac88: ldr  x8, [x19, #0x10]             ; acc.count
10018ac8c: cbz  x8, 0x10018aca8              ; 空 ⇒ 走 "en" 回退
10018ac90: ldrb w20, [x19, #0x20]            ; ★ 取 acc[0]（第一个命中的 tag）
10018ac98: bl   0x100976d00                  ; release(acc)
10018ac9c: mov  x0, x20
10018aca0: bl   0x10018a4b0                  ; ★ tag -> 语言串
10018aca4: b    0x10018acb8                  ; return
10018aca8: bl   0x100976d00                  ; release(acc)
10018acb0: mov  x1, #-0x1e00000000000000     ; x1 = 0xe200000000000000（0xE0|2）
10018acb4: mov  w0, #0x6e65                  ; w0 = 0x6e65 → LE 'e','n'
10018acb8: ... ret                           ; ★ 空 ⇒ 硬回退 "en"
```

⇒ 源码形态：`preferredLanguages.compactMap(normalize).first.map(name(of:)) ?? "en"`（累加器不提前 break ⇒ 是 `compactMap` 后取 `first`，不是 `first(where:)`）。

#### (e) `0x10018a4b0`：selection tag → 语言串（跳转表 36 项 @`0x10097fbb0`）

```
10018a4b0: mov  x8, x0
10018a4b4: mov  x1, #-0x1a00000000000000     ; 0xe600000000000000
10018a4b8: mov  x0, #0x7973 ; 4bc movk #0x7473,lsl16 ; 4c0 movk #0x6d65,lsl32
                                             ; ⇒ 预置 (x0,x1) = "system"（=default 返回值）
10018a4c4: and  x8, x8, #0xff                ; 只取低 8 位
10018a4c8: adrp x9, 0x10097f000 ; add x9,x9,#0xbb0   ; x9 = 0x10097fbb0
10018a4d0: adr  x10, 0x10018a4e0
10018a4d4: ldrb w11, [x9, x8]
10018a4d8: add  x10, x10, x11, lsl #2
10018a4dc: br   x10                          ; ★ target = 0x10018a4e0 + 4*table[tag]
```
- 表 `0x10097fbb0` **实测 36 字节**（`r433b_langchain.py` 解出：`08 00 2a 30 1b 42 … 15 0c 06`）；第 36 字节起是另一张 u16 表的数据（`00 00 1e 00 6c 00 …`），**不是本表**。
- 每个 case 块 = `movz x1,#0xe2…; movz/movk x0,…; ret`（3~5 条指令，块首 0x10018a4e0 起连续排列）。
- 逐项（`r433b_langchain.out`，工具自动解码）：

| tag | 目标块 | 串 | | tag | 目标块 | 串 |
| --- | --- | --- | --- | --- | --- | --- |
| 0 | `0x10018a500`（lv 块内的 `ret`，直接返回预置值） | **`system`** | | 18 | `0x10018a620` | `da` |
| 1 | `0x10018a4e0` | **`zh-Hans`** | | 19 | `0x10018a668` | `nb` |
| 2 | `0x10018a588` | **`en`** | | 20 | `0x10018a5dc` | `fi` |
| 3 | `0x10018a5a0` | **`zh-Hant`** | | 21 | `0x10018a5fc` | `pl` |
| 4 | `0x10018a54c` | `es` | | 22 | `0x10018a65c` | `ar` |
| 5 | `0x10018a5e8` | `pt-BR` | | 23 | `0x10018a674` | `he` |
| 6 | `0x10018a614` | `hi` | | 24 | `0x10018a57c` | `cs` |
| 7 | `0x10018a5b8` | `id` | | 25 | `0x10018a570` | `el` |
| 8 | `0x10018a638` | `ja` | | 26 | `0x10018a698` | `hu` |
| 9 | `0x10018a564` | `ko` | | 27 | `0x10018a504` | `ro` |
| 10 | `0x10018a62c` | `fr` | | 28 | `0x10018a680` | `sk` |
| 11 | `0x10018a540` | `de` | | 29 | `0x10018a68c` | `hr` |
| 12 | `0x10018a558` | `ru` | | 30 | `0x10018a644` | `sl` |
| 13 | `0x10018a608` | `vi` | | 31 | `0x10018a5c4` | `tr` |
| 14 | `0x10018a528` | `th` | | 32 | `0x10018a650` | `ms` |
| 15 | `0x10018a594` | `it` | | 33 | `0x10018a534` | `uk` |
| 16 | `0x10018a51c` | `nl` | | 34 | `0x10018a510` | `et` |
| 17 | `0x10018a5d0` | `sv` | | 35 | `0x10018a4f8` | `lv` |

- tag 0 落到「lv 块里的 `ret`」不是巧合：`0x10018a4b4..4c0` 在 `br` 之前就把 `(x0,x1)` 预置成 `"system"`，而表项 0 = `0x08` → `0x10018a500` 正是 `lv` 块的 `ret` ⇒ **tag 0 的语义 = `default` 分支 = `"system"`**（LLVM 把与 `default` 同目标的 case 合并掉了）。36 项无一条指向「未设置 (x0,x1)」的路径 ⇒ 0..35 全覆盖。
- 表长 36（0..35）且**无边界检查**（只有 `and #0xff`）⇒ 编译器凭 `!range` 认定实参只能取 0..35（枚举判别式范围）⇒ 该枚举 **36 个 case**。

#### (f) `0x10019b728`：整体语言串（如 `"zh-Hant-TW"`）→ tag（`0x24` = 不支持）

边界：起点 `0x10019b728`（idx 5047），下一起点 `0x10019c810` ⇒ **size 0x10e8（4328 B）**；`ret` @`0x10019bd10`（唯一出口，`0x10019bcf4 sub sp,x29,#0x50 … ret` 是公共尾声）。

Foundation 调用（`r368_stubmap.json` 实名）：

| 调用点 | 桩地址 | 符号 |
| --- | --- | --- |
| `0x10019b8ac` | `0x100972830` | `_$s10Foundation6LocaleV10identifierACSS_tcfC` = `Locale.init(identifier:)` |
| `0x10019b8b8` | `0x10097292c` | `Locale.language` |
| `0x10019b8c4` | `0x100972908` | `Locale.Language.languageCode: Locale.LanguageCode?` |
| `0x10019b940` | `0x100972854` | `Locale.LanguageCode.identifier: String` |
| `0x10019b9c4` | `0x100972914` | `Locale.Language.script: Locale.Script?` |
| `0x10019ba84` | `0x1009728d8` | `Locale.Script.identifier: String` |
| `0x10019ba24` | `0x1009728f0` | `Locale.region: Locale.Region?` |
| `0x10019bb28` | `0x1009728c0` | `Locale.Region.identifier: String` |
| 各处 | `0x100975ea8` | `_$ss27_stringCompareWithSmolCheck__9expecting…`（`expecting: .equal`，`w4=0`） |

Optional 判空统一形态：`swift_getEnumTagSinglePayload(value, 1, metadata)`（VWT `+0x30`，`mov w1,#1`）后 `cmp w0,#1; b.ne <非空>`。

代码骨架（逐条见 `r433b_b728.txt`）：

1. `Locale(identifier: s)` → `.language` → `.languageCode?`；**nil ⇒ `0x10019b92c mov w0,#0x24`**（第 130 行；全函数唯一一处写 0x24 立即数）。
2. `.identifier` 与 `"zh"` 比较（`0x10019b95c mov w8,#0x687a` + `0x10019b968 mov x8,#-0x1e…`；慢比较 `0x10019b998`）；不等 → 跳 `0x10019baf8` 去走两字母码链。
3. 是 `"zh"`：
   - `.script?`：nil ⇒ 转 region 判定（`0x10019b9fc b.ne 0x10019ba78`；nil 时 `0x10019b9f8 cmp w0,#1` 落空 → `0x10019ba00..0x10019ba14` destroy 后下落 `0x10019ba18`）；
   - `.script.identifier` 与 `"Hans"`（`0x10019badc..af0`：比较串 `0x0000736e6148`=LE`Hans`，`x1=0xe4…`=4 长度）⇒ **`0x10019baf0 mov w0,#0x1`**；
   - 与 `"Hant"`（`0x10019bc34 mov w8,#0x6148; movk #0x746e,lsl16` = LE `Hant`）⇒ **`0x10019bcf0 mov w0,#0x3`**；
   - 否则 → `0x10019bcb0..0x10019bcd8`（不等 ⇒ `tbz w21,#0x0 → 0x10019ba18`）→ **region 判定**：
     ```
     10019ba24..ba48: Locale.region?(tag==1 ⇒ nil)
        nil  ⇒ 10019ba6c: x21=0 ; x20 = 0xe000000000000000（空串）→ b 0x10019bb44
        非空 ⇒ 10019bb24..bb40: Locale.Region.identifier -> (x21,x20)
     10019bb44: adrp x0,0x100b70000; add x0,#0x8d0 ; adrp x1,0x10097b000; add x1,#0x660 ; bl 0x1000260c8
     10019bb58: adrp x1,0x100b6a000; add x1,#0xed0 ; bl 0x100976fac (_swift_initStaticObject)
                ⇒ 静态常量数组（3 元素）
     10019bb90..bba4: 把 region 装进栈上下文，x0 = 0x100029c08（闭包），x2 = 该数组，bl 0x100189590（Array.contains(where:)）
     10019bbb4: mov w24, #0x3
     10019bbe4: tst  w21, #0x1
     10019bbe8: csinc w0, w24, wzr, ne          ; ★ 命中 ⇒ 3，否则 ⇒ 1
     ```
     闭包 `0x100029c08` 实体（`r408a_fn.py 0x100029c08 0x100029c60`）：`ldr x0,[closure]; ldp x2,x3,[ctx]; cmp x0,x2; ccmp x1,x3,#0,eq; b.eq → 1 ; else _stringCompareWithSmolCheck(expecting:.equal)` —— 就是 `{ $0 == region }`。
     ⇒ **`["TW","HK","MO"].contains(where: { $0 == region }) ? 3 : 1`**，与上一轮语义一致，本轮拿齐了三条：静态数组（3 元素常量）、`contains(where:)` 调用点 `0x10019bba4`、闭包实体 `0x100029c08`。
4. 非 `"zh"`：`0x10019baf8` 起 **两字母码顺序链**（每条 = `movz/movk w8=字面量 → cmp x23(=word0),x8 → mov x8,#0xe2… → cmp x20,x8 → 相等则 … → mov w0,#tag → b 0x10019bcf4`）。`r433b_langchain.py` 自动抽出全链（`@` = `cmp x23, x8` 站点）：

| 入参语言码 | tag | 备注 | cmp 站点 |
| --- | --- | --- | --- |
| `en` | 2 | | `0x10019bafc` |
| `es` | 4 | | `0x10019bc60` |
| `pt` | 5 | → `pt-BR` | `0x10019bd18` |
| `hi` | 6 | | `0x10019bd6c` |
| `id` / **`in`** | 7 | 别名 `in`→id | `0x10019bdc0` / `0x10019bdf4` |
| `ja` | 8 | | `0x10019be5c` |
| `ko` | 9 | | `0x10019beb0` |
| `fr` | 10 | | `0x10019bf04` |
| `de` | 11 | | `0x10019bf58` |
| `ru` | 12 | | `0x10019bfac` |
| `vi` | 13 | | `0x10019c000` |
| `th` | 14 | | `0x10019c054` |
| `it` | 15 | | `0x10019c0a8` |
| `nl` | 16 | | `0x10019c0fc` |
| `sv` | 17 | | `0x10019c150` |
| `da` | 18 | | `0x10019c1a4` |
| `nb` | 19 | | `0x10019c1f8` |
| `fi` | 20 | | `0x10019c24c` |
| `pl` | 21 | | `0x10019c2a0` |
| `ar` | 22 | | `0x10019c2f4` |
| `he` | 23 | | `0x10019c348` |
| `cs` | 24 | | `0x10019c39c` |
| `el` | 25 | | `0x10019c3f0` |
| `hu` | 26 | | `0x10019c444` |
| `ro` | 27 | | `0x10019c498` |
| `sk` | 28 | | `0x10019c4ec` |
| `hr` | 29 | | `0x10019c540` |
| `sl` | 30 | | `0x10019c594` |
| `tr` | 31 | | `0x10019c5e8` |
| `ms` | 32 | | `0x10019c63c` |
| `uk` | 33 | | `0x10019c690` |
| `et` | 34 | | `0x10019c6e4` |
| `lv` | 35 | `0x10019c780 mov w0,#0x23` | `0x10019c738` |
| **`no`** | **19** | 别名 → `nb`（`0x10019c79c b.eq 0x10019c228` → `0x10019c240 mov w0,#0x13`） | `0x10019c78c` |
| **`iw`** | **23** | 别名 → `he`（`0x10019c7d0 b.eq 0x10019c378` → `0x10019c390 mov w0,#0x17`） | `0x10019c7c0` |
| 其余任意（含 `"en-US"` 已被 Locale 归到 `en`；如 `"xx"`） | **0x24** | `0x10019c808 tbz w21,#0x0, 0x10019b92c`（回到唯一的 `mov w0,#0x24` 出口） | — |

> 说明：`0x10019b728` 取的是 `Locale.Language.languageCode.identifier`（纯语言码，含别名归一），脚本/地区**只在语言码为 `zh` 时才看**——所以 `"zh-TW"` 会走 region 判定、`"en-GB"` 直接 2、`"pt-BR"` 走 `pt`→5(`pt-BR`)。

#### (g) `w21 == 0x24` 的判别意义（**不是字符 `'$'`**）

```
10018abd4: and  w21, w0, #0xff      ; tag = 低字节
10018abe8: cmp  w21, #0x24          ; 36
10018abec: b.eq 0x10018aba0         ; 相等 ⇒ 不 append，直接下一项
```
`0x24` 的数值 = **36** = 有效 tag 0..35 的**下一个**（36 值枚举的「空位/哨兵」）。三处互证：
1. 跳转表 `0x10097fbb0` 恰好 36 字节（0..35），`0x10018a4b0` 无边界检查 ⇒ 合法入参范围 0..35；
2. `0x10019b728` 的 `0x24` 出口是 `languageCode == nil` 与「语言码不在这 34 个两字母码里」两路共用（`0x10019c808 → 0x10019b92c`）；
3. 消费端 `0x10018aafc` 只在 `w21 == 0x24` 时**不 append**（`cmp #0x24; b.eq 循环头`），说明它是「无值/不支持」哨兵 —— `Optional<LangTag>.none` 的 extra inhabitant（或 `LangTag.unknown` 的第 37 个值），语义都是「这个 preferredLanguage 归不到我们的 34 个语言里，丢弃」。

数值上巧合等于 `'$'`(0x24) 与长度/字符比较无关：该比较是 `cmp w21, #0x24`（寄存器 vs 立即数），而非 `ldrb` 后与字符常量比。

#### (h) 完整语言选择判定表（输入 → 输出，闭合）

**入口 1：`_selection` tag 直接决定（`0x10018a4b0`）**

| selection tag | `0x10018a4b0` 返回 `s` | `0x10018aafc` 判定 | 最终返回 |
| --- | --- | --- | --- |
| 0 | `"system"` | 命中 `== "system"` ⇒ 进 preferredLanguages | 见入口 2 |
| 1 | `"zh-Hans"` | 非 system | `"zh-Hans"` |
| 2 | `"en"` | 非 system | `"en"` |
| 3 | `"zh-Hant"` | 非 system | `"zh-Hant"` |
| 4..35 | 见 (e) 表（`es`/`pt-BR`/…/`lv`） | 非 system | 原样返回 |

**入口 2：selection == system ⇒ 遍历 `preferredLanguages`（`0x10019b728` 逐项归一），取第一个成功项**

| 元素（`Locale(identifier:)` 视角） | `0x10019b728` | `0x10018a4b0` 回读 | 备注 |
| --- | --- | --- | --- |
| `zh` + script `Hans`（如 `zh-Hans`、`zh-Hans-CN`、`zh-CN` 多数情况下 script 由 Locale 补出/缺省看 region） | 1 | `zh-Hans` | |
| `zh` + script `Hant`（`zh-Hant`、`zh-Hant-TW`） | 3 | `zh-Hant` | |
| `zh` + script 缺省/其他 + region ∈ {`TW`,`HK`,`MO`} | 3 | `zh-Hant` | `contains(where:)@0x10019bba4`，闭包 `0x100029c08` |
| `zh` + script 缺省/其他 + region 其它或 nil | 1 | `zh-Hans` | nil region ⇒ 空串比较 ⇒ 不命中 |
| `en`（`en-US`/`en-GB` …） | 2 | `en` | |
| `es` / `pt` / `hi` / `id`,`in` / `ja` / `ko` / `fr` / `de` / `ru` / `vi` / `th` / `it` / `nl` / `sv` / `da` / `nb`,`no` / `fi` / `pl` / `ar` / `he`,`iw` / `cs` / `el` / `hu` / `ro` / `sk` / `hr` / `sl` / `tr` / `ms` / `uk` / `et` / `lv` | 4..35 | 对应码（`pt`→`pt-BR`） | (f) 链 |
| `languageCode == nil`（Locale 无法解析，如 `""`）或语言码不在表内（如 `"xx"`、`"fil"`） | **0x24** | — | 被 `cmp #0x24` 丢弃 |
| 全部被丢弃 / 数组为空 | — | — | **`"en"`**（`0x10018aca8..0x10018acb4` 硬回退） |

**调用点定位**（`0x10019c810` 内 `0x10019c8f8..0x10019c908`，产物 `r424e_u30c_fn.txt` L58-63）：

```
10019c8f8: ldr  x21, [x23, #0x18]   ; AppLanguageStore._preferredLanguages（Array 指针）
10019c8fc: mov  x0, x21 ; bl 0x100976d18     ; retain
10019c904: mov  x1, x26             ; ← x26 = 0x10019c8c4 ldrb w26,[x23,#0x10] = _selection（1 字节）
10019c908: bl   0x10018aafc         ; (preferredLanguages, selection) -> String
10019c91c..0x10019c940: cmp 结果 vs "zh-Hans"（x27=0x0073_6e61_482d_687a + 0xe7…）
10019c948: 命中 ⇒ 返回 zh 文案；否则走 [String: Bundle] 查表（U-30-C，补证31 §2.1）
```
⇒ 上一轮「`0x10019c810` 用 `0x10018aafc` 解析当前生效语言」的对接点在此一一对上：`x0=[store+0x18]`（`_preferredLanguages`）、`x1=[store+0x10]`（`_selection`）。

#### (i) C 风格伪代码（可直接实现）

```c
// 0x10018a4b0：selection tag(0..35) -> 语言串
const char *sel_name(uint8_t sel) {
  static const char *T[36] = {"system","zh-Hans","en","zh-Hant","es","pt-BR","hi","id",
    "ja","ko","fr","de","ru","vi","th","it","nl","sv","da","nb","fi","pl","ar","he",
    "cs","el","hu","ro","sk","hr","sl","tr","ms","uk","et","lv"};
  return T[sel & 0xff];                       // 无越界检查（LLVM !range）
}

// 0x10019b728：整体语言串 -> tag 或 0x24
uint8_t normalize(const char *id) {
  Locale L = Locale(identifier: id);
  Language lang = L.language;
  if (lang.languageCode == nil) return 0x24;
  if (lang.languageCode.identifier == "zh") {
    if (lang.script != nil) {
      if (lang.script.identifier == "Hans") return 1;
      if (lang.script.identifier == "Hant") return 3;
      // fallthrough
    }
    const char *region = L.region ? L.region.identifier : "";
    return contains_where_eq({"TW","HK","MO"}, region) ? 3 : 1;   // 0x100189590 + 闭包 0x100029c08
  }
  static const struct { const char *c; uint8_t t; } M[] = {
    {"en",2},{"es",4},{"pt",5},{"hi",6},{"id",7},{"in",7},{"ja",8},{"ko",9},{"fr",10},
    {"de",11},{"ru",12},{"vi",13},{"th",14},{"it",15},{"nl",16},{"sv",17},{"da",18},
    {"nb",19},{"fi",20},{"pl",21},{"ar",22},{"he",23},{"cs",24},{"el",25},{"hu",26},
    {"ro",27},{"sk",28},{"hr",29},{"sl",30},{"tr",31},{"ms",32},{"uk",33},{"et",34},
    {"lv",35},{"no",19},{"iw",23} };
  for (i in M) if (eq(lang.languageCode.identifier, M[i].c)) return M[i].t;  // 链式比较，in/no/iw 走别名块
  return 0x24;
}

// 0x10018aafc：(preferredLanguages:[String], selection:UInt8) -> String
const char *effective_language(Array<String> pref, uint8_t selection) {
  const char *s = sel_name(selection);
  if (!eq(s, "system")) return s;              // 非 system：直接用 selection 映射
  uint8_t acc[64]; int n = 0;                  // [UInt8] 累加器（compactMap 结果）
  for (String p in pref) {                     // 不 break，全遍历
    uint8_t t = normalize(p);
    if (t == 0x24) continue;                   // 丢弃不支持
    acc[n++] = t;                              // Array append（+0x10 count / +0x20 data）
  }
  if (n == 0) return "en";                     // 硬回退
  return sel_name(acc[0]);                     // 取第一个命中的 tag 再转回语言串
}
```


### 2.2 U-31-C：`AppLanguageStore._selection` 的类型与取值集合、`_preferredLanguages: [String]`

#### (a) 字段声明（`r412c_desc.py 0x1009d8bd4`）

```
=== desc 0x1009d8bd4  flags=0x80010050 kind=16(Class) generic=False unique=True ksf=0x8001
    fullname: txt_reader.AppLanguageStore      name@0x10097fc30 = 'AppLanguageStore'
    accessFn=0x10018baf4  FieldDescriptor=0x100aa4a84
      [ 0] rec@0x100aa4a94 flags=0x2 name='_selection'           typeref=0x100a0a48e
      [ 1] rec@0x100aa4aa0 flags=0x2 name='_preferredLanguages'   typeref=0x100a5d1f4
      [ 2] rec@0x100aa4aac flags=0x0 name='_$observationRegistrar' typeref=0x100a0c976
```
`flags=0x2` = 可变存储（`var`）；`0x100aa4a94` 是 FieldRecord（12 B：`flags@+0, typeRel@+4, nameRel@+8`）。

#### (b) `_selection` typeref `0x100a0a48e` → `txt_reader.AppLanguage`

原始字节（`r427c_typeref.py 0x100a0a48e 0x100a0a4f0`）：

```
0x100a0a48e: 02 rel32 91 db 10 00   => 0x100b18020   (槽)
0x100a0a493: 00                                     (记录终止 NUL)
```
- 首字节 `0x02` = **typeref 的 indirect symbolic reference**（非内联 mangled 名），后 4 字节 `s32` 相对该 4 字节自身的地址：`0x100a0a48f + 0x0010db91 = 0x100b18020` ✔（工具打印 `=> 0x100b18020`）。
- 槽 `0x100b18020`（`r171_fixups.pkl['fix']`）= `('rebase', 4305292316)` = `0x1009d8c1c` ⇒ **符号间接指向类型描述符 `0x1009d8c1c`**。
- 该记录之后（`0x100a0a494` 起）的 `02 …` / `y` / `A B` 字节是**同一 typeref 段内下一个字段的 typeref**，与 `_selection` 无关（误把它们当成 `_selection` 的类型会得到 SwiftUI 的 `_ConditionalContent` 等错结论——本轮已排除）。

`r412c_desc.py 0x1009d8c1c`：

```
=== desc 0x1009d8c1c  flags=0x00000052 kind=18(Enum) generic=False unique=True ksf=0x0
    fullname: txt_reader.AppLanguage     name@0x10097fc60 = 'AppLanguage'
    accessFn=0x10018bcf0  FieldDescriptor=0x100aa4ab8
      [ 0] system              [ 1] simplifiedChinese   [ 2] english
      [ 3] traditionalChinese  [ 4] spanish             [ 5] brazilianPortuguese
      [ 6] hindi               [ 7] indonesian          [ 8] japanese
      [ 9] korean              [10] french              [11] german
      [12] russian             [13] vietnamese          [14] thai
      [15] italian             [16] dutch               [17] swedish
      [18] danish              [19] norwegianBokmal     [20] finnish
      [21] polish              [22] arabic              [23] hebrew
      [24] czech               [25] greek               [26] hungarian
      [27] romanian            [28] slovak              [29] croatian
      [30] slovenian           [31] turkish             [32] malay
      [33] ukrainian           [34] estonian            [35] latvian
    （共 36 条 field record，flags 全 0x0 = 无关联值）
```

描述符头字节（`0x1009d8c1c` 起 0x28 B）：`52 00 00 00 | 44 e6 ff ff | 3c 70 fa ff | c8 30 7b ff | 8c be 0c 00 | 00 00 00 00 | 24 00 00 00 | 50 00 00 00 | 5c 00 00 00`
- `+0x00 flags=0x52`（kind=0x12 Enum）；`+0x04 parent`（rel → `0x1009d7264` = 模块 `txt_reader`）；`+0x08 name`（rel → `0x10097fc60` "AppLanguage"）；`+0x0c accessFn`（rel → `0x10018bcf0`）；`+0x10 fieldDesc`（rel → `0x100aa4ab8`）；`+0x18 = 0x24 = 36` = **NumFields（36 个 case）**，与跳转表 36 项严格相等。

**36 个 case 顺序 == tag 值序号 == `0x10018a4b0` 跳转表项序**，三方（枚举 case 名 / `0x10018a4b0` 返回串 / `0x10019b728` 返回 tag）完全对齐，例：

| tag | case | `0x10018a4b0` 串 | `0x10019b728` 归一化入参 |
| --- | --- | --- | --- |
| 0 | `system` | `"system"` | （selection 专用，不被 preferredLanguages 归一化产出） |
| 1 | `simplifiedChinese` | `"zh-Hans"` | `zh`+`Hans` 或 `zh`+region∉{TW,HK,MO} |
| 2 | `english` | `"en"` | `en` |
| 3 | `traditionalChinese` | `"zh-Hant"` | `zh`+`Hant` 或 `zh`+region∈{TW,HK,MO} |
| 5 | `brazilianPortuguese` | `"pt-BR"` | `pt` |
| 19 | `norwegianBokmal` | `"nb"` | `nb` 或 `no` |
| 23 | `hebrew` | `"he"` | `he` 或 `iw` |
| 35 | `latvian` | `"lv"` | `lv` |

⇒ `_selection: AppLanguage`（**枚举，36 case，非 Optional**：typeref 直接指 Enum 描述符，无 `Sq`(Optional) 包裹；`0x10019c8c4 ldrb w26,[x23,#0x10]` 单字节 tag，无额外判定分支）。

#### (c) `_preferredLanguages` typeref `0x100a5d1f4` → `[String]`

原始字节：`53 61 79 53 53 47 00 00 | 02 23 e5 0b 00 …`

`r427c_typeref.py` 逐字节：
```
0x100a5d1f4: 53 S    0x100a5d1f5: 61 a    0x100a5d1f6: 79 y
0x100a5d1f7: 53 S    0x100a5d1f8: 53 S    0x100a5d1f9: 47 G     end 0x100a5d1fa
```
解码（`r393a_mangling.rst` 标准库缩写 + bound-generic 语法）：
- `Sa` = `Swift.Array`（`S` = Swift 模块、`a` = Array）；
- `y … G` = bound generic 参数列表的开闭标记（本仓既有多轮用法：`y` 起、`G` 止）；
- `SS` = `Swift.String`；
⇒ **`SaySSG` = `Swift.Array<Swift.String>` = `[String]`**。

后端形态互证：`0x10019c8f8 ldr x21,[x23,#0x18]` 得到一个 8 字节指针，`0x10018aafc` 内 `ldr x25,[x19,#0x10]`（count）+ `ldp x23,x24,[…,#-8]`（16 字节元素 `String`）⇒ 单个 Array 缓冲区指针 + `_ArrayBody{count@+0x10, capacityAndFlags@+0x18}` + 元素@`+0x20`，正是 `[String]`。

> 注：本次校验也顺带确认了「`0x100a5d1f4` 之后紧邻的 `02 23 e5 0b 00 … SwiftUI.UIViewRepresentableContext<TextReaderPageView> …`」属于别的字段 typeref，不是 `_preferredLanguages` 的类型的一部分（`0x100a5d1f9` 的 `G` 已经收敛，`0x100a5d1fa` 是 NUL 对齐）。

### 2.3 U-31-F：全局字典 `0x100b72a70`（`[String: Bundle]`）的填充来源（产物 `r433b_bd98.txt` / `r433b_dicttab.{py,out}` / `r433b_b2f4.txt`）

#### (a) 谁触发建立（唯一调用点：把函数地址当 `_swift_once` 的被调函数）

```
10019caf0: adrp x0, 0x100b6a000 ; 10019caf4: add x0, x0, #0x938     ; x0 = 0x100b6a938（once 令牌）
10019caf8: adrp x1, 0x10018b000 ; 10019cafc: add x1, x1, #0xd98     ; x1 = 0x10018bd98（初始化函数）
10019cb00: bl   0x100977018                                          ; _swift_once
10019cb04: b    0x10019c990                                          ; 回字典查表段（L() 非 zh 支）
```
- `0x10019c810` 内两条 once 链：`0x10019c844..0x10019c850`（令牌 `0x100b6a930`，init `0x10018b0f4` = `AppLanguageStore` 单例）与 `0x10019caf0..0x10019cb04`（令牌 `0x100b6a938`，init `0x10018bd98` = 本字典）。
- **全镜像 `0x10018bd98` 无任何 `bl`/`b` 引用**（`rg "0x10018bd98" full.asm` 只有定义行本身；`r424e_calls.py 0x10018bd98` total=0；`r171_fixups` 无 rebase 指向它、二进制也无 8 字节明文指针）——唯一引用就是上面这条 **`adrp+add` 进寄存器后作 `_swift_once` 的 x1 实参**（本轮用 `full.asm` 全量扫 `adrp 0x10018b000` + `#0xd98` 命中 1 处）。这也解释了上一轮「只看到写入点，不知谁触发」。

#### (b) `0x10018bd98`（`0x4cc` B，下一函数起点 `0x10018c264`）逐段

**段 1：36 次循环，把语言码不等于 `"system"` 的 tag 收进 `[UInt8]`**
```
10018bdc0: ldr  x19, [x19, #0x970]     ; GOT __swiftEmptyArrayStorage → 累加器（[UInt8]）
10018bdc4..bd8: x23 = 0x100b6af20 ; x24 = "zh-Hans"(0x00736e61482d687a) ; x25 = 0x10018c264 ; x22 = 0
10018bde4: b    0x10018bdfc
10018bdf0: add  x22, x22, #0x1
10018bdf4: cmp  x22, #0x24             ; ★ i < 36
10018bdf8: b.eq 0x10018c058             ; 循环完 → 段 2
10018bdfc: add  x8, x23, x22
10018be00: ldrb w26, [x8, #0x28]        ; ★ tag = table(0x100b6af48)[i]
10018be04: mov  x20, #-0x1900000000000000   ; 预置长度标记 0xe700…（7 字节小串 = "zh-Hans"）
10018be08: mov  x0, x24
10018be0c: adr  x8, 0x10018be0c
10018be10: ldrsw x9, [x25, x26, lsl #2] ; ★ 跳转表 0x10018c264[tag]（int32，相对 0x10018be0c）
10018be14: add  x8, x8, x9
10018be18: br   x8                      ; tag→语言码串（或 tag 0 → 0x10018bde8 直接跳过）
10018bfc0: mov  x2, #0x7973 / movk x2,#0x7473,lsl16 / movk x2,#0x6d65,lsl32
10018bfcc: mov  x1, x20                 ; 长度标记挪到 x1
10018bfd0: mov  x3, #-0x1a00000000000000   ; 0xe600000000000000（6 字节）⇒ 比较常量 "system"
10018bfd8: bl   0x100975ea8              ; _stringCompareWithSmolCheck(expecting:.equal)
10018bfe8: tbnz w21, #0x0, 0x10018bdf0   ; ★ == "system" ⇒ 不 append，下一项
10018bfec..c014: _swift_isUniquelyReferenced_nonNull_native(acc) + COW 复制（bl 0x100197d80）
10018c028: str  x21, [x19, #0x10]        ; acc.count = count+1
10018c02c: add  x8, x19, x27
10018c030: strb w26, [x8, #0x20]         ; ★ acc.append(tag)（元素 @+0x20，1 字节）
```
- **索引表 `0x100b6af48`（36 B）实测 = `[0,1,2,…,35]`（identity）**（`r433b_dicttab.py`）。
- **跳转表 `0x10018c264`（36×int32，基址 `0x10018be0c`）逐项解出**（产物 `r433b_dicttab.out`）：tag 0 → `0x10018bde8`（skip）、tag 1 → `0x10018bfc0`（落进预置 `x24/x20` = `"zh-Hans"`）、tag 2..35 → 各 `movz/movk x0 + movz x20` 块，串 **与 `0x10018a4b0` 的 36 项表逐项相同**（`es, pt-BR, hi, id, ja, ko, fr, de, ru, vi, th, it, nl, sv, da, nb, fi, pl, ar, he, cs, el, hu, ro, sk, hr, sl, tr, ms, uk, et, lv`；`tag 0` 在本函数里不等串比就被跳过 ⇒ 与「`0x10018a4b0(0)="system"`」语义一致）。
- ⇒ **累加器 = `[1,2,…,35]`（35 个 tag，AppLanguage 除 `.system` 外的全部 case）**。

**段 2：逐个 tag 生成语言码 + 向 `mainBundle` 找 `<lang>.lproj` + `Bundle(path:)`**
```
10018c058: ldr  x21, [x19, #0x10]      ; n = 35
10018c060..c06c: x0 = objc_opt_self(NSBundle)  (GOT 0x100b65f88 _OBJC_CLASS_$_NSBundle) → [sp+8]
10018c070..c07c: x22 = __swiftEmptyArrayStorage（pairs 数组）；x20 = x19 + 0x20（&tags[0]）
10018c09c..c0a4: x1 = 'mainBundle'（GOT 0x100b64618 rebase→0x100ab7469）; ldrb w23,[x20],#1  ; tag
10018c0a8..c0b4: objc_msgSend(NSBundle, @selector(mainBundle)) → x25（_objc_retainAutoreleasedReturnValue）
10018c0bc..c0c0: x0 = w23 ; bl 0x10018a4b0          ; ★ tag → 语言码 String
10018c0cc: bl   0x100974948                          ; String._bridgeToObjectiveC() → NSString
10018c0dc..c0ec: x0/x1 = "lproj"（0x6c70/0x6f72/0x6a + 0xe5… = 5 字节小串）→ toString
10018c0f4..c108: objc_msgSend(x25, @selector(pathForResource:ofType:), langCode, @"lproj")
10018c124: cbz  x26, 0x10018c094                     ; path == nil ⇒ 该语言跳过（不入字典）
10018c128..c140: x0 = [NSBundle allocWithZone]; objc_msgSend(x0, @selector(initWithPath:), path) → x25
10018c14c: cbz  x25, 0x10018c094                     ; Bundle(path:) == nil ⇒ 跳过
10018c080..c090: str x26,[x22,#0x10] ; madd x8,x27,#0x18,x22 ; stp x23,x24,[x8,#0x20] ; str x25,[x8,#0x30]
                 ; ★ 元组 (String 语言码, Bundle) 24 B 追加进 pairs（x23/x24 = String 两字；x25 = Bundle）
```
`x1` 选择子来源（GOT rebase 文本）：`0x100b64618`→`'mainBundle'`、`0x100b64ef0`→`'pathForResource:ofType:'`、`0x100b64ef8`→`'initWithPath:'`（`r408a_fn.py` 注解行尾原文）。

**段 3：pairs → 字典 → 写全局槽**
```
10018c1b4: bl 0x100977030                    ; release(tags)
10018c1bc: ldr x19, [x22, #0x10]             ; n = pairs.count
10018c1c0: cbz x19, 0x10018c1e8              ; 空 ⇒ __swiftEmptyDictionarySingleton
10018c1c4..c1d8: x20 = 0x1000260c8(0x100b72b58, 0x10097fdf8)   ; [String: Bundle] 的 metadata 缓存
10018c1e0: bl 0x100975bd8                    ; ★ _$ss18_DictionaryStorageC8allocate8capacityAByxq_GSi_tFZ（x0 = 35）
10018c1f0: str x0, [sp, #0x18]               ; 新字典
10018c1f4..c208: retain(pairs) ; x1 = 1 ; x2 = &[sp+0x18] ; bl 0x10019b2f4   ; ★ 逐对插入
10018c20c: cbnz x21, 0x10018c244             ; 异常（0x10019b2f4 内 fatalError 路径）→ _swift_unexpectedError
10018c210..c218: release(pairs) ; x8 = [sp+0x18]
10018c21c..c220: adrp x9, 0x100b72000 ; str x8, [x9, #0xa70]   ; ★ 写全局字典 0x100b72a70
10018c240: ret
```

`0x10019b2f4`（`0x3c8` B，`r433b_b2f4.txt`）定性：x0 = pairs 数组（`ldr x8,[x0,#0x10]` count；`ldp x23,x22,[x19,#0x20]` key String；`ldr x21,[x19,#0x30]` Bundle）、x1 = 1（同键策略标志）、x2 = `&dict`（inout，`ldr x20,[x2]` 取原字典）。内部走 `_StringGuts.hash(into:)`（GOT `0x100b1c7d0`）+ `0x10018c6c0`（哈希/查找例程）、`0x10018fe44`（扩容）、`0x10018cdf0`；**重复键**进 `0x10019b3c8..0x10019b3d4`（`KEY_TYPE_OF_DICTIONARY_VIOLATES_HASHABLE_REQUIREMENTS`）与 `0x10019b604..0x10019b6b4`（`_StringGuts.grow` + `String.append` + `_assertionFailure`，即 `Dictionary(uniqueKeysWithValues:)` 的「Duplicate values for key」fatalError）。本处 35 个 key 互不相同，该路径不可达。

#### (c) key 集合与 `.lproj` 目录实测对照（静态数据闭合）

```
$ ls -d Payload/txt-reader.app/*.lproj | wc -l          → 35
集合比对（脚本内联）：keys == dirs → True；缺失 0，多余 0
keys = [zh-Hans, en, zh-Hant, es, pt-BR, hi, id, ja, ko, fr, de, ru, vi, th, it,
        nl, sv, da, nb, fi, pl, ar, he, cs, el, hu, ro, sk, hr, sl, tr, ms, uk, et, lv]
dirs = [ar, cs, da, de, el, en, es, et, fi, fr, he, hi, hr, hu, id, it, ja, ko, lv,
        ms, nb, nl, pl, pt-BR, ro, ru, sk, sl, sv, th, tr, uk, vi, zh-Hans, zh-Hant]
```
⇒ 字典在真机上**恰有 35 项**，key = 语言码，value = `Bundle(path: <mainBundle>/<key>.lproj)`（全部命中，无 nil 跳过）。`"system"` 不入表；`L()` 里 `zh-Hans` 走早返回、其余语言用该表查 `localizedStringForKey:value:table:`（table=`Localizable`）。

---

## 三、更正

（写作中）

---

## 四、未证实

（写作中）

---

## 五、本轮新脚本与产物清单

（写作中）
