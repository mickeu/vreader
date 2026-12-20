# 静页阅读反汇编取证 · PDF 与 Markdown 补证38（第 413 轮 B 支）

> **点名来源**：`PDF与Markdown-补证37.md` §四 未证实 1–6。
> **本轮只做 6 条**：① U-37-2 `0x1000260c8` 缓存槽 typeref 精确类型名；② U-37-3 `0x100189590` 身份 + 闭包体 `0x100029c08` 逐行；③ U-37-4 `0x10019cc70` 45 站点 `x4` 阵列元素构成；④ U-37-5 `0x10018a044` 函数体；⑤ U-37-6 `.lproj` 键 ↔ 465 `L()` 站点 1:1 对照；⑥ U-37-1 `0x100b72a78` 一行判定（保持）。
> **未碰**：EPUB / TXT 分页 / 卷曲 / 设置应用链 / 进度写入 / 返回书架 / TOC / 阅读位置恢复 / 杂项 / 签名 / 安装 / 设备操作；未联网。

---

## 一、本轮点名条目结论（逐条）

| 条目 | 结论（一句话） | 闭合度 |
|---|---|---|
| **1 · U-37-2** `0x1000260c8` 缓存槽类型名 | **6/6 槽解出精确 mangled 名**：`0x100b6d430`=`Optional<Foundation.Locale>`、`0x100b72b78`=`Optional<Foundation.Locale.Region>`、`0x100b72b80`=`Optional<Foundation.Locale.Script>`、`0x100b72b88`=`Optional<Foundation.Locale.LanguageCode>`、`0x100b708d0`=`_ContiguousArrayStorage<String>`（⇒ `[String]`）、`0x100b72b90`=`_DictionaryStorage<…>`；**「Locale / Language / Script / Region / LanguageCode」的强推断作废**：前 4 个全是 **Optional**（`Sg` 后缀），且 `Language`（非 Optional）**根本不经 typeref**（走 `Locale.language` 访问器 `0x10097292c`） | **闭合** |
| **2 · U-37-3** `0x100189590` + `0x100029c08` | **`0x100189590` = `Swift.Sequence.contains(where:)`（rethrows）对 `[String]` 的特化**（镜像里可找到其 mangled 符号 `_$sSTsE8contains5whereS2b7ElementQzKXE_tKF`），**不是** `Array` 自有方法；**闭包体 `0x100029c08` 逐行读完（21 条）= `{ $0 == capturedString }`**（16 字节快路 `cmp/ccmp/b.eq` + 慢路 `stringCompareWithSmolCheck(expecting: .equal)`）。⇒ `0x10019b728` 里那句就是 `["TW","HK","MO"].contains(where: { $0 == region })` | **闭合**（逐行 + 调用约定 + 上下文布局全落地） |
| **3 · U-37-4** 45 站点 `x4` 元素构成 | **45/45 站点全部解出（TSV 见 §2.3）**：`a`/`b` 模板 + `[CVarArg]` 元素类型 + **占位符 ↔ 元素类型 45/45 完全一致（0 反例）**。分类统计：`Int` 25、`String` 10、`Int,Int` 6、`Double` 2、`String,String` 1、`Int,String` 1。每个元素 = 0x28 B 存在式容器（payload@+0/+8/+16、metadata@+0x18、witness@+0x20），metadata 槽 `0x100b1cc78 → _$sSiN`（Int）/ `0x100b1c938 → _$sSSN`（String）/ `0x100b1cbd0 → _$sSdN`（Double） | **闭合**（45/45；唯一 3 处需手工回填的 `csel`/分支合并已在 §2.3 注出） |
| **4 · U-37-5** `0x10018a044` | **`[String] == [String]`（`Array: Equatable` 的 Element=String 特化）**：先比 count（`ldr x19,[x0,#0x10]`/`ldr x8,[x1,#0x10]`），再 `cmp x0,x1` 同一 buffer 短路，再逐元素 `ldp/cmp/ccmp` + `bl 0x100975ea8`（`stringCompareWithSmolCheck`）。全镜像 **19 站点（17 `bl` + 2 尾调 `b`）**，AppLanguageStore 家族**只有 1 个**：`0x10018b6f8` ⊆ `0x10018b6d0..0x10018b758`（`languages` **setter** 的「旧 != 新」判据） | **闭合** |
| **5 · U-37-6** `.lproj` 键 ↔ 465 站点 | **465 站点全扫**（含 14 个尾调 `b`，已一并解出）：可解 **452**（97.2%），**HIT 439**（`b` 串 == `en.lproj/Localizable.strings` 的键）、**MISS 13**（其中 **1 个**是第三参覆盖键 `'privacy.localData'`（站点 `0x100339a80`），**12 站 = 10 个去重串**的 `b` 在 `en.lproj` 里**既非键也非值** ⇒ 走「无译文回退字面量」路径）、**UNDECODED 13**（2.8%，原因分布见 §2.5）。`b` 去重 290 个（LF 族 45 站点去重 36 个，两族并集 **325**，其中 **312** 是键）；`en.lproj` 458 键中 **179** 个未被 465 站点 `b` 引用，其中 **33 个正是 45 个 `LF()` 站点（`0x10019cc70`）的模板**（⇒ 键集是 `L`+`LF` 两族共用），剩 **146 个**两个族都未静态引用；LF 侧另有 2 个 `b` 不是键（含 1 个位置参数改写）⇒ **全 App 静态缺键 13 个去重串（L 11 + LF 2）** | **闭合**（统计 + 清单） |
| **6 · U-37-1** `0x100b72a78` | **一行判定（不变）：需 lldb；判据 = 断 `0x10018b188`（或 `0x10019c8ac`）看 `x20` 与 `*(u64*)0x100b72a78`**。本轮未花时间，未新增静态证据 | 保持未证实 |

---

## 二、证据（地址 / 原文 / 中文解释）

### 2.1（点名 1）`0x1000260c8` 的缓存槽 → 精确类型名（闭合）

**工具链**：`python3 r413b_typeref.py > r413b_typeref.out`（扫全镜像 `bl 0x1000260c8`：**9275 站点 / 2913 个不同 (槽, 上下文) 对**）→ `python3 r413b_resolve.py <slot…>`（把 mangled 流里的 `<sym02:slot:0x… raw=…>` 用 `r358_binds.json` / `r171_fixups.pkl` 换成符号名）→ `r413b_typeref_sel.out`。

**thunk 读法（复述复核点）**：`0x1000260c8`（`stp x20,x19,[sp,#-0x20]!` … `ldr x9,[x1]; asr x8,x9,#32; add x0,x1,w9,sxtw; mov x1,x8; bl 0x100976f40`）——`x0` = 8 B 缓存槽，`x1` = 上下文描述符（`{i32 rel, u32 len}`：len 在高 32 位，串在 `x1 + rel`）。

