# TOC 目录跳转专项 · 补证 4（第 169 轮）

对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，未加壳，strip，VA = 0x100000000 + fileoff）。
承接：`TOC目录跳转专项-补证3.md`（第 161 轮）、`TOC目录跳转专项-补证2.md`（第 156 轮）。
本轮只做两件事：
- (A) `EbookNavigationItem`（descriptor `0x1009d763c`，metadata `0x100b1ee60`，VWT `0x100b1edf8`）的 **Decodable 一致性 witness 实现指针位置**（conformance descriptor、witness table 地址、每个 requirement 的实现函数），以及 Swift 侧 decode 的调用点地址。
- (B) **点击回调**：目录行被点选后读 `item.fragment` / `item.path` 并触发跳转的 Swift 指令地址。

素材：`/tmp/txtr/full.asm`（101MB）、`/tmp/txtr/Payload/txt-reader.app/txt-reader`、`/tmp/txtr/r163_funcstarts.json`、`/tmp/txtr/stubmap.json`、`/tmp/txtr/meta_all.json`。
本轮脚本：`/tmp/txtr/r169_*.py`。

---

## 0. 已知前提（来自补证 2 / 补证 3，本轮沿用）

| 项 | 值 |
|---|---|
| 类型描述符 | `0x1009d763c`（`EbookNavigationItem`，`__TEXT.__constg_swiftt`） |
| 字段描述符 | `0x100aa2164`：`title:SS @+0x00`、`path:SS @+0x10`、`fragment:SSSg @+0x20`、`depth:Si @+0x30` |
| 类型元数据 | `0x100b1ee60`（`[-8]=VWT 0x100b1edf8`、`[0]=0x200`、`[+8]=0x1009d763c`） |
| VWT | `0x100b1edf8`（size=stride=0x38） |
| 一致性 | `Equatable 0x100979a38`、`Encodable 0x10097a0dc`、`Decodable 0x10097a154`（`__swift5_proto` 登记槽 0x100ac3428 / 0x100ac34a8 / 0x100ac34b4） |
| 懒取见证表 | `0x100027f80`(Decodable → 缓存 `0x100b6d3d8`)、`0x1000281f0`(Encodable → 缓存 `0x100b6d418`) |
| 元数据访问器 | `0x100028c6c`（`mov x1,#0; ret`） |
| Array<ENI> 专用化 | `0x1000ede64`、`0x100198b28` |
| 数据来源 JS | `0x1009a99a0` `renderReadOnlyMarkdown`，产出 `{title,path:'document.html',fragment:'jingye-heading-<n>',depth}` |
| 跳转端 JS | `0x1009af850` `document.getElementById(fragment) \|\| ...getElementsByName(fragment)[0]` |

---

## 1. 结论速览（本轮新增）

1. **ENI 的 Decodable 一致性描述符 = `0x10097a154`**（在 `__TEXT.__const`，`__swift5_proto` 槽 `0x100ac34b4` 指着它）。它不是普通的「静态 witness table 指向」形态：`+0x08 WitnessTablePattern = 0`、`+0x0c Flags = 0x00030000`（HasResilientWitnesses｜HasGenericWitnessTable 位），**见证实现指针就内联在描述符里**（`+0x18`），见证表由 `swift_getWitnessTable` 运行时生成。
2. **Decodable 唯一要求 `init(from:)` 的实现指针 = `0x10000511c`**（见证 thunk），它 `bl 0x10001b674`，`0x10001b674` 才是编译器合成的 `EbookNavigationItem.init(from:)` 主体（整段用 `KeyedDecodingContainer` 依次解 4 个键）。
3. **Swift 侧 decode 调用点 = `0x1000239d8`**：`bl 0x100971dd4` = `$s10Foundation11JSONDecoderC6decode_4fromxxm_AA4DataVtKSeRzlFTj`（`JSONDecoder.decode<A>(_:from:)` 的 dispatch thunk，`A: Decodable`）。同一函数内 `0x1000239ac bl 0x100027f00` 取 `Array<EbookNavigationItem>: Decodable` 的见证表，而该访问器在 `0x100027f38 → 0x100027f70 → 0x100027f80` 三次跳转后执行 `0x100027f98 bl swift_getWitnessTable(0x10097a154, 0x100b1ee60)` —— 这就是本轮要找的「Swift 侧 decode 调用链」。
4. **`0x100023xxx` 这个函数同时是「拼装 renderReadOnlyMarkdown JS」的函数**（补证 3 的 `0x100023668` 也在其中），即 **JS 渲染 → 回传 JSON → 解成 `[EbookNavigationItem]`** 在同一条 Swift 函数里完成（§3 给出调用序列）。
5. 跳转端 JS 字符串 `0x1009af850` 全二进制**唯一**代码引用点：`0x100068874`（`adrp+add`），落在 `0x100068xxx` 的点击/跳转路径里（§4）。

