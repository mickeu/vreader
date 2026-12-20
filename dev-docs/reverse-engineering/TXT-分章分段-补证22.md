# TXT 分章分段 补证 22 —— 四条点名补证（w21 两对串 / initialSearchTarget 的 Optional 性 / 盒内 8B 空洞 / ctx+0x538·+0x540 生命周期）

> 范围：只做 `TXT-分章分段-补证21.md` §未证实 2/4/5/6 点名 4 条。
> 证据基线：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr=0x100000000+fileoff）；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，漏 `ret=0xc0 0x03 0x5f 0xd6`）；函数边界只用 `/tmp/txtr/r176_fstarts.json`；符号底座 `r368_stubmap.json` / `r171_fixups.pkl`。
> 前置：`TXT-分章分段-补证21.md`（§未证实 1–6、§2–4、§3.1）、`任务书-下一会话续跑.md`「关键 ABI / 解码规则」「399 起新增/更正规则」。
> 本轮脚本前缀 `r399b_`（清单见 §五）。

## 一、结论汇总表

|#|点名项|结论|闭合度|
|---|---|---|---|
|1|`0x100357cc4 bl 0x100975ea8` 比较的两对串|**lhs = 按 `pageModeIndex` 选出的模式名（三组内联 smol 常量 + 默认组），rhs = 常量「上下滚动」（`w0=0xbbe68bb8e48ab8e4`,`w1=0xac000000a88ae59a`）**；index 3 短路 `w21=1`。解出的四组 = 「仿真翻页」/「覆盖翻页」/「平移翻页」/「无效果」；三组共用尾字 `x26=0xac000000b5a1e9bb`=「翻页」4 字节 + count 12/非 ASCII 判别。⇒ `w21 = (pageModeIndex == 3) = (pageMode 名字 == 「上下滚动」)`。`0x10009c7b8` = **ReaderSettings 值析构（VWT destroy witness）thunk**，不是显示名/本地化助手。`ctx+0xe5 = (initialSearchTarget.keyword._object == 0) && !previewEnabled && !(pageModeIndex == 3)`|**闭合**|
|2|ReaderView 字段 #18 `initialSearchTarget` 是否 Optional|**是 Optional：`LibraryTXTSearchTarget?`**。fieldmd 类型串 = `02 <rel32→GOT 0x100b182a0→desc 0x1009d8788 struct LibraryTXTSearchTarget> 53 67 00`（`Sg`=Optional，NUL 结尾，同 desc 内 8 组兄弟字段校准）；`swift_initStructMetadata` 的 `fieldTypes[18]` = `0x10098c790` = `TypeLayout{size=0x28,stride=0x28,flags=0x02230007,xi=0x7ffffffe}` = 单载荷枚举（`HasEnumWitnesses`、`xi=payloadXI−1`、size==payloadSize）⇒ **判 Optional，且该 Optional 无独立 tag 字节、size=stride=0x28=40 B**（补证21 §3.1 判「非 Optional」**被推翻**；其「40 B」尺寸结论不变）|**闭合（静态两层互证）**|
|3|盒内 `[D, D+8)` 8 字节空洞|**不是空洞、不是 DCE 捕获槽、不是 Optional tag**：`[C, C+1)` 是 Bool#2（`0x100357e7c strb w8,[x28,x22]`，`x22=C`），`[C+1, C+8)` 是 7 字节对齐填充，40 B 载荷起于 `D+8 = alignUp(C+1, 8)`；`size = D+0x30` 恰为 `C+0x30`。两处盒（`0x100357e2c` / `0x10035cd24`）同形，`swift_allocObject(md, size, alignMask)` 三参数与「被谁回收」见 §2.3|**闭合**|
|4|`ctx+0x540`（ReaderView*）/`ctx+0x538`（Book*）生命周期|**借用（borrowed）**：ramp `0x10035c4b8` 写入一次（`0x10035c4d8 str x5,[x22,#0x540]`、`0x10035c4dc str x4,[x22,#0x538]`，**无 retain**），此后体段/续体只有 12 处读（`0x538` 4 处 + `0x540` 8 处，清单见 §2.4.2），**无一处 swift_retain/release**（区间内 6 处 `bl 0x100977048` 全是字符串/对象载荷，非这两个指针）。二者指向闭包盒内已 `initializeWithTake` 的 ReaderView / Book 副本，所有权随盒交给 Task，体段不持有|**闭合（读写点全枚举 + 无 retain/release）**|

---

## 二、逐条证据

### 2.1 条目 1：`w21` 的两对串（`0x100357c10..0x100357d00`）

#### 2.1.1 原文（fstart `0x1003575bc`，size 0x948；本段落在 `0x100357bfc..0x100357cd4`）

```asm
100357bfc  add  x8, x19, #0x4a0          ; x8 = sret 缓冲（栈上 ReaderSettings 拷贝，0xc2 B）
100357c00  add  x20, x19, #0x90
100357c04  ldr  x0, [x19, #0x28]         ; x0 = Binding<ReaderSettings> 的地址
100357c08  bl   0x1009741d4              ; SwiftUI.Binding.wrappedValue.getter → &ReaderSettings 落 x8
100357c0c  add  x20, x19, #0x4a0         ; x20(swiftself) = &ReaderSettings 拷贝
100357c10  bl   0x1001a442c              ; ReaderSettings.pageModeIndex(self=拷贝) → w0 = 0..4
100357c14  mov  x20, x0
100357c18  add  x0, x19, #0x4a0
100357c1c  bl   0x10009c7b8              ; ★ ReaderSettings 值析构 thunk（见 2.1.4）
100357c20  and  w8, w20, #0xff           ; w8 = index
100357c24  cmp  w8, #0x1
100357c28  b.le 0x100357c50              ; index<=1 → 0x100357c50
100357c2c  cmp  w8, #0x2
100357c30  b.eq 0x100357c64              ; index==2 → 组「平移翻页」
100357c34  cmp  w8, #0x3
100357c38  b.ne 0x100357c74              ; index==4(及异常) → 组「无效果」
100357c3c  mov  w21, #0x1                ; ★ index==3：短路，w21 = 1（不比较）
100357c40  mov  x26, #0xe59a ; movk x26,#0xa88a,lsl#16 ; movk x26,#0xac00,lsl#48   ; x26=0xac000000a88ae59a
100357c4c  b    0x100357ccc
100357c50  cbnz w8, 0x100357c90          ; index==1 → 组「覆盖翻页」；index==0 → 落到下面
100357c54  mov  x0, #0xbbe4 ; movk #0xe7bf,lsl#16 ; movk #0x9f9c,lsl#32            ; → 0x100357c9c 补 lsl48
100357c60  b    0x100357c9c             ; 组「仿真翻页」
100357c64  mov  x0, #0xb9e5 ; movk #0xe7b3,lsl#16 ; movk #0xbba7,lsl#32            ; 组「平移翻页」
100357c70  b    0x100357c9c
100357c74  mov  x26, #0x9c ; movk x26,#0xa900,lsl#48                              ; x26=0xa90000000000009c
100357c7c  mov  x0, #0x97e6 ; movk #0xe6a0,lsl#16 ; movk #0x8895,lsl#32 ; movk #0x9ee6,lsl#48   ; 组「无效果」
100357c8c  b    0x100357ca0
100357c90  mov  x0, #0xa6e8 ; movk #0xe786,lsl#16 ; movk #0x969b,lsl#32            ; 组「覆盖翻页」
100357c9c  movk x0, #0xbfe7, lsl #48    ; ★三组共用尾巴：补 bit63..48
100357ca0  mov  x3, #0xe59a ; movk #0xa88a,lsl#16 ; movk #0xac00,lsl#48            ; x3 = 0xac000000a88ae59a
100357cac  mov  x2, #0xb8e4 ; movk #0xe48a,lsl#16 ; movk #0x8bb8,lsl#32 ; movk #0xbbe6,lsl#48  ; x2 = 0xbbe68bb8e48ab8e4
100357cbc  mov  x1, x26                 ; x1 = 模式名 _object
100357cc0  mov  w4, #0x0                ; expecting = 0 = _StringComparisonResult.equal
100357cc4  bl   0x100975ea8             ; _StringCompareWithSmolCheck(lhs=所选模式名, rhs=「上下滚动」, expecting:.equal)
100357cc8  mov  x21, x0                 ; w21 = 比较结果
100357ccc  mov  x0, x26
100357cd0  bl   0x100976d00             ; swift_bridgeObjectRelease(x26)：smol 常量尾字，运行期 no-op（bit63=1 表 immortal）
```

