# TXT 页范围缓存策略专项（第97轮）

**目标**：静页阅读 App Store `txt-reader`（bundle `txt-reader`）1.2.10，arm64 主镜像。以下地址均为 vaddr（镜像基址 `0x100000000`）。本报告仅把反汇编、Swift field metadata、ObjC selector relocation 能直接支持的事项列为事实；无法闭合者明确标注“未证实”。

## 一、Key 生成、容器类型与读写路径

### 1. `cache` 是 `NSCache<NSString, Value>`，不是 Swift Dictionary；`keys` 与 `generations` 才是两个 Swift Dictionary

**结论（已闭合）**：`ReaderPageRangeMemoryCache` 的 `+0x20 cache` field metadata 类型为 `So7NSCacheCySo8NSStringC...`，即 key 的 ObjC 类型为 `NSString`；值为嵌套类型 `ReaderPageRangeMemoryCache.Value`。`+0x28 keys`、`+0x30 generations` 的 typeref 均为 `SDy...`（Swift Dictionary）。

**依据：**

```text
0x1009d9910 → 0x100aa6404 (field descriptor)
fields = lock, diskLock, cache, keys, generations
```

`0x100aa6404` 的五个 field typeref（按 field 顺序）中：

```text
lock        → 0x1009ea526  "So6NSLockC"
diskLock    → 0x1009ea526  "So6NSLockC"
cache       → 0x100a1cb12  "So7NSCacheCySo8NSStringC..."
keys        → 0x100a1cb32  "SDy..."
generations → 0x100a10bde  "SDy..."
```

初始化对物理 offset 的绑定见：

```asm
0x10022fad4  str x0,[x20,#0x20]   ; cache
0x10022fae8  str x0,[x20,#0x28]   ; keys
0x10022faf4  str x0,[x20,#0x30]   ; generations
```

中文解释：页范围对象本身由 ObjC `NSCache` 索引；`keys/generations` 是协同元数据字典。不能把 `+0x28` 误写成页值主缓存。

### 2. 内存主 key 是由两个 Swift String 分量组成并规范化为仅 `[A-Za-z0-9_]` 的 `NSString`

**结论（已闭合）**：内存 `NSCache` 的查询和写入均先调用 `0x100243bec` 生成 Swift String，之后经 `Foundation._bridgeToObjectiveC` 变成 `NSString` 作为 `NSCache` key。该生成器接受两个 String ABI 参数（`x0/x1` 为第一 `String`，`x2/x3` 为第二 `String`），逐 Unicode scalar 扫描，仅保留 letter、number、下划线；其他字符被替换为 `_`。这证明 key **由两个字符串成分组成，并已 sanitizer 化**。

**生成函数证据：**

```asm
; 0x100243bec 的 ABI 入口：x0,x1,x2,x3 四个机器字
0x10021f52c  mov x0,x24
0x10021f530  mov x1,x23
0x10021f534  mov x2,x22
0x10021f538  mov x3,x21
0x10021f53c  bl 0x100243bec
0x10021f540  mov x21,x1
0x10021f544  bl Foundation._bridgeToObjectiveC ; String → NSString
0x10021f55c  mov x0,x20                         ; cache = this+0x20
0x10021f560  mov x2,x22                         ; NSString key
0x10021f564  bl objc_msgSend
```

`0x100243d70`（同一 sanitizer 的公开调用点）显示其字符筛选逻辑：

```asm
0x100243eb8  bl isLetter
0x100243ec4  tbnz w0,#0,0x100243ee8
0x100243ec8  bl isNumber
0x100243ed4  tbnz w0,#0,0x100243ee8
0x100243ed8  cmp x21,#0x5f                    ; '_'
0x100243ee8  bl append                         ; 保留 letter/number/_
0x100243f18  ... mov w2,#0x5f ...
0x100243f2c  bl _stringCompareWithSmolCheck   ; 其余替为 '_'
```

**读 cache 的证据：**

```asm
0x10021f514..51c  取 this+0x10 lock 并 lock
0x10021f528         ldr x20,[x20,#0x20]
0x10021f52c..53c    两 String 分量 → 0x100243bec
0x10021f544         _bridgeToObjectiveC
0x10021f554         x1=[0x100b64000+0xf98]    ; selector ref
0x10021f55c..564    objc_msgSend(cache, selector, NSString-key)
0x10021f578..594    若返回对象非空，取其 payload（否则返回 0）
```