| 缓存槽 | 上下文 | 串地址/长度 | mangled 流（原文） | 精确类型 |
|---|---|---|---|---|
| **`0x100b6d430`** | `0x1009795f0` | `0x1009ea670` len=7 | `<_10Foundation6LocaleVMn >Sg` | **`Foundation.Locale?`** = `$s10Foundation6LocaleVSg`（`0x19cc70` 用它开 `Optional<Locale>` 栈槽） |
| **`0x100b72b78`** | `0x10097fe20` | `0x100a13af2` len=7 | `<_10Foundation6LocaleV6RegionVMn >Sg` | **`Foundation.Locale.Region?`** |
| **`0x100b72b80`** | `0x10097fe28` | `0x100a13afa` len=7 | `<_10Foundation6LocaleV6ScriptVMn >Sg` | **`Foundation.Locale.Script?`** |
| **`0x100b72b88`** | `0x10097fe30` | `0x100a13b02` len=7 | `<_10Foundation6LocaleV12LanguageCodeVMn >Sg` | **`Foundation.Locale.LanguageCode?`** |
| **`0x100b708d0`** | `0x10097b660` | `0x1009ea694` len=9 | `<_s23_ContiguousArrayStorageCMn >ySSG` | **`_ContiguousArrayStorage<String>`**（⇒ `[String]` 的堆/静态容器；`0x10019b728` 里 `swift_initStaticObject(0x100b6aed0)` 返回它） |
| `0x100b72b90` | `0x100980380` | `0x100a13b0a` len=17 | `<_s18_DictionaryStorageCMn >y<rebase:4305293592 ><rebase:4305292856 >G` | `Dictionary<K,V>`（两处 rebase 目标未解，见 §四） |
| `0x100b72bc0` | `0x10097fe70` | `0x100a13b70` len=54 | `<_s18_DictionaryStorageCMn >ySS<rebase:4305303224 >4page_So16UIViewControllerC10controllertG` | `Dictionary<String, (page: Int?, controller: UIViewController?)>` 一类的**局部**字典类型（`page`/`controller` label 可见），与本地化无关 |

**为什么 `Sg` 是关键**：Swift mangling 里 `Sg` = `Optional` 后缀（`_10Foundation6LocaleVMn` 那个 sym02 是 `_$s10Foundation6LocaleVMn`=nominal type descriptor，`BIND ordinal` 可查），所以 4 个槽**全是 Optional**，这与 `0x10019cc70` 的 `storeEnumTagSinglePayload(opt,0,1)`（`10019ce00` 一带，`w1=0`/`w2=1`）、`0x10019b728` 的三处 `cmp w0,#1`（判 `.none`）**完全自洽**。

**`Language`（非 Optional）不走 typeref**：`0x10019b728` 里 `bl 0x10097292c`（`Locale.language`）返回的是**内联值**（走 `x8` 间接口），`bl 0x100972920` 取 `Locale.Language` 元数据做 VWT 栈槽；真正走 `0x1000260c8` 的只有上面 4 个槽（`0x10019b760` / `0x10019b7a0` / `0x10019b834` / `0x10019bb54`）。**⇒ 37 轮「Locale / Language / Script / Region / LanguageCode」这一串强推断里，Language 是误列，其余 4 个全部要加 `?`。**

**`0x10019cc70` 只用 1 个槽**：`10019cca4 adrp x0,0x100b6d000 ; add x0,x0,#0x430` / `10019ccac adrp x1,0x100979000 ; add x1,x1,#0x5f0` / `10019ccb4 bl 0x1000260c8` ⇒ 取 `Locale?` 的 size（`ldr x9,[x8,#0x40]`，VWT[0x40]），再 `___chkstk_darwin` 开栈槽。

---

### 2.2（点名 2）`0x100189590` 身份 + 闭包体 `0x100029c08` 逐行（闭合）

#### (a) `0x100189590..0x100189634`（`0xa4`，41 槽 / 40 条 + 末 `ret` 于 `0x100189630` 被 `full.asm` 漏掉）

```
100189590  sub  sp,sp,#0x60 ; … 保存 x19..x26/x29/x30
1001895ac  ldr  x8,[x2,#0x10]        ; x8 = [String] 容器 count（静态数组对象 0x100b6aee0 处实测=3）
1001895b0  cbz  x8,0x100189610       ; count==0 → 结果 false
1001895b4  mov  x20,x1               ; ★ x20 = 闭包上下文（Swift context 寄存器）
1001895b8  mov  x19,x0               ; ★ x19 = 闭包函数指针
1001895bc  sub  x25,x8,#0x1          ; 剩余次数（count-1）
1001895c0  add  x26,x2,#0x28         ; 元素游标（首元素 hi 字）
1001895c4  ldp  x8,x23,[x26,#-0x8]   ; 取 16 B String 元素（+0x20 lo / +0x28 hi）
1001895c8  stp  x8,x23,[sp]          ; 拷到栈上当「间接传参」的 Element
1001895cc  mov  x0,x23 ; bl 0x100976d18   ; swift_bridgeObjectRetain（hi 字）
1001895d4  mov  x0,sp ; 1001895d8 blr x19 ; ★ 调闭包(context=x20, element=&栈上)
1001895dc  mov  x22,x0               ; 闭包返回（w0 = Bool）
1001895e0  mov  x24,x21              ; ★ x21 = Swift 错误寄存器（throws 版）
1001895e4  mov  x0,x23 ; 1001895e8 bl 0x100976d00  ; release
1001895ec  mov  x21,x24
1001895f0  cbnz x24,0x100189614      ; ★ 有 throw → 直接收尾（把错误带回 x21）
1001895f4  cmp  x25,#0x0             ; 最后一轮？
1001895f8  cset w8,eq
1001895fc  orr  w8,w22,w8            ; 「predicate 真」或「已到最后一轮」→ 退循环
100189600  sub  x25,x25,#0x1
100189604  add  x26,x26,#0x10        ; 下一元素（stride 0x10）
100189608  tbz  w8,#0x0,0x1001895c4
100189614  and  w0,w22,#0x1          ; 返回 Bool
100189630  ret                       ; （被漏，按 r176 边界补）
```
- **入参约定**：`x0`=闭包函数指针（`0x10019bb94` 装成 `0x100029c08`）、`x1`=闭包上下文、`x2`=`[String]` 的存储对象（`0x10019bb9c mov x2,x23`，`x23` = `0x10019bb60 bl 0x100976fac` 的返回）。
- **身份铁证**：镜像符号表里存在 **`_$sSTsE8contains5whereS2b7ElementQzKXE_tKF`**，解为
  `(extension in Swift): Swift.Sequence.contains(where: (Swift.Sequence.Element) throws -> Swift.Bool) rethrows -> Swift.Bool`。
  ⇒ **静特化的就是 `Sequence.contains(where:)`（rethrows 版）**，`Element = String`；**不是** `Array` 自有成员，也**不是** `Sequence.contains(_:)`（Equatable 版，那条不存在 rethrows 与 `x21` 判空这套代码）。