#### 2.1.2 常量解码（Swift 小字符串规则，实测校准，脚本 `r399b_smol.py`）

**规则（本轮实测更正）**：小字符串 = 16 B = `{w0=_countAndFlagsBits: 前 8 字节内容, w1=_object: 后 8 字节内容}`；
- **w1 最高字节（bits 63..56）= `(discr << 4) | count`**：`discr` 在高半字节（**0xA = 含非 ASCII 字节 / 0xE = 纯 ASCII**，bit63=1 是 immortal 标记），**`count` 在低半字节（bits 59..56）**；
- 内容 = `LE8(w0)` 接 `LE7(w1)` 前 `count−8` 字节。
（⚠️ 任务书/本轮点名把「长度在最高字节高半字节」写反了，实测是**低**半字节；见 §三 更正-1。校验：`0xac` → count=12 / discr=0xa；`0xa9` → count=9 / discr=0xa；`0xca`? 未出现。）

|组|index|w0|w1|discr/count|解出文本|
|---|---|---|---|---|---|
|A|0|`0xbfe79f9ce7bfbbe4`（`0x100357c54` 三次 mov + `0x100357c9c` 补 `0xbfe7`）|`0xac000000b5a1e9bb`（`x26`，见 `0x100357b18`）|0xa / 12|**仿真翻页**|
|B|1|`0xbfe7969be786a6e8`（`0x100357c90` + `0x100357c9c`）|同上 `0xac000000b5a1e9bb`|0xa / 12|**覆盖翻页**|
|C|2|`0xbfe7bba7e7b3b9e5`（`0x100357c64` + `0x100357c9c`）|同上|0xa / 12|**平移翻页**|
|D|3|—（短路 `w21=1`）|—（`x26` 换成 `0xac000000a88ae59a` 只为配平 release 槽）|—|**「上下滚动」**（由 index 语义给出，见下）|
|E|default(4)|`0x9ee68895e6a097e6`（`0x100357c7c..c88`，自带 lsl48）|`0xa90000000000009c`（`0x100357c74/c78`）|0xa / 9|**无效果**|
|rhs|—|`0xbbe68bb8e48ab8e4`（`0x100357cac..cb8`）|`0xac000000a88ae59a`（`0x100357ca0..ca8`）|0xa / 12|**上下滚动**|

- 共享尾字 `x26` 来源：`0x100357b18 mov x26,#0xe9bb; 0x100357b1c movk #0xb5a1,lsl#16; 0x100357b20 movk #0xac00,lsl#48` ⇒ `0xac000000b5a1e9bb`，LE 字节 `bb e9 a1 b5 | 00 00 00 | ac` = 「翻页」两字的后 1 字节(`bb`) + `e9 a1 b5`（页）＋3 字节零填充，count=12/非 ASCII。三组 A/B/C 的前 8 字节分别是「仿真翻」「覆盖翻」「平移翻」→ 拼上该尾字都是 12 字节 ✓。**这解释了为什么三组只有 `x0` 不同、`x1` 复用 `x26`**（`0x100357cbc mov x1,x26`）。
- 对 rhs 的核对：`0xbbe68bb8e48ab8e4` LE = `e4 b8 8a`（上）`e4 b8 8b`（下）`e6 bb`+`9a`（滚，`9a` 来自 w1 首字节）`e5 8a a8`（动）= **上下滚动** ✓（与 `0x100357b18` 的 `x26` 是同一个字的另一种切分）。
- `x2/x3` 不是「按 index 选的另一对」，而是**固定 rhs**：整段 `0x100357ca0..cb8` 无条件重建 `x3=0xac000000a88ae59a`、`x2=0xbbe68bb8e48ab8e4`（「上下滚动」），三条分支汇合于 `0x100357ca0`（A/B/C/E 全部经过）⇒ **比较的两对串 = (所选模式名 , 固定常量「上下滚动」)**。

#### 2.1.3 `0x1001a442c` 的 5 条串表与 index→选组对照

`0x1001a442c`（fstart，size 0x160）前段原文（`0x1001a443c..0x1001a4464`）：

```asm
1001a443c  mov  x0,#0xa6e8 ; movk #0xe786,lsl#16 ; movk #0x969b,lsl#32 ; movk #0xbfe7,lsl#48  ; 0xbfe7969be786a6e8 = 「覆盖翻页」w0
1001a444c  mov  x21,#0xe9bb ; movk #0xb5a1,lsl#16 ; movk #0xac00,lsl#48                       ; 0xac000000b5a1e9bb = 「翻页」尾 w1
1001a4458  ldp  x19, x20, [x20, #0x50]   ; ★ self+0x50 = ReaderSettings.pageMode: String（w0,w1）
1001a445c  cmp  x19, x0 ; 1001a4460 ccmp x20,x21,#0,eq
1001a4464  b.eq 0x1001a44c4              ; pageMode == 「覆盖翻页」 → return 2
```
后续四条（`0x1001a4468` 「左右翻页」→2、`0x1001a44d8` 「上下翻页」→3、`0x1001a4510` 「上下滑动」→3、`0x1001a4560` 兜底调 `0x1001cc8e0`）与任务书一致，逐串解码值：
「左右翻页」=`0xbfe7b38fe5a6b7e5`+`0xac000000b5a1e9bb`、「上下翻页」=`0xbfe78bb8e48ab8e4`+同尾、「上下滑动」=`0xbbe68bb8e48ab8e4`+`0xac000000a88ae591`（`e6 bb 91`=滑）。
兜底 `0x1001a456c bl 0x1001cc8e0` → 返回 0..4，或 5（未命中）；`0x1001a4580 cmp w9,#5; csel w0,w0(=3),w8,eq` ⇒ **未命中 → 3**。

`0x1001cc8e0`（fstart，size 0x64）确认是 `_findStringSwitchCase` 包装：

