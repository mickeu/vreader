# 静页阅读反汇编取证 · PDF 与 Markdown 补证33（第 346 轮）

> 轮次：346。承接 `PDF与Markdown-补证32.md`（326）§3「未证实」5 条 + 316 报告 §3 残留。
> 目标二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）。
> 口径：每条结论「地址 / 指令或字节原文 / 中文解释」；推测标「推断」并给依据；矛盾入「更正」节；未证实入「未证实」节。函数边界取 `r176_fstarts.json`，符号槽取 `r171_fixups.pkl ['fix']`（bind 值 = (ord, name) 三元组），导出符号取 `stubmap.json`。
> 成稿：**闭合 2 条（326 §3-1、§3-2）**、**半闭合 2 条（326 §3-3、§3-4：结构已定，命名/所属未证）**、**更正 1 条**（否证 326 §3-1 的 WebView 量测假设）、**未证实 5 条**（半闭合残留 2 + 316 §3 残留 3）。

---

## 结论速览

| 条目 | 结论 | 强度 |
|---|---|---|
| 326 §3-1「量测用 ObjC 类」 | `0x10001f17c` 内**没有任何 WebView / UIScreen / CoreText 引用**；7 次 `objc_msgSend` 全落在 `NSFileManager`（6 次）与 `NSJSONSerialization`（1 次）。「写临时 HTML → 交 WebView 量测」不成立；量算走 `String.count` / 字符偏移（326 §1.6）+ `URLResourceValues.fileSize` 过滤（判据 8 MiB） | 闭合（含更正） |
| 326 §3-2「`0x100022a18`/`0x100022a38` 慢路径 append」 | 两处都是 Swift stdlib `_ArrayBuffer` 扩容特化体的调用点：thunk `0x1001967ec` → `0x100198d94`，元素 stride **0x50**、缓冲区头 0x20、元素元数据 `0x100b1edc8`（=`EPUBPrintSource` md），容量回读 = `(malloc_size−0x20)/0x50` 再除 2 | 闭合 |
| 326 §3-3「stride 0x78 中间表」 | 不是新「表」：是 **`Set<T>` → `Array<T>` 拷贝**，T 为 0x78 字节 Hashable 结构（插入点 `0x1001c2ed0`，桶 stride 0x78；拷贝点 `0x1000ecff0`）。T 的字段证据：`+0x00` 8 字节值（单独拷进 8B 元素数组）、`+0x68` 是 `Array<String>`（读其末元素 16B String）。**T 的类型名未证** | 半闭合 |
| 326 §3-4「`0x1000083b0` 的 x0」 | 签名 = `(x0: URL, x1: 格式枚举字节, x8: sret → EbookPublication 0x90 B)`；x0 由 async 闭包上下文 `[x22,#0x118]` 捕获，x1 = `w1&0xff` 书格式标签（0=TXT 1=PDF 2=EPUB 3=MD 4=MOBI 5=AZW3，字符串逐条解出）。**x0 是「书文件 URL」还是「书目录 URL」未钉死** | 半闭合 |
| 316 §3-②③④ | 未动，判据原样保留（本轮预算用尽，见 §三.3–§三.5） | 未证实 |

---

## 一、闭合

### 1.35（326 §3-1）「量测用 ObjC 类」= `NSFileManager` + `NSJSONSerialization`，无 WebView

**证据 A — 函数内全部 ObjC 类槽只有两个。** `r346_gotref.py`（对 `r326_1f17c_full.txt` 全 4113 行做 adrp+ldr 折叠 → 命中 `r171_fixups.pkl ['fix']` 的 bind 项）：

```
  1  _OBJC_CLASS_$_NSFileManager       @100021bd0  (adrp x8,0x100b65000 / ldr x0,[x8,#0xf40])
  1  _OBJC_CLASS_$_NSJSONSerialization @1000223e8  (adrp x8,0x100b65000 / ldr x0,[x8,#0xf98])
  4  _OBJC_CLASS_$__TtCs12_SwiftObject @10001fa04
```

槽位逐条对位（fix 表原文）：
```
0x100b65f40 ('bind', 3122, '_OBJC_CLASS_$_NSFileManager')
0x100b65f98 ('bind', 3133, '_OBJC_CLASS_$_NSJSONSerialization')
```

**证据 B — 7 次 `objc_msgSend` 的选择器全部解出**（selref 槽为 rebase → `__cstring` 原文）：