---

## 2. 三个一致性描述符逐字节解码（事实）

解析方式（`/tmp/txtr/r169_eni.py`）：`__swift5_proto`（`0x100ac33d8` 长 `0x1d40`，1872 条 rel32）每条 `entry_va + int32` 得到一个 `ProtocolConformanceDescriptor` 起点；再按 Swift ABI 逐字段解。

**记录布局（本轮实测，0x28 字节 / 条，可变长）**：

| 偏移 | 字段 | 说明 |
|---|---|---|
| `+0x00` | `Protocol`（relative **indirectable**） | 低 2 位 = 1 → 目标处是 __DATA_CONST 的 bind 槽，dyld 绑定成 libswiftCore 里的协议描述符 |
| `+0x04` | `TypeRef`（relative indirectable） | 低 2 位 = 0 → 直接指向本镜像的类型描述符 |
| `+0x08` | `WitnessTablePattern` | 全为 0（无静态见证表） |
| `+0x0c` | `Flags` | `0x00030000`（HasResilientWitnesses 0x10000 ｜ HasGenericWitnessTable 0x20000） |
| `+0x10` | `ResilientWitnesses.NumWitnesses` | u32 |
| `+0x14 + 8*i` | `ResilientWitness[i].Requirement`（indirectable） | 低 2 位 = 1 → bind 槽（协议要求描述符） |
| `+0x18 + 8*i` | `ResilientWitness[i].Implementation`（direct） | **见证实现函数地址** |
| 尾部 12 字节 | `u32 0x00010000 / rel Instantiator=0 / rel -> __DATA.__bss` | 指向 `0x100bb0560` 之类，落在 `__DATA.__bss`（0x100bae9e0+0x2a128 区间），即运行时惰性实例化槽（性质待验证，见 §7） |

**校验：与 `EbookNavigationItem` 相关的 7 条一致性记录（`TypeRef` 的 4 字节基址 = 字段自身地址，故真实目标 = 打印值 + 4）**

```
记录 0x1009799d8  Protocol->0x100b1f668 bind=_$ss12IdentifiableMp            TypeRef->0x1009d7658(EbookSection)
                  witness[0] req=0x100b1f670 _$ss12IdentifiableP2IDAB_SHTn     impl=0x1009ea72b (thunk)
                  witness[1] req=0x100b1f678 _$s2IDs12IdentifiablePTl          impl=0x1009ea5df (thunk)
                  witness[2] req=0x100b1f680 _$ss12IdentifiableP2id2IDQzvgTq   impl=0x1000048fc
记录 0x100979a10  Protocol->0x100b1f548 bind=_$sSQMp   TypeRef->0x1009d7658(EbookSection)  req=_$sSQ2eeoiySbx_xtFZTq  impl=0x10000486c
记录 0x100979a38  Protocol->0x100b1f548 bind=_$sSQMp   TypeRef->0x1009d763c(ENI)           req=_$sSQ2eeoiySbx_xtFZTq  impl=0x10000517c
记录 0x10097a0dc  Protocol->0x100b1f5b0 bind=_$sSEMp   TypeRef->0x1009d763c(ENI)           req=_$sSE6encode2toys7Encoder_p_tKFTq impl=0x100005168
记录 0x10097a104  Protocol->0x100b1f5b0 bind=_$sSEMp   TypeRef->0x1009d7658(EbookSection)  req=_$sSE6encode2toys7Encoder_p_tKFTq impl=0x100004850
记录 0x10097a154  Protocol->0x100b1f5c0 bind=_$sSeMp   TypeRef->0x1009d763c(ENI)           req=_$sSe4fromxs7Decoder_p_tKcfCTq   impl=0x10000511c   ★ Decodable
记录 0x10097a17c  Protocol->0x100b1f5c0 bind=_$sSeMp   TypeRef->0x1009d7658(EbookSection)  req=_$sSe4fromxs7Decoder_p_tKcfCTq   impl=0x100004824
```