```asm
1001cc8f4  adrp x0,0x100b72000 ; add x0,x0,#0xf40          ; 表类型 md
1001cc904  bl 0x1000260c8                                  ; 取 [StaticString] 元数据
1001cc908  adrp x1,0x100b6b000 ; add x1,x1,#0x618          ; ★ 静态数组对象 0x100b6b618
1001cc910  bl 0x100976fac  (_swift_initStaticObject)
1001cc914  mov x1,x20 ; mov x2,x19 ; 1001cc91c bl 0x100975c20  (_$ss21_findStringSwitchCase5cases6string…)
1001cc92c  cmp x20,#5 ; 1001cc934 csel x0,x20,x8(=5),lo    ; 命中→index，否则 5
```
静态数组对象 `0x100b6b618` 内 5 个 `{ptr,count}` 槽的 fixup（`r171_fixups.pkl`）指向 **0x1009a8833 / 0x1009a8840 / 0x1009a884d / 0x1009a885a / 0x1009a8867**，字节实测：

|index|地址|字节|文本|长度|
|---|---|---|---|---|
|0|`0x1009a8833`|`e4bbbf e79c9f e7bfbb e9a1b5`|仿真翻页|12|
|1|`0x1009a8840`|`e8a686 e79b96 e7bfbb e9a1b5`|覆盖翻页|12|
|2|`0x1009a884d`|`e5b9b3 e7a7bb e7bfbb e9a1b5`|平移翻页|12|
|3|`0x1009a885a`|`e4b88a e4b88b e6bb9a e58aa8`|上下滚动|12|
|4|`0x1009a8867`|`e697a0 e69588 e69e9c`|无效果|9|

⇒ 表序 = **仿真翻页 / 覆盖翻页 / 平移翻页 / 上下滚动 / 无效果**（与任务书一致）。

**index→组对照（`0x100357c20..0x100357c8c`）**：

|`w20&0xff`|分支|`x0`(w0)|`x1`(w1)|比出的名字|是否比较|`w21`|
|---|---|---|---|---|---|---|
|0|`0x100357c54`|`0xbfe79f9ce7bfbbe4`|`x26=0xac000000b5a1e9bb`|仿真翻页|是（≠上下滚动）|0|
|1|`0x100357c90`|`0xbfe7969be786a6e8`|同上|覆盖翻页|是|0|
|2|`0x100357c64`|`0xbfe7bba7e7b3b9e5`|同上|平移翻页|是|0|
|3|`0x100357c3c`|—|—|（=上下滚动）|**否，硬编码**|**1**|
|4(其它)|`0x100357c74`|`0x9ee68895e6a097e6`|`0xa90000000000009c`|无效果|是|0|

⇒ **`w21 ≡ (pageModeIndex == 3) ≡ (pageMode 名字 == 「上下滚动」)`**。三条比较分支的结果恒为「不等」（编译器没折叠 `_stringCompareWithSmolCheck`，只对 index==3 做了短路），所以语义等价成立。

#### 2.1.4 `0x10009c7b8` = ReaderSettings 值析构 thunk（**不是**显示名/本地化助手）

`r387b_fstart.py`：`0x10009c7b8 FSTART size=0x34 next=0x10009c7ec`。整函数（`0x10009c7b8..0x10009c7e4`）：

```asm
10009c7b8  stp x20,x19,[sp,#-0x20]! ; stp x29,x30,[sp,#0x10] ; add x29,sp,#0x10
10009c7c4  mov x19, x0                       ; 保存入参（值地址）
10009c7c8  adrp x1,0x100b26000 ; add x1,x1,#0x478   ; x1 = 0x100b26478 = md(ReaderSettings)（静态元数据）
10009c7d0  ldur x8, [x1, #-0x8]              ; md[-8] → VWT(ReaderSettings)（文件内 0x20000000b26410，rebased 0x100b26410）
10009c7d4  ldr  x8, [x8, #0x8]               ; VWT+0x08 = destroy 见证（0x1001bbdc4）
10009c7d8  blr  x8                           ; destroy(x0 = 入参值地址)
10009c7dc  mov  x0, x19                      ; 返回原地址
10009c7e0  ldp x29,x30,[sp,#0x10] ; 10009c7e4 ldp x20,x19,[sp],#0x20 ; ret(0xd65f03c0, full.asm 漏)
```
佐证：`0x100b26478` 文件内首字 `0x0002000000000000`（md[0]=0x200=Struct kind）；`0x100b26410` 的 11 字 VWT 实测 `[+0x08]=0x100000001bbdc4`（destroy）、`+0x40=0xc2`(194=ReaderSettings size)、`+0x48=0xc8`(200=stride)、`+0x50=0x02030007 | 0x7fffffff<<32`（与补证 275 号规则一致）。

**结论**：`0x100357c1c bl 0x10009c7b8` 是「把栈上 0x4a0 处的 ReaderSettings 临时拷贝析构掉」——发生在 `0x100357c10 bl 0x1001a442c`（pageModeIndex 读完 `pageMode`）之后。它**不返回字符串、不做本地化、与 `0x1001b3f00`（本地化显示名）/`0x1001ddd14`（页模式中文名）无关**。补证21 把它当「显示名/本地化助手」的读法作废。

#### 2.1.5 `ctx+0xe5`（Bool#1）的可读形式

```asm
100357d44  ldrsw x8,[x27,#0x3c]     ; slot 0x3c → (0x3c-0x10)/4 = 字段 #11 previewEnabled: Bool
100357d48  ldrb  w8,[x23,x8]
100357d4c  orr   w8,w8,w21          ; w21 = (pageModeIndex==3)
100357d50  cmp   x20,#0x0           ; x20 = initialSearchTarget.keyword 的 _object（key 串字1）
100357d54  cset  w9,eq
100357d58  bic   w8,w9,w8
100357d5c  str   w8,[x19,#0x14]     ; → 盒+0x20 → ctx+0xe5
```
⇒ **`ctx+0xe5 = (initialSearchTarget.keyword._object == 0) && !previewEnabled && !(pageModeIndex == 3)`**
即中文语义：**「初始搜索目标的关键词为空、且未开启预览、且当前翻页模式不是上下滚动」**。（同形的第二份代码在任务体 `0x10035cae0..0x10035cbdc` 再次出现，见 §2.4。）
注意 `x20` 在 `0x100357d04..0x100357d14` 分支里被置 0（`didApply == true` 时），所以「keyword 为空」在运行期常由该置零路径给出。

---

### 2.2 条目 2：字段 #18 `initialSearchTarget` 是 `LibraryTXTSearchTarget?`（Optional，但 40 B 无 tag 字节）

#### 2.2.1 fieldmd 流侧（决定性证据一）

`r399b_fieldraw.py` 解析 ReaderView（desc `0x1009db8fc`，119 字段，FieldDescriptor `0x100aa8c60`，FieldRecord 12 B = `[flags@+0, type_rel@+4, name_rel@+8]`）：

```
 18  fl=0x0002  initialSearchTarget  @0x100aa8d48  typestream=0x100a5d41c
     raw = 02 83 ae 0b 00 53 67 00
```

逐字节：`0x02` = Context/Indirect 符号引用（rel 基准 = rel32 字段自身 `0x100a5d41d`）；rel32 = `0x000bae83` → `0x100a5d41d+0xbae83 = 0x100b182a0`（GOT 槽）；该槽 fixup = rebase → **`0x1009d8788`**，实测该处 descriptor：`flags=0x00000051`（kind 17 = Struct）、Name 指针 `0x10097e3b0` → C 串 **`LibraryTXTSearchTarget`**。随后 `0x53 0x67` = mangling `Sg`（**Optional 后缀**），`0x00` = 串结束符。