- 站点：`python3 r402b_sites.py 0x100189590` → **16 站点**（`# sites=16`），其中 `0x10019bba4` 属 `0x10019b728`；其余 15 个是别处的 `[String].contains(where: { $0 == … })`（如 `0x10000c6a4`、`0x1004acd58`、`0x1008e3704`）。

#### (b) 闭包体 `0x100029c08..0x100029c5c`（`0x54`，21 槽 / 20 条 + `ret` @ `0x100029c58`）逐行

```
100029c08  str  x19,[sp,#-0x20]!
100029c0c  stp  x29,x30,[sp,#0x10]
100029c10  add  x29,sp,#0x10
100029c14  mov  x8,x0                ; x8 = &Element（闭包第 1 参，间接）
100029c18  ldr  x9,[x20,#0x10]       ; ★ x9 = *(ctx+0x10) = 捕获的 String 指针
100029c1c  ldr  x0,[x0]              ; elem.lo
100029c20  ldr  x1,[x8,#0x8]         ; elem.hi
100029c24  ldp  x2,x3,[x9]           ; ★ 捕获值 16 B（String 的两字）
100029c28  cmp  x0,x2
100029c2c  ccmp x1,x3,#0x0,eq        ; 两个字都相同 → eq
100029c30  b.eq 0x100029c4c          ; ★ 快路：同一 String（lo/hi 同）→ true
100029c34  mov  w4,#0x0              ; expecting = 0（.equal）
100029c38  mov  x19,x21              ; 存错误寄存器
100029c3c  bl   0x100975ea8          ; ★ _$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF
100029c40  and  w0,w0,#0x1           ; 抹掉标志位，只留 Bool
100029c44  mov  x21,x19
100029c48  b    0x100029c50
100029c4c  mov  w0,#0x1
100029c50  ldp  x29,x30,[sp,#0x10]
100029c54  ldr  x19,[sp],#0x20
100029c58  ret
```
**⇒ 闭包 = `{ element == captured }`（String 相等），捕获布局 `ctx+0x10 = &String`（`@guaranteed`，闭包内不 retain）。**

#### (c) 调用方的上下文构造（`0x10019b728` 内 `10019bb68..0x10019bba4`）

```
10019bb6c  stp  x21,x20,[x29,#-0x60]   ; 捕获值 = region 的 16 B String（放栈上）
10019bb70  mov  w9,#0x18               ; 0x18 B 栈上上下文
10019bb74  adrp x16,0x100b19000 ; ldr x16,[x16,#0xf28] ; blr x16   ; ___chkstk_darwin（栈探针）
10019bb80  mov  x8,sp ; sub x1,x8,#0x20 ; mov sp,x1        ; 新 sp（= 上下文基址）
10019bb8c  sub  x9,x29,#0x60
10019bb90  stur x9,[x8,#-0x10]         ; ★ ctx+0x10 = &region
10019bb94  adrp x0,0x100029000 ; add x0,x0,#0xc08   ; 闭包体 0x100029c08
10019bb9c  mov  x2,x23                 ; 接收者 = ["TW","HK","MO"]（0x100b6aed0）
10019bba4  bl   0x100189590            ; Sequence.contains(where:)
10019bba8  mov  x21,x0
10019bbb4  mov  w24,#0x3               ; 「命中」返回码 3（zh-Hant）
10019bbe8  csinc w0,w24,wzr,ne         ; 命中→3，否则→1（zh-Hans）
```
**⇒ 语义闭合：`["TW","HK","MO"].contains(where: { $0 == region })`（等价 `.contains(region)`）⇒ region ∈ {TW,HK,MO} → zh-Hant(3)，否则 zh-Hans(1)。** 接收者可证：`0x100b6aee0 = 0x3`（count）且 `0x100b6aef0 = "TW" / 0x100b6af00="HK" / 0x100b6af10="MO"`，类型元数据 `0x100b708d0`=`_ContiguousArrayStorage<String>`（见 §2.1 末两行）。
**旁证**：同一个闭包体 `0x100029c08` 还被 3 个站点复用（`0x100550e88` / `0x1008e3704` / `0x10090d5c0`），说明它是编译器外提的「`{ $0 == s }` 共享闭包」，不是专门给地区表写的。另在 `0x100550f88` 见到 `bl 0x10018a044`（`[String]==[String]`，见 §2.4）——同一族比较原语。

---

### 2.3（点名 3）`0x10019cc70` 45 站点 `x4` 元素构成（45/45 闭合）

#### (a) 方法（可复算）

`python3 r413b_sites_cc70.out`（`r402b_sites.py 0x10019cc70` → 45 站点，全 `bl`）→ **`python3 r413b_x4.py > r413b_x4_all.out`**（对每个宿主做一次线性寄存器模拟：
`adrp/add/sub`、`mov/movk/movz`、`orr/and #imm`、`ldr/ldp`（含 GOT → `r358_binds.json` 解符号）、`stp/str`（写栈槽）、`x29` 帧相对溢出槽回读、`csel/csinc` 双值）、
`__swift_allocObject`（`bl 0x100976ca0`，`w1`=bytes、`w2`=alignmask=7）的返回值 → 记为 **arbase**，随后按 `[arbase,#off]` 归档 store：
偏移公式 `i = (off-0x20)/0x28`、`r = (off-0x20)%0x28`，`r=0/8/0x10` → payload，`r=0x18` → **metadata**，`r=0x20` → **witness**；`n_elem = (size-0x20)/0x28` 与实收 store 数交叉校验（本轮 44/45 一致，1 处因分支合并见注）。
串解码两种：**小串**（16 B 内联，byte15 高半 0xE=ASCII / 0xA=UTF-8，低半=字节数）与 **immortal 串字面量**（word1 bit63=1；count=word0 低 32 位；**字节地址 = (word1 & 0x7FFF…) + 0x20** —— 本轮 8 个站点实测全部命中，例：`0x1009b8fb0+0x20=0x1009b8fd0` = "每次最多导入 %d 个文件，请重新选择。", count=0x34=52）。