（bind 槽 → 符号名由 `LC_DYLD_CHAINED_FIXUPS` 的 import 表解出：`/tmp/txtr/r164_imports.json[2779] = [33,0,'_$sSeMp']`、`[2780] = '$sSe4fromxs7Decoder_p_tKcfCTq'`、`[2765]='_$sSQMp'`…）

### 2.1 `0x10097a154`（ENI : Decodable）原始字节与逐字段

```
0x10097a154  6d541a00 e4d40500 00000000 00030000  01000000 61541a00 b0af68ff 00000100 00000000 e8632300
```

| 字段地址 | 原文（u32 小端） | 解 |
|---|---|---|
| `0x10097a154` | `0x001a546d` | Protocol，indirectable（低 2 位=1）→ `0x10097a154+(0x1a546d&~3)=0x100b1f5c0`，该槽 bind 到 `_$sSeMp`（`Swift.Decodable` 协议描述符，import #2779） |
| `0x10097a158` | `0x0005d4e4` | TypeRef，direct → `0x10097a158+0x5d4e4 = 0x1009d763c`（= ENI 类型描述符，与补证 3 一致） |
| `0x10097a15c` | `0x00000000` | WitnessTablePattern = NULL |
| `0x10097a160` | `0x00030000` | Flags |
| `0x10097a164` | `0x00000001` | NumResilientWitnesses = 1（Decodable 只有 `init(from:)` 一个要求） |
| `0x10097a168` | `0x001a5461` | witness[0].Requirement，indirectable → `0x10097a168+(0x1a5461&~3)=0x100b1f5c8`，该槽 bind 到 `_$sSe4fromxs7Decoder_p_tKcfCTq`（import #2780 = `Decodable.init(from: Decoder) throws` 的要求描述符） |
| `0x10097a16c` | `0xff68afb0`（= -0x975050） | witness[0].Implementation，direct → `0x10097a16c-0x975050 = 0x10000511c` ★ |
| `0x10097a170` | `0x00010000` | GenericWitnessTable：u16 `WitnessTableSizeInWords=0` / u16 `WitnessTablePrivateSizeInWordsAndRequiresInstantiation=1` |
| `0x10097a174` | `0x00000000` | Instantiator = NULL（rel） |
| `0x10097a178` | `0x002363e8` | rel → `0x10097a178+0x2363e8 = 0x100bb0560`（落在 `__DATA.__bss`，运行时零初始化槽） |

**同构校验（Encodable / Equatable 两条）**：
- `0x10097a0dc`（Encodable）：req 槽 `0x100b1f5b8` = `_$sSE6encode2toys7Encoder_p_tKFTq`，impl `0x10097a0f4-0x974f8c = 0x100005168`。
- `0x100979a38`（Equatable）：req 槽 `0x100b1f550` = `_$sSQ2eeoiySbx_xtFZTq`，impl `0x100979a50-0x9748d4 = 0x10000517c`。

### 2.2 三个见证 thunk 与真实实现

| 一致性 | 见证实现（描述符里写的） | 函数体 |
|---|---|---|
| Decodable | `0x10000511c` | `sub sp,sp,#0x60 / str x19,[sp,#0x40] / stp x29,x30,[sp,#0x50] / mov x19,x8 / add x8,sp,#0x8 / bl 0x10001b674 / cbnz x21,0x100005158 / ldur q0,[sp,#0x8]…str x8,[x19,#0x30] / ret` |
| Encodable | `0x100005168` | `stp x29,x30,[sp,#-0x10]! / mov x29,sp / bl 0x100004ed0 / ldp / ret` |
| Equatable | `0x10000517c` | 逐字段比较 4 个成员：`title`(x0/x1 vs x2/x3)、`path`(x23/x24 vs x25/x26)、`fragment`（`cbz x20 / cbz x21` 判 nil + `x19/x20 vs x22/x21`）、`depth`（`cmp x27,x28; cset w0,eq`），字符串比较走 `bl 0x100975ea8`（`swift_stringEqual` 系） |

