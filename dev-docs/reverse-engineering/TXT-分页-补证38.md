# 静页阅读反汇编取证 · TXT 分页 补证38

（第 424b 轮，脚本前缀 `r424b_`，全部在 `/tmp/txtr/`。承接 `TXT-分页-补证37.md` §四 未证实 1–4 与 §五 脚本清单。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`（vaddr = fileoff + 0x100000000），全量反汇编 `/tmp/txtr/full.asm`，函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`，runtime 源码 `/tmp/rt_dl`，IRGen 源码 `/tmp/irgen_dl`。本轮未联网、未装包、未做 EPUB/PDF/卷曲/设置/进度/签名/安装/设备操作。）

## 一、结论速览

| 点名项 | 本轮结论 | 闭合度 |
|---|---|---|
| **1** `Book`（desc `0x1009d8f2c`, flags `0x10051`, 27 字段）27 个字段尺寸 | **闭合**。completer `0x1001bf3c4` 的 27 条 `TypeLayout*` 逐槽解出（21 条静态 24 B 记录直读 + 2 条外部 `Mn` VWT + 3 条 Builtin VWT + 1 条本地访问器），**27/27 尺寸定死**：`size = 321 (0x141)`、`stride = 328 (0x148)`、`align = 8`（`/tmp/rt_dl/Metadata.cpp:2321-2359` 的 `performBasicLayout`：`layout.size = size` @2351 = 未填充累加和；`layout.stride = max(1, roundUpToAlignMask(size, alignMask))` @2359；`swift_initStructMetadata` 末尾 `vwtable->publishLayout(layout)` @2954 把两者分别写进 VWT `+0x40(size)` / `+0x48(stride)`）；FOV = `[0,16,32,48,64,72,80,88,96,104,112,120,128,144,160,176,184,200,208,216,224,240,256,264,280,296,312]`。**与补证35/36 的 `0x148`（主）候选一致，`0x138`（次）被证伪**（源自把 `Optional<Date>` 当成 8 B）。 | **闭合** |
| **1 附带：`Optional<Book>` 的 spare-bit 结论** | **有富余位 ⇒ 不增字节**。`Book` 含 4 个 `String` 字段（静态 `TypeLayout` `0x100980aa8`：`size=16 stride=16 flags=0x10007 xis=0x7fffffff`），按 `Runtime/Metadata.cpp:2937-2949`「struct 的 extraInhabitantCount = 各字段最大值」⇒ `Book.extraInhabitantCount = 0x7fffffff ≥ 1` ⇒ `Optional<Book>` = **size 321 / stride 328（无 tag 字节）**，自身 `xis = 0x7ffffffe`（同 `Optional<String>` 的 `0x100980af0` 形态）。 | **闭合** |
| **2-A** `A = size(Book)` | **闭合 = 321（0x141；`stride` = 328 = 0x148）**（项 1 直出；也是 `BookTextSearchView` idx0 的 `TypeLayout*` = `VWT+0x40(local 0x1001bf3b0 = Book.Ma)` 的实值）。 | **闭合** |
| **2-B** `B = size(Environment<DismissAction>)` | **未证实**（候选 `{8, 16, 17, 24}` 四分支，各有 in-repo 来源；静态不可得已二次锁定：`0x100077fe4` 是泛型 metadata helper，VWT 与 `Environment`/`DismissAction` 描述符都在 SwiftUI dylib，镜像内 0 字节）。**四分支的完整 FOV/size 数值表**见 §2-2(d)，另有 3 条运行期判据。 | **未证实** |
| **2-C** `C = size(State<Book?>)` | **闭合 = 336**（=`alignUp(size(Optional<Book>)=321, 8)+8 = 328+8`）。**更正补证37 的「`C = A+16`」强推断**：`Optional<Book>` 靠富余位不增字节 ⇒ 只有一次 8 B 对齐（按 stride 口径 = `A_stride + 8`，不是 `+16`）。 | **闭合** |
| **2-D** `D = size(State<UUID?>)` | **闭合 = 32**（`alignUp(Optional<UUID>=17, 8)+8 = 24+8`）。 | **闭合** |
| **2-E** `E = size(State<PendingTXTEdit?>)` | **闭合 = 496**（`PendingTXTEdit` 重算 `size = stride = 488`（含 `Book` size 321 → 16+321=337→align8 344），其 `xis = 0x7fffffff` ⇒ `Optional<PendingTXTEdit>` = 488 无 tag ⇒ `alignUp(488,8)+8`）。 | **闭合** |
| **2-FOV** `BookTextSearchView` 25 字段 FOV 数值表 | **24/25 槽闭合**（20 槽静态/实测 + A/C/D/E 4 槽本轮闭合），仅 idx8 `_dismiss` 的宽度 `B` 未定 ⇒ 给主表 `B=24` + `8/16/17` 三分支；总 `size`：B=8⇒1720、B=16⇒1728、B=17/24⇒**1736**（`B=17` 与 `B=24` 在 25 个 FOV 槽上逐项等价）。 | **24/25 闭合** |
| **3** outlined 助手符号名 | **不可得（未证实），一行结论**：`llvm-nm -C` 全表 3262 条符号里唯一含 `Outline` 的命中是 Undefined `_kCGPDFOutlineDestination`（Quartz，与 IRGen outlined 值操作无关），`0x1002c7a18` / `0x10002992c` / `0x100029998` / `0x100029c5c` 名字均不在符号表（`PrivateLinkage`/`linkonce_odr` 已 strip）。**不再投入**。 | **未证实（复核完毕）** |

---

## 二、证据链

### 2-1 点名项 1：`Book`（desc `0x1009d8f2c`）27 字段尺寸全定

#### (a) 描述符头与「为什么尺寸要离线算」

```
$ python3 r399a_fov.py 1009d8f2c
== desc 0x1009d8f2c "Book" flags=0x10051 kind=17 typeflags=0x0001 NumFields=27 FOVOff=2
   AccessFn=0x1001bf3b0  Fields=0x100aa4f58  Cache=0x100b73880  Incomplete=0x100b738a0  Completion=0x1001bf3c4
```

- `flags & 0x1F = 0x11 = 17 = Struct`；`typeflags = (flags >> 16) & 3 = 1` ⇒ `TypeContextDescriptorFlags.MetadataInitialization = 1 = SingletonMetadataInitialization`（补证37 §2-2(a) 已定案）。
- ⇒ 该类型的 metadata **不在 `__DATA` 里静态发出**，`AccessFn 0x1001bf3b0` 是「缓存槽 + `swift_getSingletonMetadata`」访问器，**首次访问时由 `CompletionFunction 0x1001bf3c4` 调 `swift_initStructMetadata` 把 27 条 `TypeLayout*` 算成 FOV**。
- ⇒ 「27 个字段尺寸」= `0x1001bf3c4` 压栈的 27 条 `TypeLayout*` 的 `(size, stride, flags)`。`TypeLayout` 记录 = 24 B `{u64 size, u64 stride, u32 flags, u32 extraInhabitants}`，其布局与 `ValueWitnessTable` 的 `+0x40..+0x58` 完全同构（`size@+0x40 / stride@+0x48 / flags@+0x50 / xis@+0x54`）—— 这解释了为什么 completer 里对「外部 dylib 类型」压的是 **`VWT+0x40`（=&VWT->size，可直接当 `TypeLayout*` 用）**。

#### (b) completer `0x1001bf3c4` 的关键段（`r396b_seq.py 1001bf3c4 1001bf4c0`，原文节选）