**本轮边界。** 这两个 String 分量的业务字段名无法由本段 ABI 单独命名。特别是，“bookId + styleSignature”、“bookId + size”或“style + size”的具体组合均**未证实**；不能以文件名的 UUID 分量替代内存 key。能实现的最低可靠行为只是：`sanitize(componentA) + separator? + sanitize(componentB)` 的具体连接格式必须继续由 `0x100243bec` 全函数返回值/调用者参数追溯后确认。

### 3. `keys` 字典记录按 key 关联的桥接对象；其值对象长度大于 192 时触发更新路径，但这不是 LRU 的充分证据

**结论（已闭合到数据流）**：generation 命中后，`0x10021fbc4` 会对 `+0x28 keys` 进行 native Dictionary lookup / COW update；value slot 写入在 `0x10021fe78..fe98`。随后读取该 value object 的 `+0x10`，并以 `0xc0`（192）判断，超过时走 `0x10021ff14..220060` 的重建/替换分支。

```asm
0x10021fd70  add x0,x22,#0x28
0x10021fd80  bl swift_beginAccess
0x10021fd84  ldr x0,[x22,#0x28]
0x10021fd88  bl swift_isUniquelyReferenced_nonNull_native
0x10021fd9c  str x8,[x22,#0x28]               ; COW sentinel
0x10021fda4  bl 0x10018c4e4                   ; Dictionary lookup
...
0x10021fe78  ldr x19,[x20,#0x38]
0x10021fe88  add x20,x19,x23,lsl#3            ; value slot
0x10021fe98  bl 0x10042dbd8                   ; 写入/assign helper
...
0x10021ff00  ldr x19,[x23,#0x10]
0x10021ff0c  cmp x19,#0xc0
0x10021ff10  b.ls 0x10021ff8c
0x10021ff14..0x100220060                       ; >192 的替换路径
```

**未证实：** value 的精确 Swift 类型、`+0x10` 是否为 Array count，以及 192 是否是 recency/key-list 上限。没有 `removeFirst`、数组头部移动、时间戳比较或 `NSCache` delegate 证据时，禁止称为 LRU/FIFO。

### 4. 磁盘文件 key 与内存 key 不同：文件名是 `v9-<UUID.description>-<sanitized(second String)>.json`

**结论（已闭合）**：读写均构造相同文件名：固定 `v9-` + UUID description + `-` + `0x100243d70` 的 sanitizer 输出 + `.json`。这里的 `<UUID>` 和第二 String 的业务意义尚未证实。

```asm
; 读：0x10021f6a0..718
0x10021f6a0..6ac  小端 "v9-"
0x10021f6c8       CustomStringConvertible.description ; UUID
0x10021f6e0..6e8  append '-'
0x10021f6ec..6f4  两字 String → 0x100243d70
0x10021f708..718  append ".json"

; 写：0x100220318..38c，同构
0x100220318..324  "v9-"
0x100220340       UUID description
0x100220358..360  '-'
0x100220364..368  0x100243d70
0x10022037c..38c  ".json"
```

## 二、容量、淘汰与第三参数检查

### 1. `0x60=96` 是 `NSCache.countLimit`；`0x7530=30000` 是 `NSCache.totalCostLimit`

**结论（已闭合）**：此前无名的两次 ObjC message 现已通过 selector-ref 原始指针解出：`0x100b64ff8` 指向 `__objc_methname` 的 `setCountLimit:`，`0x100b64ff0` 指向 `setTotalCostLimit:`。`ReaderPageRangeMemoryCache.init` 将 `96` 和 `30000` 分别传入它们。

**selector 指针原文（vaddr → 原始 64-bit 指针低 32 位 → C-string）：**

```text
[0x100b64ff8] = 0x0000000100ab891a → "setCountLimit:"
[0x100b64ff0] = 0x0000000100ab8f6b → "setTotalCostLimit:"
```

**调用指令：**

```asm
0x10022faf8  ldr x0,[x20,#0x20]            ; NSCache
0x10022fafc  adrp x8,0x100b64000
0x10022fb00  ldr x1,[x8,#0xff8]            ; 0x100b64ff8=setCountLimit:
0x10022fb04  mov w2,#0x60
0x10022fb08  bl objc_msgSend                ; countLimit = 96

0x10022fb0c  ldr x0,[x20,#0x20]
0x10022fb10  adrp x8,0x100b64000
0x10022fb14  ldr x1,[x8,#0xff0]            ; 0x100b64ff0=setTotalCostLimit:
0x10022fb18  mov w2,#0x7530
0x10022fb1c  bl objc_msgSend                ; totalCostLimit = 30000
```