**`0x10000511c` 解码**：
- `mov x19, x8` —— x8 是 Swift 的间接返回缓冲区（ENI 是 0x38 字节结构体，不能走 x0/x1 返回）。
- `bl 0x10001b674` —— 真正的 `init(from:)`；`cbnz x21` 检查 **x21 = Swift 的 swifterror 寄存器**（抛错则跳过结果搬运）。
- 之后 `ldur q0/q1` + `stp q0,q1,[x19]`、`ldur q0,[sp,#0x28]; str q0,[x19,#0x20]`、`ldr x8,[sp,#0x38]; str x8,[x19,#0x30]` —— 恰为 0x38 字节搬运，与 VWT 的 `size=stride=0x38` 对齐（补证 3 §3）。

---

## 3. Swift 侧 decode 调用点（事实）

### 3.1 见证表访问器三级跳

```
0x100027f00:  adrp x8,0x100b6d000
0x100027f04:  ldr  x0,[x8,#0x3d0]        ; 缓存槽 0x100b6d3d0
0x100027f08:  cbz  x0,0x100027f10
0x100027f0c:  ret                        ; 快路径
0x100027f10:  sub sp,sp,#0x30 ...        ; 慢路径
0x100027f20:  adrp x0,0x100b6d000 / add x0,x0,#0x3c8   ; x0=0x100b6d3c8（类型缓存）
0x100027f28:  adrp x1,0x100979000 / add x1,x1,#0x5d8   ; x1=0x1009795d8（Array<ENI>:Decodable 的条件一致性描述符）
0x100027f30:  bl   0x10002610c
0x100027f38:  bl   0x100027f70            ; ← 取 ENI 的 Decodable 见证（下一级）
0x100027f3c:  str  x0,[sp,#0x8]
0x100027f40:  adrp x0,0x100b1c000 / ldr x0,[x0,#0xb60]  ; x0 = *(0x100b1cb60)
0x100027f48:  add  x2,sp,#0x8 / mov x1,x19
0x100027f50:  bl   0x100976f64             ; swift_getWitnessTable(conf, type, instantiationArgs)
0x100027f54:  adrp x8,0x100b6d000 / add x8,x8,#0x3d0 / stlr x0,[x8]
0x100027f6c:  ret
```

```
0x100027f70:  adrp x8,0x100b6d000
0x100027f74:  ldr  x0,[x8,#0x3d8]          ; 缓存槽 0x100b6d3d8 = ENI:Decodable 见证
0x100027f78:  cbz  x0,0x100027f80 / ret
0x100027f80:  stp x29,x30,[sp,#-0x10]! / mov x29,sp
0x100027f88:  adrp x0,0x10097a000 / add x0,x0,#0x154   ; x0 = 0x10097a154  ★ Decodable 一致性描述符
0x100027f90:  adrp x1,0x100b1e000 / add x1,x1,#0xe60   ; x1 = 0x100b1ee60  ★ ENI 类型元数据
0x100027f98:  bl   0x100976f64             ; swift_getWitnessTable
0x100027f9c:  adrp x8,0x100b6d000 / add x8,x8,#0x3d8
0x100027fa4:  stlr x0,[x8]                 ; 写入缓存 0x100b6d3d8
0x100027fac:  ret
```

即：**`0x100027fa4` 这一条 `stlr` 写完后，`[0x100b6d3d8]` 就是运行时实例化出来的 `EbookNavigationItem : Decodable` 见证表指针**（其第 0 项 = `init(from:)` 的 thunk `0x10000511c`）。

### 3.2 谁调 0x100027f00（全二进制 2 处）

