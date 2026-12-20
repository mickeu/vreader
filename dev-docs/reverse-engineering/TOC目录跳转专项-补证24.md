# TOC 目录跳转专项 · 补证24（第 402 轮 A）

> 承接 `TOC目录跳转专项-补证23.md` §五 未证实 3 条：**U-23-A**（书签跳转是否复用 TOC goto）、**U-23-C**（`0x100077fe4` 原型）、**U-23-B**（`Environment<…>.Content` size）。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344）；函数边界**只用** `/tmp/txtr/r176_fstarts.json`（30460 条）。
> 本轮只做上述 3 条，不涉 EPUB 分页 / TXT 分页 / 卷曲 / 设置 / 进度写入 / 返回书架 / 签名 / 安装 / 设备操作。

## 一、结论汇总表

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-23-A** 书签跳转（`onBookmark` / `0x10008e658`）是否与 TOC 目录跳转共用同一 goto 实现 | **判定：不可静态判（现有证据倾向「各自独立」）**。已闭合三段：①**`0x10008e658` 不是跳转函数**，它是 `EPUBMarksLibraryView` 域的 SwiftUI 闭包/子视图构造体（`0x10008e708 bl 0x1000ab698` = `EPUBMarksLibraryView.Ma`），体内**没有任何导航调用**；②它的「open 分支」= 两枚 partial-apply thunk 中的 `0x1000c0f60 → 0x10008edf0`，该闭包只做 `DismissAction.callAsFunction()`（`0x10008ee68`）+ 读动态字段槽 #4 = `onBookmark` 并 `blr` 调用（`0x10008ee7c/0x10008ee84/0x10008ee8c`）——**跳转实现被推迟到宿主（`EbookReaderView`）注入的 `onBookmark` 闭包**；③`EbookLocation` 的字段读点扫描（`ldr x?,[x?,#0x10]` + `ldr d?,[x?,#0x18]`）= **31 对 / 30 函数**，与 `0x10008e658` 域**零交集**，且 30 个函数经画像多为合成 Codable（`UUID.Ma`/`Date.Ma`/`URL.Ma` + `memcpy` + `0x1000260c8`）。若按「同一 goto = 同一函数被两侧都调用」的口径，本镜像内**没有任何函数同时是 TOC 侧与书签侧的公共被调者**（详见 §2.2d） | **未证实（有负证据）** |
| 2 | **U-23-C** `0x100077fe4` 的确切原型 | **函数体 0x58 B 逐指令已读尽**。原型 = `MetadataResponse f(MetadataRequest /*w0*/, void **cache /*x1*/, Metadata *(*argMa)(MetadataRequest) /*x2*/, MetadataResponse (*outerMa)(MetadataRequest, Metadata*) /*x3*/)`；返回 `x0=Metadata*`、`x1=MetadataState`。**不是** `(ctx, u32 key, cache*, Ma_Arg, Ma_Outer)`：没有 ctx、没有 u32 key，`x0` 是 **MetadataRequest**（53/53 调用点都是 `mov w0, #0x13f`）。体内**无 `swift_once` / 无锁**：仅 1 次 `ldr` 读缓存槽 + `stlr`（release）写缓存槽，状态非 Complete（`x1 != 0`）时**不写缓存** | **闭合** |
| 3 | **U-23-B** `Environment<DismissAction>.Content` / `Environment<ScenePhase>.Content` 的 size/stride | 静态不可得（补证22/23 已钉死：VWT 与 `…Mn` 描述符全是 import 符号）。**lldb 域，不深挖**（断 `0x1000aa8c4` / `0x1000aa900` 读 `$x8` 的 `{size,stride,flags,xi}`） | **未证实（lldb 域）** |

## 二、逐条证据

### 2.1 U-23-C：`0x100077fe4` 原型（闭合）

#### (a) 定界与全段反汇编

`r176_fstarts.json`：`0x100077fe4` 是独立函数，区间 **`0x100077fe4..0x10007803c`（size 0x58）**；邻居：`0x100077e38`(0x198) / `0x100077fd0`(0x14) / `0x100077fe4`(0x58) / `0x10007803c`(0x20)。全段（`r326_dump.py 0x100077fe0 0x100078040` → `/tmp/txtr/r402a_d_77fe4.txt`）：

```
100077fe4:  stp  x22, x21, [sp, #-0x30]!
100077fe8:  stp  x20, x19, [sp, #0x10]
100077fec:  stp  x29, x30, [sp, #0x20]
100077ff0:  add  x29, sp, #0x20
100077ff4:  mov  x20, x0              ; x20 = x0（MetadataRequest，全程不解释，原样转发给 x3）
100077ff8:  ldr  x0, [x1]             ; x0 = *cache        ← 唯一一次缓存槽读（普通 ldr，非 ldaxr）
100077ffc:  cbz  x0, 0x100078008      ; 槽为空 → 慢路
100078000:  mov  x1, #0x0             ; 命中：state = 0（MetadataState.Complete）
100078004:  b    0x10007802c          ; 返回 (x0=*cache, x1=0)
100078008:  mov  x19, x3              ; x19 = x3（外层 nominal 的 Ma）
10007800c:  mov  x21, x1              ; x21 = cache 槽指针
100078010:  mov  w0, #0xff            ; w0 = 0xff = MetadataRequest.Abstract（"任意状态、不阻塞"）
100078014:  blr  x2                   ; x0 = argMa(0xff) → 泛型实参的 metadata
100078018:  mov  x1, x0               ; x1 = 实参 metadata
10007801c:  mov  x0, x20              ; x0 = 调用方原始 request（0x13f）
100078020:  blr  x19                  ; outerMa(request, argMeta) → x0=metadata, x1=state
100078024:  cbnz x1, 0x10007802c      ; state != 0（非 Complete）→ 不写缓存，直接返回
100078028:  stlr x0, [x21]            ; *cache = metadata（release 存）
10007802c:  ldp  x29, x30, [sp, #0x20]
100078030:  ldp  x20, x19, [sp, #0x10]
100078034:  ldp  x22, x21, [sp], #0x30
100078038:  (ret — 原始字 0xd65f03c0，full.asm 漏 ret，见 r308_raw.py 口径)
```