**中文解释：** 96 是 `NSCache` 对象计数上限，30000 是总 cost 上限；具体逐项 cost 如何传入（是否恒为 1、按页数或内存字节）未在本轮命中，因此不能把 30000 说成“页数阈值”或“30 秒 TTL”。`NSCache` 自身的逐出受系统实现控制，主二进制未实现 LRU 链表。

### 2. 未发现此实例的显式 `removeAllObjects` / `removeObjectForKey:` 调用，不能虚构手工淘汰策略

**事实边界：** 镜像 ObjC method-name 表中确有：

```text
0x100ab8160 "removeAllObjects"
0x100ab81d4 "removeObjectForKey:"
```

但本轮针对 `ReaderPageRangeMemoryCache` 的已闭合调用点（`0x10021e8f0/0x10021f4f0/0x10021f5c4/0x10021fbc4/0x100220090/0x10022fa80`）未见对这两个 selector 的装载/消息发送。已确认的 `NSCache` 操作是 `objectForKey:` 型读取和配置两个 limit；写入 selector的精确名称/参数尚待由 `0x10021fbc4` 内 `+0x20` 调用的 selector relocation 单独解码。

**结论：** 本轮没有证实应用侧手工 `removeAll`、`removeValue`、LRU 链表或第三个容量参数。唯一已闭合的容量约束是 NSCache 的两项 limit。

### 3. 第三处容量参数：未证实

全缓存构造中已闭合的 `NSCache` 容量 selector 仅上述两处。`0xc0` 是 `keys` 字典 value 关联对象 `+0x10` 的局部阈值，语义未闭合，故不能列作“第三处容量参数”。

## 三、generations 失效门控与分页调用者

### 1. generation 等值是命中必要条件；不等即直接绕开内存命中路径

**结论（已闭合）**：读取函数 `0x10021fbc4` 从 `this+0x30 generations` 查询（lookup key 在调用前保存于栈），取 native dictionary value slot 后与入参 `x23` 比较；不等跳 `0x10021fe14`，不进入 key 构造、NSCache 读取与 `keys` 更新区。

```asm
0x10021fbe8  mov x23,x5                       ; caller-supplied generation
...
0x10021fc68  add x0,x20,#0x30
0x10021fc78  bl swift_beginAccess
0x10021fc7c  ldr x20,[x20,#0x30]
0x10021fc98  bl 0x10018c4e4                   ; Dictionary lookup
0x10021fc9c  tbz w1,#0,0x10021fe00
0x10021fca0  ldr x8,[x20,#0x38]
0x10021fcb0  ldr x19,[x8,x0,lsl#3]
0x10021fcc4  cmp x19,x23
0x10021fcd4  b.ne 0x10021fe14                 ; generation mismatch → miss

; 只有相等才继续：
0x10021fcd8..fce8  组装 String key 后调用 0x100243bec
0x10021fcf4         ldr x20,[x22,#0x20]       ; NSCache
0x10021fd70..fe98  访问/更新 keys 字典
```

中文解释：generation 不相等时是 cache miss；这是必要条件，不足以说明 generation 何时或如何递增。

### 2. `generations` 有独立查询 helper；其返回值是可选整数式词槽，读取路径支持“无 key → 0”

**结论（已闭合）**：`0x10021e8f0` 在 `this+0x30` 上做 native Dictionary lookup。空 storage 或 lookup miss 时将 `x21=0`；命中时从 `storage+0x38[index*8]` 取值并返回。

```asm
0x10021e91c  add x0,x20,#0x30
0x10021e92c  bl swift_beginAccess
0x10021e930  ldr x20,[x20,#0x30]
0x10021e934  ldr x8,[x20,#0x10]
0x10021e938  cbz x8,0x10021e95c
0x10021e944  bl 0x10018c4e4
0x10021e94c  tbz w1,#0,0x10021e964
0x10021e950  ldr x8,[x20,#0x38]
0x10021e954  ldr x21,[x8,x0,lsl#3]
0x10021e95c/964  mov x21,#0
0x10021e988  mov x0,x21; ret
```