| msgSend 站点 | selref 槽 | 选择器原文 | 语义 |
|---|---|---|---|
| `0x1000207c8` | `0x100b64668` | `stringByDeletingLastPathComponent` | NSString 去末段 |
| `0x100020804` | `0x100b64668` | 同上 | 同上 |
| `0x100021ab0` | `0x100b64668` | 同上 | 同上 |
| `0x100021b70` | `0x100b64670` | `stringByAppendingPathComponent:` | NSString 追加路径段 |
| `0x100021be0` | `0x100b64528` | `defaultManager` | `+[NSFileManager defaultManager]`（前 `0x100021bd0 ldr x0,[x8,#0xf40]` + `0x100021bd4 bl 0x10097697c objc_opt_self`） |
| `0x100021c18` | `0x100b645b0` | `fileExistsAtPath:` | 判存在（`0x100021c28 tbnz w20,#0x0, 0x100022fdc`） |
| `0x1000224b8` | `0x100b64660` | `dataWithJSONObject:options:error:` | 见证据 D |

**证据 C — 无渲染量测：整个函数零 WebView / UIScreen / CoreText 引用。** `r346_gotsites.py <slot...>`（扫全量 101MB `full.asm`，adrp+ldr 折叠命中指定 GOT 槽）实测：

```
_OBJC_CLASS_$_WKWebView  (槽 0x100b66058 = bind 3157, 0x100b66b30 = bind 3157)
   引用站点全部在这些宿主函数内：0x10008283c / 0x1000c8cd4 / 0x10010085c / 0x100105334 /
   0x100105d3c / 0x1002efe94 / 0x1002f4c98 / 0x1008c7520 / 0x1008c7f80   —— 无一在 0x10001f17c
_OBJC_CLASS_$_WKWebViewConfiguration (0x100b65fe8) → 0x100099710 / 0x10009ad24 / 0x10010085c / 0x100105334
_OBJC_CLASS_$_UIScreen (0x100b66158) → 0x1001de0ec(fn 0x1001ddd14) / 0x1001edff4(fn 0x1001ede88)
_CTFramesetterCreateWithAttributedString (0x100b1a568) / _CTFrameDraw (0x100b1a540) /
_CTFrameGetVisibleStringRange (0x100b1a558) 均未在 0x10001f17c 出现
```

`0x10001f17c` 的 500 条 `bl` 的**本地目标全集**（`stubmap` 反解）也不含上述任一函数：
`0x10000a5f0 / 0x10001835c / 0x100018f3c / 0x1000192a0 / 0x10001a634 / 0x10001c984 / 0x10001cc54 / 0x10001d388 / 0x10001e820 / 0x10001edd8 / 0x1000260c8 / 0x100027dcc / 0x100027e30 / 0x100028060 / 0x100028094 / 0x1000282d0 / 0x1000283d0 / 0x1000295f0 / 0x100029840 / 0x100029880 / 0x1000298b4 / 0x1000298e0 / 0x100029998 / 0x100029a38 / 0x100029c5c / 0x1000969e8 / 0x1000ecff0 / 0x1000ed754 / 0x100169040 / 0x10018c3f4 / 0x1001961ec / 0x100196634 / 0x100196658 / 0x1001967ec / 0x1001967f8 / 0x100196814 / 0x100196820 / 0x100197dd8 / 0x100197e0c / 0x100197e28 / 0x100197e4c / 0x100197e80 / 0x10019f3e0 / 0x10019f590 / 0x1001c2ed0 / 0x10042d840 / 0x100971eac / 0x100971f18 / 0x100972224 / 0x100972230 / 0x1009722f0 / 0x10097238c / 0x100972494 / 0x1009724e8 / 0x1009725e4 / 0x100972938 / 0x100974708 / 0x10097484c / 0x100974930 / 0x100974948 / 0x10097496c / 0x100974a5c / 0x100974af8 / 0x100974c00 / 0x100974c54 / 0x100974c60 / 0x100974c9c / 0x100974ca8 / 0x1009750ec / 0x100975638 / 0x100975650 / 0x1009756a4 / 0x1009756b0 / 0x100975908 / 0x100975bd8 / 0x100975bf0 / 0x100975bfc / 0x100975ddc / 0x100975ea8 / 0x100976010 / 0x100976634 / 0x1009768d4 / 0x100976964 / 0x10097697c / 0x100976ca0 / 0x100976cd0 / 0x100976d78 / 0x100976dcc / 0x100976e14 / 0x100977000 / 0x100977060 / 0x100977120 / 0x10097712c / 0x10097721c`。