| 调用点 | 指令 | 宿主 |
|---|---|---|
| `0x1000239ac` | `bl 0x100027f00` | 与 `0x100023668`（构造 `renderReadOnlyMarkdown` JS，补证 3）**同一个函数**；紧接着 `0x1000239d8` 调 JSONDecoder |
| `0x10001b1cc` | `bl 0x100027f00` | 另一处 `KeyedDecodingContainer.decodeIfPresent(Array<ENI>, forKey:)`（key raw=7），宿主是一个「含 `[EbookNavigationItem]` 字段」的大结构体 `init(from:)`（候选：JS 回传的 `{body, headings}` 结果类型，待验证） |

### 3.3 decode 调用点原文（★ 交付点）

```
0x1000239a4:  bl  0x1000260c8           ; 取 Array<EbookNavigationItem> 的类型元数据（缓存 0x100b6d3c8 / conf 0x1009795d8）
0x1000239a8:  mov x19,x0
0x1000239ac:  bl  0x100027f00           ; 取 Array<EbookNavigationItem>:Decodable 见证表 → x4
0x1000239b0:  mov x4,x0
0x1000239b4:  sub x8,x29,#0x70          ; x8 = 返回值缓冲区（Optional<Array<ENI>> 或 Array<ENI>）
0x1000239b8:  mov x0,x19                ; x0 = 元数据
0x1000239bc:  sub x9,x29,#0x8 / stur x23,[x9,#-0x100]
0x1000239c4:  mov x1,x23
0x1000239c8:  stur x22,[x29,#-0xd0]
0x1000239cc:  mov x2,x22
0x1000239d0:  mov x3,x19
0x1000239d8:  bl  0x100971dd4           ; ★ JSONDecoder.decode<A: Decodable>(_ type: A.Type, from: Data) 的 dispatch thunk
0x1000239dc:  mov x28,x21               ; 错误（swifterror）转存
```

`0x100971dd4` 的桩名（`/tmp/txtr/stubmap.json`）：`$s10Foundation11JSONDecoderC6decode_4fromxxm_AA4DataVtKSeRzlFTj` —— `dispatch thunk of Foundation.JSONDecoder.decode<A>(_: from: Foundation.Data) throws -> A where A: Swift.Decodable`。

**同一函数内的前后文（同一函数里完成 JS 注入与解码）**：

```
0x100023668  adrp x8,0x1009a9000 / 0x10002366c add x8,x8,#0x9a0    ; renderReadOnlyMarkdown 脚本首字节（补证 3）
0x100023670  sub x8,x8,#0x20 / 0x100023678 orr x1,x8,#0x8000000000000000  ; Swift 大字符串字面量
0x10002367c  bl  0x100974948            ; String._bridgeToObjectiveC(NSString)
0x10002390c  bl  0x100976a18 / 0x100023904 bl 0x100976a54 …
0x10002391c  adrp x8,0x100b65000 / ldr x0,[x8,#0xf98] / 0x100023924 bl 0x10097697c=objc_opt_self
0x100023928  stur xzr,[x29,#-0x70]
0x10002392c  adrp x8,0x100b64000 / ldr x1,[x8,#0x660] / mov x2,x20 / mov x3,#0 ; 0x100023940 bl 0x100976964=objc_msgSend
0x10002395c  cbz x28,0x100023a30 …
0x100023964  bl  0x1009725e4            ; Data._unconditionallyBridgeFromObjectiveC(NSData)
0x100023974  mov x0,#0 / 0x100023978 bl 0x100971dec  ; JSONDecoder.alloc / type metadata
0x10002397c  ldr w1,[x0,#0x30] / ldrh w2,[x0,#0x34] / 0x100023984 bl 0x100976ca0   ; swift_allocObject（JSONDecoder 实例）
0x10002398c  bl  0x100971de0            ; JSONDecoder.init()
0x1000239a4… 0x1000239d8（上表）        ; decode
```

---

## 4. 跳转端（点击后读 fragment → 求滚动偏移 → 滚 WebView）—— 本轮定位到 JS 调用点

### 4.1 JS 字符串 `0x1009af850` 的全二进制唯一代码引用点