**「串以 NUL 结尾」与「Sg = Optional」的双重校准（同 desc 邻近字段）**：

|字段|raw（到 NUL）|解读|依据|
|---|---|---|---|
|#11 `previewEnabled`|`53 62 00`|`Sb` → Bool|`Sb`=Bool（mangling.rst:611）|
|#25 `onFinish`|`79 79 63 00`|`yyc` → `@escaping () -> ()`|无 `Sg`；`yyc`=空参数列表+escaping 函数（任务书 399 规则）|
|#17 `onRecoveryExit` / #19 `onOpenDetail` / #24 `onUnfinish`|`79 79 63 53 67 00`|`yyc`+`Sg` → `(() -> ())?`|同一编译单元内同名函数类型的可选版本|
|#14 `transitionSourceFrame`|`02 63 18 11 00 53 67 00`|=`<sym>`+`Sg` → `CGRect?`|见 2.2.2：其 layout 记录 `0x10098c778` = {size 0x21=33, stride 0x28=40}（=32+1 tag 字节）→ 证实「`02 <rel> Sg` = Optional<该符号>」|
|#40 `_annotationSaveError`|`02 bb eb 0b 00 79 53 53 53 67 47 00`|`<sym State>` + `y` + `SS` + `Sg` + `G` → `State<String?>`|补证21 §4 已闭|
|#13 `_settings`|`02 db ed 0b 00 79 02 cd ac 0b 00 47 00`|`Binding<ReaderSettings>`|补证 275|
|**#18**|**`02 83 ae 0b 00 53 67 00`**|**`LibraryTXTSearchTarget?`**|本行|

全镜像 `rel32 → 0x100b182a0` 的扫描（numpy 4 位移全文件扫描，脚本 `r399b_relscan`）只有 3 处命中，且**全部带 `Sg`**：
- `0x100a5d41d`（ReaderView #18 的字段类型流）；
- `0x100a29894`：`… y 02 <rel> 53 67 47 00` → 某泛型包裹（如 `State<LibraryTXTSearchTarget?>`/`Binding<…>`）的实参；
- `0x100a1f67b`：`… 53 67 79 79 63 74 63 53 67 00` → 元组/函数类型内。
⇒ 镜像里**没有任何一处**把 `LibraryTXTSearchTarget` 作为非可选字段类型使用。

#### 2.2.2 编译器自己的字段布局表（决定性证据二，压制「只是反射元数据写错」的可能）

`ReaderView` 的元数据初始化函数 **`0x1003e2f24`**（fstart，size 0x3a4）末尾：

```asm
1003e3284  add x3, sp, #0x8        ; x3 = fieldTypes[]（119 项，每项 8 B 的「layout 引用」）
1003e3288  add x4, x19, #0x10      ; x4 = md+0x10 = FOV 基址
1003e328c  mov x0, x19             ; md
1003e3290  mov w1, #0x100          ; flags
1003e3294  mov w2, #0x77           ; 119 个字段
1003e3298  bl  0x100976fb8         ; _swift_initStructMetadata(md, 0x100, 119, fieldTypes, FOV)
```
字段 i 的 layout 引用 = `[sp + 8 + 8*i]`。**索引校准（3 个已知字段）**：
- i=10 `book` → `[sp+0x58]` = `0x1003e2fe0 ldur x8,[x0,#-8]; add x8,x8,#0x40`（x0 来自 `0x1003e2fd4 bl 0x1001bf3b0` = Book 元数据访问器）⇒ 该槽 = `&VWT(Book)+0x40` ✓（Book 落在第 11 个槽 → base=sp+8 ✓）；
- i=13 `_settings` → `[sp+0x70]` = `0x10098c760` = `{size 0xd2=210, stride 0xd8=216, flags 0x02030007, xi 0x7fffffff}` = **Binding<ReaderSettings> = 16+194** ✓；
- i=14 `transitionSourceFrame` → `[sp+0x78]` = `0x10098c778` = `{size 0x21=33, stride 0x28=40, flags 0x02220007, xi 0}` = **CGRect?** ✓。

**i=18 `initialSearchTarget`** → `[sp+0x98]`：

```asm
1003e3010  adrp x25, 0x10098c000
1003e3014  add  x25, x25, #0x790      ; x25 = 0x10098c790
1003e3018  stp  x25, x20, [sp, #0x98] ; [sp+0x98]=field#18 的 layout 引用；[sp+0xa0]=x20(=0x10098bea0, field#19)
```
`0x10098c790` 的 24 B 记录（TypeLayout 记录格式 `{u64 size, u64 stride, u32 flags, u32 xi}`，379 规则）：

```
TypeLayout @0x10098c790: size=0x28 (40) stride=0x28 (40) flags=0x02230007 xi=0x7ffffffe
```
与 **`LibraryTXTSearchTarget` 自己的**记录/见证对比（不同对象，排除「这就是 T 自己的布局记录」）：

|编号|地址|内容|含义|
|---|---|---|---|
|(a)|`0x100b24048`（T 的 VWT）|`+0x40=0x28 +0x48=0x28 +0x50=0x02030007 +0x54=0x7fffffff`|T = struct，xi=**Max**(未知)，flags **无** `HasEnumWitnesses`|
|(b)|`0x100b24088`、`0x100994b60`、`0x100b225b8`、`0x100b244d8`、`0x100b257a0`、`0x100b2d5c8`、`0x100b38b58`、`0x100b3ad00`|`{0x28,0x28,0x02030007,0x7fffffff}`（同一条 24 B 记录模式的 8 处）|T 作为**结构体**的 layout 记录（xi=Max）|
|(c)|**`0x10098c790`**（字段 #18 用的那条）|`{0x28,0x28,0x02230007,0x7ffffffe}`|**枚举**记录：flags 带 `0x00200000 HasEnumWitnesses`，xi=**Max−1**|

按本地 Swift 6.2.1 源码（`/tmp/irgen_dl/TypeLayout.cpp`）：
- `EnumTypeLayoutEntry::fixedSize`（:2570-2589，单载荷枚举分支）：`if (*payloadNumExtraInhabitants >= numEmptyCases) size = *payloadSize;` ⇒ 这里 size=0x28 ⇒ **payloadXIs ≥ 1**（即编译期认为载荷有额外值，故**不加 tag 字节**）；
- `EnumTypeLayoutEntry::fixedXICount`（:2628-2646）：`payloadXIs - numEmptyCases` ⇒ 0x7ffffffe = 0x7fffffff − 1 ⇒ **payloadXIs = 0x7fffffff(Max，未知)**、numEmptyCases=1（=Optional.none）。

⇒ 两条独立静态判据同指：**字段 #18 的静态类型是 `Optional<LibraryTXTSearchTarget>`（单载荷枚举）**，而它在这个二进制里的**布局是 size=stride=0x28=40 B、align 8、无独立 tag 字节**（编译器把载荷的额外值数当作「未知/Max」，于是走「size 等于载荷」分支；tag 交给 enum 见证/载荷额外值通路）。这也解释了为什么 `flags` 带 `HasEnumWitnesses`（379 的「HasEnumWitnesses 不等于字段是枚举」告警针对的是 `PrivateFixedLayouts` 共享记录；此处 (b)/(c) 两条 key 的 xi 不同 ⇒ 是两条不同记录，不适用该告警）。