**证据 D — 函数真正做的事（量算 + 文件闸门 + JSON）**：`r340_syms.py 0x10001f17c 0x1000231c4` + stubmap 解出的关键调用：

```
10001f7f0  bl 0x10097238c  URL.resourceValues(forKeys:)      ; 取 URLResourceValues
10001f840  bl 0x100972224  URLResourceValues.fileSize.getter ; x28=Int, w27=optional
10001f860  tbnz w27,#0x0, 0x10001f86c
10001f864  cmp  x28, #0x800, lsl #12   ; ★ 上限 0x800000 = 8 MiB
10001f868  b.le 0x10001f8a8            ; 超过 8MiB 判失败
100022bf4  bl 0x1009756b0  String.write(to:atomically:encoding:)  ; x0=[x19,#0xa0] URL, w1=1, x2=内容,[x3]=UTF8
1000224b8  bl 0x100976964  objc_msgSend(NSJSONSerialization, dataWithJSONObject:options:error:)
                            ; x2 = x25（= 0x10002248c Dictionary._bridgeToObjectiveC 的返回值）, w3=2, x4=&[x19,#0x4c0]
10002248c  bl 0x100974708  Dictionary._bridgeToObjectiveC() → NSDictionary
1000224dc  bl 0x1009725e4  Data._unconditionallyBridgeFromObjectiveC(NSData) → Data（回读 JSON 字节）
```

⇒ `fileSize` 是**输入侧体量闸门（8 MiB）**，不是「量测渲染结果」。量算本身是 `String.count`（`0x100974c00`）+ 字符偏移累加（326 §1.6）。

**证据 E（附带新事实）**：函数引用 Swift 类 `_TtC11CryptoSwift15StreamDecryptor`（rebase 槽 `0x100b64020`，站点 `0x100021578`，由 `r346_gotref.py` 的 rebase-cstring 扫描列出）⇒ 该函数里有 CryptoSwift 流式解密环节（EPUB 混淆/加密容器），与「量测」无关。

**裁定**：`0x10001f17c` 的 7 次 objc_msgSend 全是 `NSFileManager` + `NSJSONSerialization`，没有任何浏览器渲染量测；326 §3-1 的「写临时 HTML → 交给某 WebView 量测 → 读回」假设**被否证**（见 §二.1）。

---

### 1.36（326 §3-2）`0x100022a18` / `0x100022a38` = Swift `Array` 扩容慢路径（元素 stride 0x50 = `EPUBPrintSource`）

**两处入口原文**（`r326_1f17c_full.txt` 行 3600+ 区）：

```
100022a18  ldr  x3, [x19, #0xe0]        ; 数组（与快路径 0x1000219a8 同槽 = Array<EPUBPrintSource>）
100022a1c  ldr  x8, [x3, #0x10]         ; count
100022a20  add  x1, x8, #0x1            ; minimumCapacity = count+1
100022a24  mov  w0, #0x0                ; bufferIsUnique = false（非唯一引用 → 必须复制）
100022a28  mov  w2, #0x1                ; growForAppend = true
100022a2c  bl   0x1001967ec             ; ★ 扩容
100022a30  mov  x3, x0                  ; 新缓冲区
100022a34  b    0x1000219ac             ; 回快路径（ldp x26,x8,[x3,#0x10] 之后）继续写元素
---
100022a38  cmp  x8, #0x1                ; x8 已在 0x1000219ac 处 lsr #1 → 是 capacity
100022a3c  cset w0, hi                  ; bufferIsUnique = (capacity > 1)
100022a40  mov  x1, x20                 ; minimumCapacity = 旧 count+1
100022a44  mov  w2, #0x1                ; growForAppend = true
100022a48  bl   0x1001967ec
100022a4c  mov  x3, x0
100022a50  b    0x1000219bc             ; 回快路径 str x20,[x3,#0x10] 前
```

**触发条件（快路径内）**：
```
1000219a4  tbz  w0, #0x0, 0x100022a18   ; swift_isUniquelyReferenced_nonNull_native == 0 ⇒ 0x100022a18
1000219b4  cmp  x26, x8, lsr #1         ; count vs capacity(=x8>>1)
1000219b8  b.hs 0x100022a38             ; 满/超 ⇒ 0x100022a38
```