要点（逐条对应指令）：

| 行 | 事实 | 解释 |
| --- | --- | --- |
| `0x100077ff4` | `mov x20, x0` | `x0` 在 53/53 调用点均为 `mov w0, #0x13f`（= `LayoutComplete(0x3f) | NonBlocking(0x100)`，任务书 393a 已定 `MetadataRequest` 位义）⇒ **`x0` 是 request，不是 ctx** |
| `0x100077ff8` | `ldr x0, [x1]` | `x1` = **8 字节缓存字指针**；19 个不同槽（见 (c)），全部落在 `__DATA,__data`（`r402a_77fe4.py` 逐站点打段名） |
| `0x100078010` | `mov w0, #0xff` | 调 `x2` 时**改写** request 为 `Abstract`（0xff），与调用方传的 0x13f 无关 ⇒ `x2` 是「任意状态即可」的类型元数据访问器（Ma） |
| `0x100078018/1c` | `mov x1,x0` / `mov x0,x20` | `x3` 的实参顺序 = `(request, argMeta)` ⇒ `x3` = **bound-generic 形式的 Ma**：`MetadataResponse *(MetadataRequest, Metadata *)` |
| `0x100078024` | `cbnz x1, …` | 用 `x1`（MetadataState）做缓存门槛：只有 `state == 0 (Complete)` 才 `stlr` 落槽 |
| `0x100078028` | `stlr x0, [x21]` | 释放语义存；**无 `swift_once`、无 `os_unfair_lock`、无 CAS/`ldaxr`**——与 stdlib `swift_getWitnessTable` 的「`ldr; cbz; …; stlr` 幂等竞态」同款（见 §2.1e 对照） |
| 全函数 | 只 1 次读槽 + 1 次写槽 | 无第二次读槽（无 double-check），无 tag 改写 |

#### (b) 定型后的原型（可直接实现）

```c
typedef struct { void *metadata; uint8_t state; } MetadataResponse; // x0 / x1

// 0x100077fe4  —  "cached bound-generic metadata accessor shim"
MetadataResponse r402a_cachedGenericMetadata(
        MetadataRequest request,          // w0：调用方固定 0x13f
        void **cache,                     // x1：__DATA,__data 的 8B 惰性槽（初始 0）
        void *(*argAccessor)(MetadataRequest),          // x2：泛型实参的 Ma，被以 0xff 调用
        MetadataResponse (*outerAccessor)(MetadataRequest, void *)); // x3：被泛型化 nominal 的 Ma

/* 伪代码（逐指令等价）
   if (*cache != NULL) return (MetadataResponse){ *cache, 0 /*Complete*/ };
   void *arg = argAccessor(0xff /*Abstract*/);
   MetadataResponse r = outerAccessor(request /*0x13f*/, arg);
   if (r.state == 0) *cache = r.metadata;     // stlr
   return r;                                   // (metadata, state) 原样返回
*/
```

**与点名假设的差异（更正）**：点名写的 `(ctx, u32 key, cache*, Ma_Arg, Ma_Outer) -> (metadata, tag)` 中 **`ctx` 与 `u32 key` 都不存在**——`x0` 是 `MetadataRequest`（`0x13f` 常量，非指针），返回值第二字 `x1` 是 **MetadataState**（调用方判据 `cmp x1, #0x3f`，见 (d)），不是业务 tag。

#### (c) 全部调用点（53 个 `bl` 站点 / 36 函数 / 19 个缓存槽）

`r402a_77fe4.py 0x100077fe4 26`（流式一遍 `full.asm`，按原函数回溯 x0/x1/x2/x3 的生产者）结果：

```
sites=53   functions=36   distinct cache slots=19
x0 : 53/53 = imm 0x13f
x1 : 53/53 = adrp+add → __DATA,__data 槽（无 GOT、无寄存器透传）
x3 : GOT[0x100b1ce38]=_$sSqMa                          21
     GOT[0x100b1aa98]=_$s7SwiftUI11EnvironmentV7ContentOMa  19
     GOT[0x100b1c060]=_$s7SwiftUI5StateVMa                8
     GOT[0x100b1c1c8]=_$s7SwiftUI7BindingVMa              3
     GOT[0x100b1c298]=_$s7SwiftUI8BindableVMa             2
x2 : 35 站是 GOT 直取的 `…VMa`：DismissActionVMa 13 / UUIDVMa 11 / ScenePhaseOMa 4 /
     DateVMa 3 / URLVMa 2 / ColorSchemeOMa 1 / OpenURLActionVMa 1
     18 站是 __TEXT 里的 12B Ma thunk（`adrp cache; adrp desc; b 0x10002aad8`）：
     0x10010ee48 5 / 0x100087934 2 / 0x100258a34 2 / 0x1001bf3b0 2 / 0x1001da4e4 2 /
     0x10018baf4 2 / 0x10024bdb8 1 / 0x100321550 1 / 0x10024ac00 1
```

**(缓存槽, 实参 Ma, 外层 Ma) 三元组去重（19 条，可归 2 类）**

