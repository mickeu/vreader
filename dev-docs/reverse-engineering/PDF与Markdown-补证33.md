# 静页阅读反汇编取证 · PDF 与 Markdown 补证33（第 346 轮）

> 轮次：346。承接 `PDF与Markdown-补证32.md`（326）§3「未证实」5 条 + 316 报告 §3 残留。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；推测标「推断」并给依据；矛盾入「更正」节；未证实入「未证实」节。函数边界取 `r176_fstarts.json`。
> 状态：**草稿（逐条追加中）**。

## 结论速览

| 条目（326 §3） | 本轮结论 | 强度 |
|---|---|---|
| 1「量测用 ObjC 类」 | **闭合并更正**：`0x10001f17c` 内**没有任何 WebView / UIScreen / CoreText 引用**；7 次 `objc_msgSend` 全部落在 `NSFileManager`（6 次）与 `NSJSONSerialization`（1 次）。「写临时 HTML → 交 WebView 量测」的旧推断不成立；本函数走的是**纯字符计数量算** + 文件大小上限校验 | 闭合（含更正） |
| 2「`0x100022a18`/`0x100022a38` 慢路径 append」 | **闭合**：两处都是 Swift stdlib `_ArrayBuffer._consumeAndCreateNew(bufferIsUnique:minimumCapacity:growForAppend:)` 的特化体（thunk `0x1001967ec` → `0x100198d94`），元素 stride **0x50 = `EPUBPrintSource`**（具体证据：`madd` 0x50、元素元数据 `0x100b1edc8`、容量 = `(malloc_size−0x20)/0x50`） | 闭合 |
| 3「stride 0x78 中间表」 | 见 §一.3 | 待定 |
| 4「`0x1000083b0` 的 x0 语义」 | 见 §一.4 | 待定 |
| 5「316 §3-②③④⑤ 残留」 | 见 §三 | 待定 |

---

## 一、闭合

### 1.35（326 §3-1）「量测用 ObjC 类」= `NSFileManager` + `NSJSONSerialization`，无 WebView

**证据 A — 函数内全部 bind 槽（ObjC 类）只有这两个类。**
`r346_gotref.py r326_1f17c_full.txt`（对 0x10001f17c..0x1000231c4 全量 dump 做 adrp+ldr 折叠，命中 `r171_fixups.pkl ['fix']` 的 bind 项）输出中，`_OBJC_CLASS_$` 类条目只有：

```
  1  _OBJC_CLASS_$_NSFileManager      @100021bd0   (adrp x8,0x100b65000 / ldr x0,[x8,#0xf40])
  1  _OBJC_CLASS_$_NSJSONSerialization @1000223e8  (adrp x8,0x100b65000 / ldr x0,[x8,#0xf98])
  4  _OBJC_CLASS_$__TtCs12_SwiftObject @10001fa04
```

槽位与 fixup 表逐条对位：

```
0x100b65f40  ('bind', 3122, '_OBJC_CLASS_$_NSFileManager')
0x100b65f98  ('bind', 3133, '_OBJC_CLASS_$_NSJSONSerialization')
```

**证据 B — 7 次 `objc_msgSend` 的选择器全部解出**（同样用 rebase 槽 → __cstring 直读；选择器串在 `0x100b64xxx` 页的 selref 槽里）：

| msgSend 站点 | selref 槽 | 选择器原文字符串 | 语义 |
|---|---|---|---|
| `0x1000207c8` | `0x100b64668` | `stringByDeletingLastPathComponent` | NSString 去末段（拼路径） |
| `0x100020804` | `0x100b64668` | 同上 | 同上 |
| `0x100021ab0` | `0x100b64668` | 同上 | 同上 |
| `0x100021b70` | `0x100b64670` | `stringByAppendingPathComponent:` | NSString 追加路径段 |
| `0x100021be0` | `0x100b64528` | `defaultManager` | `+[NSFileManager defaultManager]` |
| `0x100021c18` | `0x100b645b0` | `fileExistsAtPath:` | 存在性检查（`0x100021c28 tbnz w20,#0x0, 0x100022fdc` 判返回值） |
| `0x1000224b8` | `0x100b64660` | `dataWithJSONObject:options:error:` | `NSJSONSerialization`，`w3=2`（options），`x4=&[x19,#0x4c0]`（error 接收） |