**thunk `0x1001967ec`（12 B，`r326_dump.py 0x1001967bc 0x100196818`）**：
```
1001967ec  adrp x4, 0x100b1d000
1001967f0  ldr  x4, [x4, #0x9f0]        ; fix bind 2498 = _swift_bridgeObjectRelease（第 5 个隐参：释放旧缓冲区）
1001967f4  b    0x100198d94             ; 特化体（0x128 B：0x100198d94..0x100198ebc）
```

**特化体 `0x100198d94` 关键指令**（`r326_dump.py 0x100198d94 0x100198ebc`）：
```
100198db4  tbz  w2, #0x0, 0x100198de4         ; growForAppend==false → 容量取 x1
100198db8  ldr  x9, [x20, #0x18]              ; 旧 capacity|flags
100198dbc  lsr  x8, x9, #1                    ; cap = capacity>>1
100198dc0  cmp  x8, x1 ; b.ge 0x100198de8     ; cap >= min ⇒ 用 cap
100198dd4  and  x8, x9, #0xfffffffffffffffe
100198dd8  cmp  x8, x1 ; csel x8, x8, x1, gt  ; 否则 max(2*cap, min)（几何增长）
100198de8  ldr  x22, [x20, #0x10]             ; oldCount
100198df0  csel x23, x8, x22, gt              ; 新容量
100198e08  bl   0x1000260c8                   ; swift_getTypeByMangledNameInContext（Array 元数据）
100198e0c  mov  w8, #0x50                     ; ★ 元素 stride 0x50
100198e10  mov  x9, #0x20                     ; ★ 缓冲区头 0x20
100198e14  madd x1, x23, x8, x9               ; 申请字节 = 0x20 + 新容量*0x50
100198e1c  bl   0x100976ca0                   ; swift_allocObject
100198e24  bl   0x1009768b0                   ; malloc_size
100198e28  sub  x8, x0, #0x20
100198e2c  mov  x9, #0x6666666666666666 ; movk x9, #0x6667   ; 魔数除 0x50
100198e34  smulh x8, x8, x9 ; asr x9, x8, #5 ; add x8, x9, x8, lsr #63
100198e40  lsl  x8, x8, #1                    ; capacity 存成 2*cap
100198e44  stp  x22, x8, [x23, #0x10]         ; 新缓冲区 count/capacity
100198e88  adrp x3, 0x100b1e000 ; add x3, x3, #0xdc8   ; ★ 0x100b1edc8 = EPUBPrintSource md
100198e94  bl   0x100976cd0                   ; swift_arrayInitWithCopy(dst,src,count,md)
100198e9c  blr  x19                           ; x19 = x4 = _swift_bridgeObjectRelease（释放旧缓冲区）
100198ea0  mov  x0, x23                       ; 返回新缓冲区
```

**裁定**：两处即 Swift stdlib 「consume & create new buffer」的两个调用点；元素类型由 `0x100198e88` 传入的 `0x100b1edc8`（`EPUBPrintSource` md）钉死，与 326 §1.1 的 8 字段 / stride 0x50 / size 0x50 自洽。缓冲区布局：`+0x10` count、`+0x18` `2*capacity|标志`、元素区自 `+0x20`，容量回读用 `malloc_size`。

---

### 1.37（326 §3-3，半闭合）stride 0x78 的「中间表」= `Set<T>` → `Array<T>` 拷贝，T 是 0x78 B 的 Hashable 结构

**证据 A — 这是 `Array<T>`（连续），元素区自 +0x20**：
```
1000204d4  ldr  x25, [x19, #0x1b0]     ; 数组对象
1000204d8  ldr  x26, [x25, #0x10]      ; count
1000204dc  cbz  x26, 0x100020aa0
1000204e0  mov  x23, #0x0              ; i = 0
1000204e4  add  x27, x25, #0x20        ; 元素区基址
100020500  mov  w8, #0x78
100020504  madd x8, x23, x8, x27       ; elem = base + i*0x78
100020508  ldp  q0, q1, [x8]           ; 逐 16B 拷 0x78 字节到栈 [x19,#0x4c0..0x538]
```