| 次数 | cache 槽 | x2（实参 Ma） | x3（外层 Ma） | 结论类型 |
| --- | --- | --- | --- | --- |
| 13 | `0x100b70f90` | `_$s7SwiftUI13DismissActionVMa` | `EnvironmentV7ContentOMa` | `Environment<DismissAction>.Content` |
| 6 | `0x100b6e7e0` | `_$s10Foundation4UUIDVMa` | `StateVMa` | `State<UUID>` |
| 5 | `0x100b6dc48` | `_$s10Foundation4UUIDVMa` | `SqMa` | `Optional<UUID>` |
| 5 | `0x100b6dc50` | thunk `0x10010ee48`（desc `0x1009d84f0`） | `SqMa` | `Optional<τ1>` |
| 4 | `0x100b6e7d0` | `_$s7SwiftUI10ScenePhaseOMa` | `EnvironmentV7ContentOMa` | `Environment<ScenePhase>.Content` |
| 2 | `0x100b70cb0` | `_$s10Foundation3URLVMa` | `SqMa` | `Optional<URL>` |
| 2 | `0x100b706e0` | thunk `0x100087934`（desc `0x1009d7b88`） | `SqMa` | `Optional<τ2>` |
| 2 | `0x100b76520` | thunk `0x100258a34`（desc `0x1009d9e58`） | `SqMa` | `Optional<τ3>` |
| 2 | `0x100b77570` | thunk `0x1001bf3b0`（desc `0x1009d8f2c`） | `BindingVMa` | `Binding<τ4>` |
| 2 | `0x100b77ce8` | thunk `0x1001da4e4` | `SqMa` | `Optional<τ5>` |
| 2 | `0x100b7b2e8` | thunk `0x10018baf4` | `BindableVMa` | `Bindable<τ6>` |
| 1 | `0x100b70950` | `_$s10Foundation4DateVMa` | `SqMa` | `Optional<Date>` |
| 1 | `0x100b774d0` | thunk `0x10024bdb8` | `SqMa` | `Optional<τ7>` |
| 1 | `0x100b761c8` | `_$s7SwiftUI11ColorSchemeOMa` | `EnvironmentV7ContentOMa` | `Environment<ColorScheme>.Content` |
| 1 | `0x100b7a200` | `_$s10Foundation4DateVMa` | `StateVMa` | `State<Date>` |
| 1 | `0x100b7a798` | `_$s10Foundation4DateVMa` | `BindingVMa` | `Binding<Date>` |
| 1 | `0x100b7af80` | thunk `0x100321550` | `SqMa` | `Optional<τ8>` |
| 1 | `0x100b7b2e0` | `_$s7SwiftUI13OpenURLActionVMa` | `EnvironmentV7ContentOMa` | `Environment<OpenURLAction>.Content` |
| 1 | `0x100b7cb48` | thunk `0x10024ac00` | `StateVMa` | `State<τ9>` |

**实参形态归 2 类**（唯一差别在 x2 的取法）：

- **类 1（35/53 站）**：`adrp x2, GOT页; ldr x2,[x2,#off]` 直取「实参 Ma 的 stub 桩」（`…VMa` 在 SwiftUI/Foundation dylib 内）。
- **类 2（18/53 站）**：`adrp x2, __TEXT页; add x2, x2, #off` 直接取本镜像内的 **12 B Ma thunk**，thunk 体 = `adrp x1,〈cache 槽〉; add x1, x1, #off; adrp x2,〈desc〉; add x2, x2, #off; b 0x10002aad8`（例：`0x10010ee48` = `adrp x1,0x100b70000; add x1,x1,#0xda0; adrp x2,0x1009d8000; add x2,x2,#0x4f0; b 0x10002aad8`；`0x10002aad8` = `mov x8,x0; ldr x0,[x1]; cbz …; bl 0x100976eec`=`swift_getSingletonMetadata` 慢路，与补证23 §3.1b 的 `EbookBookmark.Ma` `0x10002aac4` 完全同构）。

`x3` 全部 5 个都是 GOT 直取的 `…VMa`（外层 nominal 都是泛型名义类型：`Optional`/`Environment.Content`/`State`/`Binding`/`Bindable`），无 thunk 形态。

#### (d) 调用侧对返回值的消费（证明 `x1` = MetadataState）

每个站点后固定 4 条（`r402a_win.py` 窗口所见，例 `0x1000aa8b4`）：

```
1000aa8b0:  bl   0x100077fe4
1000aa8b4:  cmp  x1, #0x3f           ; state ≤ LayoutComplete(0x3f) ?
1000aa8b8:  b.hi 0x1000aaae8         ; Abstract(0xff) 等 → 慢路
1000aa8bc:  ldur x8, [x0, #-0x8]     ; VWT = md[-8]
1000aa8c0:  add  x8, x8, #0x40       ; VWT+0x40 = TypeLayout 记录地址
```

⇒ 调用方把 `x0` 当 **metadata**、`x1` 当 **MetadataState**（`0x3f` = LayoutComplete；`0xff` = Abstract ⇒ 慢路）。与 `MetadataResponse`（`{Metadata*, MetadataState}`，x0/x1）一致，与「tag」无关。

#### (e) 与 `0x100026200`（witness table 版）对照

`0x100026200..0x100026240`（size 0x40，`r402a_d_26200.txt`）：