```
1001bf3c4: sub  sp, sp, #0x120
1001bf3e0: mov  w0, #0x13f
1001bf3e4: bl   0x100972824            ; STUB _$s10Foundation4UUIDVMa  → x0 = UUID metadata
1001bf3e8: cmp  x1, #0x3f              ; x1 = "metadata state"（>0x3f 走慢路径补齐）
1001bf3ec: b.hi 0x1001bf4d4
1001bf3f0: ldur x8, [x0, #-0x8]        ; x8 = VWT
1001bf3f4: add  x8, x8, #0x40          ; x8 = &VWT->size  (= TypeLayout*)
1001bf3f8: adrp x20, 0x100980000
1001bf3fc: add  x20, x20, #0xaa8       ; x20 = 0x100980aa8（静态 TypeLayout：String）
1001bf400: stp  x8, x20, [sp, #0x8]    ; slot0 = UUID,  slot1 = String
1001bf404: stp  x20, x20, [sp, #0x18]  ; slot2, slot3 = String
1001bf408: adrp x21, 0x100b1c000
1001bf40c: ldr  x21, [x21, #0x538]     ; GOT 0x100b1c538 → bind _$sBi64_WV
1001bf410: add  x22, x21, #0x40        ; x22 = &Bi64WV->size
1001bf414: stp  x22, x22, [sp, #0x28]  ; slot4, slot5 = Bi64 (Double)
1001bf418: mov  w0, #0x13f
1001bf41c: bl   0x1009727c4            ; STUB _$s10Foundation4DateVMa  → Date metadata
...
1001bf430: stp  x8, x8, [sp, #0x38]    ; slot6, slot7 = Date
1001bf434: stp  x22, x22, [sp, #0x48]  ; slot8, slot9 = Bi64 (Int)
1001bf438: adrp x8, 0x100980000
1001bf43c: add  x8, x8, #0xac0         ; 0x100980ac0（静态 TL：Bool）
1001bf440: stp  x22, x8, [sp, #0x58]   ; slot10 = Bi64, slot11 = Bool
1001bf444: mov  w0, #0x13f
1001bf448: bl   0x1001bbd70            ; LOCAL：Optional<Date> 的缓存式 metadata 访问器（见 (c)-6）
1001bf44c: cmp  x1, #0x3f
1001bf450: b.hi 0x1001bf4d4
1001bf454: ldur x8, [x0, #-0x8]
1001bf458: add  x8, x8, #0x40          ; x8 = &Optional<Date>.VWT->size
1001bf45c: adrp x9, 0x100980000
1001bf460: add  x9, x9, #0xb30         ; 0x100980b30（静态 TL：size 9 / stride 16）
1001bf464: stp  x8, x9, [sp, #0x68]    ; slot12 = Optional<Date>, slot13 = Optional<Int>
1001bf468: add  x10, x21, #0x40
1001bf46c: stp  x9, x10, [sp, #0x78]   ; slot14 = Optional<Int>, slot15 = Bi64 (Int)
1001bf470: adrp x11, 0x100b1c000
1001bf474: ldr  x11, [x11, #0x530]     ; GOT 0x100b1c530 → bind _$sBi32_WV
1001bf478: add  x11, x11, #0x40
1001bf47c: stp  x20, x11, [sp, #0x88]  ; slot16 = String, slot17 = Bi32 (UInt32)
1001bf480: adrp x11, 0x100b1c000
1001bf484: ldr  x11, [x11, #0x548]     ; GOT 0x100b1c548 → bind _$sBoWV
1001bf488: adrp x12, 0x100980000
1001bf48c: add  x12, x12, #0xba8       ; 0x100980ba8（静态 TL：size 1, xis 249 = BookFormat）
1001bf490: add  x11, x11, #0x40
1001bf494: stp  x11, x12, [sp, #0x98]  ; slot18 = BoWV (SwiftUI.Color), slot19 = BookFormat
1001bf498: adrp x11, 0x100980000
1001bf49c: add  x11, x11, #0xaf0       ; 0x100980af0（静态 TL：Optional<String> 16B xis 0x7ffffffe）
1001bf4a0: stp  x11, x11, [sp, #0xa8]  ; slot20, slot21 = Optional<String>
1001bf4a4: stp  x10, x11, [sp, #0xb8]  ; slot22 = Bi64 (Int), slot23 = Optional<String>
1001bf4a8: stp  x9, x9, [sp, #0xc8]    ; slot24, slot25 = Optional<UInt>/Optional<UInt64>
1001bf4ac: str  x8, [sp, #0xd8]        ; slot26 = Optional<Date>（与 slot12 同一枚指针）
1001bf4b0: add  x3, sp, #0x8           ; fieldTypes = sp+0x8
1001bf4b4: add  x4, x19, #0x10         ; fieldOffsets = md+0x10
1001bf4b8: mov  x0, x19                ; md
1001bf4bc: mov  w1, #0x100             ; layoutFlags
                                           ; 随后 bl 0x100976fb8 swift_initStructMetadata(md,0x100,27,sp+8,md+0x10)
```

#### (c) 27 槽逐槽定尺寸（`r424b_book27.py 1009d8f2c`）

| slot | sp 槽 | 压栈表达式（asm 依据见 (b)） | 解析结果 (size, align) | 判据级别 |
|---|---|---|---|---|
| 0 | `+0x08` | `ldur _,[x0,#-8]; add #0x40` on **`_$s10Foundation4UUIDVMa`**（`0x100972824` STUB，GOT bind `0x100b19730`） | **16**, 8 | 外部 ABI（Foundation `UUID` = `uuid_t` = `(UInt8 × 16)`，无富余位）；布局链反证：`id@0` 之后 `title@16`（String 必须 8 对齐且为 16 B，若 UUID≠16 则 `title` 偏移不落 16） |
| 1 | `+0x10` | 静态 TL `0x100980aa8` | **16**, 8 | 直读：`size=16 stride=16 flags=0x010007 align=8 xis=0x7fffffff`（`String`） |
| 2 | `+0x18` | 同上 | 16, 8 | 同上 |
| 3 | `+0x20` | 同上 | 16, 8 | 同上 |
| 4 | `+0x28` | `GOT 0x100b1c538` bind **`_$sBi64_WV`** +0x40 | **8**, 8 | `Builtin.Int64`（`/tmp/rt_dl/BuiltinTypes.def:41`）；`Double` 与 `Int64` 同布局同富余位（0，见 (d)） |
| 5 | `+0x30` | 同上 | 8, 8 | 同上（`fileSizeMB: Double`） |
| 6 | `+0x38` | `_$s10Foundation4DateVMa`（`0x1009727c4` STUB，GOT bind `0x100b196b8`）VWT+0x40 | **8**, 8 | Foundation `Date` = 单一 `Double`（`TimeInterval`）的 `@frozen` 值型；本镜像内 Date 是 resilient（无静态记录可读）⇒ 判据级别 = 外部 ABI + 下条链一致性 |
| 7 | `+0x40` | 同上 | 8, 8 | 同上 |
| 8 | `+0x48` | `Bi64_WV` +0x40 | 8, 8 | `Int` |
| 9 | `+0x50` | 同上 | 8, 8 | `Int` |
| 10 | `+0x58` | 同上 | 8, 8 | `Int` |
| 11 | `+0x60` | 静态 TL `0x100980ac0` | **1**, 1 | 直读：`size=1 stride=1 flags=0x200000 align=1 xis=254`（`Bool`） |
| 12 | `+0x68` | `bl 0x1001bbd70` → VWT+0x40（**见 (c)-6**） | **9**, 8 | 见 (d)：`Optional<Date>` = 9（stride 16），与 `Optional<Int>`/`Optional<Double>` 同位级 |
| 13 | `+0x70` | 静态 TL `0x100980b30` | **9**, 8 | 直读：`size=9 stride=16 flags=0x200007 xis=0`（`Optional<Int>`） |
| 14 | `+0x78` | 同上 | 9, 8 | 同上 |
| 15 | `+0x80` | `Bi64_WV` +0x40 | 8, 8 | `Int`（`rating`） |
| 16 | `+0x88` | 静态 TL `0x100980aa8` | 16, 8 | `String`（`review`） |
| 17 | `+0x90` | `GOT 0x100b1c530` bind **`_$sBi32_WV`** +0x40 | **4**, 4 | `Builtin.Int32`（`BuiltinTypes.def:39`）= `UInt32`（`accentHex`）—— 与 `flags/align=4` 相符：本槽是全 27 槽唯一 align 4 的字段 |
| 18 | `+0x98` | `GOT 0x100b1c548` bind **`_$sBoWV`** +0x40 | **8**, 8 | `Builtin.NativeObject`（`BuiltinTypes.def:54`，`BUILTIN_POINTER_TYPE(Bo, …)`）= 指针布局 8/8（外部 VWT，未在本镜像直读 size/xis；富余位按指针型 ≥1）⇒ `accent: SwiftUI.Color` 被 IRGen 按「单指针 resilient 值」压栈（与 r382a「Color = singleton-aggregate → NativeObject 布局」一致） |
| 19 | `+0xa0` | 静态 TL `0x100980ba8` | **1**, 1 | 直读：`size=1 stride=1 flags=0x200000 xis=249`（无载荷 6-case 枚举 `BookFormat`，desc `0x1009d9118`：256−7=249） |
| 20 | `+0xa8` | 静态 TL `0x100980af0` | 16, 8 | 直读：`size=16 stride=16 flags=0x2210007 xis=0x7ffffffe`（`Optional<String>`：16 B + tag 塞进 String 富余位） |
| 21 | `+0xb0` | 同上 | 16, 8 | 同上 |
| 22 | `+0xb8` | `Bi64_WV` +0x40 | 8, 8 | `Int`（`contentVersion`） |
| 23 | `+0xc0` | 静态 TL `0x100980af0` | 16, 8 | `Optional<String>`（`fileSignature`） |
| 24 | `+0xc8` | 静态 TL `0x100980b30` | 9, 8 | `Optional<UInt>`（`SuSg`） |
| 25 | `+0xd0` | 静态 TL `0x100980b30` | 9, 8 | `Optional<UInt64>`（`_$ss6UInt64VMn` + `Sg`） |
| 26 | `+0xd8` | `slot12` 同一指针（`str x8,[sp,#0xd8]`） | 9, 8 | `Optional<Date>`（`deletedAt`，与 `finishedAt` 同类型、同 `TypeLayout*`） |

**6 个「上一轮未定项」的落点**：`UUID=16`（slot0）、`Date=8`（slot6/7）、`Bi64=8`（slot4/5/8/9/10/15/22）、`Bi32=4`（slot17）、`BoWV=8`（slot18）、`local 0x1001bbd70`（slot12/26）。

#### (c)-6 `local 0x1001bbd70` 的真身 = `Optional<Foundation.Date>` 的**本地缓存式 metadata 访问器**（不是 SwiftUI.Color！）

```
$ python3 r396b_seq.py 1001bbd70 1001bbdc0
1001bbd70: stp  x20, x19, [sp, #-0x20]!
1001bbd74: stp  x29, x30, [sp, #0x10]
1001bbd78: add  x29, sp, #0x10
1001bbd7c: mov  x19, x0                 ; x19 = request
1001bbd80: adrp x8, 0x100b70000
1001bbd84: ldr  x0, [x8, #0x950]         ; 缓存槽 0x100b70950（单例 metadata cache）
1001bbd88: cbz  x0, 0x1001bbd94
1001bbd8c: mov  x1, #0x0
1001bbd90: b    0x1001bbdb8              ; 命中 → 直接返回 (md, state=0)
1001bbd94: mov  w0, #0xff                ; 未命中：请求 Date 的静态 metadata
1001bbd98: bl   0x1009727c4              ; STUB _$s10Foundation4DateVMa → x0 = Date md
1001bbd9c: mov  x1, x0
1001bbda0: mov  x0, x19
1001bbda4: bl   0x10097556c              ; STUB _$sSqMa  → Optional<Date> metadata（运行时用 Date 的 VWT 现算）
1001bbda8: cbnz x1, 0x1001bbdb8          ; 未完成则原样返回（x1 = state）
1001bbdac: adrp x8, 0x100b70000
1001bbdb0: add  x8, x8, #0x950
1001bbdb4: stlr x0, [x8]                 ; 写回缓存槽 0x100b70950
1001bbdb8: ldp  x29, x30, [sp, #0x10]
1001bbdbc: ldp  x20, x19, [sp], #0x20
```