`adrp_map.pkl` 查 `0x1009af850` → 只有 1 条 `add` 引用（`0x100068874`）。原文：

```
0x10006886c  ldr   x9, [x28, #0x18]        ; x28 = x20（入口 0x1000681e8 mov x28,x20），x9 = 该对象的 +0x18 字
0x100068870  adrp  x8, 0x1009af000
0x100068874  add   x8, x8, #0x850          ; x8 = 0x1009af850 = JS 正文首字节
0x100068878  sub   x8, x8, #0x20           ; Swift 大字符串字面量惯例：指针 = 正文 - 0x20
0x10006887c  stp   x8, x9, [x19, #0x50]    ; 存成一个 Swift String（[+0x50]=object 指针，[+0x58]=count/flags）
```

JS 正文实测长度 **171 字节**：

```
const target = document.getElementById(fragment) || document.getElementsByName(fragment)[0];
return target ? Math.max(0, target.getBoundingClientRect().top + scrollY) : 0;
```

宿主函数：`0x1000681c4..0x100068da8`（size 0xbe4，`r168_fs_starts.json` 排序后的函数边界）。

### 4.2 真正发出 JS 的指令：`callAsyncJavaScript`（★ 交付点）

```
0x100068a14  add   x5, x5, #0x5c           ; 0x10009d05c（补充信息：异步续体指针）
0x100068a18  orr   x0, x9, x8              ; x0 = 0xD0000000000000AB（x9=0xD000000000000088, x8=0x23）
0x100068a1c  ldp   x8, x20, [x19, #0x50]   ; x8 = JS 字面量指针, x20 = count
0x100068a20  orr   x1, x8, #0x8000000000000000   ; Swift String object 字（永生字面量标记位）
0x100068a24  mov   x2, x23                 ; x2 = count（补 0x100068a40 bl swift_bridgeObjectRelease 印证）
0x100068a28  mov   x3, #0x0                ; in frame = nil
0x100068a2c  mov   x4, x26                 ; in: WKContentWorld
0x100068a30  mov   x6, x25                 ; completionHandler / continuation
0x100068a34  bl    0x10097553c
```

`0x10097553c` 的桩名（`stubmap.json`）：
`$sSo9WKWebViewC6WebKitE19callAsyncJavaScript_9arguments2inAF17completionHandlerySS_SDySSypGSo11WKFrameInfoCSgSo14WKContentWorldCys6ResultOyyps5Error_pGcSgtF`
= **`WKWebView.callAsyncJavaScript(_:arguments:in:in:completionHandler:)`**（WebKit 的 Swift 桥接）。JS 正文就是 §4.1 那段，`arguments` 里带 `fragment` 变量（见 §4.3），`in:` 传的是 `WKContentWorld.pageWorld`。

### 4.3 `arguments` 的关键字面量 "fragment"（Swift 侧就在这拼参数）

```
0x100068880  adrp  x0, 0x100b6e000 / 0x100068884 add x0,x0,#0x2c0   ; 元数据 0x100b6e2c0
0x100068888  adrp  x1, 0x10097b000 / 0x10006888c add x1,x1,#0x440   ; 类型上下文 0x10097b440
0x100068890  bl    0x1000260c8
0x100068894  add   x1, x19, #0x80
0x100068898  bl    0x100976fa0              ; swift_initStackObject（栈上对象）
0x10006889c  mov   x24, x0
0x1000688a0  adrp  x8, 0x100979000 / 0x1000688a4 ldr q0,[x8,#0x200]  ; 16 字节常量
0x1000688a8  str   q0, [x0, #0x10]
0x1000688ac  mov   x8, #0x7266              ; 'f','r'
0x1000688b0  movk  x8, #0x6761, lsl #16     ; 'a','g'
0x1000688b4  movk  x8, #0x656d, lsl #32     ; 'm','e'
0x1000688b8  movk  x8, #0x746e, lsl #48     ; 'n','t'
0x1000688c0  str   x8, [x26, #0x20]!        ; 写入 "fragment"（ASCII 66 72 61 67 6d 65 6e 74）
0x1000688c8  adrp  x9, 0x100b1c000 / ldr  x9,[x9,#0x938]   ; _$sSSN = String 类型元数据（Any 装箱用）
0x1000688d0  str   x9, [x0, #0x48]
0x1000688d4  ldr   x8, [x19, #0x30]
0x1000688d8  stp   x10, x8, [x0, #0x28]     ; x10 = 0xE800000000000000（"fragment" 的 count/flags 字）
0x1000688dc  str   x22, [x0, #0x38]         ; ★ 被传进 JS 的 fragment 实参（x22，见 §6 未证实 3）
```