**未证实：** dictionary key 的精确 Swift type、value 是否确为 `Int`（读取宽度为 64-bit 足以排除 byte-only 值，但不能独立命名 Swift nominal type）、递增运算、clear/replace 写点、以及失效事件（文本变化、版式变化、设置变化等）。第97轮没有形成 `generations[key] = ...` 的实例字段写入闭环，故不得杜撰“递增 generation”或“修改风格就清空”。

### 3. pagination/cache 实际调用链已收窄：任务计算后调用缓存协调函数；缓存 lookup/写盘回调同一入口

**结论（已闭合到调用边）**：`0x100220090` 是一个异步 task/协调入口。它先取当前 generation（`bl 0x10021e8f0`），再调用内存缓存查询 `0x10021f5c4`；若未命中，进入分页结果生成逻辑，成功且未取消后重建磁盘 JSON，并在尾部调用 `0x10021fbc4` 进行缓存处理。

```asm
; 0x100220090: generation + memory-cache query
0x10022014c  mov x0,x19
0x100220154  bl 0x10021e8f0
0x100220158  cmp x0,x28
...
0x1002201b0  mov x0,x19
0x1002201b8  bl 0x10021e8f0
0x1002201c0..1cc  参数准备
0x1002201cc  bl 0x10021f5c4                    ; cache object query
0x1002201d0  cbz x0,0x1002201dc               ; miss

; 成功路径防取消、磁盘写、回调 cache 处理
0x1002202cc  bl Never.bool.isCancelled
0x1002202d0  tbnz w0,#0,0x1002205f8
0x100220318..38c  v9-UUID-sanitized.json
0x10022047c..4d0  JSONEncoder.encode
0x100220550  mov w1,#1
0x10022055c  bl Foundation.Data.write(to:options:)
0x1002205c4..5dc  参数准备；bl 0x10021fbc4
```

这条链闭合了：**generation gate → NSCache lookup → miss 后计算/序列化 → JSON 写盘 → cache 回调**。`0x100220090` 的 direct caller 是：

```asm
0x1003e8be8  bl 0x100220090
```

其 wrapper/task 还可见调用 `0x10021ebac`：

```asm
0x1002bb41c..42c  准备 x0..x5、w5=1
0x1002bb430        bl 0x10021ebac
```

`0x10021ebac` 是带五个输入的缓存/磁盘协调例程，且在其内部多次通过 `0x10021e8f0` 读取 generation。此处足以证明分页 task 使用该缓存子系统；尚未证明 `0x100220090` 内部哪一 basic block 直接 `bl 0x100245ddc`，所以不把它强行标成真 CoreText 分页 caller。

### 4. 真分页核心与页缓存的关系：仅能确认同属分页路径，直接 `bl` 边仍限两处

既有全局 direct-call 枚举仍有效：

```text
0x1002236a0  bl 0x100245ddc
0x10035e508  bl 0x100245ddc
```

均传 `(x0,x1,x2,x3,w4=0x40)`。第97轮新定位的是 cache 协调 task 到 `0x100220090/0x10021ebac`，并未出现第三个 direct `bl 0x100245ddc`。因此“缓存 miss 一定在该函数内直接调用 0x100245ddc”是**未证实**的；当前可严谨表述为分页异步路径会访问该页范围 cache，真分页计算的 direct callers仍是上述两点。

## 四、`CachedPageRanges`、页面记录与磁盘 JSON

### 1. `CachedPageRanges` JSON 根对象只含字段 `ranges`

**结论（已闭合）**：Swift nominal descriptor `0x1009d9854` 的 field descriptor 为 `0x100aa63bc`，field count `1`，field name 在对应 reflstr 指向 `ranges`；其 field typeref 开头为 `Say...`，即 Swift Array。故 JSONDecoder/JSONEncoder 的目标 `CachedPageRanges` 根结构为单字段数组 wrapper，而非裸数组。

```text
0x100ac544c → 0x1009d9854: CachedPageRanges
0x1009d9854 → 0x100aa63bc: field count = 1
field = ranges
0x100aa63bc field type typeref = 0x100a1caf6, prefix "Say..."
```

读/写证据：

```asm
0x10021f8e0  bl Foundation.Data.contentsOf
0x10021f904  bl Foundation.JSONDecoder.allocator
0x10021f958  bl Foundation.JSONDecoder.decode

0x10022047c  bl Foundation.JSONEncoder.allocator
0x1002204d0  bl Foundation.JSONEncoder.encode
0x100220550  mov w1,#1
0x10022055c  bl Foundation.Data.write(to:options:)
```