```
100026200:  stp x20, x19, [sp, #-0x20]!
100026204:  stp x29, x30, [sp, #0x10]
100026208:  add x29, sp, #0x10
10002620c:  mov x19, x0              ; x19 = cache 槽
100026210:  ldr x0, [x0]             ; *cache
100026214:  cbnz x0, 0x100026234     ; 命中 → 返回 x0
100026218:  mov x20, x2              ; x20 = x2（一致性描述符）
10002621c:  mov w0, #0xff            ; Abstract
100026220:  blr x1                   ; x1(0xff) → 类型 metadata
100026224:  mov x1, x0
100026228:  mov x0, x20              ; x0 = 一致性描述符
10002622c:  bl  0x100976f64          ; _swift_getWitnessTable(conformance, type)
100026230:  stlr x0, [x19]           ; 落缓存
100026234:  ldp x29, x30, [sp, #0x10]
100026238:  ldp x20, x19, [sp], #0x20
10002623c:  (ret)
```

原型：`WitnessTable *cachedWT(WitnessTable **cache /*x0*/, Metadata *(*typeAccessor)(MetadataRequest) /*x1*/, ConformanceDescriptor *conf /*x2*/)`。

| 维度 | `0x100077fe4`（本轮定型） | `0x100026200`（任务书 393a 的「witness table 版」） |
| --- | --- | --- |
| 参数数 | 4（x0 request、x1 cache*、x2 argMa、x3 outerMa） | 3（x0 cache*、x1 typeAccessor、x2 conformance） |
| x0 语义 | MetadataRequest 值（0x13f） | cache 槽指针 |
| 依赖元数据来源 | 两次 `blr`（实参 Ma 0xff → 外层 Ma(request, arg)） | 一次 `blr` + `bl _swift_getWitnessTable`（0x100976f64） |
| 返回 | (x0 metadata, x1 **MetadataState**) | 单值 x0 witness table |
| 缓存条件 | 仅 `state == 0`（Complete）才 `stlr` | 无条件 `stlr` |
| 读槽/写槽 | 1 读（`ldr`）/ 1 写（`stlr`） | 1 读（`ldr`）/ 1 写（`stlr`） |
| 调用点 | **53** 站 / 36 函数 / 19 槽 | **1484** 站（`rg -c 'bl\s+0x100026200' full.asm` = 1484；`r402a_26200_cls.txt` 抽样：x0 恒 `__DATA,__data` 槽、x1 恒 Ma/thunk、x2 恒一致性描述符如 `_$sScEs5ErrorsMc`、`_CocoaErrorV…Mc`） |
| 同步原语 | 无锁、无 `swift_once`（同款幂等竞态） | 同 |

**唯一性**：`r402a_shape.py` 以 6 指令形态（`mov w0,#0xff` / `blr xR` / `mov x1,x0` / `mov x0,xR` / `blr xR` / `cbnz x1,…`）扫全 `full.asm`，**命中 1 处**（`0x100078010`，即本函数）⇒ `0x100077fe4` 是本镜像里「bound-generic 缓存式元数据 helper」的**唯一共享实现**（不是每类型各一份）。

### 2.2 U-23-A：书签跳转 vs TOC 跳转

#### (a) `0x10008e658` 的真实身份：`EPUBMarksLibraryView` 域的闭包构造体（不是跳转函数）

区间 `0x10008e658..0x10008edf0`（size 0x798，498 行）。

| 证据 | 指令 | 解释 |
| --- | --- | --- |
| 取视图元数据 | `0x10008e708 bl 0x1000ab698` | `0x1000ab698` = **`EPUBMarksLibraryView.Ma`**（`r371_who.py 0x1009d7de8` 原文：`数据槽(rebase→本地址): 1 0x100b6fa58` / `code 0x1000ab6a0 add 直接 fn 0x1000ab698` ⇒ desc `0x1009d7de8` 的引用点落在 `0x1000ab6a0` 的 adrp+add，归到函数 `0x1000ab698`） |
| 取书签元数据 | `0x10008e694 bl 0x10002aac4` | `EbookBookmark.Ma`（补证23 §3.1b） |
| 取 Color/Date/UUID 元数据 | `0x10008e770 bl 0x100973fd0`（`Color.RGBColorSpace.Ma`）、`0x10008e7a8 bl 0x1009727c4`（`DateMa`）、`0x10008ebb0 bl 0x100972824`（`UUIDMa`） | SwiftUI 视图值构造 |
| 取一致性 witness | `0x10008ebd0 bl 0x100026200`（x2 = `_$s10Foundation4UUIDVs23CustomStringConvertibleAAMc`） | `UUID: CustomStringConvertible`（拼事件/标识串） |
| 两次 `swift_allocObject` | `0x10008eab8 bl 0x100976ca0`（元数据 `0x100b210d98`）、`0x10008eb30 bl 0x100976ca0`（元数据 `0x100b210dc0`） | 两个**闭包上下文盒** |
| 两枚 partial-apply thunk 落盒 | `0x10008ed28 adrp/add → 0x1000c0f60` + `0x10008ed38 stp x10, x9, [x8]`；`0x10008ed44 → 0x1000c138c` + `0x10008ed4c stp x9, x22, [x8]` | 闭包对 `{invoke, ctx}` |
| 以 `x8` 出参返回 | `0x10008e688/0x10008e68c stur x8, [x9,#-0x100]`、`0x10008ed68 sub sp, x29, #0x70` | 大结构 `sret`（视图值） |

两枚 thunk（各 0x14 B）本体（`r326_dump`）：

```
1000c0f60:  adrp x0, 0x10002a000 ; add x0, x0, #0xac4    ; x0 = EbookBookmark.Ma
1000c0f64:  adrp x1, 0x10008e000 ; add x1, x1, #0xdf0    ; x1 = 0x10008edf0
1000c0f70:  b    0x1000c13a0                              ; → partial-apply 装配/转发

1000c138c:  adrp x0, 0x10002a000 ; add x0, x0, #0xac4    ; x0 = EbookBookmark.Ma
1000c1394:  adrp x1, 0x10008e000 ; add x1, x1, #0xeac    ; x1 = 0x10008eeac
1000c139c:  b    0x1000c13a0
```