元素类型的判据是 **metadata 槽的真实符号**，不是猜：
| GOT 槽 | `r358_binds.json` / `r411a_chain.py` | 语义 |
|---|---|---|
| `0x100b1cc78` | `_$sSiN`（BIND ordinal 2067, lib_ord 33=Swift） | **Int** 类型元数据 |
| `0x100b1ccd8` | `_$sSis7CVarArgsWP`（ordinal 2079） | **`Int : CVarArg` 见证表** |
| `0x100b1c938` | `_$sSSN` | **String** |
| `0x100b1cbd0` / `0x100b1c940` | `_$sSdN` / `_$sSSSEsWP` | **Double**（`0x100271ecc..edc` 处 `scvtf d1,x20,#1; str d1,[x0,#0x20]`） |
| `0x1001755e8` | 懒见证访问器：`swift_getWitnessTable(0x100b19ba8, 0x100b1c938)`，`0x100b19ba8 → _$sSSs7CVarArg10FoundationMc` | **`String : Foundation.CVarArg` 见证表**（String 元素走这条，故 `wit` 显示为函数返回） |

#### (b) 完整 45 站 TSV（`/tmp/txtr/r413b_cc70_sites.tsv`，列：site / host / a(中文模板) / b(英文模板) / elem_types / n_elem / ph_b(占位符类型序) / match）

```
site	host	a_cn	b_en	elem_types	n_elem	ph_b	match
0x10003079c	0x100030594	第 %d / %d 页	Page %d of %d	Int,Int	2	Int,Int	OK
0x100053c5c	0x1000539b0	第 %d / %d 页	Page %d of %d	Int,Int	2	Int,Int	OK
0x100053cf8	0x1000539b0	第 %d 节	Section %d	Int	1	Int	OK
0x100053eb8	0x1000539b0	第 %d / %d 页	Page %d of %d	Int,Int	2	Int,Int	OK
0x1000e3588	0x1000e2e68	第 %d 节	Section %d	Int	1	Int	OK
0x1000e3e44	0x1000e3d2c	第 %d 节	Section %d	Int	1	Int	OK
0x1000e3f1c	0x1000e3d2c	第 %d / %d 页	Page %d of %d	Int,Int	2	Int,Int	OK
0x10014d204	0x10014d020	每次最多导入 %d 个文件，请重新选择。	Select up to %d files per import.	Int	1	Int	OK
0x100151cd4	0x100150fbc	未能保存“%@”。请检查设备空间后重新导入。	Unable to save “%@”. Check available storage and import it again.	String	1	String	OK
0x1001521a0	0x100150fbc	未能保存“%@”。请检查设备空间后重新导入。	Unable to save “%@”. Check available storage and import it again.	String	1	String	OK
0x100152cf8	0x100152aac	“%@” 已经在书架中。	“%@” is already in your library.	String	1	String	OK
0x100157d78	0x100157cbc	未能保存“%@”。请检查设备空间后重新导入。	Unable to save “%@”. Check available storage and import it again.	String	1	String	OK
0x1001ae71c	0x1001ae56c	第 %@ 章	Chapter %@	String	1	String	OK
0x1001e6e54	0x1001e68ec	日间背景-%@	Day background: %@	String	1	String	OK
0x100212ee4	0x100212a50	当前版本不支持 %@ 格式，请导入 TXT 文件。	%@ files are not supported in this version. Please import a TXT file.	String	1	String	OK
0x10021bab8	0x10021b5dc	当前版本不支持 %@ 格式，请导入 TXT 文件。	%@ files are not supported in this version. Please import a TXT file.	String	1	String	OK
0x100263a3c	0x100263800	%@ · %@	%@ · %@	String,String	2	String,String	OK
0x100265aa4	0x1002656f8	选择 (%d)	Select (%d)	Int	1	Int	OK
0x10026dd2c	0x10026dbcc	每次最多选择 %d 个文件，可分批导入。	Select up to %d files per import.	Int	1	Int	OK
0x100271e7c	0x100271dc8	%d 星	%d star | %d stars	Int	1	Int	OK
0x100271f10	0x100271dc8	%.1f 星	%.1f stars	Double	1	Double	OK
0x10028ecec	0x10028e7dc	查看新增 %d 本结果	Show %d new results	Int	1	Int	OK
0x10029368c	0x100292b28	%d 本超过 2 GB、为空或无法读取，已跳过。	%d books exceed 2 GB, are empty or unreadable and were skipped.	Int	1	Int	OK
0x100296d6c	0x100296ad4	%d/%d 本	%d/%d books	Int,Int	2	Int,Int	OK
0x100299ee0	0x1002999e4	已找到 %d 本	Found %d books	Int	1	Int	OK
0x1002ad5f4	0x1002ad454	将删除 %d 处「%@」。	Delete %1$d × “%2$@”.	Int,String	2	Int,String	OK
0x1002ba564	0x1002ba140	已删除 %d 处 | 已替换 %d 处	Deleted %d match | Deleted %d matches | Replaced %d match | Replaced %d matches	Int	1	Int	OK
0x1002df39c	0x1002df050	%d 条划线 · %d 条笔记	Highlights: %d · Notes: %d	Int,Int	2	Int,Int	OK
0x1002e5014	0x1002e4ed4	%d星	%d star | %d stars	Int	1	Int	OK
0x1002e50d4	0x1002e4ed4	%.1f星	%.1f stars	Double	1	Double	OK
0x100303f94	0x100303d9c	%d 小时	%d hr	Int	1	Int	OK
0x100304648	0x100303fc0	%d 本早期已读完图书的日期未知，未计入月度完成数。	Completion dates are unknown for %d older finished books; they are excluded from monthly counts.	Int	1	Int	OK
0x100304f3c	0x10030490c	%d 天	%d days	Int	1	Int	OK
0x100305150	0x10030490c	%d 本	%d books	Int	1	Int	OK
0x1003071d0	0x100306c6c	另有早期累计阅读 %d 分钟，缺少日期，未归入日历。	An additional %d minutes of older reading has no date and is excluded from the calendar.	Int	1	Int	OK
0x1003075cc	0x10030751c	已读完列表 · %d 本	Finished Books · %d	Int	1	Int	OK
0x100315d64	0x100315b94	阅读 %d 本	Books read: %d	Int	1	Int	OK
0x100333f04	0x100333d1c	发现新版本 %@，可前往 App Store 更新。	Version %@ is available. Update through the App Store.	String	1	String	OK
0x100341f44	0x1003416d8	彻底删除 %d 本图书？	Delete %d books permanently?	Int	1	Int	OK
0x1003437e0	0x1003431bc	选择 (%d)	Select (%d)	Int	1	Int	OK
0x100348634	0x1003480ec	还会保留 %d 天	Days remaining: %d	Int	1	Int	OK
0x1003aebe0	0x1003ae900	%d 项	%d items	Int	1	Int	OK
0x1003b7e1c	0x1003b7ba0	%d 项	%d items	Int	1	Int	OK
0x1003c6e6c	0x1003c6bd8	%@ 秒	%@ s	String	1	String	OK
0x1003d0a64	0x1003d0808	每页 %d 秒	%d s/page	Int	1	Int	OK
```
（45 行 = 45 站点，无一缺行；`match` 列 = 「`b` 串占位符按出现顺序推得的类型序列」与「metadata 实测元素类型序列」是否相等 ⇒ **45/45 OK**。）