### 2. `0x100aa5190` 的页面持久记录是 7 字段 Codable 结构；字段名和类型已从 field metadata 闭合

**结论（已闭合）**：`0x100aa5190` 的 field metadata header 中 `numFields=7`（`0x100aa519c = 0x00000007`）。字段名的 reflstr 相对引用依次解析为：

| 序号 | 字段名 | metadata typeref / 可确认类型 |
|---:|---|---|
| 1 | `bookId` | `SS`（Swift `String`） |
| 2 | `startOffset` | `Si`（Swift `Int`） |
| 3 | `length` | `Si`（Swift `Int`） |
| 4 | `pageIndex` | `Si`（Swift `Int`） |
| 5 | `styleSignature` | `SS`（Swift `String`） |
| 6 | `nextOffset` | `SiSg`（`Int?`） |
| 7 | `version` | `SiSg`（`Int?`） |

**原始 metadata 依据：**

```text
0x100aa5190: fff6f3fa 00000000 000c0000 00000007
                      ^ field count = 7
```

相邻字段类型相对引用落点：

```text
bookId         → 0x1009ea5de "SS"
startOffset    → 0x1009ea59c "Si"
length         → 0x1009ea59c "Si"
pageIndex      → 0x1009ea59c "Si"
styleSignature → 0x1009ea5de "SS"
nextOffset     → 0x100a5cf2c "SiSg"
version        → 0x100a5cf2c "SiSg"
```

**JSON schema（字段名/optional 性已证，JSON null 表示仅由 Codable 常规行为推导，未作为机器码事实）：**

```json
{
  "ranges": [
    {
      "bookId": "String",
      "startOffset": 0,
      "length": 0,
      "pageIndex": 0,
      "styleSignature": "String",
      "nextOffset": 0,
      "version": 0
    }
  ]
}
```

**重要边界：** 此字段表说明持久页范围记录携带 `bookId` 与 `styleSignature`，但不能反向证明 NSCache 的二分量内存 key 就是这两字段；二者之间尚缺同一调用点的参数来源闭环。

### 3. 可直接实现的最小准确模型

```swift
struct CachedPageRanges: Codable {
    var ranges: [CachedPageRange]
}

struct CachedPageRange: Codable {
    var bookId: String
    var startOffset: Int
    var length: Int
    var pageIndex: Int
    var styleSignature: String
    var nextOffset: Int?
    var version: Int?
}

// 已闭合：NSCache<String, Value> 的 limit。
let cache = NSCache<NSString, Value>()
cache.countLimit = 96
cache.totalCostLimit = 30_000

// 已闭合：generation 仅相等才可命中。
if generations[unknownGenerationKey] == requestedGeneration {
    // 继续查 NSCache；key 的两个 String 分量业务名和连接格式未证实。
}
```

该骨架刻意不实现 LRU、手动 remove、generation 自增或内存 key 拼接格式，因为第97轮没有得到相应静态证据。

## 待验证项与下一步建议

1. **内存 key 两分量的精确来源。** 对 `0x10021f4f0` 和 `0x10021f5c4` 的 direct caller 做寄存器回溯，记录 `x0..x3` 入参的 producer；重点验证是否为 `bookId/styleSignature`。当前仅能确认它们是两段 String ABI 值。
2. **`0x10021fbc4` 中 `+0x20 NSCache` 的写入 selector。** 解出 `0x10021fd50..fd64` 的 selector ref，确认是 `setObject:forKey:` 还是带 `cost:` 版本；这将闭合 30000 cost 的实际计费策略。
3. **generations 的写点。** 以 `ReaderPageRangeMemoryCache` 实例被保存在全局 `0x100b75240`（初始化 `0x10021f4d8..4e0`）为锚，结合 `add #0x30`、`swift_beginAccess`、`0x10018c4e4` 和 native Dictionary insert helper，剥离其他对象的同 offset 噪声；目标是闭合 key、赋值值、递增/replace、以及触发事件。
4. **keys 的 `0xc0` 阈值。** 反解 `0x10042dbd8` 与 `0x100244110` 的对象类型/Array mutator，才能确认是 recency-list 限制、key 聚合清理，还是其他管理数据。
5. **磁盘 JSON 样本动态验证。** 若可取得 App Container，搜索 `v9-*.json`，用上述 schema 解码并核对 optional 字段出现条件；静态 metadata 已闭合字段，不应以运行时样本反改字段名。