判据三条：① `mov w0,#0xff` → `bl 0x1009727c4`（`_$s10Foundation4DateVMa`，GOT bind `0x100b196b8`）= 取 `Date` 元数据；② 紧接着 `bl 0x10097556c`（`_$sSqMa`）= 用该元数据造 `Optional<T>`（`Sq` = `Swift.Optional`）元数据；③ 单例缓存槽 `0x100b70950` + `stlr` 发布。⇒ **它返回的是 `Optional<Date>` 的 metadata，槽 12/26 的 `TypeLayout*` = `&Optional<Date>.VWT->size`**。

> 上一轮（r407c 的 `r387c_fov.classify`）把该本地函数误判为 `('extMa', '_$s7SwiftUI5ColorVMa')`（`ext_ma_sym` 只扫 `adrp/ldr GOT` 且符号以 `Ma` 结尾，恰好扫到函数体内 `0x100b…` 的 GOT 形态命中），于是把 `Optional<Date>` 当成 `SwiftUI.Color` = 8 B —— 这正是 312 vs 328 分歧的唯一来源。见 §三-1。

#### (d) 决定性一环：`Optional<Date> = 9`（不是 8）—— 本镜像内可实证 `Double` 无富余位

1. **`Optional<Double>` 的静态 `TypeLayout` 是 size 9 / stride 16**（直读二进制）：
   - `0x100994f18`：`size=9 stride=16 flags=0x0200007 align=8 xis=0`（`Metadata.duration: Double?`，desc `0x1009dd760` 第 26 字段）
   - `0x10099a7d0`：`size=9 stride=16 flags=0x0200007 align=8 xis=0`（`HTTPRequest.timeoutInterval: Double?`，desc `0x1009e0214` 第 4 字段）
   - 另有静态 metadata 侧反证：`Playback`（desc `0x1009e076c`，静态 metadata，`total=41 stride=48`）字段 `#2 rate: Double?` 的 FOV 差 = **9**（`r424b_staticproof.py` 输出 `('Double?','Playback','0x1009e076c',2,'rate',32,9,'total=41 stride=48')`）。
   - 对照：`Optional<String>`（`0x100980af0`）= 16（不增字节，靠 String 的 `0x7fffffff` 富余位），`Optional<Int>`（`0x100980b30`）= 9（增 1 B tag）⇒ **`Double` 与 `Int` 同级：0 富余位**。
2. **struct 的富余位规则**（`/tmp/rt_dl/Metadata.cpp:2937-2949`，`swift_initStructMetadata` 原文）：
   ```
   // We have extra inhabitants if any element does. Use the field with the most.
   unsigned extraInhabitantCount = 0;
   for (unsigned i = 0; i < numFields; ++i) {
     unsigned fieldExtraInhabitantCount = fieldTypes[i]->getNumExtraInhabitants();
     if (fieldExtraInhabitantCount > extraInhabitantCount)
       extraInhabitantCount = fieldExtraInhabitantCount;
   }
   layout.extraInhabitantCount = extraInhabitantCount;
   ```
   ⇒ `Date`（= 单 `Double` 的 struct）`extraInhabitantCount = 0`。
3. **`Optional<T>` 规则**（`/tmp/rt_dl/Enum.cpp:128-146` 原文）：
   ```
   size_t payloadSize = payloadLayout->size;
   unsigned payloadNumExtraInhabitants = payloadLayout->getNumExtraInhabitants();
   if (payloadNumExtraInhabitants >= emptyCases) { size = payloadSize; unused = payload - emptyCases; }
   else { size = payloadSize + getEnumTagCounts(...).numTagBytes; }
   ```
   `emptyCases = 1`，`payloadXis = 0` ⇒ `numTagBytes = 1` ⇒ **`size(Optional<Date>) = 8 + 1 = 9`、`stride = alignUp(9, 8) = 16`**。
4. ⇒ slot12/slot26 的 `TypeLayout*` 值 = `(size 9, stride 16, xis 0)` —— **与 `Optional<Int>` 的 `0x100980b30` 同构**（若 `_$sSqMa` 与 `Optional<Int>` 都落 9/16，FOV 累加才自洽，见 (e) 表的偏移链）。

#### (e) `Book` 27 字段表（`r424b_book27.py` 直出 + 人工按 (d) 修正 slot12/26 为 9）

| idx | 字段 | 类型（typeref 解码） | offset | size | align | 富余位 xis | 判据 |
|---|---|---|---|---|---|---|---|
| 0 | `id` | `Foundation.UUID` | 0 | 16 | 8 | 0 | slot0 `UUIDMa`→VWT+0x40（(c)） |
| 1 | `title` | `String` | 16 | 16 | 8 | 0x7fffffff | 静态 TL `0x100980aa8` |
| 2 | `author` | `String` | 32 | 16 | 8 | 0x7fffffff | 同上 |
| 3 | `intro` | `String` | 48 | 16 | 8 | 0x7fffffff | 同上 |
| 4 | `progress` | `Double` | 64 | 8 | 8 | 0 | `Bi64_WV`（(d)） |
| 5 | `fileSizeMB` | `Double` | 72 | 8 | 8 | 0 | 同上 |
| 6 | `importedAt` | `Foundation.Date` | 80 | 8 | 8 | 0 | `DateMa`→VWT+0x40（(c)）+ (d) |
| 7 | `lastReadAt` | `Foundation.Date` | 88 | 8 | 8 | 0 | 同上 |
| 8 | `openCount` | `Int` | 96 | 8 | 8 | 0 | `Bi64_WV` |
| 9 | `totalMinutes` | `Int` | 104 | 8 | 8 | 0 | 同上 |
| 10 | `longestSession` | `Int` | 112 | 8 | 8 | 0 | 同上 |
| 11 | `isFinished` | `Bool` | 120 | 1 | 1 | 254 | 静态 TL `0x100980ac0` |
| 12 | `finishedAt` | `Date?` | **128** | **9** | 8 | 0 | `0x1001bbd70`（(c)-6）+ (d) |
| 13 | `totalReadingSeconds` | `Int?` | **144** | 9 | 8 | 0 | 静态 TL `0x100980b30` |
| 14 | `legacyReadingSeconds` | `Int?` | **160** | 9 | 8 | 0 | 同上 |
| 15 | `rating` | `Int` | **176** | 8 | 8 | 0 | `Bi64_WV` |
| 16 | `review` | `String` | **184** | 16 | 8 | 0x7fffffff | 静态 TL `0x100980aa8` |
| 17 | `accentHex` | `UInt32` | **200** | **4** | 4 | 0 | `Bi32_WV`（`BuiltinTypes.def:39`） |
| 18 | `accent` | `SwiftUI.Color` | **208** | **8** | 8 | 指针型（≥1，外部 VWT 未直读） | `_$sBoWV`（`BuiltinTypes.def:54`） |
| 19 | `format` | `BookFormat`（desc `0x1009d9118`, enum） | **216** | **1** | 1 | 249 | 静态 TL `0x100980ba8` |
| 20 | `contentPath` | `String?` | **224** | 16 | 8 | 0x7ffffffe | 静态 TL `0x100980af0` |
| 21 | `originalContentPath` | `String?` | **240** | 16 | 8 | 0x7ffffffe | 同上 |
| 22 | `contentVersion` | `Int` | **256** | 8 | 8 | 0 | `Bi64_WV` |
| 23 | `fileSignature` | `String?` | **264** | 16 | 8 | 0x7ffffffe | 静态 TL `0x100980af0` |
| 24 | `textEncodingRawValue` | `UInt?` | **280** | 9 | 8 | 0 | 静态 TL `0x100980b30` |
| 25 | `readingOffset` | `UInt64?` | **296** | 9 | 8 | 0 | 同上 |
| 26 | `deletedAt` | `Date?` | **312** | **9** | 8 | 0 | 与 slot12 同一 `TypeLayout*` |
| — | **合计** | — | — | **`size = 321`**（`stride = 328`） | align 8 | — | `performBasicLayout`：`size`=321、`stride=alignUp(321,8)=328` |

**逐字段 FOV 递推校验**（`r424b_book27.py` 自动累加，修正 slot12/26=9 后）：
`[0, 16, 32, 48, 64, 72, 80, 88, 96, 104, 112, 120, 128, 144, 160, 176, 184, 200, 208, 216, 224, 240, 256, 264, 280, 296, 312]`，末字段 312 + 9 = 321 → **`size = 321 (0x141)`、`stride = alignUp(321,8) = 328 = 0x148`、`align = 8`**（`typeflags=1`，两个数都写在运行时生成的 VWT `+0x40/+0x48`）。
（对齐事件实测 8 处（`alignUp` 只在这 8 个位置产生填充）：`12`（121→128，+7）、`13`（137→144，+7）、`14`（153→160，+7）、`18`（204→208，+4，`UInt32`→`Color` 的 align 8）、`20`（217→224，+7）、`25`（289→296，+7）、`26`（305→312，+7）、末尾（321→328，+7）；其余各步 0 填充。用 `alignUp` 递推 27 步后累加和 = **321**（`layout.size`），`layout.stride` = 328。）

**typeref 原始字节**（`r399a_ty.py 1009d8f2c`，逐条 FieldRecord 的 mangled 流；`SR2` = `0x02` GOT 间接引用）：