#### 2.2.3 与补证21 §3 的机码证据交叉（不再矛盾）

补证21 用来判「非 Optional」的三项机码证据，在「Optional 无 tag 字节」下全部**仍然成立**，因此不再构成反证：
1. `0x100357e2c add x1,x27,#0x30`（盒 size = D+0x30 = 8 + 0x28）：Optional 的 size/stride 就是 0x28，**回看 §2.3**，`[D+1,D+8)` 是填充，载荷在 `D+8..D+0x30`；
2. `0x100357d20..d28` 5 字（40 B）拷贝、无 `ldrb [x8,#0x28]` 读 tag：因为**没有 tag 字节可读**；
3. `0x1003e8cac` 无条件 retain 字1/字3：因为 `LibraryTXTSearchTarget` 时「Optional 没有独立 tag 需要判定」的表示下，IRGen 直接按 40 B 载荷逐字 take/retain（见 (c) 的 size==payloadSize）。这条从「反证」降为「中性」。

**裁定**：字段 #18 `initialSearchTarget` **是 `LibraryTXTSearchTarget?`（Optional）**；它占 **40 B / stride 40 / align 8**（无 tag 字节）。补证21 §3.1「读法 B（非 Optional）」**撤销**，改判读法 A，并把「Optional ⇒ 41 B」的通用推论标注为「该类型不适用（payload XI 编译期未知）」。
`0x100a5d41c` 字节里的 `0b 00` 是 rel32 `0x000bae83` 的高两字节，**不是** mangling 前缀 `0x0b`（`0x0b` = symbolic-extended-existential-type-shape 的读法在此不成立）。


---

### 2.3 条目 3：盒内 `[D, D+8)` 的 8 字节 = Bool#2 的 1 字节 + 7 字节对齐填充（不是 DCE 捕获槽、不是 Optional tag）

#### 2.3.1 盒 1（`0x100357dec..0x100357eb8`，属 fstart `0x1003575bc`）

```asm
100357dec  ldr  x8, [x19, #0x70]         ; x8 = VWT(Book)（0x1003576e8 str x8,[x19,#0x70]）
100357df0  ldrb w8, [x8, #0x50]          ; w8 = amB = alignMask(Book)
100357df4  add  x9, x8, #0x21
100357df8  bic  x24, x9, x8              ; A = alignUp(0x20+1, align(Book))
100357dfc  ldr  x9, [x19, #0x50]         ; x9 = VWT(ReaderView)（0x10035762c）
100357e00  ldrb w9, [x9, #0x50]          ; w9 = amR
100357e04  add  x10, x28, x9             ; x28 = Size(Book)（0x1003576ec ldr x28,[x8,#0x40]）
100357e08  add  x10, x10, x24
100357e0c  mov  x20, x21
100357e10  bic  x21, x10, x9             ; B = alignUp(A + sizeof(Book), align(ReaderView))
100357e14  ldr  x10, [x19, #0x58]        ; x10 = Size(ReaderView)（0x100357630 ldr x12,[x8,#0x40]; 0x100357654 stp x12,x8,[x19,#0x58]）
100357e18  add  x22, x21, x10            ; C = B + sizeof(ReaderView)
100357e1c  orr  x8, x8, x9               ; amB|amR
100357e20  and  x27, x22, #0xfffffffffffffff8   ; D = align8(C)
100357e24  adrp x0,0x100b2e000 ; add x0,x0,#0xdb8   ; ★ x0 = 盒类元数据 0x100b2edb8
100357e2c  add  x1, x27, #0x30           ; ★ size = D + 0x30
100357e30  orr  x2, x8, #0x7             ; ★ alignMask = (amB|amR)|7 → align 8
100357e34  bl   0x100976ca0              ; ★ swift_allocObject(md, size, alignMask) → x28 = 盒
100357e3c  ldr  x8, [x19]                ; MainActor.shared
100357e40  stp  x8, x23, [x0, #0x10]     ; 盒+0x10 / +0x18
100357e44  ldr  w8, [x19, #0x14]
100357e48  strb w8, [x0, #0x20]          ; 盒+0x20 = Bool#1
100357e4c  add  x1, x0, x24              ; dst = 盒+A
100357e50  mov  x0, x26                  ; src = 栈上 Book 临时
100357e54/5c adrp x23,0x1001bf000; add x23,x23,#0x3b0   ; x2 = md(Book)
100357e60  bl   0x10002962c              ; initializeWithTake(Book) → 盒+A
100357e64  add  x1, x28, x21             ; dst = 盒+B
100357e68  mov  x0, x25                  ; src = 栈上 ReaderView 临时
100357e6c/70 adrp x2,0x1003d7000; add x2,x2,#0x444      ; md(ReaderView)
100357e74  bl   0x10002962c              ; initializeWithTake(ReaderView) → 盒+B
100357e78  and  w8, w20, #0x1
100357e7c  strb w8, [x28, x22]           ; ★ 盒 + C = Bool#2（1 字节）
100357e80  add  x8, x28, x27             ; x8 = 盒 + D
100357e84  ldr  x10, [x19, #0x68] ; ldr x9,[x19,#0x8]
100357e8c  stp  x10, x9, [x8, #0x8]      ; 盒+D+0x08, +0x10
100357e90  ldp  x9, x10, [x19, #0x20]
100357e94  stp  x10, x9, [x8, #0x18]     ; 盒+D+0x18, +0x20
100357e98  ldr  x9, [x19, #0x18]
100357e9c  str  x9, [x8, #0x28]          ; 盒+D+0x28（共 5 字 = 0x28 B，落在 [D+8, D+0x30)）
100357ea0  adrp x3,0x10098c000 ; add x3,x3,#0xce0        ; AF 记录 0x10098cce0
100357eb0  ldr  x2, [x19, #0x80]          ; priority（TaskPriority?）
100357eb4  mov  x4, x28                   ; ★ 盒作为闭包上下文传给 Task
100357eb8  bl   0x1000c8334               ; Task.create(name:0, x1:0, priority, AF, ctx=盒) → x0=Task
```

#### 2.3.2 结论：`[D, D+8)` 里是什么

|盒内区间|内容|写点|
|---|---|---|
|`[C, C+1)`|Bool#2（1 B）|`0x100357e7c strb w8,[x28,x22]`（`x22 = C`）|
|`[C+1, D+8)`|**对齐填充**|无写点|
|`[D+8, D+0x30)`|40 B 载荷（`LibraryTXTSearchTarget`，见 §2.2）|`0x100357e8c/e94/e9c`|
|盒总长|`D + 0x30`|`0x100357e2c add x1,x27,#0x30`|