**证据 C — 无「渲染量测」证据：整个函数无 WKWebView / UIScreen / CoreText 引用。**
`r346_gotsites.py`（全 101MB `full.asm` 扫 adrp+ldr 命中指定 GOT 槽，阈值取 r171 fix 表）实测：
- `_OBJC_CLASS_$_WKWebView` 槽 `0x100b66058`/`0x100b66b30` 的引用站点全在 `0x10008283c`、`0x1000c8cd4`、`0x10010085c`、`0x100105d3c`、`0x1002efe94`、`0x1002f4c98`、`0x1008c7520`、`0x1008c7f80` 等函数，**没有一个在 `0x10001f17c` 内，也没有一个出现在 `0x10001f17c` 的 bl 目标表里**（该函数 500 条 bl 的本地目标全集：`0x10001c984/0x10001cc54/0x10001d388/0x10001e820/0x100029840/0x100029880/0x1000298b4/0x100029998/0x100029a38/0x100028060…` 无一是上表函数）。
- `_OBJC_CLASS_$_UIScreen` 槽 `0x100b66158` 只在 `0x1001de0ec`（fn `0x1001ddd14`）、`0x1001edff4`（fn `0x1001ede88`）被引用。
- CoreText 槽 `_CTFramesetterCreateWithAttributedString` `0x100b1a568`、`_CTFrameDraw` `0x100b1a540`、`_CTFrameGetVisibleStringRange` `0x100b1a558` 亦不在本函数。

**证据 D — 函数真正做的事（与「量算」而非「渲染量测」相符）**。`r340_syms.py` + stubmap 解出的全部非 stdlib 调用：

```
$sSS10FoundationE5write2to10atomically8encodingyAA3URLV_SbSSAAE8EncodingVtKF   @100022bf4  (String.write(to:atomically:encoding:)，w1=1 atomically，x2=内容字符串，x3=UTF8 元数据)
$sSS10FoundationE10contentsOf8encodingSSAA3URLVh_SSAAE8EncodingVtKcfC          (String(contentsOf:encoding:))
$s10Foundation3URLV14resourceValues7forKeysAA011URLResourceD0VShySo16NSURLResourceKeyaG_tKF @10001f7f0
$s10Foundation17URLResourceValuesV8fileSizeSiSgvg                              @10001f840
$sSS10FoundationE20replacingOccurrences2of4with7optionsSSqd___qd_0_So22NSStringCompareOptionsV  (19 次)
$ss19_DictionaryStorageC8allocate8capacityAByxq_GSi_tFZ / $ss6HasherV5_hash4seed_S2i_s6UInt64VtFZ  (Dictionary+Hasher)
$sSD10FoundationE19_bridgeToObjectiveCSo12NSDictionaryCyF                      @10002248c (Dictionary → NSDictionary 交 NSJSONSerialization)
```

**文件大小上限校验（`0x10001f840..0x10001f868`）**：

```
10001f7f0  bl  0x10097238c        ; URL.resourceValues(forKeys:) 返回 URLResourceValues
10001f840  bl  0x100972224        ; URLResourceValues.fileSize.getter → x28=Int, x27=optional flag
10001f860  tbnz w27, #0x0, 0x10001f86c     ; fileSize == nil → 走异常/跳过
10001f864  cmp  x28, #0x800, lsl #12       ; ★ 0x800<<12 = 0x800000 = 8 MiB
10001f868  b.le 0x10001f8a8                 ; ≤8MiB 才继续正常流程
```

⇒ fileSize 在这里是**输入 HTML 的体量闸门（8 MiB）**，不是「量测渲染结果」。

**证据 E（附带，新事实）**：函数里还引用了 Swift 类 `_TtC11CryptoSwift15StreamDecryptor`（rebase 槽 `0x100b64020`，站点 `0x100021578`），即 EPUB 内容解密环节（字体混淆/加密容器）——与「量测」无关。

**裁定（含 326 更正）**：`0x10001f17c` 的「量测」不是浏览器渲染量测；量算全靠 `String.count` / 字符偏移累加（见 326 §1.6）。ObjC 只有 `NSFileManager`（拼路径、判存在）与 `NSJSONSerialization`（把某个 Dictionary 序列化成 JSON）。326 §3-1 的「交给某 WebView 量测」推断被证据 C 否证。

---

### 1.36（326 §3-2）`0x100022a18` / `0x100022a38` = Swift `Array` 扩容慢路径（元素 stride 0x50 = `EPUBPrintSource`）

两处入口各 4–5 条指令，随后都**跳回内联快路径**继续填充：

```
100022a18  ldr  x3, [x19, #0xe0]        ; 数组（EPUBPrintSource 数组，与快路径 0x1000219a8 同槽）
100022a1c  ldr  x8, [x3, #0x10]         ; x8 = count
100022a20  add  x1, x8, #0x1            ; x1 = count+1（minimumCapacity）
100022a24  mov  w0, #0x0                ; w0 = 0 → bufferIsUnique = false（缓冲区非唯一，必须复制）
100022a28  mov  w2, #0x1                ; w2 = 1 → growForAppend = true
100022a2c  bl   0x1001967ec             ; ★ 扩容慢路径
100022a30  mov  x3, x0                  ; 新缓冲区
100022a34  b    0x1000219ac             ; 回快路径 ldp x26,x8,[x3,#0x10] 之后继续
---
100022a38  cmp  x8, #0x1                ; x8 = capacity（前一指令 ldr x8,[x3,#0x18] 后已 lsr #1）
100022a3c  cset w0, hi                  ; w0 = (capacity > 1) → bufferIsUnique
100022a40  mov  x1, x20                 ; minimumCapacity = count+1
100022a44  mov  w2, #0x1                ; growForAppend = true
100022a48  bl   0x1001967ec
100022a4c  mov  x3, x0
100022a50  b    0x1000219bc             ; 回快路径 str x20,[x3,#0x10] 前
```