即：`arguments` 的键就是字面量 `"fragment"`，与 `0x1009af838` 的 JS 里 `document.getElementById(fragment)` 的形参名一一对应 —— **JS 侧的 `fragment` 变量 = Swift 侧传进 arguments 的那个字符串**。

### 4.4 拿到偏移后的滚动动作

```
0x100068a78  adrp x8,0x100b6d000 / ldr x8,[x8,#0xbd0]
0x100068a80  add  x8, x27, x8
0x100068a84  ldp  x1, x2, [x8]              ; 读 UIScrollView 的 bounds/contentOffset 相关
0x100068a88  ldp  d0, d1, [x8, #0x10]
0x100068a8c  sub  x0, x29, #0xf8
0x100068a90  bl   0x100060b80               ; 计算目标 CGPoint（JS 返回的 scroll 偏移）
0x100068a94  fmov d1, d0
0x100068a98  adrp x8,0x100b64000 / 0x100068a9c ldr x1,[x8,#0x740]   ; sel = setContentOffset:animated:
0x100068aa0  fmov d0, xzr
0x100068aa4  mov  x0, x21
0x100068aa8  mov  w2, #0x0                  ; animated = NO
0x100068aac  bl   0x100976964               ; objc_msgSend
0x100068ab8  bl   0x100069328
0x100068abc  adrp x8,0x100b64000 / 0x100068ac0 ldr x1,[x8,#0x828]   ; sel = layoutIfNeeded
0x100068ac8  bl   0x100976964               ; objc_msgSend
```

`WKContentWorld.pageWorld` 的取法（3 处同款）：

```
0x100068680  adrp x8,0x100b65000 / 0x100068684 ldr x0,[x8,#0xfb0]   ; 0x100b65fb0 bind = _OBJC_CLASS_$_WKContentWorld
0x100068688  bl   0x10097697c               ; objc_opt_self
0x10006868c  adrp x8,0x100b64000 / 0x100068690 ldr x1,[x8,#0x698]   ; selref 0x100b64698 = "pageWorld"
0x100068694  bl   0x100976964               ; objc_msgSend -> [WKContentWorld pageWorld]
```
同款另见 `0x10006892c-0x10006893c`、`0x100068b88`。`pageWorld` 在本二进制里只作为 `__objc_methname` 字符串出现一次（`0x100ab7829`），实现来自 WebKit。

### 4.5 谁触发这个滚动函数：6 个调用点，全部由 `Equatable.==` 把关

| 调用点 | 宿主函数（起..止） | 前后文 |
|---|---|---|
| `0x100067dd8` | `0x100067b64..0x100067dfc`（0x298） | `0x100067d90 bl 0x10097490c`（`$sSQ2eeoiySbx_xtFZTj` = `dispatch thunk of static Equatable.==`）→ `0x100067dcc tbz w25,#0x0, skip` → 不等才跳 `bl 0x1000681c4` |
| `0x100069014` | `0x100068da8..0x100069038`（0x290） | 同款：`0x100068fd0 bl 0x10097490c` → `0x10006900c tbz w24,#0x0, skip` |
| `0x10006dc54` | `0x10006d468..0x10006dc84`（0x81c） | `0x10006dc38 blr x21`（闭包调用）后紧接 `bl 0x1000681c4` |
| `0x10006e3c8` | `0x10006dc84..0x10006e3f8`（0x774） | 同上族 |
| `0x10007357c` | `0x100073054..0x1000739e8`（0x994） | 同上族 |
| `0x1000745a0` | `0x100074194..0x100074a0c`（0x878） | 同上族 |