- **算术验证**：载荷的 Swift 布局规则是 `offset = alignUp(当前偏移+已放字节, 类型对齐)` = `alignUp(C+1, 8)`。代码里 `D = align8(C)`，`载荷 = D + 8`。两支相等 iff `C ≡ 0 (mod 8)` ⇒ 该代码形态**反推出编译期已知 `C ≡ 0 (mod 8)`**，因 `B` 已是 8 的倍数（`0x100357e10 bic …,x9` 中 `x9=amR=7`），故等价于 **`sizeof(ReaderView) ≡ 0 (mod 8)`**（`x10=[x19,#0x58]=VWT+0x40=Size`，不是 Stride）。所以在「C 8 对齐」的前提下，`[D+1, D+8)` 恰是 **7 字节填充**，`[D, D+1)` 是 Bool#2；**不存在任何未写的 8 字节槽**。
- **不是「被 DCE 的捕获槽」**：盒 size = `D+0x30` = `C+0x30`；若中间真有一个 8 B 捕获槽，size 会是 `C+0x38` 或载荷起点会更后；且 `x28`（盒）在 `0x100357eb4` 之后直接交给 Task，中间无任何 `str` 落在 `[D, D+8)`（全函数 594 行 dump `r399b_f575bc.asm` 中，写 `盒+0x??` 的只有 `0x100357e40/e48/e7c/e8c/e94/e9c` 六处；thunk `0x10035c4b8` 也只读 `ctx+0x538/0x540/0x548/0xe5/0xe6`，不读 `[D, D+8)`）。
- **不是「Optional 的 tag 预留」**：§2.2 已证该字段的 Optional **没有独立 tag 字节**（size==payloadSize）。即便假设有 tag，也放不下——`[D+8, D+0x30)` 已写满 40 B，盒到 `D+0x30` 为止。
- **回收者**：盒所有权**转移**给 `0x1000c8334`（Task.create，AF `0x10098cce0` → ramp `0x10035c4b8` ctxSize 1536）；`0x1003575bc` 之后**没有**对 `x28` 的 `swift_release`/`swift_deallocObject`（`r399b_f575bc.asm` 尾部只有 `0x100357ed8` 对 `[x19,#0x78]` 的 `0x1000295f0` 析构与 `0x100357ed4` 的 State setter）。任务结束时由 runtime 用盒元数据 `0x100b2edb8` 的析构路径 `swift_deallocObject` 释放（消费式传参）。

#### 2.3.3 盒 2（`0x10035cd08..0x10035cd60`，属 fstart `0x10035c9f8`，size 0x4fc）

```asm
10035ccd8  str  x0, [x22, #0x588]        ; md(Book) 存 ctx
10035ccdc  ldur x19, [x0, #-8]           ; x19 = VWT(Book)
10035cce4  ldr  x21, [x19, #0x40]        ; x21 = Size(Book)
10035cce8  add  x8, x21, #0xf ; and x0,x8,#~0xf ; 10035ccf0 bl 0x1009770c0  ; swift_task_alloc(align16(Size(Book)))
10035cd04  bl   0x100029670              ; initializeWithCopy(Book) → 缓冲
10035cd08  ldrb w8, [x19, #0x50]         ; amB
10035cd0c  add  x9, x8, #0x20
10035cd10  bic  x19, x9, x8              ; A' = alignUp(0x20, align(Book))
10035cd14  add  x21, x19, x21            ; A' + Size(Book)
10035cd18  and  x28, x21, #0xfffffffffffffff8   ; D' = align8(A'+Size(Book))
10035cd1c  adrp x0,0x100b2e000 ; add x0,x0,#0xde0  ; 盒类元数据 0x100b2ede0
10035cd24  add  x1, x28, #0x30           ; ★ size = D' + 0x30（同形）
10035cd28  orr  x2, x8, #0x7             ; alignMask = amB|7
10035cd2c  bl   0x100976ca0              ; swift_allocObject(md=0x100b2ede0, size, alignMask) → x25
10035cd34  stp  xzr, xzr, [x0, #0x10]    ; 盒+0x10/+0x18 = 0（本盒没有 MainActor 两个捕获字）
10035cd38  add  x1, x0, x19              ; dst = 盒+A'
10035cd3c  mov  x0, x27 ; 10035cd40 mov x2,x26 ; 10035cd44 bl 0x10002962c   ; initializeWithTake(Book) → 盒+A'
10035cd48  strb w20, [x25, x21]          ; 盒 + (A'+Size(Book)) = Bool
10035cd4c  add  x8, x25, x28             ; x8 = 盒 + D'
10035cd50  ldr  x9, [x24, #0x20]         ; x24 = ctx+0x548（第一层盒的 40 B 载荷指针）
10035cd54  ldp  q1, q0, [x24]            ; q1=[x24]…（16 B）、q0=[x24+0x10]（16 B）
10035cd58  stur q1, [x8, #0x8]           ; 盒+D'+0x08..+0x18
10035cd5c  stur q0, [x8, #0x18]          ; 盒+D'+0x18..+0x28
10035cd60  str  x9, [x8, #0x28]          ; 盒+D'+0x28..+0x30（共 40 B）
10035cd68  bl   0x1009770d8              ; swift_task_dealloc(Book 缓冲)
10035cd84  bl   0x100029c5c              ; （另一 breadcrumb：把 40 B 写进 ctx 结构 x22+0x320）
10035cd88/8c adrp x3,0x10098c000; add x3,x3,#0xcf0 ; AF 记录 0x10098cf0
10035cd9c  mov  x4, x25                  ; ★ 盒 2 传给 Task.create
10035cda0  bl   0x10005b280              ; 第二个 Task.create 专用化 → x0=Task → ctx+0x598
```
- 盒 2 的 `[D', D'+8)` 同样是 `Bool`（写在 `盒+A'+Size(Book)`，因为 `A'+Size(Book)` 8 对齐时 = D'）+ 7 字节填充，形状与盒 1 完全一致；
- 盒 2 的 40 B **来自 `ctx+0x548`**（`0x10035cc64 ldr x24,[x22,#0x548]`，即盒 1 在 ramp 0x10035c4d0 存入的那个指针）⇒ 「initialSearchTarget 40 B」在两层 Task 之间按值转发；
- 盒 2 的两个捕获字 `+0x10/+0x18` 被显式清零（`0x10035cd34 stp xzr,xzr,[x0,#0x10]`），盒 1 存的是 `MainActor.shared + witness`（`0x100357e40`）—— 说明第二层 Task 的闭包不捕 MainActor 两个隐式字。
- 盒 2 的 40 B 三段写（`0x10035cd58/5c/60`）同样**不碰 `[D', D'+8)`**；其 size 公式 `D'+0x30` 与盒 1 同。

---

### 2.4 条目 4：`ctx+0x538`（Book*）/ `ctx+0x540`（ReaderView*）生命周期

#### 2.4.1 写点（唯一一处，ramp `0x10035c4b8`，fstart size 0xac）

```asm
10035c4b8  orr  x29,x29,#0x1000000000000000        ; swiftasync 帧标记
10035c4d0  str  x7, [x22, #0x548]                 ; ctx+0x548 = 第 5 个捕获（40 B 载荷指针 = 盒+D+8）
10035c4d4  strb w6, [x22, #0xe6]                  ; Bool#2
10035c4d8  str  x5, [x22, #0x540]                 ; ★ ctx+0x540 = ReaderView*（= 盒+B）
10035c4dc  str  x4, [x22, #0x538]                 ; ★ ctx+0x538 = Book*（= 盒+A）
10035c4e0  strb w3, [x22, #0xe5]                  ; Bool#1
10035c4e4  mov  x0,#0 ; 10035c4e8 bl 0x10097505c  ; MainActor 元数据 → ctx+0x550 / x19
10035c500  bl   0x100975050                       ; MainActor.shared → ctx+0x558
10035c520  bl   0x100026200                       ; swift_getWitnessTableCached → ctx+0x560
10035c530  bl   0x100975008                       ; Actor.unownedExecutor → ctx+0x568/+0x570
10035c560  b    0x100977114                       ; swift_task_switch(0x10035c564, x1, x2)
```
**写点只有 `0x10035c4dc`（0x538）与 `0x10035c4d8`（0x540）两条，均为裸 `str`，前后没有 `swift_retain`/`swift_release`**（`r326_dump 0x10035c4b8..0x10035c564` 共 50 行全部列于上）。