```
 0 id                        sym02 → GOT 0x100b19738 bind=_$s10Foundation4UUIDVMn   flags=0x0
 1 title                     inline 'SS'   (53 53 00)                               flags=0x2
 2 author                    inline 'SS'
 3 intro                     inline 'SS'
 4 progress                  inline 'Sd'   (53 64 00)
 5 fileSizeMB                inline 'Sd'
 6 importedAt                sym02 → GOT 0x100b196c0 bind=_$s10Foundation4DateVMn
 7 lastReadAt                sym02 → 同
 8 openCount                 inline 'Si'
 9 totalMinutes              inline 'Si'
10 longestSession            inline 'Si'
11 isFinished                inline 'Sb'
12 finishedAt                sym02 → DateVMn + 'Sg'  (Date?)
13 totalReadingSeconds      inline 'SiSg'  (53 69 53 67 00)  → Int?
14 legacyReadingSeconds     inline 'SiSg' → Int?
15 rating                    inline 'Si'
16 review                    inline 'SS'
17 accentHex                 sym02 → GOT 0x100b1d7f0 bind=_$ss6UInt32VMn
18 accent                    sym02 → GOT 0x100b1bf70 bind=_$s7SwiftUI5ColorVMn
19 format                    sym02 → GOT 0x100b18008，fixup=('rebase',0x1009d9118) = enum BookFormat
20 contentPath               inline 'SSSg' → String?
21 originalContentPath       inline 'SSSg' → String?
22 contentVersion            inline 'Si'
23 fileSignature             inline 'SSSg'
24 textEncodingRawValue      inline 'SuSg' (53 75 53 67 00) → UInt?
25 readingOffset             sym02 → GOT 0x100b1d828 bind=_$ss6UInt64VMn + 'Sg' → UInt64?
26 deletedAt                 sym02 → DateVMn + 'Sg' → Date?
```

#### (f) `Optional<Book>` 的富余位结论（spare-bit）

- `Book` 的 `extraInhabitantCount` = 27 个 `TypeLayout` 的 `xis` 最大值（`Metadata.cpp:2937-2949`）= **`0x7fffffff`**（来自 4 个 `String` 字段的 `0x100980aa8`）。
- `Optional<Book>`：`emptyCases = 1 ≤ 0x7fffffff` ⇒ 走 `Enum.cpp:139-142` 的「不增字节」分支 ⇒ **`size(Optional<Book>) = 321`、`stride = 328`、`xis = 0x7ffffffe`，无需 tag 字节**（与 `Optional<String>` = 16 同型）。
- 结论：**`Optional<Book>` 不因 Optional 增字节；`Book?` 与 `Book` 同为 size 321 / stride 328**。⇒ `State<Book?>` 的 `_value` 占 0..320、`_location` 落在 alignUp(321,8)=328（见 §2-2）。

#### (g) 与 312（`0x138`）候选的差异定位（一句话）

`312 = 328 − 16` 的差完全来自 `Optional<Date>` 的两处（slot12/26）：把 `9` 误当 `8` 时，`12/26` 的 stride 位置上每个 8 B 少 1 B，两处各产生一次「跳过对齐」的错位，累计正好 −16（详见 §三-1 的逐步对照表）。

---

### 2-2 点名项 2：`BookTextSearchView`（desc `0x1009da400`）A..E 与 FOV 数值表

#### (a) 25 槽的实测来源（`r399a_symrun.py 1002acb30 1002acd18` + `r387c_fov.resolve_slot`）

| idx | 字段 | 类型 | size | align | TypeLayout 来源 |
|---|---|---|---|---|---|
| 0 | `book` | `Book` | **321**（size；stride 328）（本轮） | 8 | `VWT+0x40(local 0x1001bf3b0 = Book.Ma)` → Book 的 completer `0x1001bf3c4`（§2-1） |
| 1 | `textBlocks` | `[TextBlock]` | 8 | 8 | `_$sBbWV`（`Builtin.BridgeObject`，GOT `0x100b1c528`） |
| 2 | `settings` | `ReaderSettings` | 194 | 8 | 静态 TL `0x100987038`（`size=194 stride=200 flags=0x2030007`） |
| 3 | `currentReadingOffset` | `UInt64?` | 9 | 8 | 静态 TL `0x100987050`（`9/16 xis=0`） |
| 4 | `initialQuery` | `String` | 16 | 8 | 静态 TL `0x100986eb8` |
| 5 | `initialQueryID` | `UUID` | 16 | 8 | `_$s10Foundation4UUIDVMa` → VWT+0x40 |
| 6 | `onSelectResult` | `() -> Void` | 16 | 8 | `_$syycWV`（厚函数） |
| 7 | `onEditResult` | `() throws -> Void` | 16 | 8 | 同上 |
| 8 | `_dismiss` | `Environment<DismissAction>` | **B = 未证实** | 8 | `VWT+0x40(local 0x100077fe4)`（泛型 metadata helper，VWT 在 SwiftUI dylib） |
| 9 | `_searchFocused` | `FocusState<Bool>` | 17 | 8 | 静态 TL `0x100986fc8`（`size=17 stride=24 flags=0x010007 xis=0x7ffffffe`） |
| 10 | `_inputDraft` | `State<BookSearchInputDraft>` | 16 | 8 | 静态 TL `0x100986eb8` ⇒ `sizeof(BookSearchInputDraft) ≤ 8` |
| 11 | `_queryIsEmpty` | `State<Bool>` | 16 | 8 | 静态 TL `0x100986fb0` |
| 12 | `_results` | `State<[BookTextSearchResult]>` | 16 | 8 | `0x100986eb8` |
| 13 | `_workingBook` | `State<Book?>` | **C = 336**（本轮） | 8 | `VWT+0x40(local 0x10027bd04)` = State.Ma 特化（运行时构造）→ 本轮用规则闭合 |
| 14 | `_workingTextBlocks` | `State<[TextBlock]?>` | 16 | 8 | 静态 TL `0x100986fb0` |
| 15 | `_isSearching` | `State<Bool>` | 16 | 8 | 同上 |
| 16 | `_editMessage` | `State<String?>` | 24 | 8 | 静态 TL `0x100987068`（`24/24 flags=0x2010007 xis=0x7ffffffe`） |
| 17 | `_searchTask` | `State<Task<Void,Never>?>` | 16 | 8 | `0x100986fb0` |
| 18 | `_appliedInitialQueryID` | `State<UUID?>` | **D = 32**（本轮） | 8 | `VWT+0x40(local 0x10027bd04)` |
| 19 | `_searchedQuery` | `State<String>` | 24 | 8 | 静态 TL `0x100987080` |
| 20 | `_userSubmittedSearch` | `State<Bool>` | 16 | 8 | `0x100986fb0` |
| 21 | `_pendingEdit` | `State<PendingTXTEdit?>` | **E = 496**（本轮） | 8 | `VWT+0x40(local 0x10027bd04)` |
| 22 | `_editPreviewTask` | `State<Task<Void,Never>?>` | 16 | 8 | `0x100986fb0` |
| 23 | `_isApplyingEdit` | `State<Bool>` | 16 | 8 | 同上 |
| 24 | `_searchViewIsVisible` | `State<Bool>` | 16 | 8 | 同上 |

#### (b) A / C / D / E 的闭合链

- **A = 321（stride 328）**：idx0 的 `TypeLayout*` = `&Book.VWT->size`（通过 `bl 0x1001bf3b0` 取 Book 的单例 metadata）；Book 的 `size` 由 §2-1 的 27 槽 `swift_initStructMetadata` 累加 = **321**（`layout.size`）、`layout.stride` = 328。**闭合**。
- **C = 336**：`State<T>` 布局规则（补证20 定案，`_value: T` @0 + `_location` 类引用 8 B @`alignUp(size(T),8)`，总 = `alignUp(size(T),8)+8`；本轮用 5 个静态 `State<…>` 记录复核无误：`State<Bool>`=16、`State<String>`=24、`State<String?>`=24、`State<[X]>`=16、`State<Task?>`=16）。`T = Book?`，`size(Optional<Book>) = 321`（§2-1(f)）⇒ `C = alignUp(321,8) + 8 = 328 + 8 = 336`。**闭合**。
- **D = 32**：`T = UUID?`，`UUID` xis=0（16 B 全由 16 个 `UInt8` 组成）⇒ `Optional<UUID>` = 17（`Enum.cpp:145` 的 tag 字节分支）⇒ `alignUp(17,8) + 8 = 24 + 8 = 32`。**闭合**（与补证37 的强推断一致，本轮升级为规则+链闭合）。
- **E = 496**：`T = PendingTXTEdit?`。`PendingTXTEdit`（desc `0x1009da38c`, flags `0x10051` 也是惰性, 6 字段, completer `0x1002a11c4`）本轮重算（`r424b_book27.py 1009da38c`，`Book` 用 size 321 / stride 328）：

  | idx | 字段 | 类型 | offset | size |
  |---|---|---|---|---|
  | 0 | `id` | `UUID` | 0 | 16 |
  | 1 | `book` | `Book` | 16 | **321**（stride 328） |
  | 2 | `query` | `String` | 344 | 16 |
  | 3 | `replacement` | `String` | 360 | 16 |
  | 4 | `result` | `BookTextSearchResult?` | 376 | **97**（`Optional` 增 1 B：`BookTextSearchResult` xis=0，`_$sSqMa` 动态路径） |
  | 5 | `matchCount` | `Int` | 480 | 8 |
  | — | 合计 | — | 321… | **size = stride = 488**（473 → align8 480 + 8 = 488） |

  `PendingTXTEdit` 的 xis = max(其字段) = `0x7fffffff`（含 `Book`/`String`）⇒ `Optional<PendingTXTEdit>` = 488 无 tag ⇒ `E = alignUp(488,8)+8 = 496`。**闭合**。

  > 口径说明：C/D/E 的**类型名**取自 `BookTextSearchView` 的 FieldDescriptor `0x100aa7314` 解码流（`State<Book?>` / `State<UUID?>` / `State<PendingTXTEdit?>`，补证37 §2-2(e) 已闭合），**不依赖**「`0x10027bd04` 是 `State<T>` 的 Ma 特化」这条标签；本轮复核该函数 body 是通用「缓存槽 + `bl 0x10002610c` + `blr x19` 回调 + `stlr`」形态（`r396b_seq.py 10027bd04 10027bd70`），体内未出现 State 类型名，故该标签沿用补证37、保留为**推断**（不影响 C/D/E 的数值）。
  （上一轮 `r424b_book27.py` 用旧的 A=312 会得 472 / 480；本轮 Book size 321 ⇒ 488。）