两处入口的触发条件（快路径里）：
```
1000219a4  tbz  w0, #0x0, 0x100022a18     ; swift_isUniquelyReferenced_nonNull_native == false ⇒ 0x100022a18
1000219b4  cmp  x26, x8, lsr #1
1000219b8  b.hs 0x100022a38               ; count >= capacity ⇒ 0x100022a38
```

`0x1001967ec` 是个 12 字节 thunk（`r326_dump.py 0x1001967bc 0x100196818`）：

```
1001967ec  adrp x4, 0x100b1d000
1001967f0  ldr  x4, [x4, #0x9f0]       ; = _swift_bridgeObjectRelease（fix 表 bind 2498），作「释放旧缓冲区」回调
1001967f4  b    0x100198d94            ; 特化体（0x128 B）
```

`0x100198d94`（Swift stdlib 数组缓冲区「consume and create new」，已按元素 stride 0x50 特化）关键指令：

```
100198db4  tbz  w2, #0x0, 0x100198de4          ; growForAppend=false 时直接用 x1
100198db8  ldr  x9, [x20, #0x18]              ; 旧 capacity|flags
100198dbc  lsr  x8, x9, #1                    ; cap = capacity>>1
100198dc0  cmp  x8, x1 ; b.ge ...             ; cap >= min ⇒ 用 cap
100198dd4  and  x8, x9, #~1 ; cmp x8,x1 ; csel ; b   ; 否则 max(2*cap, min)（几何增长）
100198de8  ldr  x22, [x20, #0x10]             ; oldCount
100198df0  csel x23, x8, x22, gt              ; 新容量
100198e08  bl   0x1000260c8                    ; swift_getTypeByMangledNameInContext（取 Array 元数据）
100198e0c  mov  w8, #0x50                      ; ★ 元素 stride 0x50
100198e10  mov  x9, #0x20                      ; ★ 缓冲区头 0x20
100198e14  madd x1, x23, x8, x9                ; 分配字节数 = 0x20 + 新容量*0x50
100198e1c  bl   0x100976ca0                    ; swift_allocObject
100198e24  bl   0x1009768b0                    ; malloc_size(ptr)
100198e28  sub  x8, x0, #0x20
100198e2c  mov  x9, #0x6666666666666666 ; movk x9,#0x6667   ; 魔数除法 /0x50
100198e34  smulh x8, x8, x9 ; asr x9,x8,#5 ; add x8,x9,x8,lsr#63
100198e40  lsl  x8, x8, #1                     ; capacity 存成 2*cap（低位为标志）
100198e44  stp  x22, x8, [x23, #0x10]          ; 新缓冲区: count=oldCount, cap
100198e5c  tbz  w21, #0x0, 0x100198e88          ; w21=x0：bufferIsUnique?
100198e60  mov  w8, #0x50                       ; 就地 memmove 分支：oldCount*0x50 字节
100198e74  add  x8, x22, x22, lsl #2 ; lsl x2, x8, #4   ; 5*count*16 = count*0x50
100198e7c  bl   0x1009768e0                     ; memmove
100198e88  adrp x3, 0x100b1e000 ; add x3, x3, #0xdc8    ; ★ x3 = 0x100b1edc8 = EPUBPrintSource md（326 §1.1）
100198e90  mov  x2, x22
100198e94  bl   0x100976cd0                     ; swift_arrayInitWithCopy(dst,src,count,md)
100198e98  mov  x0, x20
100198e9c  blr  x19                             ; x19 = x4 = _swift_bridgeObjectRelease → 释放旧缓冲区
100198ea0  mov  x0, x23                         ; 返回新缓冲区
```

**裁定**：`0x100022a18` / `0x100022a38` 不是别的「append 实现」，而是 Swift stdlib 特化扩容的**两条调用点**；元素类型由 `0x100198e88` 直接传 `0x100b1edc8`（`EPUBPrintSource` md）钉死，stride 0x50 与 326 §1.1 的字段布局自洽。容量语义：缓冲区 `+0x10` count、`+0x18` 存 `2*capacity|标志`，元素区从 `+0x20` 起，容量回收靠 `malloc_size` 除 0x50。

（余下条目见下文，正在补写）