#### 2.4.2 读点（`0x538` 4 处 + `0x540` 8 处 = 12 处，`rg '^10035[cd].*#0x(538|540)' full.asm` 全量；另有 `0x548` 读 2 处）

|#|地址|指令|所在 fstart|用途|
|---|---|---|---|---|
|1|`0x10035c594`|`ldr x23,[x22,#0x538]`|`0x10035c564`|先 `0x10035c588 ldrb w8,[x22,#0xe5]; cmp w8,#1; b.ne 0x10035c714`：Bool#1==1 才走这里 → 把 Book* 作实参送进 `Task.init` 捕获（Book 值拷贝）|
|2|`0x10035c724`|`ldr x25,[x22,#0x538]`|`0x10035c564`|Bool#1≠1 分支（`0x10035c714`）：Book* 用于初始化 Book 闭包盒（`0x10035c62c bl 0x100029670` copy）|
|3|`0x10035ca78`|`ldr x20,[x22,#0x540]`|`0x10035c9f8`（体段）|`x20` 作 ReaderView swiftself：`0x10035ca80 bl 0x1003d7444` 取 md，`0x10035ca88 ldrsw x8,[x0,#0x44]`（slot 0x44 → 字段 **(0x44−0x10)/4 = 13 `_settings: Binding<ReaderSettings>`**），把 210 B 拷到 ctx+0x10，再 `bl 0x1009741d4`（Binding.wrappedValue）→ `0x1001a442c` pageModeIndex → `0x10009c7b8` 析构（**与 §2.1 同形**，见 2.4.3）|
|4|`0x10035cbe8`|`ldr x8,[x22,#0x540]`|`0x10035c9f8`|`0x10035cbec ldrsw x9,[x21,#0x1e0]` → 字段 **(0x1e0−0x10)/4 = 116 `_openingTextPreview: State<String?>`**；`add x8,x8,x9` → 读 State 3 字 → `0x10035cc40 bl 0x1009740f0`（State.wrappedValue.set）写回（补证21 §4 已记）|
|4b|`0x10035cc6c`|`ldr x25,[x22,#0x538]`|`0x10035c9f8`|`0x10035cc64` 之前的 Bool#1 分支汇合点：`0x10035cc5c ldr x8,[x22,#0x550]; str x8,[sp]`，再 `ldr x24,[x22,#0x548]`（读 40 B 载荷指针）+ `ldr x25,[x22,#0x538]`（Book*）→ 进第二层闭包盒（§2.3.3 的 `0x10035ccd8..0x10035cd60`：Book 按值拷进盒 2，40 B 从 `ctx+0x548` 拷进盒 2）|
|5|`0x10035d200`|`ldr x8,[x22,#0x538]`|`0x10035d198`（下一体段）|`ldrsw x9,[x20,#0x68]` 取字段偏移后 `ldr x8,[x8,x9]` → **Book* 作 Book 字段读取的基址**（`x20`=md，同段 `ldr x25,[x19,x9]` 为另一对象同槽位）|
|6|`0x10035d224`|`ldr x24,[x22,#0x540]`|`0x10035d198`|ReaderView* 作实参继续传递|
|7|`0x10035d34c`|`ldr x20,[x22,#0x540]`|`0x10035d198`|ReaderView swiftself|
|8|`0x10035d404`|`ldr x23,[x22,#0x540]`|`0x10035d198`|ReaderView swiftself / 实参|
|9|`0x10035d860`|`ldr x8,[x22,#0x540]`|`0x10035d8ec`|`ldrsw x9,[x21,#0xfc]` → 字段 **(0xfc−0x10)/4 = 59 `_contentLoadTask: Task<…>?`**（同族字段 #7/#59/#70/#71/#73/#83/#93/#112 共用 0x100a5d3c8 类型流 `State<Task<…>?>`）；随后 `ldp x21,x23,[x8]; … strb` + 两处 `bl 0x100977048`（**retain 的是 Task/对象载荷，不是 ReaderView***）|
|10|`0x10035d998`|`ldr x24,[x22,#0x540]`|`0x10035d8ec`|ReaderView* 传入后续调用（`0x10035d99c/9a0` 取 0x1009becfe0 等常量）|
|11|`0x10035da34`|`ldr x20,[x22,#0x540]`|`0x10035d8ec`|ReaderView swiftself（与 #9 对称的另一分支）|
|12|`0x10035d1fc`|`ldr x20,[x22,#0x588]`（对照项，非 0x538/0x540）|`0x10035d198`|`0x10035ccd8` 存的 md(Book)，说明该段用 md 槽 + 0x538 基址的组合读取 Book 字段|

（`0x10035d200` / `0x10035d998` 处 `r387b_fstart.py` 报 NOT-FSTART，prev 分别是 `0x10035d198` / `0x10035d8ec`；边界以 r176_fstarts 为准。）

#### 2.4.3 体段里同形的 pageMode 比较（第二份，闭合 `w21` 语义）

`0x10035cae0..0x10035cbdc`（体段 `0x10035c9f8`）复刻了 §2.1 的同一段：`bl 0x1009741d4`（Binding.wrappedValue → ReaderSettings）→ `0x10035caf4 bl 0x1001a442c` → `0x10035cb00 bl 0x10009c7b8` → 同三组常量（`0xbfe79f9ce7bfbbe4` / `0xbfe7969be786a6e8` / `0xbfe7bba7e7b3b9e5`，尾字 `x23=0xac000000b5a1e9bb`，default `0x9ee68895e6a097e6`+`0xa90000000000009c`）→ 同一 rhs `0xbbe68bb8e48ab8e4`/`0xac000000a88ae59a` → `0x10035cbbc bl 0x100975ea8`；index==3 处 `0x10035cb20` 直接 `ldr x20,[x22,#0x578]`（Task 句柄）后 `bl 0x100977030`（release）并跳走。⇒ **同一语义 `pageModeIndex == 3` 在体段用作「不是上下滚动才继续」的门控**，与 §2.1 的 `w21` 完全一致（互为交叉证据）。

#### 2.4.4 `swift_retain`/`swift_release` 逐条核对（区间 `0x10035c4b8..0x10035db00`）

`bl 0x100977048`（`swift_retain`）共 6 处：`0x10035cc14`（x0=x24=await 结果 String 字0？实为 `str x24,[x22,#0x358]` 后的 String/对象字）、`0x10035d3b4`（x0=x23）、`0x10035d880` 与 `0x10035d888`（x0=x23/x21，来自 `0x10035d86c ldp x21,x23,[x8]` 的 State 内对象）、`0x10035da5c` 与 `0x10035da64`（同形）。**没有一条以 ctx+0x538 / ctx+0x540 装入的寄存器作 x0**。
`bl 0x100977030`（`swift_release`）在区间内 23 处，作用于 `ctx+0x550/0x558/0x578(Task)/0x598` 等；`bl 0x100976d00`（`swift_bridgeObjectRelease`）作用于字符串字。**均不涉及 0x538/0x540**。