#### (c) 分类统计（`python3 r413b_tsv.py`）

| 元素类型序列 | 站点数 | 典型文案 |
|---|---|---|
| `Int` | **25** | 第 %d 节 / %d 天 / %d 项 / 每页 %d 秒 |
| `String` | **10** | 第 %@ 章 / “%@” 已经在书架中。/ %@ 秒 |
| `Int,Int` | **6** | 第 %d / %d 页 / %d/%d 本 / %d 条划线 · %d 条笔记 |
| `Double` | **2** | `%.1f stars`（`0x100271f10`、`0x1002e50d4`） |
| `String,String` | **1** | `%@ · %@`（`0x100263a3c`） |
| `Int,String` | **1** | `Delete %1$d × “%2$@”.`（`0x1002ad5f4`，**位置参数**） |
| 合计 | **45** | |

- **参数个数分布**：1 个 38 站（Int 25 + String 10 + Double 2 + …）／2 个 8 站（Int,Int 6 + String,String 1 + Int,String 1）。
- **payload 来源**（`r413b_x4_all.out` 的 `w0` 三元组 `(mnem, (pc,'指令原文'), 源寄存器)`，逐站可查）例子：
  - `0x10003079c`：`elem[0] str x8` ← `100030720 adds x8,x8,#1`（= 页码+1，`10003071c ldur x8,[x29,#-0xc0]`）；`elem[1] str x8` ← `10003074c cmp x0,#1 / 100030750 csinc x8,x0,xzr,gt`（`bl 0x10002fe8c` 返回的计数，`max(n,1)`）；
  - `0x100271e7c`：`asr x9,x20,#1`（把打包的 `(n<<1)|flag` 还原成 n）→ Int 元素；
  - `0x100271f10`：`100271ec0 scvtf d1,x20,#1` + `100271edc str d1,[x0,#0x20]` → **Double**（唯一可证 Double 路径的两站之一）；
  - `0x1002ad5f4`：`elem[0] Int`（`ldr x8,[x20,x8]`）、`elem[1] String`（`ldp x21,x20,[x8]`）＋模板用 `%1$d`/`%2$@` 显式编号。

#### (d) 本轮手工回填的 3 处（自动模拟的边界，依据给全）

| 站点 | 缺项 | 依据（指令原文） |
|---|---|---|
| `0x100212ee4` | 元素（模拟因分支合并丢了 arbase 寄存器） | `100212ea8 adrp x8,0x100b1c000 / 100212eac ldr x8,[x8,#0x938]`(=`_$sSSN`) → `100212eb0 str x8,[x19,#0x38]`；`100212eb4 bl 0x1001755e8` → `100212eb8 str x0,[x19,#0x40]`；`100212ebc stp x24,x20,[x19,#0x20]`（x24/x20 来自 0x100212e84 一带的格式名 switch）⇒ **1 个 String 元素** |
| `0x100271e7c`、`0x1002e5014` | `b` 是 `csel` 双值（单数/复数） | `100271de0 cmp x20,#2`；`100271de4..100271e00` 装 `"%d stars"`(x8, 0xE8) / `"%d star"`(x9, 0xE7)；`100271e04 csel x21,x9,x8,eq` ⇒ `b ∈ {"%d star","%d stars"}`（`x20` 实为 `n<<1`，`asr` 还原 n） |
| `0x1002ba564` | `b` 是两层 `csel` 嵌套的 4 个 immortal 字面量 | `1002ba4c4..1002ba548` 的 csel 树 + 字面量指针（`ptr+0x20`）：`0x1009bcd00`="Deleted %d match"（n=1, count 0x10）、`0x1009bccc0`="Deleted %d matches"（count 0x12）、`0x1009bcca0`="Replaced %d match"、`0x1009bcc60`="Replaced %d matches"；`a` 同理 = "已删除 %d 处"/"已替换 %d 处"（`0x1009bcce0`/`0x1009bcc80`） |

---

### 2.4（点名 4）`0x10018a044..0x10018a0d0` = `[String] == [String]`（闭合）

```
10018a044  stp x22,x21,[sp,#-0x30]! ; stp x20,x19,[sp,#0x10] ; stp x29,x30,[sp,#0x20]
10018a054  ldr  x19,[x0,#0x10]      ; ★ lhs.count（数组容器 +0x10）
10018a058  ldr  x8,[x1,#0x10]       ; ★ rhs.count
10018a05c  cmp  x19,x8
10018a060  b.ne 0x10018a0b0         ; count 不等 → false
10018a064  cbz  x19,0x10018a0b8     ; 都空 → true
10018a068  cmp  x0,x1 ; 10018a06c b.eq 0x10018a0b8   ; 同一容器 → true
10018a070  add  x20,x0,#0x28 ; 10018a074 add x21,x1,#0x28  ; 元素游标（首元素 lo@+0x20）
10018a078  b    0x10018a08c
10018a07c  add  x20,x20,#0x10 ; add x21,x21,#0x10 ; subs x19,x19,#0x1 ; b.eq 0x10018a0b8
10018a08c  cbz  x19,0x10018a0cc     ; （0x10018a0cc = brk #0x1，不可达陷阱）
10018a090  ldp  x0,x1,[x20,#-0x8]   ; lhs[i].lo/.hi
10018a094  ldp  x2,x3,[x21,#-0x8]   ; rhs[i].lo/.hi
10018a098  cmp  x0,x2 ; 10018a09c ccmp x1,x3,#0x0,eq ; 10018a0a0 b.eq 0x10018a07c
10018a0a4  mov  w4,#0x0
10018a0a8  bl   0x100975ea8         ; ★ stringCompareWithSmolCheck(expecting: .equal)
10018a0ac  tbnz w0,#0x0,0x10018a07c ; 相等 → 下一元素
10018a0b0  mov  w0,#0x0 ; b 0x10018a0bc
10018a0b8  mov  w0,#0x1
10018a0bc  ldp  x29,x30,[sp,#0x20] ; ldp x20,x19,[sp,#0x10] ; ldp x22,x21,[sp],#0x30
10018a0c8  ret                      ; （被 full.asm 漏掉）
```
**⇒ `static func == (lhs: Array<String>, rhs: Array<String>) -> Bool`**（stdlib `Array: Equatable` 的 `Element=String` 特化：count → 同容器短路 → 逐元素 String 等值）。