**证据 B — 这个数组是 `Set<T>` 转出来的**：来源链 `0x100020104 ldr x25,[x19,#0x4c0]` ← `0x1000200e4 str x0,[x19,#0x4c0]`，x0 = `bl 0x1000ecff0` 的返回值（x0 入参是 `[x19,#0xd8]`，即 `0x100020018` 存进去的 Set）。
- `0x1000ecff0`（0x8c B）：`1000ed008 ldr x20,[x0,#0x10]`（Set 的 count）；count==0 → 返回 `__swiftEmptyArrayStorage`（`0x100b1d970`）；否则 `1000ed018 bl 0x1001979a4` → `1000ed030 bl 0x100095808` → `1000ed044 bl 0x10009cc8c`，返回 `x19`（Array）。
- `0x100095808`（0x1a8 B）是 **哈希桶位图遍历**：`1000958b4 rbit x8,x25 / 1000958b8 clz x8,x8 / 1000958c0 and x25,x9,x25`（64 位位图逐位），`1000958cc mov w10,#0x78 / 1000958d0 madd x1,x8,x10,x9` → 桶 stride 0x78。
- `0x1001c2ed0`（0x164 B）是 **Set 插入**：`1001c2fc0 str x21,[x9,x0,lsl #3]`（哈希数组，storage+0x30）、`1001c2fb0/1001c2fb8 ldr/orr/str x10,[x9,#0x40]`（位图，storage+0x40）、`1001c2f7c ldr x8,[x8,#0x38]`（桶，storage+0x38）、`1001c2fc8 mov w10,#0x78 / 1001c2fcc madd x9,x0,x10,x9`、`1001c2fd0..1001c2ff4` 把 0x78 字节从 `[x19]` 整块拷入桶、`1001c2ff8 ldr x9,[x8,#0x10] / adds #1 / str`（count+1）；哈希由 `1001c2efc bl 0x10018c3f4` 计算，`1001c2f60` 再算一次做去重比较。
- 插入调用点：`0x10001ffe4 ldr x20,[x19,#0xd8]` / `0x10001ffee bl 0x100977000`（唯一引用检查）/ `0x10001fff8 add x0,x19,#0x330`（元素，0x10001ff90..0x10001ffe0 逐槽填 15×8B）/ `0x10001fffc add x20,x19,#0x4c0`（Set 槽）/ `0x100020004 bl 0x1001c2ed0` / `0x100020018 ldr x8,[x19,#0x4c0]; str x8,[x19,#0xd8]`。

**证据 C — T 的字段（只列有指令依据的）**：
- **`+0x00` = 8 字节值**：`1000216b0 mov w8,#0x78 / 1000216b4 umull x8,w26,w8 / 1000216b8 add x22,x8,#0x20 / 1000216c4 ldr x23,[x24,x22]`（取元素首字）→ `100021704..10002170c str x23,[x8,#0x20]`（`x8 = x20 + x27<<3`，8 字节元素数组）⇒ `+0x00` 单字被收入一个 `Array<8B>`。
- **`+0x68` = `Array<String>`**：`100020198 ldr x8,[x19,#0x528]`（复制基址 0x4c0 + 0x68）；`10002019c ldr x9,[x8,#0x10]!`（Array 对象 +0x10 = count，写回 x8）；`1000201a0 cbz x9, 下一元素`；`1000201a4 add x8,x8,x9,lsl #4`；`1000201a8 ldp x20,x23,[x8]` ⇒ 取 `base+0x10+count*16 = (base+0x20)+(count-1)*16` = **最末一个 16 字节 String**；随后 `1000201c8 bl 0x10001cc54(x20,x23)` 派生一个值，非 nil 时 `100020218 str x20,[x9,#0x20]` 追加进 `[x19,#0x1b8]` 的 8B 数组。
- T 由 15 个 8 字节槽拼出（`0x10001ff90`..`0x10001ffe0`：`str x26,x22,x25,[x190],x23,x24,x27,[x28],x20,[0x78 双字],[0x20],[0x40],[0x58],x0`）⇒ 0x78 字节，与 stride 0x78 自洽。

**裁定（半闭合）**：326 的「打印页 → section 归属中间表」猜测**不准确**；实为 `Set<T>`→`Array<T>`。T 的类型名本轮未证（见 §三.1）。

---

### 1.38（326 §3-4，半闭合）`0x1000083b0` 的入参：`x0 = 书的 Foundation URL`，`x1 = 格式枚举字节`，`x8 = sret`

**证据 A — 包装函数 `0x100008358`（0x58 B）**：
```
100008368  mov x19, x8          ; sret 指针
10000836c  mov x8, sp           ; 本地 0xb0 缓冲
100008370  bl  0x1000083b0      ; x0/x1 原样透传
```