#### (c) B 为什么仍未证实（已排除的路径，不再投入）

**5 个非静态槽的槽值原文**（`r387c_fov.emulate(0x1002acb30)` 直出，`F._s(slot)`）：

```
idx0  ('vwt40', ('md', 4305293100))                     ; = Book desc 0x1009d8f2c；解析 → Book 的 completer 0x1001bf3c4 → size 321（stride 328）
idx8  ('vwt40', ('md', ('MaOver', None, '_$s7SwiftUI11EnvironmentV7ContentOMa',
                        ('got', 4306611280, '_$s7SwiftUI13DismissActionVMa', None))))
      ; ⇒ 运行时的「Environment<DismissAction>.Content」枚举 metadata（构造参数 = DismissAction 的 Ma）
idx13 ('vwt40', ('md', ('extMa', 'fn 0x10027bd04')))    ; State<Book?> 的 Ma 特化（本地函数）
idx18 ('vwt40', ('md', ('extMa', 'fn 0x10027bd04')))    ; State<UUID?>      同
idx21 ('vwt40', ('md', ('extMa', 'fn 0x10027bd04')))    ; State<PendingTXTEdit?> 同
```

⇒ **三条独立信息都指向「B 的布局 = `Environment<DismissAction>.Content` 2-case 枚举在 SwiftUI dylib 内的 VWT 的 `size` 字段」**（idx8 不是直接取 `Environment` 的 VWT，而是取它的 `Content` 枚举；这与补证22 见证到的 `swift_getEnumCaseMultiPayload`（2 case）完全吻合）。

| 已排除路径 | 排除依据 |
|---|---|
| 找 `Environment<DismissAction>` 的静态 `TypeLayout` 记录 | idx8 的槽值 = `VWT+0x40`（`r399a_symrun` 输出 `sp+0x48 VWT+0x40(local 0x100077fe4)`），该 `VWT` 由 `bl 0x100077fe4` 在**运行时**取。`0x100077fe4` 本轮实读（`r396b_seq.py 100077fe4 100078070`）= 「缓存 + 双层调用」helper：`ldr x0,[x1]; cbz x0,→; mov x1,#0; b end` / 慢路径 `mov w0,#0xff; blr x2`（内层 Ma）→ `mov x1,x0; mov x0,x20; blr x19`（外层构造回调）→ `cbnz x1` → `stlr x0,[x21]`（写缓存槽）；描述符 `_$s7SwiftUI11EnvironmentVMn` / `_$s7SwiftUI13DismissActionVMn` 皆是 **GOT bind 到 SwiftUI dylib**（补证23 §3.4 已把该路径钉死为不可静态读），镜像内 0 字节。（同型但不同族的一枚：`0x10027bd04` = `State<T>` 的 Ma 特化，body 走 `bl 0x10002610c` + `blr x19`，见 `r424b_book27.py 1009da38c` 的 `('md', 4305293100)` 等槽。） |
| 用别的 View 结构体的静态偏移反推 | `EbookReaderView`（desc `0x1009d7d74`，70 字段）里 `#9 _dismiss` 的 24 B 是**推断值**（`PDF与Markdown-补证22.md:216/406`：`0x1000a5e60..0x1000a5ef0` 的 `swift_getEnumCaseMultiPayload` + `cmp w0,#0x1` + `blr x8` 见证只给出「2 case 枚举、case0=KeyPath 类引用 8 B、case1=DismissAction 载荷走 VWT copy」），其「新偏移」表是由 size 累加**重算**出来的（同文 §4.1），**不是实测偏移** ⇒ 不能反推 B。 |
| `_$s7SwiftUI11EnvironmentV` 的 `wrappedValue` 调用点量宽 | `Environment<Value>.wrappedValue` 只把「结构体地址」当 `self` 传入（`x0 = &_dismiss`），不暴露 `sizeof`。 |
| 从 `swift_getKeyPath` / `Content` 枚举布局算 | `Environment<Value>.Content` 是 `@frozen enum { case key(KeyPath<EnvironmentValues, Value>); case value(Value) }`（补证22 §三 已录 `0x1009834f0` 记录解码 = `Environment.Content y DismissAction`）：`size = max(8, size(DismissAction))(+tag)`，而 `DismissAction` 自身布局同样在 SwiftUI dylib ⇒ 断链。 |

**候选与分支**：`B ∈ {8, 16, 17, 24}`，**4 个候选、无一可在本镜像内证**（下表给各来源与排除到「候选」为止的理由）：

| 候选 | 来源（in-repo） | 形态推导 | 是否可证 |
|---|---|---|---|
| **8** | `设置应用链专项-补证38.md` §二.1.3 把 `ReaderNoteEditor._dismiss` 记成 8（`0x88`，随后 `_inputFocused` 0x90） | 若 `Content` 2 case 的公共富余位够用（KeyPath 为类引用 8 B；`DismissAction` 若亦为单指针 8 B）→ 无 tag 字节，8 | ✘ `ReaderNoteEditor` 的 0x88/0x90 是**由 0x70+0x18 递推**得来（该文 §二.1.3「写点 + FOV 索引反算」只反算了**索引** 7/8，不是字节值）⇒ 不能反证 |
| **16** | 若 `DismissAction` 载荷 = 16 B（如 `(() -> Void)?`）且标签塞进富余位 | `size = max(KeyPath 8, DismissAction 16) = 16` | ✘ |
| **17** | 同 16 但**无**公共富余位可用 ⇒ 16 + 1 B tag = 17、stride 24（本镜像同型实例：`FocusState<Bool>` 静态 TL `0x100986fc8` = `size=17 stride=24`） | — | ✘ |
| **24** | `PDF与Markdown-补证22.md` §3.1 #9 推断 24（`0x1000a5e60..0x1000a5ef0` 见证到 2-case、`swift_getEnumCaseMultiPayload`、case1 走 VWT copy） | 若 `DismissAction` 载荷 16 B 且对齐到 8 后取 24 | ✘（该文自标「推断」） |

**判据（任一条即可定案）**：① lldb 在 `0x1002accf0` 之前（`bl 0x1002acb30` 之后，idx8 槽在 `sp+0x48`）读 `register read x8` 后 `memory read -fx -s8 -c4 $x8` 得 `{size, stride, flags, xis}`；② Xcode `MemoryLayout<SwiftUI.Environment<DismissAction>>.size`；③ 在 `0x10036698c`（`ReaderNoteEditor` 构造者，`ldrsw x20,[x21,#0x2c]` = FOV[7] 之后）读 `x20` 实值即 `_dismiss` 的偏移（配 `_inputFocused` 的 FOV[8] 实值，两值之差即 B）。

#### (d) FOV 数值表（`r424b_btsv.py` 直出；主表 `B=24`，另给 8/16/17 三分支）

**四分支汇总**（`r424b_btsv.py`，同一 24 槽 size 向量只换 idx8 的 B）：

| B | `size = stride` | FOV（25 项） |
|---|---|---|
| **8** | **1720** | `[0, 328, 336, 536, 552, 568, 584, 600, 616, 624, 648, 664, 680, 696, 1032, 1048, 1064, 1088, 1104, 1136, 1160, 1176, 1672, 1688, 1704]` |
| **16** | **1728** | `[0, 328, 336, 536, 552, 568, 584, 600, 616, 632, 656, 672, 688, 704, 1040, 1056, 1072, 1096, 1112, 1144, 1168, 1184, 1680, 1696, 1712]` |
| **17** | **1736** | 与 B=24 **逐项相同**（`alignUp(616+17,8) = alignUp(616+24,8) = 640`） |
| **24** | **1736** | `[0, 328, 336, 536, 552, 568, 584, 600, 616, 640, 664, 680, 696, 712, 1048, 1064, 1080, 1104, 1120, 1152, 1176, 1192, 1688, 1704, 1720]` |

⇒ **可判别性**：B=8 / B=16 各自独立；**B=17 与 B=24 在全部 25 个 FOV 槽上等价**（只在 size 上也等价 = 1736），故「24 推断」与「17」在后续用 FOV 槽做反查时**不可区分、也无需区分**。

**主表：B = 24**（与补证22 推断一致）→ `size = stride = 1736 = 0x6c8`

| idx | 字段 | offset | size |
|---|---|---|---|
| 0 | `book` | **0** (0x000) | 321 |
| 1 | `textBlocks` | **328** (0x148) | 8 |
| 2 | `settings` | **336** (0x150) | 194 |
| 3 | `currentReadingOffset` | **536** (0x218) | 9 |
| 4 | `initialQuery` | **552** (0x228) | 16 |
| 5 | `initialQueryID` | **568** (0x238) | 16 |
| 6 | `onSelectResult` | **584** (0x248) | 16 |
| 7 | `onEditResult` | **600** (0x258) | 16 |
| 8 | `_dismiss` | **616** (0x268) | **B=24** |
| 9 | `_searchFocused` | **640** (0x280) | 17 |
| 10 | `_inputDraft` | **664** (0x298) | 16 |
| 11 | `_queryIsEmpty` | **680** (0x2a8) | 16 |
| 12 | `_results` | **696** (0x2b8) | 16 |
| 13 | `_workingBook` | **712** (0x2c8) | **336** |
| 14 | `_workingTextBlocks` | **1048** (0x418) | 16 |
| 15 | `_isSearching` | **1064** (0x428) | 16 |
| 16 | `_editMessage` | **1080** (0x438) | 24 |
| 17 | `_searchTask` | **1104** (0x450) | 16 |
| 18 | `_appliedInitialQueryID` | **1120** (0x460) | **32** |
| 19 | `_searchedQuery` | **1152** (0x480) | 24 |
| 20 | `_userSubmittedSearch` | **1176** (0x498) | 16 |
| 21 | `_pendingEdit` | **1192** (0x4a8) | **496** |
| 22 | `_editPreviewTask` | **1688** (0x698) | 16 |
| 23 | `_isApplyingEdit` | **1704** (0x6a8) | 16 |
| 24 | `_searchViewIsVisible` | **1720** (0x6b8) | 16 |
| — | 合计 | — | **1736** |