`0x1000c13a0` 先 `bl 0x1000ab698`（`EPUBMarksLibraryView.Ma`），再按元数据派发到 `x1` 指向的实现 ⇒ **这两枚闭包就是 `EPUBMarksLibraryView` 里被 SwiftUI 按钮调用的两个 action**。

#### (b) 「open 分支」= `0x10008edf0`：`dismiss()` + `onBookmark(bookmark)`，**不做任何导航**

`0x10008edf0..0x10008eeac`（size 0xbc，全段）：

```
10008ee08:  mov  x19, x1                ; x19 = 第二实参（EbookBookmark 值缓冲指针）
10008ee0c:  mov  x21, x0                ; x21 = 视图 self（x0 = swiftself / 闭包 ctx）
10008ee14:  bl   0x100973070            ; DismissAction.Ma（stub _$s7SwiftUI13DismissActionVMa）
10008ee1c:  ldur x25, [x0, #-0x8]       ; VWT
10008ee20:  ldr  x8, [x25, #0x40]       ; VWT+0x40 = size
10008ee28/30: ldr x16,[x16,#0xf28] ; blr x16   ; __chkstk_darwin（按 size 动态开栈）
10008ee4c:  bl   0x1000ab698            ; EPUBMarksLibraryView.Ma
10008ee54:  ldrsw x8, [x0, #0x2c]       ; 动态字段偏移槽 index=(0x2c-0x10)/4 = 7 → 字段 #7
10008ee58:  add  x20, x21, x8           ; &self.<字段#7>
10008ee60:  bl   0x10043a530            ; 4 条指令的 getTypeByMangledName 包装：cache 槽 0x100b77270 /
                                        ; mangled 0x1009834f0 / x2 = GOT 0x100b1ac50(DismissAction.Ma) /
                                        ; x3 = imm64 0x417369736d6944 = ASCII "DismissA"（类型名哈希标签）→ b 0x10043ad20
10008ee68:  bl   0x100973064            ; DismissAction.callAsFunction() ⇒ **dismiss**
10008ee6c:  ldr  x8, [x25, #0x8]        ; destroy witness
10008ee78:  blr  x8
10008ee7c:  ldrsw x8, [x24, #0x20]      ; 动态字段偏移槽 index=(0x20-0x10)/4 = 4 → 字段 #4
10008ee80:  add  x8, x21, x8            ; &self.<字段#4>
10008ee84:  ldp  x9, x20, [x8]          ; x9 = 闭包 invoke, x20 = 闭包 ctx
10008ee88:  mov  x0, x19                ; x0 = bookmark
10008ee8c:  blr  x9                     ; **调用 onBookmark(bookmark)**
```

- 字段下标反算：`EPUBMarksLibraryView` 13 字段表（补证23 §3.1f）里 **#4 = `onBookmark: (EbookBookmark) -> Void`**、**#7 = `_dismiss: Environment<DismissAction>`** ⇒ `0x2c → #7`、`0x20 → #4` **两处都对齐**（`FOV 槽 = md+0x10+4i`，任务书 370 条）。
- 体内**无** `EPUBPageController` / `callAsyncJavaScript` / `WKWebView` / `0x100079f68` / 任何 `EPUB*` 跳转调用（`r402a_sym.py` 注解全段只出 `DismissAction`、`__chkstk_darwin`、`EPUBMarksLibraryView.Ma` 三条符号）。
- `0x10008eeac`（size 0x348，另一枚闭包）经 `r402a_sym.py` 未见导航符号；其形参同为 `EbookBookmark`（thunk `0x1000c138c` 传 `EbookBookmark.Ma`），对应 `onDeleteBookmark` 一线（补证23 表 #12 `0x10008eed8 UUID.==`）。

⇒ **书签 open 的导航实现不在 `0x10008e658` 域内，而在宿主 `EbookReaderView` 构造 `EPUBMarksLibraryView` 时注入的 `onBookmark` 闭包里**（`onBookmark` 是 `EPUBMarksLibraryView` 的字段 #4，视图自己只是 `blr` 它）。

#### (c) `EbookLocation` 的特征与其「Ma 从无人调」

- 静态元数据 `md = 0x100b1e7f8`、VWT `0x100b1e790`、FOV 向量 `0x100b1e808` = `[0x0, 0x8, 0x10, 0x20, 0x30]`（补证22 §3.1d）；字段 `section:Int@0x0` / `fraction:Double@0x8` / `chapterFraction:Double?@0x10`（tag@0x18，9 B）/ `fragment:String?@0x20` / `pdfPoint:CGPoint?@0x30`，size 0x41 / stride 0x48。
- **`0x1000269f0` = `EbookLocation` 自己的 Ma**（本轮新定位，`r402a_refs.py 0x100b1e7f8` 命中之一）：

```
1000269f0:  adrp x0, 0x100b1e000
1000269f4:  add  x0, x0, #0x7f8        ; x0 = md = 0x100b1e7f8（静态元数据，mi=0 无 completer）
1000269f8:  mov  x1, #0x0              ; state = Complete
1000269fc:  (ret 0xd65f03c0)
```

  `r396c_rel.py 0x1000269f0` → **全镜像仅 1 处 32 位相对引用**：`0x1009d7388 __TEXT,__constg_swiftt`（typeref 记录）；`rg '(bl|b) 0x1000269f0' full.asm` **0 命中** ⇒ `EbookLocation` 只作为**值类型**（静态布局内联）被读写，**从不经 metadata accessor 取元数据**（所以「以 Ma 调用点为锚」这条路对 `EbookLocation` 天然为空）。