**证据 B — 唯一业务调用点 `0x1000080f8`（0x260 B）**：
```
100008124  mov  x27, x0         ; 入口 x0 = URL
100008120  mov  x24, x1         ; 入口 x1 = 格式标签（w24 就是 w1）
100008128  mov  x22, x8         ; 入口 x8 = sret
10000812c  and  w8, w1, #0xff   ; ★ 只用低字节做格式分支
100008130  cmp  w8, #0x2 ; b.le 0x100008208
100008228  mov  w0, #0x5854 ; 10000822c movk w0, #0x54, lsl #16          ; fmt 0 → "TXT"
100008218  mov  w0, #0x4450 ; 10000821c movk w0, #0x46, lsl #16          ; fmt 1 → "PDF"
100008234  （fmt 2 无名，直接落 0x10000823c）                             ; fmt 2 → EPUB
100008164  mov  w12, #0x444d                                             ; fmt 3 → "MD"
10000816c  mov  w14, #0x4f4d ; 100008170 movk w14, #0x4942, lsl #16       ; fmt 4 → "MOBI"
10000814c  mov  w12, #0x5a41 ; 100008150 movk w12, #0x3357, lsl #16       ; fmt 5 → "AZW3"
10000818c  mov  w2, #0x5045 ; 100008190 movk w2, #0x4255, lsl #16         ; 比较串 "EPUB"
10000819c  bl   0x100975ea8   ; stringCompareWithSmolCheck
1000081b0  add  x8, x19, #0xb0     ; sret 缓冲
1000081b4  mov  x0, x27            ; ★ x0 = URL
1000081b8  mov  x1, x24            ; ★ x1 = 格式标签
1000081c0  bl   0x1000083b0
```

**证据 C — `0x1000083b0` 内两个入参各自的去向**：
```
1000083d8  mov  x28, x1        ; 保存格式标签
1000083dc  mov  x23, x0        ; 保存 URL
1000083e0  mov  x25, x8        ; sret
100008808  bl   0x100972434    ; URL.deletingLastPathComponent（326 §1.7，x0 派生自 x23）
100008620  ldr  x24, [x19, #0xb8]   ; 恢复 URL
100008624  mov  x0, x24
100008628  mov  x1, x28             ; ★ 格式标签只在这里被消费
100008630  bl   0x10001be70         ; (URL, 格式标签) → 再进一层（0x10001be70 内 bl 0x100972230 URLResourceValues.VMa）
```

**证据 D — 上游捕获点**（`0x10009859c` → `0x10005ad14` 闭包上下文）：
```
10005ad14  ldr  x0, [x22, #0x118]      ; 捕获的 URL
10005ad18  ldrb w1, [x22, #0x120]      ; 捕获的格式字节
10005ad1c  add  x8, x22, #0x10         ; sret 到上下文内
10005ad24  bl   0x10009859c            ; → 100098708 bl 0x1000080f8
10005ace4  stp  x0, x3, [x22, #0x110]  ; 捕获时（0x10005acfc 段）存 URL/附带值
10005ace0  strb w4, [x22, #0x120]      ; 捕获时存格式字节
```

**裁定**：`0x1000083b0(x0: URL, x1: 格式标签字节, x8: sret → EbookPublication 0x90 B)`。x0 是「书侧的 URL」，由 async 闭包从上游上下文捕获；x1 是书格式枚举（0..5）。**x0 到底是「书文件 URL」还是「书目录 URL」本轮未钉死**（见 §三.2）。

---

## 二、更正

1. **更正 326 §3-1 的「WebView 量测」假设**（原结论：「7 次 objc_msgSend、String.write、URLResourceValues.fileSize 明显是写临时 HTML → 交给某 WebView 量测 → 读回」）。
   - 新证据：见 §1.35 证据 B/C/D —— 7 次 msgSend 的接受者只有 `NSFileManager`（6）与 `NSJSONSerialization`（1），选择器逐条解出；整个 `0x10001f17c` 及其 bl 目标表里没有任何 WKWebView / UIScreen / CoreText 引用；`fileSize` 是 `cmp x28,#0x800, lsl #12` 的 8 MiB 上限闸门；`String.write` 的用途是写生成物（`0x100022bd0 bl 0x1000282d0` 取 UTF8 编码元数据 → `0x100022bf4`）。
   - 改判理由：326 的推断基于「objc_msgSend 计数」这一间接信号，本轮把每条 msgSend 的选择器与每个 ObjC 类槽全部解出后该信号不再支持 WebView；且 WebView 引用站点集中在 `0x10008283c/0x1000c8xxx/0x1001xxxxx` 等其它模块，与本函数无调用关系。
   - 保留部分：326 §1.4/§1.5（两处元素构造点、五步链写 `+0x88`）继续成立，本轮未发现反例。