**其余分支（B=8 / B=16 / B=17）** 见本节开头「四分支汇总」表：`B=8 → size 1720`、`B=16 → 1728`、`B=17 → 1736` 且 FOV 与 B=24 完全相同。

**符号式（与补证37 §2-2(f) 表等价，A=321/C=336/D=32/E=496 代入；`A` 此处按 size 口径，`alignUp(A,8)=328`）**：`idx0..8 = [0, A, A+8, A+208, A+224, A+240, A+256, A+272, A+288] = [0,328,336,536,552,568,584,600,616]`；`idx9 = alignUp(A+288+B, 8)`；其后按 §2-2(b) 的 size 向量累加（`+C` 于 idx14、`+D` 于 idx19、`+E` 于 idx22 起）。总 `size = offs[24] + 16`：`B∈{17,24}` ⇒ `offs[9]=640`、`size=1736`（= `A+B+C+D+E+520`）；`B=16` ⇒ `offs[9]=632`、`size=1728`；`B=8` ⇒ `offs[9]=624`、`size=1720`。

**独立复核：与 `BookTextSearchView.body` 的 5 个读点是否相容**
`body`（`0x1002ada84..0x1002ae908`）里 md 寄存器 x22 的 5 处 `ldrsw`（补证37 §2-2(g)）读的 `index = (off−0x10)/4` = 2 / 5 / 21 / 22 / 23。它们只取决于 **FOV 槽位序号**（FOV 数组在 metadata 里按字段序号排，与 size 无关），因此本轮 size 修正**不影响**这 5 条闭合结论。数值上仍自洽：idx21 的 `_pendingEdit`（State<PendingTXTEdit?> 496 B）位于 0x4a8，`add x20,x25,x19` 取址后只做 16 B (`ldp`) + 1 B (`ldrb`) 的 State 头访问，与 size 无关。

---

### 2-3 点名项 3：outlined 助手符号名（复核，一行结论）

```
$ llvm-nm -C Payload/txt-reader.app/txt-reader | wc -l            → 3262
$ llvm-nm -C Payload/txt-reader.app/txt-reader | rg -i outlined    →  1
                 U _kCGPDFOutlineDestination
$ llvm-nm    Payload/txt-reader.app/txt-reader | rg -i outlined    →  1（同一条，Undefined，Quartz 符号）
```

**结论（一行）**：全符号表 3262 条里唯一含 `Outline` 的命中是 Undefined `_kCGPDFOutlineDestination`（CoreGraphics PDF 符号），IRGen outlined 值操作（`0x1002c7a18` / `0x10002992c` / `0x100029998` / `0x100029c5c` 及同家族）的符号名**不在符号表**（`PrivateLinkage`/`linkonce_odr` 已被 strip）⇒ **不可得，未证实；语义结论不受影响（已由 VWT 槽位 + Outlining.cpp ABI 闭合）。**

---

## 三、更正

### 更正-1【主】`r407c_mi1fov.json` 的 `Book` 条目（`size=312`, `fov=[0,16,…,304]`）**作废，改判 `size = 321 (0x141)`、`stride = 328 (0x148)`**

- 旧值来源：`r407c_mi1fov.py` 调 `r387c_fov.emulate(0x1001bf3c4)` + `resolve_slot`，把 slot12/26 的槽值 `('vwt40', ('md', ('extMa','_$s7SwiftUI5ColorVMa')))`（`r387c_fov.py:212 ext_ma_sym` 扫到 `bl 0x1001bbd70` 函数体里的 `adrp/ldr GOT` 形态、且符号以 `Ma` 结尾）当作 `SwiftUI.Color`，取 `EXT_SIZE['_$s7SwiftUI5ColorVMn'] = (8,8)` ⇒ `Optional<Date>` 被当成 **8 B** / xis 有富余位。
- 真身（§2-1(c)-6）：`0x1001bbd70` 是**本地**的 `Optional<Foundation.Date>` 缓存式 metadata 访问器（`mov w0,#0xff; bl 0x1009727c4 _?s10Foundation4DateVMa` → `bl 0x10097556c _?sSqMa` → `stlr` 到 `0x100b70950`）。
- 定量差异（两套 FOV 逐个对照）：

| idx | 字段 | 旧(312) offset | **新(328) offset** | Δ | 原因 |
|---|---|---|---|---|---|
| 0–11 | 同 | 0…120 | 0…120 | 0 | 两套一致（均 121 结束） |
| 12 | `finishedAt` (`Date?`) | 128 | 128 | 0 | 起点同（align8(121)=128） |
| 13 | `totalReadingSeconds` (`Int?`) | 136 | **144** | +8 | 旧把 12 后当 136（128+8，8 B 无 tag）；**实为 128+9=137 → align8 = 144** |
| 14 | `legacyReadingSeconds` (`Int?`) | 152 | **160** | +8 | 顺延 |
| 15 | `rating` (`Int`) | 168 | **176** | +8 | 顺延 |
| 16 | `review` (`String`) | 176 | **184** | +8 | 顺延 |
| 17 | `accentHex` (`UInt32`) | 192 | **200** | +8 | 顺延 |
| 18 | `accent` (`SwiftUI.Color`) | 200 | **208** | +8 | 顺延（align8(204)=208） |
| 19 | `format` (`BookFormat` 1 B) | 208 | **216** | +8 | 顺延 |
| 20 | `contentPath` (`String?`) | 216 | **224** | +8 | 顺延（align8(217)=224） |
| 21 | `originalContentPath` | 232 | **240** | +8 | 顺延 |
| 22 | `contentVersion` (`Int`) | 248 | **256** | +8 | 顺延 |
| 23 | `fileSignature` (`String?`) | 256 | **264** | +8 | 顺延 |
| 24 | `textEncodingRawValue` (`UInt?`) | 272 | **280** | +8 | 顺延 |
| 25 | `readingOffset` (`UInt64?`) | 288 | **296** | +8 | 顺延 |
| 26 | `deletedAt` (`Date?`) | 304 | **312** | +8 | 顺延 |
| — | **size / stride** | **312 / 312** | **321 / 328** | **+9 / +16** | 末字段 26 由 8→9 B：`size` = 旧 312（=304+8）→ 新 321（=312+9）；`stride` = 旧 alignUp(312,8)=312 → 新 alignUp(321,8)=328；且 8→9 使 13/14 处的两次 8 B 对齐各 +8 |

- ⇒ **`size = 321 = 0x141`、`stride = 328 = 0x148`、`align = 8`**，与补证35/36 的 `0x148`（主）候选一致；**`0x138`（次）证伪**。

### 更正-2 补证37 §四-1 的「6 个外部/本地未知」清单：6 项全部落定，且 `local 0x1001bbd70` 的归属要改写

| 补证37 措辞 | 本轮定案 |
|---|---|
| `UUID` | **16 / align 8 / xis 0**（Foundation `uuid_t`；slot0 `bl 0x100972824 _?s10Foundation4UUIDVMa`） |
| `Date` | **8 / align 8 / xis 0**（Foundation `Date` = 单 `Double`；slot6/7 `bl 0x1009727c4 _?s10Foundation4DateVMa`） |
| `Bi64` | **8 / align 8**（`_?sBi64_WV`，`BuiltinTypes.def:41`；用于 `Double`/`Int` 共 7 槽） |
| `Bi32` | **4 / align 4**（`_?sBi32_WV`，`BuiltinTypes.def:39`；slot17 `UInt32`） |
| `BoWV` | **8 / align 8**（`_?sBoWV` = `Builtin.NativeObject`，`BuiltinTypes.def:54`；slot18 `accent: SwiftUI.Color`） |
| `local 0x1001bbd70` | **`Optional<Foundation.Date>` 的本地缓存式 metadata 访问器**（不是 `SwiftUI.Color`！`0x1001bf448 bl 0x1001bbd70`，体内 `Date.Ma` + `_?sSqMa` + 缓存槽 `0x100b70950`）⇒ `Optional<Date>` = **9 / stride 16 / xis 0** |

（补证37 §四-1 原话「余下 6 个是外部/本地未知（`UUID` / `Date` / `Bi32` / `Bi64` / `BoWV` / `local 0x1001bbd70`）」——注意其中 `local 0x1001bbd70` 当时在 `r399a_symrun` 里也是按「未知」记的，本轮把它的函数体读通后定为 `Optional<Date>` 的 Ma，与 `Date` 是不同的槽。）

### 更正-3 补证37 §2-2(f) 末尾的强推断「`C = A+16`（若 Book 无富余位 ⇒ `Optional<Book>` = A+1）」→ **反过来成立**

- `Book` 有富余位（`0x7fffffff`，来自 `String` 字段）⇒ `Optional<Book>` = size 321 / stride 328（无 tag 字节）⇒ **`C = alignUp(321,8)+8 = 336`**（按 stride 口径 = `A_stride+8`，不是 `A+16`）。
- 一般化规则（供后续复用，均由 `Metadata.cpp:2937-2949` + `Enum.cpp:128-146` + 静态 TL 实测支撑）：
  `State<T>` = `alignUp(size(T) + (xis(T)==0 ? 1 : 0), 8) + 8`；`Optional<T>` = `size(T) + (xis(T) ≥ 1 ? 0 : 1)`。
  本镜像实测对照：`T=Book`(xis 0x7fffffff)→`State<Book?>`=336；`T=UUID`(xis 0)→`State<UUID?>`=32；`T=PendingTXTEdit`(xis 0x7fffffff)→`State<PendingTXTEdit?>`=496；`T=Bool`(xis 254)→`State<Bool>`=16（`0x100986fb0`）；`T=String`(xis 0x7fffffff)→`State<String>`=24（`0x100987080`）、`State<String?>`=24（`0x100987068`）。