- 引用 `md 0x100b1e7f8` 的 10 个代码点（`r402a_refs.py`）：`0x10001741c`(fn `0x1000172b4` `EbookBookmark.encode`)、`0x1000177cc`(fn `0x100017580` `init(from:)`)、`0x100017de4`(fn `0x100017cbc`)、`0x100025d70`(fn `0x100025ba4`)、`0x1000269f4`(Ma 自身)、`0x10002aaa8`(fn `0x10002aa84`)、`0x10002aba0`(fn `0x10002ab7c`)、`0x10006013c`(fn `0x10005fe7c`)、`0x1000ad2ec`(fn `0x1000ad2d4`)。
  其中 `0x10002aa84` / `0x10002ab7c` 是**一致性 witness 取用器**（`adrp x0,〈一致性描述符 0x1009794e0 / 0x1009794b8〉; x1 = md; bl 0x100976f64 swift_getWitnessTable; stlr → 槽 0x100b6d830 / 0x100b6d860`）；其余是 `Codable` 合成编解码与 Ma 本体。**没有一个是导航函数**。

#### (d) 字段读点扫描（`ldr x?,[x?,#0x10]` + `ldr d?,[x?,#0x18]`）：31 对 / 30 函数

`r402a_pair.py 40`（同一基址寄存器在 40 指令窗口内既 `ldr x?,[xM,#0x10]` 又 `ldr d?,[xM,#0x18]`；这正是「结构体内嵌 `EbookLocation` @+0x10 → 读 `.section` + `.fraction`」的形态，例：`EbookBookmark.location@0x10`、`EbookReadingState.location@0x10`）：

```
pairs=31  functions=30
0x10002a0bc 0x10002a17c 0x10008882c 0x10008b000 0x1000a54f0(2 对) 0x1000a88a8 0x1000b9cc0
0x1000be490 0x1000c3d6c 0x1000eb338 0x10011b110 0x100183174 0x100187df4 0x100187f88
0x1001d2b54 0x1001d2b78 0x1001f60e0 0x100226c0c 0x10027f008 0x1002a80a0 0x1002c6bf8
0x1002efe94 0x1002f4c98 0x1003609e8 0x1003dc38c 0x1003f2be4 0x1003fb4c4 0x1004013c8
0x100401850 0x100414554
```

对 30 个函数做画像（`r402a_prof.py` → `r402a_prof30.txt`，bl 桩名 + cstring 引用）：

- 19 个是**合成 `Codable`/容器复制**形态：`_$s10Foundation4UUIDVMa` / `4DateVMa` / `3URLVMa` + `_memcpy` + `0x1000260c8`（`swift_getTypeByMangledNameInContext2` 包装）+ `_swift_bridgeObjectRetain/Release`（例 `0x10008882c`、`0x10008b000`、`0x1000a54f0`、`0x1000a88a8`、`0x1000b9cc0`、`0x1000be490`、`0x1000c3d6c`、`0x1000eb338`、`0x10011b110`、`0x100183174`）。
- 6 个是极小函数（0xc–0x24 B：`0x100187df4/0x100187f88/0x1001d2b54/0x1001d2b78/0x100226c0c/0x10027f008/0x1003f2be4/0x1003fb4c4`）= 访问器/复制器（成对 `ldr x` + `ldr d` 就是 struct 拷贝），无字符串、无 bl。
- **`0x1003609e8`（本轮唯一「像跳转参数」的一个）**：入参 `w1`(Int)、`d0`(Double)、`x2`(结构指针)，开头即

```
100360a18:  fmov d8, d0
100360a1c:  str  w1, [x19, #0x98]
100360a24:  ldr  x8, [x2, #0x10]      ; EbookReadingState.location.section （嵌入 @0x10）
100360a2c:  ldr  d9, [x2, #0x18]      ; EbookReadingState.location.fraction
100360a30:  adrp x0, 0x100b7d000 ; add x0, x0, #0x108   ; 泛型元数据 cache 槽
100360a38:  adrp x1, 0x10098c000 ; add x1, x1, #0xc50
100360a40:  bl   0x1000260c8          ; getTypeByMangledNameInContext2 包装
```
  即「读 `EbookReadingState` 的 `location.section/fraction` 后构造某个泛型视图值」。补证23 §3.3d 已记它含 `beginAccess(x20+0x18, flags=1)`（`0x100360da4`）与一个 `State.wrappedValue.setter` 调用点——属 **阅读位置恢复/状态写回**域（`阅读位置恢复流程-补证6.md` 已收录为 `ldrsw …, #0x140 + State.get` 同族）。
- **`0x1003dc38c`（0x305c B）**：`阅读位置恢复流程-补证6/7/8.md` 已收录的同族大函数（`ldrsw …, #0x140`）。
- **没有任何一个**落在 `0x10008e658..0x10008edf0` 或 `0x10008eeac..0x10008f1f4`（书签域两枚闭包）里；也**没有任何一个**是 TOC 侧已闭合函数（`ReaderCatalogItemRow` 行 UI `0x1003b996c/0x1003b99b8`、`0x100079f68` PDF 跳转、三个 `callAsyncJavaScript` 站 `0x10008191c/0x100068798/0x10005bfbc`）。

#### (e) 判定

**判定：不可静态判（现有证据倾向「各自独立」）。** 依据分三层：