2. **补正 326 §2-2 的「`0x100022a18/0x100022a38` 是另一套 append 慢路径代码」**：不是另写的代码，而是 Swift stdlib 扩容特化体的两个调用点（§1.36），元素类型由 `0x100198e88` 传 `0x100b1edc8`（`EPUBPrintSource` md）直接互证。

---

## 三、未证实

1. **0x78 字节 Hashable 结构 T 的类型名**（承 §1.37）。已证：`Set<T>` 插入点 `0x1001c2ed0`（hash `0x10018c3f4`、桶 stride 0x78 @storage+0x38、哈希 @+0x30、位图 @+0x40、count @+0x10）、`Set→Array` 拷贝 `0x1000ecff0`、构造点 `0x10001ff90..0x10001ffe0`（15 槽拼 0x78 B）。未证：T 的 Swift 类型名 / 字段名 —— 该函数内**没有对 T 的 metadata 或 typeref 的直接引用**（构造走栈上逐槽 `str`，Set/Array 元数据在 `0x1001c2ed0`/`0x1000ecff0` 内部解析），只能从 `0x10001ffe0` 那 15 个槽的上游来源反推字段语义。下一步：追 15 槽各自的上游定义（`0x10001ff90..0x10001ffe0` 读的 `[x19,#0x190]/[x19,#0x20]/[x19,#0x40]/[x19,#0x58]/[x19,#0x78 双字]/[x19,#0x28]/x26/x22/x25/x23/x24/x27/x28/x20/x0`），或对 `Set` 的 `T` 做 `swift_getTypeByMangledNameInContext` 上下文串反查。

2. **`0x1000083b0` 的 x0 是「书文件 URL」还是「书目录 URL」**（承 §1.38）。已证：x0 是 `Foundation.URL`（`0x100008808 URL.deletingLastPathComponent`），再 `appendingPathComponent("publication-v1", isDirectory:true)`（326 §1.7）；采集点是 async 闭包上下文 `[x22,#0x118]`（`0x10005ad14`），写入点是 `0x10005ace4`。未证：闭包创建处（`0x10005acfc` 之前）x0 的构造来源（是 `book.xxx` 文件 URL 还是 `book/` 目录 URL），本轮未追 `0x10005acfc` 的调用者（`0x1000468f8 / 0x10005f45c / 0x100092be0 bl 0x10005ad98` 三处）。判据更新：若要区分，读「`deletingLastPathComponent` 之后补 `publication-v1`」这一拼法即可反推（若 x0 是文件，`publication-v1` 与书文件同级；若 x0 是目录，`publication-v1` 在上一级）——需要设备侧实际目录样本或继续追闭包构造。

3. **316 §3-② 语言枚举字节的写入点**（原封不动）：`0x10018a4b0` 的 17 个调用点出参来自 `ldrb [xN,#0x10]`（@Observable 语言字段）或 `ldrb [x0]`；该字段的 setter / 初始化点仍未查。判据不变：若来自 `UserDefaults`/JSON 的 `Int→UInt8` 截断，可塞 0x24，落点 "zh-Hans"（无崩溃）。

4. **316 §3-③ `0x10018a4b0` 跳表 0x25..0xff 的非零槽**（原封不动）：135 非零 / 121 零槽，只有 36 个能对上 0x00..0x23 的 case；其余（`0x26=30`、`0x28=108`、`0x30=149` …）指向的 case 块未解码。判据不变。

5. **316 §3-④ `Foundation.UUID` / `Foundation.Date` 的 Size/Stride**（原封不动）：需 dyld shared cache，本环境不可静态证，只能保留推断。

---