### 更正-4 派生量（凡是以「A=312 / PendingTXTEdit=472 / C=328」为输入的表/结论都要跟着改）

| 量 | 旧（312 口径） | **新（328 口径）** |
|---|---|---|
| `A = size(Book)`（size / stride） | 312 / 312 | **321 / 328** |
| `C = size(State<Book?>)` | 328（A+16 推断） | **336** |
| `PendingTXTEdit` size/stride | 472（`r424b_book27.py 1009da38c` 用旧 A 时）；补证31 只解到字段序 | **488**（`result` 97 → 480 → +8） |
| `E = size(State<PendingTXTEdit?>)` | `alignUp(size+1,8)+8`（符号式） | **496** |
| `BookTextSearchView` size/stride | `A+B+C+D+E+520`（符号式） | **`1712 + B` 仅当 B∈{17,24} 成立**；实测四分支：**B=8 ⇒ 1720、B=16 ⇒ 1728、B=17/24 ⇒ 1736**（`size = offs[24] + 16`，偏移表见 §2-2(d)） |
| `Book` FOV | `[0,16,…,304]` | `[0,16,32,48,64,72,80,88,96,104,112,120,128,144,160,176,184,200,208,216,224,240,256,264,280,296,312]` |

（补证31 §2-1 记录的 `PendingTXTEdit.replacement` 读点 `ldrsw x10,[x10,#0x1c]` → `(0x1c−0x10)/4 = 3` 与「#3 = replacement」仍成立：本轮 FOV 序号 3 = `replacement`、偏移 360；FOV 槽内容与 size 无关，故旧结论不受影响。）

### 更正-5 工具层（供后续复用）

1. **`r387c_fov.py::classify()` 的判定序坑**：`ext_ma_sym(a)`（扫 `adrp + ldr xN,[xN,#imm]` 且符号以 `Mn` 结尾）在 `('localMa', desc)` 之前还是之后决定了 `0x1001bbd70` 的归类。本轮实况：该本地访问器内含 `adrp x8,0x100b70000; ldr x0,[x8,#0x950]`（缓存槽）+ `mov w0,#0xff; bl <ext Ma>`，`ext_ma_sym` 扫描 `ldr` 时读到 GOT 形态并命中后文另一个 `Ma` 符号 ⇒ 误判 `extMa SwiftUI.Color`。
   **建议规则**：先按「`bl` 目标的函数体形态」分类——凡形如 `stp …; adrp x8; ldr x0,[x8,#imm]; cbz; mov w0,#0xff/#0x13f; bl <xxxMa>; … bl _$sSqMa` 的**本地**函数一律记为 `localMaOptional<X>`（X = 内层 `bl` 的 `xxxMa`），`TypeLayout` 走「`Optional<X>` = size(X)+1（xis(X)==0）/ size(X)（xis>0）」；不得按函数体内出现的第一个 GOT `Ma` 命名。
2. `r399a_symrun.py` 对 `0x1001bbd70` 的标签 `VWT+0x40(local 0x1001bbd70)` 是**正确**的（它按「本地函数 → 返回值即 metadata」记），缺的只是「该本地函数返回的是哪种 Optional」这一步；本轮补上。
3. `TypeLayout` 24 B 记录与 `ValueWitnessTable+0x40` 同构（`{size@+0x40, stride@+0x48, flags@+0x50, xis@+0x54}`）——解释并确认了 completer 里 `VWT+0x40` 直接当 `TypeLayout*` 用的既有做法；静态记录直读示例（本轮读取的原始 4 元组）：

```
0x100980aa8  size=16 stride=16 flags=0x010007 align=8 xis=0x7fffffff   (String)
0x100980ac0  size=1  stride=1  flags=0x200000 align=1 xis=254          (Bool)
0x100980af0  size=16 stride=16 flags=0x2210007 align=8 xis=0x7ffffffe  (String?)
0x100980b30  size=9  stride=16 flags=0x0200007 align=8 xis=0           (Int? / UInt? / UInt64?)
0x100980ba8  size=1  stride=1  flags=0x200000 align=1 xis=249          (BookFormat)
0x100994f18  size=9  stride=16 flags=0x0200007 align=8 xis=0           (Double?)
0x10099a7d0  size=9  stride=16 flags=0x0200007 align=8 xis=0           (Double?)
0x100986fc8  size=17 stride=24 flags=0x010007 align=8 xis=0x7ffffffe   (FocusState<Bool>)
0x100987038  size=194 stride=200 flags=0x2030007 align=8 xis=0x7fffffff (ReaderSettings)
0x100987050  size=9  stride=16 flags=0x0200007 align=8 xis=0           (UInt64?)
0x100987068  size=24 stride=24 flags=0x2010007 align=8 xis=0x7ffffffe  (String? 的 State)
0x100987080  size=24 stride=24 flags=0x2010007 align=8 xis=0x7fffffff  (String 的 State)
```

### 更正-7【口径】`Book` 的 `size` 与 `stride` 是两个数：**`size = 321 (0x141)`、`stride = 328 (0x148)`**（此前草稿/上行曾写成「`size = stride = 328`」，本轮在补读 `performBasicLayout` 后统一订正）

- **依据**：`/tmp/rt_dl/Metadata.cpp:2351` `layout.size = size;`（= 27 字段 size 逐项累加和，未做尾部对齐 = 321）与 `:2359` `layout.stride = std::max(size_t(1), roundUpToAlignMask(size, alignMask));`（= alignUp(321,8) = 328）；`swift_initStructMetadata`（`:2924` 起）末尾 `vwtable->publishLayout(layout)`（`:2954`），因此运行时 VWT 的 `+0x40 = 321`、`+0x48 = 328`、`+0x50 flags`（align = 8）。
- **为什么 FOV 不受影响**：`performBasicLayout`（`:2321-2346`）的字段落位用的是 `size = roundUpToAlignMask(size, eltLayout->flags.getAlignmentMask())` 然后 `size += eltLayout->size` 与 `setOffset(i, elt, size)` —— 字段起点按**对齐后**偏移记（idx1 = alignUp(321,8) = 328），故 §2-1(e) 的 27 个 FOV 数值与 §2-2(d) 的 25 个 FOV 数值**全部不变**。
- **对 A/C/D/E 的影响**：`A = size(Book) = 321`（`stride` 328，补证35/36 的「stride 候选 0x148」仍成立）；`C = size(State<Book?>) = alignUp(321,8) + 8 = 336`（不变）；`D = 32`、`E = 496`（不变，`PendingTXTEdit` 的 `size` 恰为 488，无尾填充）。
- **对脚本**：`r424b_book27.py` 同时打印 `size=`（未填充）与 `stride=`（对齐后）；`r424b_btsv.py` 的每个 size 向量项都是 `TypeLayout.size`，累加完再取 `stride = alignUp(size, align)`（脚本对 BookTextSearchView 的 25 槽里只有 idx0 的 321 与 idx3/idx9/idx17 的 9/17/4 不是 8 的倍数）。

### 更正-6 补证35/36 的口径细化：`Book` 的 `flags 0x10051` 是「含 resilient 字段」的直接后果

`Book` 含 `UUID` / `Date` / `SwiftUI.Color`（均为外部模块 resilience 类型，`TypeLayout` 只能取 `VWT+0x40`）与 `Optional<Date>`（`_?sSqMa` 现造）⇒ 布局不能在编译期定死 ⇒ `typeflags = 1`（SingletonMetadataInitialization）。这与 `r424b_staticproof.py` 的扫描结果互相印证：**全部静态 metadata 的 struct（`static_vwt` 可解）里没有任何一个含 `Date` / `Date?` / `UUID` / `Color` 字段**（该脚本输出 274 行里 `Date/UUID/Color` 命中 = 0），即「含这些类型的 struct 都被降级为惰性 completer」。同一扫描里 `Double?` 命中 10 条（`Contributor.position` / `EbookLocation.chapterFraction` / `Link.bitrate` / `Link.duration` / `Locations.progression` / `Locations.totalProgression` / `Playback.duration` / `Playback.elapsedTime` / `Playback.rate` / `ReaderCurlTempo.lastTap`），末字段处可直读 size 的一条 = `Playback.rate` **9**（`total=41 = 32+9`），另两条由静态 `TypeLayout` 直读 9/16（`0x100994f18` / `0x10099a7d0`）。`Date`/`Date?`/`UUID`/`Color` 命中 **0**（文档内 274 条命中里一条都没有）。

---

## 四、未证实

1. **`B = size(Environment<DismissAction>)`（`BookTextSearchView` idx8）** — **未证实**，候选 `{8, 16, 17, 24}`（各候选来源与「为什么只是候选」见 §2-2(c)；`ReaderNoteEditor` 侧的 8 与 `补证22` 的 24 都建立在递推/推断上，不能互证）。其中 `B=17` 与 `B=24` 在 25 个 FOV 槽 + 总 size 上**完全等价**（1736）。
   - 已排除路径见 §2-2(c)：静态 `TypeLayout` 不在镜像（VWT + 描述符均在 SwiftUI dylib）；由 `EbookReaderView` 的 24 不能反推（那是**由 size 累加重算**的偏移表，非实测；其 24 本身标「推断」）；`wrappedValue` 调用不暴露 size；`Environment<DismissAction>.Content` 枚举布局又依赖 `DismissAction`（同样在 dylib）。
   - 判据：① lldb 断在 `0x1002accf0`（`bl 0x100976fb8 swift_initStructMetadata` 之前）读 `sp+0x48`（idx8 槽）所指 24 B：`register read x8`（该槽已在 `x3` 指向的 `fieldTypes` 数组里）→ `memory read -fx -s8 -c4 $x8` 得 `{size, stride, flags, xis}`；② Xcode `MemoryLayout<SwiftUI.Environment<DismissAction>>.size`（若为 13–16 区间则 `DismissAction` 8 B 且 tag 进位，24 则是 16 B 载荷 + tag）。
   - 影响面：只影响 `BookTextSearchView` idx8 之后全部偏移的**整体平移 B 值**（表见 §2-2(d) 四分支）与其总 size（1720 / 1728 / 1736 三档）。