1. **「共用同一 goto」的正面证据为零**：书签 open 路径上唯一的「跳转」动作是 `blr` 宿主注入的 `onBookmark` 闭包（`0x10008ee84/0x10008ee8c`），其闭包体内涵在静态上不可见（由 `EbookReaderView` 在构造 `EPUBMarksLibraryView` 时以实参传入，本轮未定位到该 memberwise 构造点）。`0x10008e658` 域内不含任何 EPUB/PDF/Web 跳转被调者。
2. **两侧的被调者集合无交集**（事实）：
   - TOC 侧已闭合跳转出口 = `ReaderCatalogItemRow.onSelect`（`() -> ()`，`+0x108`，补证21/22/TOC专项）→ 「点击 → 业务跳转」被闭包捕获；PDF 侧唯一出口 `0x100079f68`（`goToPage:`/`goToDestination:` 各 1 站）；Web 侧 3 个 `callAsyncJavaScript` 站。
   - 书签侧已闭合出口 = `onBookmark`（`EPUBMarksLibraryView` 字段 #4）。
   - 30 个 `EbookLocation` 字段读点函数与上述两侧都被调者**零交集**（§2.2d）；`EbookLocation` 的 Ma（`0x1000269f0`）**零调用点**（§2.2c）⇒ 不存在「书签与 TOC 都调用同一个 `EbookLocation → 页/章节` 转换函数」这种最朴素的共用形态。
3. **倾向「各自独立」的理由（推断，非事实）**：TOC 条目类型 `EbookCatalogEntry{id:Int,title:String,section:Int,depth:Int,fragment:String?,pdfPoint:?}` 与 `EbookBookmark{id:UUID,location:EbookLocation,label:String,createdAt:Date}` **没有共享字段**（补证23 已证），且两条链各自只把「参数」往下传（TOC 传 `fragment`/`section`/`pdfPoint`，书签传整个 `EbookLocation`）；`EbookLocation` 的独有字段 `fraction`(Double) 在 TOC 侧**没有对应字段**，若共用同一个 goto 必有一个函数同时消费 `fraction` 与 `fragment/section` —— 30 个读点函数中无此形态。

**闭合判据（唯一能一次定死的两个动作）**

1. 设备侧 lldb：断 `0x10008ee8c`（`blr x9` 调 `onBookmark`）读 `x9`/`x20`，跟进去即可命名真正的书签 goto；再断 `0x1003b99b8`（`Button.init(action:)`）取 TOC 行 action 闭包指针，比较两枚目标函数是否同一地址。
2. 静态续跑：定位 `EPUBMarksLibraryView` 的 memberwise 构造点（引 `onBookmark:` 那一实参的 partial-apply thunk），看它最终 `bl` 到谁，再与 `0x100079f68` / 3 个 `callAsyncJavaScript` 站比对。

### 2.3 U-23-B：`Environment<DismissAction>.Content` / `<ScenePhase>.Content` size/stride

**lldb 域，不深挖。** 复核补证22/23 的判据仍然成立：两个 `Content` 的 `…Mn` 描述符与 VWT 均为 import 符号（补证23 §3.4b 已实测 `r358_binds.json`），镜像内零字节可读；唯一可读点是运行期 `0x1000aa8b4/0x1000aa8b8` 返回后的 `VWT+0x40` 指针（写入 `[sp,#0x48]`/`[sp,#0x50]`，`0x1000aa8c4`/`0x1000aa900`）。静态侧唯一的算术约束仍是补证22 §3.3 的 108 锚点（对 `env ∈ {8,9,16,17,24}` 无分辨力）。**结论：未证实，交 lldb（`register read x8` + `memory read -fx -s8 -c4 $x8`）。**

## 三、更正

| # | 旧说法（来源） | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| C-24-1 | 补证23 §3.1e：「`0x10008e658` = 书签打开/删除埋点函数（`epub.bookmark.open./delete.` 两条事件），open 分支」 | **`0x10008e658` 是 `EPUBMarksLibraryView` 域的 SwiftUI 闭包/子视图构造体**（`0x10008e708 bl 0x1000ab698` = 该视图 Ma；两次 `swift_allocObject` + 两枚 partial-apply thunk `0x1000c0f60`/`0x1000c138c`；`sret` 经 `x8` 返回）。两条串只是被 `String.append(UUID.description)` 拼好后**塞进闭包上下文盒**，函数体内**无任何 telemetry/track 调用**。故「埋点函数」的定性应改为「视图/闭包构造体（字符串在该体内生成，是否作埋点或 accessibility id 仍待验）」 | §2.2a/§2.2b；`r402a_sym.py r402a_d_8e658.txt`（全段符号只有 `DismissAction`/`__chkstk_darwin`/`EPUBMarksLibraryView.Ma`/`UUID.Ma`/`Color.*`/`Date.Ma`/`StringGuts.grow`/`String.append`/`swift_allocObject`/`swift_once`（4 处，惰性全局）） |
| C-24-2 | 补证23 §3.1e：「open 分支」隐含「该函数内含跳转」 | **不含跳转**。open 闭包 `0x10008edf0` 只做 `DismissAction.callAsFunction()` + `onBookmark(bookmark)`（字段 #4 via `ldrsw x8,[x24,#0x20]`）⇒ 跳转在宿主闭包 | §2.2b 全段 46 行 |
| C-24-3 | 点名假设的原型 `(ctx, u32 key, cache*, Ma_Arg, Ma_Outer) -> (metadata, tag)` | 更正为 `(MetadataRequest, cache*, argMa, outerMa) -> (Metadata, MetadataState)`：**无 ctx、无 u32 key**；`x0` 是 MetadataRequest（53/53 = `0x13f`）；`x1` 返回是 MetadataState（调用方 `cmp x1,#0x3f`），不是 tag | §2.1a/§2.1d |
| C-24-4 | 任务书/补证23：「`0x100077fe4` 只读了头 12 条」 | 全段 0x58 B 已读尽，`x26/x22` 等保存位只是 ABI 保存；体内**无 `swift_once`、无锁、无 CAS**，只有 `ldr` 读槽 + `stlr` 写槽（且仅 `state==0` 才写） | §2.1a |
| C-24-5 | 隐含：`EbookLocation` 也可经 Ma 反查消费点 | **不可**：`EbookLocation.Ma` = `0x1000269f0`（4 条指令返回 (md,0)），全镜像**零 `bl`/`b`**，唯一 rel32 引用是 typeref 记录 `0x1009d7388`。要扫消费点只能走字段读形态（`ldr x?,[x?,#0x10]`+`ldr d?,[x?,#0x18]`） | §2.2c；`r396c_rel.py 0x1000269f0`、`r402a_refs.py 0x100b1e7f8` |