#### 2.4.5 结论

- `ctx+0x538`（Book*）与 `ctx+0x540`（ReaderView*）是 **借用指针（borrowed）**：由 ramp 从闭包盒（盒 `+A` / `+B`）拷进 async ctx 一次，**无 retain**；所有读点直接用（swiftself 传参、字段基址），**无 release**。
- 两个对象的所有权在**闭包盒**：盒 1 由 `0x100357e60`/`0x100357e74`（`initializeWithTake`）在盒内构造 Book / ReaderView 副本，随后 `0x100357eb4 mov x4,x28` 把盒**消费式**交给 `0x1000c8334`；因此 ctx 里那两个指针在 Task 存活期内恒有效。**无「先 release 后使用」的风险，也不是 `@_guaranteed` 传参导致的 ±1 计数**。
- 反向：ramp 之后 `ctx+0x538/0x540` **没有第二处写点**（全区间 rg 只有 `0x10035c4dc` / `0x10035c4d8` 两条 `str`），所以不存在「临时改写后恢复」的借用窗口。

---

## 三、更正（对旧结论的修正）

1. **小字符串「长度在高半字节」写反**（补证21 §未证实-2 的描述 & 本轮任务书同句）：实测 `w1` 最高字节 = `(discr<<4)|count`，**count 在低半字节**（`0xac`→12、`0xa9`→9）、**discr 在高半字节**（0xA=含非 ASCII，0xE=纯 ASCII，bit63=1 为 immortal）。凭 `0xac`/`0xa9` 两例反算验证，见 `r399b_smol.py` 自检表。
2. **补证21 §3.1「字段 #18 非 Optional」→ 撤销，改判 Optional**：决定判据是 (a) fieldmd 类型串 `… 53 67 00`（`Sg`）与 (b) `swift_initStructMetadata` 的 `fieldTypes[18]=0x10098c790`（`flags 0x02230007` 带 `HasEnumWitnesses`、`xi=0x7ffffffe=payloadXI−1`、`size==payloadSize`）。**「Optional ⇒ 41 B」在本题不成立**（payload 的 XI 编译期未知/Max），所以「40 B」与「Optional」并不矛盾。
3. **补证21 §3「`0x100357c1c bl 0x10009c7b8` 为显示名/本地化助手」→ 更正为 ReaderSettings 值析构 thunk**（`md[-8]→VWT+0x08 destroy`）。本地化显示名仍归 `0x1001b3f00` / `0x1001ddd14`。
4. **补证21 §1.4 / §未证实-5「`[D, D+8)` 是 8 字节空洞（疑为 DCE 捕获槽或 Optional tag 预留）」→ 撤销**：`[C,C+1)` 是 Bool#2、`[C+1,D+8)` 是 7 字节对齐填充（`C≡0 mod 8` ⇒ `D=C`）。没有未写槽。
5. **补证21 §未证实-6「未见 retain/release 配对，是否借用未追」→ 闭合**：借用，无 retain/release，读写点全枚举见 §2.4.2。
6. **`0x100357c1c` 的入参**：`x0 = x19+0x4a0`（栈上 ReaderSettings 拷贝），不是字符串缓冲——补证21 §2.1 写「w21 是 0x100357c10 + 0x100357c1c 之后按 index 选串」没错，但 `0x100357c1c` 本身不产出比较串，只为给 `0x100357c10` 的临时值做析构。

## 四、未证实

1. **`sizeof(ReaderView)` 的静态真值**（承接补证21 §未证实-1，本轮只多推出一条模约束）：由 `0x100357e20 and x27,x22,#~7` + 固定 `D+8` 载荷偏移 ⇒ 编译期已知 `sizeof(ReaderView) ≡ 0 (mod 8)`；具体数值仍需 lldb `VWT+0x40`。
2. **`0x1000c8334` / `0x10005b280`（两处 Task.create）的符号名**：`r368_stubmap.json` 无条目（本地函数/专用化），本轮只按实参形状（x0=0,name；x1=0；x2=priority；x3=AF；x4=盒）与后续 `ctx+0x578/0x598` 存 Task 句柄认定为 Task 创建；两处 AF 记录 `0x10098cce0`(ramp `0x10035c4b8`, ctxSize 1536) 与 `0x10098cf0`(ramp 待核) 的 ctxSize 只核了前者。
3. **`ctx+0x540` 在 `0x10035d8ec` 段读到的 `slot 0xfc`（字段 #59 `_contentLoadTask`）与其后两处 `0x100977048` retain 的确切对象**：此段未逐指令全解（只到地址级）；结论「retain 的不是 ReaderView*」依据 x0 来自 `ldp x21,x23,[x8]`（State 内 2 字）而非 ctx 槽。
4. **`0x10021d9a0`（任务体算 `String?` 的函数）业务名**（承接补证21 §未证实-3，未深挖，本轮不动）。
5. **`LibraryTXTSearchTarget` 的运行时 extra-inhabitant 数**：VWT `+0x54=0x7fffffff`（未知）；因此 `Optional<T>` 的 nil 究竟编码在 40 B 内哪个位型，本轮**未证实**（需要 lldb 读 `swift_getEnumTagSinglePayload` 的实参或观察 `initialSearchTarget == nil` 时的 5 字）。**注意：这对实现有影响**——克隆者若用 Swift 重写，`LibraryTXTSearchTarget?` 的布局会随编译期 XI 可见性而变（可能变 41/48）。

## 五、本轮新脚本清单（前缀 `r399b_`）

|脚本/产物|作用|
|---|---|
|`/tmp/txtr/r399b_smol.py`|Swift 小字符串解码器（`w0,w1 → discr,count,字节,文本`），带 8 条自检（页模式 5 串 + 别名 3 串）。修正了「count 在半字节哪一侧」的旧说法。|
|`/tmp/txtr/r399b_fieldraw.py <desc> [idx…]`|打印结构体描述符每个字段的 FieldRecord（flags/名）与**类型流原始字节**（到 NUL，最多 40 B），用于 fieldmd 侧判据（本轮产出 §2.2.1 的表）。|
|`/tmp/txtr/r399b_ctx.py <addr> [before] [after]`|按地址打印 `full.asm` 前后 N 条指令（小窗，低内存），用于 retain/release 现场核对。|
|`/tmp/txtr/r399b_f575bc.asm`|`0x1003575bc` 整函数 594 行 dump（`r397b_dump.py` 产出，复查盒构造/写点用）。|
|`/tmp/txtr/r399b_rvmdinit.asm`|`0x1003e2f24`（ReaderView 元数据初始化）232 行 dump，含 119 项 `fieldTypes[]` 逐槽赋值与 `swift_initStructMetadata` 调用（§2.2.2 依据）。| 

（沿用：`r326_dump.py`、`r387b_fstart.py`、`r397b_fd.py`、`r368_stubmap.json`、`r171_fixups.pkl`、`r176_fstarts.json`。）