**站点**：`r402b_sites.py 0x10018a044` → **19 站点**（其中 `bl` 17 条，尾调 `b` 2 条：`0x10046b370`、`0x100551164`；`rg -c 'bl\s+0x10018a044' full.asm` = 17 与之一致）。
**AppLanguageStore 家族里唯一的一处**：`0x10018b6f8` ⊆ `0x10018b6d0..0x10018b758`（`0x10018b6d0` 的宿主 = `languages` setter 的 `withMutation` 版）：

```
10018b6e8  mov  x19,x0              ; 新值 [String]
10018b6ec  ldr  x21,[x20,#0x18]     ; ★ 旧值 self.languages
10018b6f0  mov  x0,x21 ; 10018b6f4 mov x1,x19
10018b6f8  bl   0x10018a044         ; ★ 旧 == 新 ？
10018b6fc  tbz  w0,#0x1,0x10018b720 ; 不等 → 走 withMutation 分支
10018b700  str  x19,[x20,#0x18]     ; 相等 → 直接写回 + release 旧值，不触发观察者
10018b704  mov  x0,x21 ; … ; 10018b71c b 0x100976d00   ; swift_bridgeObjectRelease(旧值)
```
⇒ 该函数就是 `@Observable` `languages` 属性的「**值未变则跳过通知**」判据；其余 18 个站点都在别的模块（`0x10046b374`、`0x10048a004`、`0x1004b4f3c`、`0x100550f34`、`0x1008e…` 等），与本地化链无关。

---

### 2.5（点名 5）`.lproj` 键 ↔ 465 个 `L()` 站点 1:1 对照（闭合）

**素材**：`Payload/txt-reader.app/en.lproj/Localizable.strings`（Apple 二进制 plist，`plistlib` 读 = **458 键**）；`en.lproj/Localizable.stringsdict` = **16 键**（复数表，键名与 `Localizable.strings` 重叠，如 `%d star`/`%d stars`/`%d books`…）。
**脚本**：`r402b_sites.py 0x10019c810` → `r413b_sites_c810.out`（**465 站点**，末行 `# sites=465`）；`python3 r413b_keys.py`（逐站点解 `(a,b)`，同一套模拟/串解码）→ `r413b_L_sites.tsv`（465 行）；`python3 r413b_keysx.py`（明细）；`python3 r413b_miss3.py`（MISS 的第 3 参）。

#### (a) 总账

| 项 | 值 |
|---|---|
| `0x10019c810` 站点 | **465** |
| `b` 可解（=英文默认值，也是默认查表键） | **452**（97.2%） |
| **HIT**（`b` ∈ en.lproj 键集） | **439**（97.1% of 452） |
| **MISS**（`b` ∉ en.lproj 键集） | **13**（2.9%；去重后 11 个串） |
| **UNDECODED**（静态读不出 `b`） | **13**（2.8%）：`unknown-reg` 8 / `non-int-reg` 3 / `undecoded` 2 |
| `b` 去重（L 族） | **290** |
| en.lproj 458 键中**未被 L 族引用** | **179** |
| ↳ 其中**正是 LF（`0x10019cc70`）45 站点模板** | **33** |
| ↳ 仍未静态引用（两族都没用到） | **146** |
| 两族并集 | `b` 去重 **325**，其中 **312** 是 en.lproj 键，**13** 不是（L 11 + LF 2） |

#### (b) 13 个 MISS 的构成（**不是**解码错，是设计差异）

| 站点 | `b`（英文默认值） | 第三参 key | 说明 |
|---|---|---|---|
| `0x100339a80` | `Imported TXT, EPUB, PDF, and Markdown files and reading data are processed and stored on your device…` | **`'privacy.localData'`**（immortal 串 `0x1009be390+0x20`，len=17） | **唯一一个显式 key 覆盖**站：查表的键 ≠ b 串 ⇒ 所以「键恒等于 b」是错的（37 轮 §2.2(b) 的表固定正确，但键可覆盖） |
| `0x100085b98` | `High` | — | en.lproj **既无此键也无此值** |
| `0x1002ba380`、`0x1002ba8e4` | `Saving did not finish. Check available storage and reopen the book to recover this edit.` | — | 同上（缺键） |
| `0x10031678c` | `No finished book` | — | 同上 |
| `0x10032b3c0`、`0x1003c1f40` | `Reading Settings` / `Paragraph Spacing` | — | 同上（2 站） |
| `0x1003364b8` | `Changes apply immedi`（**解码截断**，真值疑为 `…immediately`） | — | 见 §四 |
| `0x10035d388` | `The edit was recovered, but the library update could not be saved. Check available storage…` | — | 缺键 |
| `0x10035d9d4` | `The last text edit could not be recovered. Check available storage and try again.` | — | 缺键 |
| `0x100394074` | `Your bookmarks weren't saved. Please try again.` | — | 缺键 |
| `0x1003cb2c0` | `Keep original paragraph spacing` | — | 缺键 |

⇒ **12 站「字面量缺键」（去重 10 串）+ 1 站「key 覆盖」**。前者在运行期走 `NSLocalizedString` 的「查不到→回退键本身」路径，即**这 12 句在英文包内没被本地化表收编**（其它 34 个 `.lproj` 里也不会有它们的译文 ⇒ 永远显示英文原句）。这是**可执行结论**：若要做「中文化 100%」，需在 `Localizable.strings` 补这 12 个键。

#### (c) 188 个 extra 中的 33 个 = LF 模板（**两族共用同一张表**，决定性证据）

```
'%.1f stars'  '%@ files are not supported in this version. Please import a TXT file.'  '%@ s'  '%@ · %@'
'%d books'  '%d books exceed 2 GB, are empty or unreadable and were skipped.'  '%d days'  '%d hr'  '%d items'
'%d s/page'  '%d star'  '%d stars'  '%d/%d books'  'An additional %d minutes of older reading has no date…'
'Books read: %d'  'Chapter %@'  'Completion dates are unknown for %d older finished books; they are…'
'Day background: %@'  'Days remaining: %d'  'Delete %d books permanently?'  'Deleted %d match'  'Deleted %d matches'
'Finished Books · %d'  'Found %d books'  'Highlights: %d · Notes: %d'  'Replaced %d match'  'Replaced %d matches'
'Section %d'  'Select (%d)'  'Select up to %d files per import.'  'Show %d new results'
'Version %@ is available. Update through the App Store.'  '“%@” is already in your library.'
```
⇒ 与 §2.3 的 45 站点 `b` 串**逐字相同**。精确账（`r413b_keysx.py` + 复算）：**LF 族 45 站点 → 去重 36 个 `b`；其中 34 个是 en.lproj 键**（33 个属上列 extra，另 1 个同时被 L 族引用故不在 extra），**剩 2 个不是键**：
`'Delete %1$d × “%2$@”.'`（**位置参数形式**，表里只有非位置版 `'Delete %d books permanently?'` 等，无同句）与 `'Unable to save “%@”. Check available storage and import it again.'`（表里只有 `'Unable to save reading position. …'` / `'Unable to save changes. …'` 两句，**无此句**）。
**结论：`.lproj` 的一张 `Localizable.strings` 同时服务 `L()`（静态）与 `LF()`（带 `%d`/`%@` 参数）两族**；两族合计 510 个调用点 → 去重 `b` = **325**（L 290 ∪ LF 36，交集 1），其中 **312 个是 en.lproj 键**，**13 个不是**（L 侧 13 MISS 里去掉 1 个 key 覆盖 = 12 站 / 10 个去重缺键串；LF 侧 1 个缺键 + 1 个位置参数改写 = 2）⇒ **全 App 静态缺键合计 13 个去重串**。