## 四、未证实

| 编号 | 项 | 现状 | 下一步（可执行） |
| --- | --- | --- | --- |
| **U-24-A** | 书签 goto **本体**（`onBookmark` 闭包里的实现） | 未证实。已闭合：`0x10008e658` 不是 goto；open 闭包 `0x10008edf0` 只 `dismiss()`+`onBookmark(bookmark)`；`EbookLocation` 无 Ma 调用点；30 个字段读点函数与两域零交集 | ①lldb 断 `0x10008ee8c` 读 `$x9` 跟入；②静态：找 `EPUBMarksLibraryView` memberwise 构造点（实参 = `0x1000c0f60` 那类 thunk 之外的另一枚 = 宿主闭包），追它 `bl` 到谁 |
| **U-24-B** | `epub.bookmark.open.` / `.delete.` 两条串的**消费方**（埋点？accessibility id？） | 未证实。已证串在 `0x10008e658` 体内拼成并存入闭包上下文盒；体内无 track 调用 | 在 `0x10008eab8/0x10008eb30` 两个 `swift_allocObject` 元数据（`0x100b210d98`/`0x100b210dc0`）的上下文布局里定位这两个 String 字段偏移，再看哪个闭包成员读它 |
| **U-24-C** | `0x1003609e8`（读 `EbookReadingState.location.section/fraction` + `beginAccess(x20+0x18, flags=1)`）的业务身份 | 未证实（本轮只做参数形态判定：`w1`=Int、`d0`=Double、`x2`=状态指针） | 看其 `0x1000260c8` 的 mangled 串（`0x10098cc50`）解出泛型视图名；查它写回的 `State` 是哪个视图的字段 |
| **U-23-B** | `Environment<…>.Content` size/stride | 未证实（静态不可得） | lldb `0x1000aa8c4`/`0x1000aa900` 读 `$x8` 的 TypeLayout |

## 五、本轮新脚本清单（前缀 `r402a_`，全部在 `/tmp/txtr/`）

| 脚本 | 作用 | 用法 |
| --- | --- | --- |
| `r402a_fb.py` | 用 `r176_fstarts.json` 给任意地址定界（lo/hi/size） | `python3 r402a_fb.py 0x100077fe4 0x10008e658` |
| `r402a_win.py` | 流式扫 `full.asm`，对匹配行打印窗口并**注解** `adrp+ldr`→GOT 符号 / `bl`→stub 符号 | `python3 r402a_win.py 'bl\s+0x100077fe4' 12 > out.txt` |
| `r402a_77fe4.py` | 扫某目标的全部 `bl` 站点并按函数回溯 **x0/x1/x2/x3 的生产者**（GOT 符号 / adrp+add 槽 + 段名 / imm） | `python3 r402a_77fe4.py 0x100077fe4 26`（也用于 `0x100026200`） |
| `r402a_shape.py` | 找 6 指令「`mov w0,#0xff / blr / mov x1,x0 / mov x0,xR / blr / cbnz x1,`」形态的唯一性 | `python3 r402a_shape.py`（命中 1 = `0x100078010`） |
| `r402a_refs.py` | 多目标地址引用扫描（adrp+ldr/ldur/ldrsw/ldrb、adrp+add、adr），归到 r176 函数 | `python3 r402a_refs.py 0x100b1e7f8 0x100b1e808 …` |
| `r402a_sym.py` | 给 `r326_dump.py` 的落盘清单做符号注解（stub/GOT） | `python3 r402a_sym.py r402a_d_8e658.txt` |
| `r402a_pair.py` | 全镜像扫「`ldr x?,[xM,#0x10]`+`ldr d?,[xM,#0x18]`」成对读点，按函数去重 | `python3 r402a_pair.py 40`（约 70 s） |
| `r402a_prof.py` | 对 fn 列表做画像（bl 桩名 + `__cstring` 串引用），一遍流式 | `python3 r402a_prof.py r402a_30fns.txt` |
| 落盘中间件 | `r402a_d_77fe4.txt`（`0x100077fe4` 全段）、`r402a_d_26200.txt`（`0x100026200` 全段）、`r402a_d_8e658.txt`（498 行）、`r402a_d_8edf0.txt`（46 行）、`r402a_77fe4_sites.txt`、`r402a_77fe4_cls.txt`（53 站分类）、`r402a_26200_cls.txt`（1484 站分类）、`r402a_shape_out.txt`、`r402a_pair40.txt`、`r402a_prof30.txt`、`r402a_30fns.txt`、`r402a_refs1.txt` | — |

复用既有工具：`r326_dump.py`（唯一 dump）、`r371_who.py`、`r396c_rel.py`、`r358_binds.json`、`r368_stubmap.json`、`r160_secs.json`、`r156_chain.json`、`r176_fstarts.json`、`full.asm`。未使用禁用工具（`r261_dump`/`r197_dump2`/`r214_fast`/`r251_typeref`），全程 `rg`、未用 `grep`、未用 `sed -i`。