## 四、本轮脚本与命令（可复现，均落 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r346_gotref.py <asm_dump>` | ★ 解析 dump 里 `adrp xN,page` + `ldr/ldrb/add xM,[xN,#imm]`，折叠成绝对槽地址后查 `r171_fixups.pkl ['fix']`：bind → 打印 `count + 符号名 + 首站地址`；配合另一段（rebase → cstring）可同时列出选择器/类名 |
| `r346_gotsites.py <slot_hex> ...` | ★ 全量扫 `full.asm`（101 MB，约 50 s）找 adrp+ldr/add/str 折叠命中指定 GOT 槽的站点，并按 `r176_fstarts.json` 报宿主函数（用于判「某 ObjC 类是否被某函数/其所在模块引用」） |
| `r346_9859c.txt` | `0x10009859c` 头部 dump（1.38 上游证据） |
| 复用 | `r326_dump.py`（跨页安全的区间 dump）、`r326_1f17c_full.txt`（`0x10001f17c` 全量 4113 行）、`r326_83b0.txt`、`r340_syms.py`、`stubmap.json`、`r171_fixups.pkl`、`r176_fstarts.json` |

复算命令：

```
cd /tmp/txtr
# ① 全函数 dump（务必用 r326_dump，勿用 r304_ann）
python3 r326_dump.py 0x10001f17c 0x1000231c4 > r326_1f17c_full.txt
# ② 函数内 ObjC 类/导入槽（本案答案：NSFileManager / NSJSONSerialization）
python3 r346_gotref.py r326_1f17c_full.txt
# ③ 选择器原文（selref → rebase → cstring）
python3 - <<'EOF'
import pickle
fx=pickle.load(open('/tmp/txtr/r171_fixups.pkl','rb'))['fix']
f=open('/tmp/txtr/Payload/txt-reader.app/txt-reader','rb'); B=0x100000000
def cstr(a):
    f.seek(a-B); o=b''
    while True:
        c=f.read(1)
        if not c or c==b'\0': break
        o+=c
    return o
for slot in (0x100b64668,0x100b64670,0x100b64528,0x100b645b0,0x100b64660):
    v=fx[slot]; print(hex(slot), v, cstr(v[1]))
EOF
# ④ WKWebView / UIScreen 引用站点（证明不在 0x10001f17c）
python3 -c "import pickle;fx=pickle.load(open('r171_fixups.pkl','rb'))['fix'];print([(hex(a),v[2]) for a,v in fx.items() if v[0]=='bind' and v[2] in ('_OBJC_CLASS_\$_WKWebView','_OBJC_CLASS_\$_WKWebViewConfiguration','_OBJC_CLASS_\$_UIScreen')])"
python3 r346_gotsites.py 0x100b66058 0x100b66b30 0x100b65fe8 0x100b66158
# ⑤ 慢路径 append（326 §3-2）
python3 r326_dump.py 0x1001967bc 0x100196818      # thunk 0x1001967ec → 0x100198d94
python3 r326_dump.py 0x100198d94 0x100198ebc      # 特化体（stride 0x50、md 0x100b1edc8）
# ⑥ stride 0x78（326 §3-3）
python3 r326_dump.py 0x1000204d4 0x100020550      # Array<T> stride 0x78 遍历
python3 r326_dump.py 0x1001c2ed0 0x1001c3034      # Set.insert（桶 stride 0x78）
python3 r326_dump.py 0x1000ecff0 0x1000ed0c0      # Set → Array
python3 r326_dump.py 0x100095808 0x1000958d8      # 位图桶遍历 stride 0x78
# ⑦ 0x1000083b0 入参（326 §3-4）
python3 r326_dump.py 0x1000080f8 0x1000083b0      # 包装 + 格式标签分支
python3 r326_dump.py 0x10005ace0 0x10005ae00      # 闭包上下文捕获点
rg -N 'bl\t0x1000083b0|bl\t0x1000080f8|bl\t0x10009859c' full.asm
```

---

## 五、统计

- **闭合 2 条**：326 §3-1（量测 ObjC 类 = NSFileManager + NSJSONSerialization）、326 §3-2（0x100022a18/a38 = Swift Array 扩容特化体两调用点）。
- **半闭合 2 条**：326 §3-3（stride 0x78 = Set<T>→Array<T>，T 名未证）、326 §3-4（x0=URL / x1=格式标签 / x8=sret，URL 语义未钉死）。
- **更正 1 条**（否证 326 §3-1 的 WebView 量测假设）+ **补正 1 条**（326 §2-2）。
- **未证实 5 条**：半闭合残留 2（T 类型名、x0 语义）+ 316 §3-②③④ 3 条（原样保留，判据已写清）。