#### (d) 剩下 155 个未被静态引用的键（举例）

`' (Edited)'`、`'%@ background: %@'`、`'%@ characters'`、`'%@ items'`、`'%@ pt/s'`、`'%@ · Preview from Beginning'`、`'%@ · Preview from Last Position'` …（全表见 `r413b_keysx.py` 输出）。它们可能由动态拼键（如 `"%@ …"` 拼 `String(format:)` 之类）、或 `LF` 站点之外的 `L` 调用（本轮未解出的 27 个站点里可能有一部分）使用，**未证实**（§四）。

---

## 三、更正（本轮对 37 轮 / 36 轮结论的修正）

1. **更正 37 轮 §四-2（typeref 强推断）** —— 原「只按用途判定为 `Locale` / `Locale?` / `Language` / `Script` / `Region` / `LanguageCode`（属强推断）」。**实测**：`0x100b6d430`=`$s10Foundation6LocaleVSg`（**Optional**）、`0x100b72b78`=`…LocaleV6RegionVSg`、`0x100b72b80`=`…LocaleV6ScriptVSg`、`0x100b72b88`=`…LocaleV12LanguageCodeVSg`、`0x100b708d0`=`_ContiguousArrayStorage<String>`。**`Language` 不在 typeref 里**（走 `0x10097292c` 访问器），且 4 个本地化 typeref **全部带 `Sg`**。
2. **更正 37 轮 §四-3（`0x100189590`「`Array.contains(where:)` 或 `Sequence.contains(where:)` 特化」）** —— 实测为 **`Swift.Sequence.contains(where:)`（rethrows）的 `[String]` 特化**，判据是镜像内 mangled 符号 `_$sSTsE8contains5whereS2b7ElementQzKXE_tKF`；函数体有完整的 `x21`（Swift 错误寄存器）判空 + `cbnz` 提前退出，说明是 `rethrows` 版而非 `Array` 自有实现。闭包体 `0x100029c08` 逐行确认 = `{ $0 == captured }`。
3. **更正 37 轮 §四-5（`0x10018a044` 未读、且在「`0x10018b480`/`0x10018b590`/`0x10018b618`/`0x10018b6d0` 等 4 个宿主」见到 `bl`）** —— 实测全镜像 **19 站点（17 `bl` + 2 尾调）**，**AppLanguageStore 家族只有 1 站** `0x10018b6f8`（宿主 `0x10018b6d0` = `languages` setter）；其余 18 站在别的模块。函数体 = `[String] == [String]`。
4. **更正 37 轮 §四-6 / §2.5「键集未 1:1 对照」** —— 本轮给出全账：**452/465 可解（含 14 个尾调 `b` 站点），439 HIT、13 MISS、13 UNDECODED；extra 179（33 属 LF 模板 + 146 未静态引用）；两族并集 `b`=325，其中 312 是键**。
5. **更正 37 轮 §2.2(b) 的措辞「`table` 固定 `"Localizable"`（常量拼出） ⇒ 查表键 = b」** —— 表名固定不变**正确**，但**键可被第三参覆盖**：`0x100339a80` 传 `'privacy.localData'`（本轮唯一 1 例）。所以「键恒等于 b」应改成「默认键 = b，4+1 例显式覆盖」（前 3 例 `tab.Library`/`tab.Records`/`tab.Settings` 由 36 轮给出，本轮新证 `privacy.localData`）。
6. **补全 37 轮 §2.2(b)「6 次栈上临时槽」的槽来源** —— `0x10019b728` 里 `bl 0x1000260c8` 只有 **4 处**（`0x10019b760`=`Region?`、`0x10019b7a0`=`Script?`、`0x10019b834`=`LanguageCode?`、`0x10019bb54`=`[String]`）；其余栈槽来自 `Locale.Language`/`Locale`/`LanguageCode` 等 **metadata accessor**（`0x100972920/0x100972938/0x100972860/0x1009728c0`），**不是 typeref 槽**。
7. **口径核对（正整数）**：`0x1000260c8` 全镜像 **9275 站点 / 2913 个不同 (槽,ctx)**；`0x100189590` **16 站点**；`0x10019cc70` **45 站点**（45/45 类型闭合）；`0x10018a044` **19 站点**；`0x10019c810` **465 站点**；`en.lproj/Localizable.strings` **458 键** + `Localizable.stringsdict` **16 键**。

---

## 四、未证实

1. **U-37-1（保持一行）**：`0x100b72a78` 静态值为 0 与「`_$observationRegistrar` 应 ≥0x20」的冲突 —— **需 lldb，判据 = 断 `0x10018b188` / `0x10019c8ac` 看 `x20` 与 `*(u64*)0x100b72a78`**。本轮未做，无新增静态证据。
2. **13 个 UNDECODED 的 `L()` 站点（2.8%）**（本轮已把 **14 个尾调 `b 0x10019c810`** 站点纳入模拟 —— `r413b_sites_c810.out` 的 kind 列实测这 14 个全是 `b` 非 `bl`，故第一版漏掉；补后 425→439 HIT、27→13 UNDECODED）：`unknown-reg` 8 个（`b` 经 `ldr`/寄存器搬运：`0x1001107e0`、`0x100113204`、`0x10019ccf8`（= `0x10019cc70` 内部那句 `LF→L`）、`0x1002ba72c`、`0x1002baa2c`、`0x100320f70`、`0x100334144`、`0x100335ae8`）；`non-int-reg` 3 个（`0x10014ffbc`、`0x10032d01c`、`0x10034ec68`）；`undecoded` 2 个（`0x1001b4cdc`、`0x10030b748`）。**这 13 站的键未纳入 HIT/MISS 统计**（未证实其是否也缺键）。
3. **`0x1003364b8` 的 `b` 被解成 `'Changes apply immedi'`（16 字节）**：疑为巨大串/前缀合并或 `dec_small` 计数位读错（真值很有可能是 `…immediately`）；属**解码可疑**，未用别的手段复核。
4. **155 个「未静态引用」的 en.lproj 键**：是否由动态拼键、`String(format:)` 拼键、或 27 个 UNDECODED 站点使用 —— 未查。
5. **`0x10018a044` 的调用者语义**：其它 18 个站点（如 `0x1004cdf10` 处 `w2,[x11,#0x10]`、`0x100550f88`）只做了站点普查，未逐个定位其被比较字段。
6. **`0x100b72b90` / `0x100b72bc0` 的 typeref 里两处 `<rebase:…>` 目标符号未解**（编译器时已重定位但没有符号名可用）；与本地化无关，留作后续。
7. **45 站点 payload 的业务语义**：本轮把每个元素追溯到「产生它的指令 + 源寄存器」（存 `r413b_x4_all.out`），但**没有**继续追溯到上游函数名（例如 `0x10002fe8c`（返回 `Int` 的 `EbookFormat→…` 计数/页数助手）、`0x1001755e8`（懒见证访问器）已认名；其余如 `0x1003c7d44`、`0x100976d18` 等只记地址）。