语义（推断依据：`==` 结果 `tbz` 后才调滚动）：**「某个值变了才滚」** 的 SwiftUI 状态观察写法（等价于 `onChange(of:)` 内做滚动），与 §3 的 decode 产物（`[EbookNavigationItem]`）在同一套阅读器视图里。

---

## 5. 未证实

1. **`0x1000681c4` 的 `x20/x28` 是什么对象**（入口 `mov x28,x20`，后 `ldr x9,[x28,#0x18]` 被当作 JS 字面量的 count/flags 字；`0x100068650 mov x0,x28 / bl swift_retain` 说明它是引用计数对象）。候选：持有当前「目标 fragment / 待滚动位置」的 SwiftUI 状态宿主对象。未取到其类型元数据引用点。
2. **`[x28,#0x18]` 与 JS 字面量长度 171 的关系未逐字节核对**（171=0xAB；仅确认 0x100068a1c/0x100068a20 把 `[x19,#0x50]`/`[x19,#0x58]` 当 Swift String 的 (object, count) 两字用）。
3. **「目录行点选 → 读 `item.fragment`（ENI +0x20）」的那一条 load 指令未定位**。已闭合的是下游：JS 正文引用点（0x100068874）、`arguments` 键 "fragment"（0x1000688ac-0x1000688c0）、`callAsyncJavaScript`（0x100068a34）、滚动（0x100068a9c/0x100068ac0）、以及 6 个 `==` 把关的调用点。缺口在 `x22`（`0x1000688dc str x22,[x0,#0x38]`，即 arguments 的 value）的上游：`x22` 在本函数内是多次复用的寄存器（0x10006836c 处还用作 `ldur x22,[x29,#-0x88]` 的比较值），需再逐块模拟寄存器生命周期才能钉死到 ENI 的 +0x20。
4. **`0x10097a154` 尾部 `0x100bb0560`（`__DATA.__bss`）的确切语义**：`+0x1c` 的 u16 `WitnessTableSizeInWords=0` / `PrivateSizeInWordsAndRequiresInstantiation=1`、`+0x20` Instantiator=0 与 `+0x24` 指向 bss 的组合，最合理解释是「见证表运行时惰性实例化的静态槽」（与 `swift_getWitnessTable` 在 0x100027f98 的调用配对），但没有任何 Swift ABI 头文件旁证，标注待验证。
5. **`0x100019b...`/`0x10001b674` 内 4 个 CodingKey 的字符串名**（"title"/"path"/"fragment"/"depth"）未逐条落到字面量地址；本轮只确认它按 `KeyedDecodingContainer` 序列解 4 个键（raw 0..3：`sturb wzr,[x29,#-0x41]` / `mov w8,#1` / `#2` / …），键的 Int raw 值从 0 递增。
6. `0x1000231c4`（含 0x100023668 JS 注入 + 0x1000239d8 decode）函数的 Swift 符号名未取到（无符号表，且其 `__unwind_info` 条目对应的是 `0x1000231c4..0x100023cdc`）。

---

## 6. 本轮脚本

- `/tmp/txtr/r169_lib.py`：VA→字节读取 + 4 字节相对指针（direct / indirectable）解码 + conformance descriptor 打印。
- `/tmp/txtr/r169_conf.py`：扫 `__TEXT.__swift5_proto`（0x100ac33d8 长 0x1d40，1872 条）反解出全部 conformance descriptor，统计 488 条同形记录。
- `/tmp/txtr/r169_eni.py`：把 ENI / EbookSection 的 7 条一致性记录逐字段解出（协议 bind 槽 → 符号名、Requirement 槽 → 符号名、Implementation 地址）。
- `/tmp/txtr/r169_dis.py` / `/tmp/txtr/r169_dis2.py`：按地址区间打印 full.asm，并把 `bl` 目标翻成 `stubmap.json` 里的 Swift 符号、把 `adrp+add/ldr` 常量折叠成绝对地址、把 `__objc_selrefs` 槽翻成 selector 名。
- 复用：`/tmp/txtr/r162_binds.py`（chained fixups bind 槽 → 导入符号）、`/tmp/txtr/r163_rng.py`（按地址区间流式打印 full.asm）。