2. **`Date = 8`（进而 `Date? = 9`）的最后一环是外部 ABI 依赖，不是本镜像内的字面证据**（本轮已把可证的部分证到极限）：
   - 本镜像内**已证**：`Double` 无富余位（`Optional<Double>` 静态 TL = 9/16，`0x100994f18` / `0x10099a7d0` + `Playback.rate` 实测 9）；struct 富余位 = 各字段最大值（`Metadata.cpp:2937-2949`）；`Optional<T>` 无富余位时 +1 tag 字节（`Enum.cpp:128-146`）。
   - **未在本镜像内直证**：`Foundation.Date` 的存储 = 单一 `Double`（Foundation ABI：`Date { var _timeIntervalSinceReferenceDate: TimeInterval }`，且本镜像里 `Date` 是 resilient：`DateMa 0x1009727c4` 走 dylib，`TypeLayout` 取 `VWT+0x40`，无静态记录）。
   - 判据：lldb 断 `0x1001bf420`（`bl DateMa` 返回后）→ `register read x0` → `memory read -fx -s8 -c4 ($x0-8)+0x40` 两字读 size/stride；或 lldb 断 `0x1001bbda4` 之后读 `Optional<Date>` 的 metadata VWT+0x40。若 `Date` 实为 >8 B 或带富余位，则 `Date?` ≠ 9，Book 的 FOV 也要按 §三-1 的 Δ 表重排（因此该项是**唯一**仍能撼动 Book 328 的外部变量）。

3. **`x4` 的语义命名**（「`onChange` 的返回类型元数据」）— **挂起**（SwiftUI 侧形参语义命名，本镜像不可证；补证37 §四-2 已给取值来源闭合）。

4. **SwiftUI 侧两条** — **挂起**：补证36 §未证实-1（`onChange`/`onAppear` 官方 ABI 命名）、§未证实-4（进入 body 前 `[x29,#-0xe0]` 缓冲是否由调用方预填）。本轮未触碰。

5. **outlined 助手的符号名** — **未证实且不可得**（§2-3：`llvm-nm` 3262 条无命中，唯一 `Outline` 命中为 Undefined `_kCGPDFOutlineDestination`）。不再投入。

6. **`Environment<DismissAction>.Content` 的 2-case 枚举内部布局**（继承补证22 §3.1 #9 的「推断」）：只由 `0x1000a5e60..0x1000a5ef0` 见证到「2 case、case0 = KeyPath 类引用 8 B、case1 = payload 走 VWT copy、`swift_getEnumCaseMultiPayload` 判 case」，**payload 宽与 tag 位置未证**；判据同未证实-1。

---

## 五、本轮新脚本与产物清单（前缀 `r424b_`，全部在 `/tmp/txtr/`）

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| **`r424b_book27.py <desc_hex>`**（新） | 总装：`desc` 头（flags/kind/typeflags/nf）→ `completer_of(desc)` → `r387c_fov.emulate` 拿 27/6 个 `TypeLayout*` 槽 → 逐槽 `resolve_slot` 打印 `(size, align, 依据)` → 按 `performBasicLayout` 累加出 FOV/size/stride，并输出「idx/name/offset/size/align/类型流」Markdown 表 | `python3 r424b_book27.py 1009d8f2c` → 27 槽全解、`size=312 stride=312`（未修正）；**脚本内已置 `FIX={12:(9,8),26:(9,8)}`（本轮修正），现直出 `size=321 stride=328`**；`python3 r424b_book27.py 1009da38c` → `PendingTXTEdit` 6 字段（`book: Book` 312→328 修正后 488） |
| **`r424b_datescan.py`**（新） | 扫 `r407c_layouts.json` 1110 个 desc：找出字段类型流为 `Date` / `Date?` / `Double?` 的 struct，逐个跑其 completer 看该槽是静态 `TypeLayout` 还是 `VWT+0x40`（动态），从而**锁定「Optional<Date> 无静态记录可读」** | 29 命中：`Date` 槽一律 `('vwt40', ('md', ('extMa','_$s10Foundation4DateVMa')))`；`Date?` 槽在 Book / ArchivedReadingBook / OPDSAvailability / Metadata / ArchiveFile 全部动态；`Double?` 槽在 `Metadata`(0x1009dd760 #26) / `HTTPRequest`(0x1009e0214 #4) 是**静态 `TypeLayout24`** `0x100994f18` / `0x10099a7d0` = **9/16** |
| **`r424b_staticproof.py`**（新，产物 `r424b_staticproof.txt` 274 行） | 只在「静态 metadata（非惰性 completer）」的 struct 里，用 `md+8+4*FieldOffsetVectorOffset` 的 FOV 差 / 尾部差**实测**字段 size（`Date`/`Date?`/`UUID`/`Color`/`Double?`/`Double`/`UInt32`/`UInt64`/`Bool`/`Int`） | 关键行：`('Double?','Playback','0x1009e076c',2,'rate',32,9,'total=41 stride=48')`（⇒ `Double?`=9）；`Date/UUID/Color` 命中 **0**（⇒ 含这些类型的 struct 全被降级为惰性）；`Double`/`Int` 全为 8 |
| **`r424b_btsv.py`**（新） | `BookTextSearchView`(0x1009da400) 25 字段 FOV 数值表：20 槽走 `emulate+resolve_slot`，5 槽代入本轮 `FIXSZ={0:321, 13:336, 18:32, 21:496}`（Book size 321、State<Book?> 336、State<UUID?> 32、State<PendingTXTEdit?> 496），B 走 8/16/17/24 四分支；打印 `FOV` 数组、`size/stride`、Markdown 表 | `B=8 → 1720`；`B=16 → 1728`；`B=17 → 1736`（FOV 同 24）；`B=24 → 1736, FOV=[0,328,336,536,552,568,584,600,616,640,664,680,696,712,1048,1064,1080,1104,1120,1152,1176,1192,1688,1704,1720]` |
| `r424b_staticproof.txt`（产物） | 上表落盘（274 行） | §2-1(d) / §三-6 引用 |

**本轮复用（未改动）**：`r399a_fov.py`（desc 头 + FD 枚举）、`r399a_ty.py` / `r399a_ty2.py`（typeref 解码）、`r399a_symrun.py`（槽值符号执行）、`r396b_seq.py`（带 stub 名线性 dump）、`r398b_vwt.py`（静态 metadata 直读范式）、`r387c_fov.py`（`emulate` / `resolve_slot` / `static_vwt` / `EXT_SIZE` / `VWT_EXT`）、`r326_dump.py`、`r171_fixups.pkl`、`r176_fstarts.json`、`r368_stubmap.json`、`r407c_layouts.json`、`r407c_mi1fov.json`（**本轮判其 Book 条目作废**）、`full.asm`、`/tmp/rt_dl/{Metadata.cpp,Enum.cpp,BuiltinTypes.def,ABIMetadata.h}`、`/tmp/irgen_dl/*`。

**本轮复现命令**：

```sh
cd /tmp/txtr
python3 r399a_fov.py 1009d8f2c                              # Book desc 头 + 27 FieldRecord + completer 0x1001bf3c4
python3 r399a_ty.py 1009d8f2c                               # 27 条 mangled 类型（SR2 → GOT bind/rebase）
python3 r396b_seq.py 1001bf3c4 1001bf4c0                     # completer 全文（27 槽压栈 + swift_initStructMetadata）
python3 r399a_symrun.py 1001bf3c4 1001bf4f0                   # 27 槽值（静态 TL / VWT+0x40）
python3 r396b_seq.py 1001bbd70 1001bbdc0                     # 0x1001bbd70 = Optional<Date> 缓存式访问器（Date.Ma + _$sSqMa + 0x100b70950）
python3 r424b_book27.py 1009d8f2c                            # 27 槽解析 + FOV/size（slot12/26 按 §三-1 记 9）
python3 r424b_book27.py 1009da38c                            # PendingTXTEdit 6 字段（Book size 321/stride 328 ⇒ size 488）
python3 r424b_datescan.py                                    # Optional<Date>/Optional<Double> 静态可达性扫描
python3 r424b_staticproof.py > r424b_staticproof.txt         # 静态 metadata 的实测字段 size（Double? = 9）
python3 r424b_btsv.py                                        # BookTextSearchView 25 槽 FOV 数值表（B=8/16/17/24 四分支）
llvm-nm -C Payload/txt-reader.app/txt-reader | rg -i outlined  # 仅 U _kCGPDFOutlineDestination
```

**附：本轮闭合/未证实一览**

| 点名项 | 状态 |
|---|---|
| 1 `Book` 27 字段尺寸（含 `Date=8`/`Bi64=8`/`Bi32=4`/`BoWV=8`/`local 0x1001bbd70`=`Optional<Date>` Ma） | **闭合**：`size=321 (0x141)` / `stride=328 (0x148)`、`align=8`、27 字段表见 §2-1(e) |
| 1 附：`Optional<Book>` spare-bit | **闭合**：`xis(Book)=0x7fffffff ⇒ Optional<Book>` size 321 / stride 328（不增字节），自身 `xis=0x7ffffffe` |
| 2 A / C / D / E | **闭合**：A=321（stride 328）、C=336、D=32、E=496 |
| 2 B | **未证实**（候选 8 / 16 / 17 / 24），已排除 4 条静态路径 + 给 3 条判据 |
| 2 FOV 数值表 | **24/25 闭合**（B 分支给两套完整数值） |
| 3 outlined 助手符号名 | **未证实（不可得）**，一行结论见 §2-3 |
| `x4` 语义命名 / SwiftUI 侧两条 | **挂起**（按任务书不做） |