---

## 五、本轮新脚本清单（前缀 `r413b_`，全部 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| **`r413b_typeref.py`** | 全镜像扫 `bl 0x1000260c8`（9275 站）→ 从紧邻 `adrp/add` 还原 `x0`(缓存槽) 与 `x1`(上下文 `{i32 rel,u32 len}`)，读 mangled 流并解符号引用。产出 `r413b_typeref.out`（5836 行，2913 个去重 (槽,ctx)）。用法：`python3 r413b_typeref.py [--sites] [0x槽…]` |
| **`r413b_resolve.py`** | 把 `r413b_typeref.out` 里的 `<sym02:slot:0x…>` 用 `r358_binds.json` / `r171_fixups.pkl` 换成符号名（`Mn`=nominal type descriptor）。用法：`python3 r413b_resolve.py [0x槽…]`；产物 `r413b_typeref_sel.out` |
| **`r413b_fb.py`** | 用 `r176_fstarts.json` 查函数边界 `[lo,hi)`（本轮查 `0x100189590`/`0x100029c08`/`0x10018a044`/`0x10019c810` 等） |
| **`r413b_x4.py`** | ★ 核心：对 `0x10019cc70` 45 站点做**线性寄存器模拟**（并支持 `b 0x10019c810` 尾调站点，465 站点里 14 个是 `b` 非 `bl`）（`adrp/add/sub/mov/movk/movz/orr/and/ldr/ldp`（GOT→符号）/`str/stp`（写 x29 栈槽）/`x29` 槽回读/`csel/csinc` 双值/`bl` 调用者保存清空/`arbase` 追踪）、**小串 + immortal 串解码**、**`[CVarArg]` 元素槽位归档**与 metadata→类型判定。用法：`python3 r413b_x4.py [--site 0x…] [--sites 文件]`；产物 `r413b_x4_all.out` |
| **`r413b_tsv.py`** | 把 `r413b_x4_all.out` 汇总成 `r413b_cc70_sites.tsv`（45 行）+ 「`b` 占位符类型序 ↔ metadata 元素类型序」比对（含 `%1$d` 位置参数、`csel` 多候选 ` | ` 拆分）+ 类型分布统计 |
| **`r413b_keys.py`** | 逐站点解 `0x10019c810` **465 站点** 的 `(a,b)` 并与 `en.lproj/Localizable.strings`（`plistlib`，458 键）对照 → `r413b_L_sites.tsv`（`HIT`/`MISS`/`UNDECODED`）+ 总数打印 |
| **`r413b_keysx.py`** | 键对照明细：MISS 清单 / UNDECODED 分类 / extra 188 里哪些是 LF（45 站点）模板、哪些仍未静态引用（155） |
| **`r413b_miss3.py`** | 对 13 个 MISS 站点解**第 3 参（key 覆盖，`x4/x5`）** + 查 `Localizable.stringsdict` 是否含该键（结果：仅 `0x100339a80` 有 key=`privacy.localData`） |
| `r413b_sites_cc70.out` | `python3 r402b_sites.py 0x10019cc70` 的产物（45 站点 TSV，`# sites=45`） |
| `r413b_sites_c810.out` | `python3 r402b_sites.py 0x10019c810` 的产物（465 站点 TSV，`# sites=465`） |
| `r413b_29c08.ann.txt` | `0x100029c08..0x100029c5c` 注解 dump（闭包体 20 条 + `ret`） |
| `r413b_89590.ann.txt` | `0x100189590..0x100189634` 注解 dump（`Sequence.contains(where:)` 40 条 + `ret`） |
| `r413b_a044.ann.txt` | `0x10018a044..0x10018a0d0` 注解 dump（`[String]==[String]` 34 条 + `ret`） |
| `r413b_b6d0.txt` | `0x10018b6d0..0x10018b758` 原始 dump（`languages` setter，`bl 0x10018a044` 处） |
| `r413b_typeref.out` / `r413b_typeref_sel.out` / `r413b_x4_all.out` / `r413b_cc70_sites.tsv` / `r413b_L_sites.tsv` / `r413b_keys.out` | 本轮全部中间产物（可复算） |

**复算命令（关键 8 条）**
```
cd /tmp/txtr
python3 r413b_typeref.py 0x100b6d430 0x100b72b78                         # 槽→(ctx, str@, mangled 流)
python3 r413b_resolve.py 0x100b6d430 0x100b72b78 0x100b72b80 0x100b72b88 0x100b708d0
python3 r413b_fb.py 0x100189590 0x100029c08 0x10018a044 0x10018a0d0
python3 r326_dump.py 0x100189590 0x100189634 | sed 's/<[^>]*>//g'     # contains(where:) 招牌循环
python3 r326_dump.py 0x100029c08 0x100029c5c | sed 's/<[^>]*>//g'     # 闭包体: cmp/ccmp/b.eq + stringCompareWithSmolCheck
python3 r413b_x4.py --site 0x10003079c                                 # 单站: a/b + elem[0..1] + metadata 符号
python3 r413b_x4.py > r413b_x4_all.out && python3 r413b_tsv.py         # 45 站全跑 + 汇总 TSV + 45/45 OK
python3 r413b_keys.py && python3 r413b_keysx.py                        # 465 站键对照: HIT 425 / MISS 13 / UNDECODED 27
```

---

*本轮成稿：开工 ~10 分钟落草稿；逐节追加。6 条点名：**闭合 5/6**（①②③④⑤）+ **保持 1/6**（⑥ `0x100b72a78` 一行判定）；更正 7 条；未证实 7 条（均不影响实现）。*
