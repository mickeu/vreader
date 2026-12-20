# 静页阅读反汇编取证 · PDF 与 Markdown 补证36（第 402 轮 B 支）

> 本轮只做 3 条点名（来自 `PDF与Markdown-补证35.md` §四 未证实 2 与 §二 2.4 的语言表块）：
> ① `0x10019c810` 的完整语义；② `0x10018a6a4` slot 0x00 与本助手的衔接是否闭合；③ §四-1 / §四-4 一行判定。
> 未碰 EPUB / TXT 分页 / 卷曲 / 设置应用链 / 进度写入 / 返回书架 / TOC / 签名 / 安装 / 设备操作，未联网下载。

## 〇、方法（可复算）

| 步骤 | 命令 | 结果 |
|---|---|---|
| 定界 | `python3 -c "…r176_fstarts.json…"` | `0x10019c810` 所属函数 = **`0x10019c810..0x10019cb08`**（跨度 `0x2f8` = 760 B = 190 个 4B 槽；末槽 `0x10019cb04 b` 是收尾，所以 `r326_dump` 数出 **189 条指令**，与"漏所有 ret"口径一致：本函数内**没有任何 `ret`**，全部出口都是 `b 0x10019c958` 共享尾声） |
| dump | `python3 /tmp/txtr/r326_dump.py 0x10019c810 0x10019cb08 > /tmp/txtr/r402b_f0.txt` | 单段 `0x2f8` ≪ `0x1000B`，未分段、未用 `r197_dump2/r261_dump/r214_fast` |
| 注解 | `python3 /tmp/txtr/r402b_ann.py 0x10019c810 0x10019cb08 > /tmp/txtr/r402b_f0.ann.txt` | 逐行 `bl/b/cond` 打 `r368_stubmap.json` 符号名 |
| 全局槽 | `python3 /tmp/txtr/r402b_meta.py <addr>` | 判定 `__got/__objc_selrefs/__objc_classrefs/__cstring/__data` 并解 selref / bind |
| fixup | `python3 /tmp/txtr/r402b_chain.py <addr>` | 解析 `LC_DYLD_CHAINED_FIXUPS`（ptr_fmt=6 / DYLD_CHAINED_PTR_64_OFFSET），确认某全局槽是否被 dyld 改写 |
| 调用点 | `python3 /tmp/txtr/r402b_sites.py 0x10019c810 > /tmp/txtr/r402b_sites.out` | 流式扫 `full.asm`（101 MB），465 站点 = 451 `bl` + 14 `b`（尾调） |

`r402b_sites.py` 为流式实现（首版 `open().read().split('\n')` 在 iSH 上 `MemoryError`，已改写为 `deque(maxlen=260)` 滑窗 + 逐行 `for line in open(...)`）。

---

## 一、结论汇总表

| 点名项 | 结论 | 闭合度 |
|---|---|---|
| **1. `0x10019c810` 的语义** | **`L(_ zh: String, _ en: String, _ key: String = "") -> String` —— App 自研「三参本地化助手」**：自由函数（非任何类型的成员），**固定 3 个 Swift String 参数占 x0..x5 六个寄存器，无 nil、无 `va_list`、非可变参、无格式串**；内部：`AppLanguageStore.shared`（惰性全局 `0x100bd8c48`）→ 两次 `ObservationRegistrar.access` → 用 `0x10018aafc(languages, selection)` 解出「当前生效语言码」→ 若 == `zh-Hans` 直接返回第 1 参；否则查惰性全局字典 `[String: NSBundle]`（`0x100b72a70`，键=语言码，值=`NSBundle(path: mainBundle.path(forResource:code,ofType:"lproj"))`）→ `-[NSBundle localizedStringForKey:(key 非空?key:en) value:en table:@"Localizable"]`；查不到 bundle 或字典时空 → 返回第 2 参。**确实走 Foundation/ObjC 本地化 API（`localizedStringForKey:value:table:`）**，但**不查 36 槽语言表**（本族语名表 `0x10018a6a4/0x10097fbd4` 与本函数无数据交叉；只借 `0x10018a4b0` 做「raw 字节 → 语言码」） | **闭合**（签名/参数/返回/数据流/调用点全证） |
| **2. `0x10018a6a4` slot 0x00 链路复核** | **闭合，且更正措辞**：slot 0x00 是**唯一**调用 `0x10019c810` 的槽（全函数仅 `0x10018a72c` 一个站点），参数 = `("跟随系统", "System Default", "")`；产物**不是固定的双语字面量**，而是**随当前界面语言变化的本地化文案**：zh-Hans → 返回 `跟随系统`；其它语言 → `xx.lproj/Localizable` 里的 `System Default` 键（缺表回退 `System Default`） | **闭合**（1 个槽 + 1 个站点） |
| **3. §四-1 / §四-4 一行判定** | §四-1（`Foundation.UUID`/`Date` 的 VWT size/stride/flags）= **外部 resilient ABI，lldb 域，不深挖**（本轮未碰，结论不变）；§四-4（`0x1000083b0` 设备路径样本）= **已静态闭合，可选旁证，不做** | 一行判定已完成 |

**关键数字**：`0x10019c810` 全 App 调用点 **465 = 451 `bl` + 14 尾调 `b`**，分布在 **301 个所属函数**；其中 **462 个站点第三参 = 空串**（`mov x4,#0; mov x5,#0` 或等价零值），**仅 3 个站点给出非空第三参**（`0x10013a53c/0x10013a580/0x10013a5c4`，全部在函数 `0x10013a4b4` 内，尾调，第三参 = `tab.Library` / `tab.Records` / `tab.Settings`）。**没有任何站点传 nil / 可选值 / 变参**。

---

## 二、逐条证据

### 2.1（点名 1）`0x10019c810` 全文与语义

#### (a) 入口与参数 ABI（闭合）

```
10019c810  sub   sp, sp, #0x80
10019c814  stp   x28, x27, [sp, #0x20]
10019c818  stp   x26, x25, [sp, #0x30]
10019c81c  stp   x24, x23, [sp, #0x40]
10019c820  stp   x22, x21, [sp, #0x50]
10019c824  stp   x20, x19, [sp, #0x60]
10019c828  stp   x29, x30, [sp, #0x70]
10019c82c  add   x29, sp, #0x70
10019c830  stp   x4, x5, [sp]          ; ← 第 3 个 String 的低/高字（x4,x5）落 sp+0 / sp+8
10019c834  str   x3, [sp, #0x10]       ; ← 第 2 个 String 的高字（x3）落 sp+0x10
10019c838  mov   x19, x2               ; ← 第 2 个 String 的低字（x2）
10019c83c  mov   x25, x1               ; ← 第 1 个 String 的高字（x1）
10019c840  mov   x24, x0               ; ← 第 1 个 String 的低字（x0）
```

**判据**：`{x0,x1}`、`{x2,x3}`、`{x4,x5}` 三对相邻寄存器被成对保存，且后续全程按「一对 8 字节 = 一个 Swift `String`」使用（retain/release 打在**高字**上：`0x10019c94c mov x0,x25; bl swift_bridgeObjectRetain`、`0x10019c954 mov x0,x26; bl swift_bridgeObjectRelease`、`0x10019c9a8 mov x0,x24; bl _swift_bridgeObjectRetain`、`0x10019ca28/0x10019c9e4/0x10019c9ec mov x0,x24/x26; bl swift_bridgeObjectRelease`，这正是 Swift String「对象在高字」的固定套路，见任务书「关键 ABI」小字符串条目）。

⇒ **签名 = `func L(_ a: String, _ b: String, _ c: String) -> String`**（x0/x1 = a，x2/x3 = b，x4/x5 = c，返回值 (x0,x1) = String）。
⇒ **不是可变参**：全程无 `va_start` 类指纹（无 `add xN, sp, #…` 构造 `va_list`、无 `sub sp, sp, #0x100` 参数溢出区读写、无 `bl __swift_…CVarArg…`），也没有 `String(format:)` 类调用（无 `-$sSS10FoundationE…%` 相关 stub；见 (b) 的完整 bl 清单）。
⇒ **没有 nil**：Swift `String` 是值类型，无「空引用」；第三参在调用点普遍写成 `mov x4,#0 ; mov x5,#0`（见 (e) 的调用点普查），这在 Swift 小串编码里 = **空串**（count 半字节 0），不是 Objective-C 的 `nil`。`0x10019c9f8 cbnz x21, 0x10019ca0c` 判的就是「第三参高字是否为 0」（空串 ⇔ 高低两字都 0）。

#### (b) 全函数指令（annotated，189 条，逐行）

```
10019c810  sub      sp, sp, #0x80                                       
10019c814  stp      x28, x27, [sp, #0x20]                               
10019c818  stp      x26, x25, [sp, #0x30]                               
10019c81c  stp      x24, x23, [sp, #0x40]                               
10019c820  stp      x22, x21, [sp, #0x50]                               
10019c824  stp      x20, x19, [sp, #0x60]                               
10019c828  stp      x29, x30, [sp, #0x70]                               
10019c82c  add      x29, sp, #0x70                                      
10019c830  stp      x4, x5, [sp]                                        
10019c834  str      x3, [sp, #0x10]                                     
10019c838  mov      x19, x2                                             
10019c83c  mov      x25, x1                                             
10019c840  mov      x24, x0                                             
10019c844  adrp     x8, 0x100b6a000 <_xmlXPathRegisterNs+0x100b6a000>   
10019c848  ldr      x8, [x8, #0x930]                                    
10019c84c  cmn      x8, #0x1                                            
10019c850  b.ne     0x10019cad8 <__text+0x198ad8>                       
10019c854  mov      x27, #0x687a            ; =26746                    
10019c858  movk     x27, #0x482d, lsl #16                               
10019c85c  movk     x27, #0x6e61, lsl #32                               
10019c860  movk     x27, #0x73, lsl #48                                 
10019c864  adrp     x8, 0x100bd8000 <_xmlXPathRegisterNs+0x100bd8000>   
10019c868  ldr      x23, [x8, #0xc48]                                   
10019c86c  adrp     x0, 0x10097f000 <_xmlXPathRegisterNs+0x10097f000>   
10019c870  add      x0, x0, #0xda8                                      
10019c874  bl       0x100976e98 <_xmlXPathRegisterNs+0x100976e98>          ; _swift_getKeyPath
10019c878  mov      x26, x0                                             
10019c87c  adrp     x8, 0x100b72000 <_xmlXPathRegisterNs+0x100b72000>   
10019c880  ldr      x22, [x8, #0xa78]                                   
10019c884  str      x23, [sp, #0x18]                                    
10019c888  adrp     x0, 0x100b7f000 <_xmlXPathRegisterNs+0x100b7f000>   
10019c88c  add      x0, x0, #0x1a0                                      
10019c890  adrp     x1, 0x10018b000 <__text+0x187000>                   
10019c894  add      x1, x1, #0xaf4                                      
10019c898  adrp     x2, 0x10097f000 <_xmlXPathRegisterNs+0x10097f000>   
10019c89c  add      x2, x2, #0xd88                                      
10019c8a0  bl       0x100026200 <__text+0x22200>                           ; (local/other) 0x100026200
10019c8a4  mov      x28, x0                                             
10019c8a8  add      x0, sp, #0x18                                       
10019c8ac  add      x20, x23, x22                                       
10019c8b0  mov      x1, x26                                             
10019c8b4  mov      x2, x28                                             
10019c8b8  bl       0x100972b48 <_xmlXPathRegisterNs+0x100972b48>          ; _$s11Observation0A9RegistrarV6access_7keyPathyx_s03KeyE0Cyxq_GtAA10ObservableRzr0_lF
10019c8bc  mov      x0, x26                                             
10019c8c0  bl       0x100977030 <_xmlXPathRegisterNs+0x100977030>          ; _swift_release
10019c8c4  ldrb     w26, [x23, #0x10]                                   
10019c8c8  adrp     x0, 0x10097f000 <_xmlXPathRegisterNs+0x10097f000>   
10019c8cc  add      x0, x0, #0xdd0                                      
10019c8d0  bl       0x100976e98 <_xmlXPathRegisterNs+0x100976e98>          ; _swift_getKeyPath
10019c8d4  mov      x21, x0                                             
10019c8d8  str      x23, [sp, #0x18]                                    
10019c8dc  add      x0, sp, #0x18                                       
10019c8e0  add      x20, x23, x22                                       
10019c8e4  mov      x1, x21                                             
10019c8e8  mov      x2, x28                                             
10019c8ec  bl       0x100972b48 <_xmlXPathRegisterNs+0x100972b48>          ; _$s11Observation0A9RegistrarV6access_7keyPathyx_s03KeyE0Cyxq_GtAA10ObservableRzr0_lF
10019c8f0  mov      x0, x21                                             
10019c8f4  bl       0x100977030 <_xmlXPathRegisterNs+0x100977030>          ; _swift_release
10019c8f8  ldr      x21, [x23, #0x18]                                   
10019c8fc  mov      x0, x21                                             
10019c900  bl       0x100976d18 <_xmlXPathRegisterNs+0x100976d18>          ; _swift_bridgeObjectRetain
10019c904  mov      x1, x26                                             
10019c908  bl       0x10018aafc <__text+0x186afc>                          ; (local/other) 0x10018aafc
10019c90c  mov      x20, x0                                             
10019c910  mov      x26, x1                                             
10019c914  mov      x0, x21                                             
10019c918  bl       0x100976d00 <_xmlXPathRegisterNs+0x100976d00>          ; _swift_bridgeObjectRelease
10019c91c  cmp      x20, x27                                            
10019c920  mov      x8, #-0x1900000000000000 ; =-1801439850948198400    
10019c924  ccmp     x26, x8, #0x0, eq                                   
10019c928  b.eq     0x10019c948 <__text+0x198948>                       
10019c92c  mov      x0, x20                                             
10019c930  mov      x1, x26                                             
10019c934  mov      x2, x27                                             
10019c938  mov      x3, #-0x1900000000000000 ; =-1801439850948198400    
10019c93c  mov      w4, #0x0                ; =0                        
10019c940  bl       0x100975ea8 <_xmlXPathRegisterNs+0x100975ea8>          ; _$ss27_stringCompareWithSmolCheck__9expectingSbs11_StringGutsV_ADs01_G16ComparisonResultOtF
10019c944  tbz      w0, #0x0, 0x10019c980 <__text+0x198980>             
10019c948  mov      x0, x25                                             
10019c94c  bl       0x100976d18 <_xmlXPathRegisterNs+0x100976d18>          ; _swift_bridgeObjectRetain
10019c950  mov      x0, x26                                             
10019c954  bl       0x100976d00 <_xmlXPathRegisterNs+0x100976d00>          ; _swift_bridgeObjectRelease
10019c958  mov      x0, x24                                             
10019c95c  mov      x1, x25                                             
10019c960  ldp      x29, x30, [sp, #0x70]                               
10019c964  ldp      x20, x19, [sp, #0x60]                               
10019c968  ldp      x22, x21, [sp, #0x50]                               
10019c96c  ldp      x24, x23, [sp, #0x40]                               
10019c970  ldp      x26, x25, [sp, #0x30]                               
10019c974  ldp      x28, x27, [sp, #0x20]                               
10019c978  add      sp, sp, #0x80                                       
10019c980  adrp     x8, 0x100b6a000 <_xmlXPathRegisterNs+0x100b6a000>   
10019c984  ldr      x8, [x8, #0x938]                                    
10019c988  cmn      x8, #0x1                                            
10019c98c  b.ne     0x10019caf0 <__text+0x198af0>                       
10019c990  adrp     x8, 0x100b72000 <_xmlXPathRegisterNs+0x100b72000>   
10019c994  ldr      x24, [x8, #0xa70]                                   
10019c998  ldr      x8, [x24, #0x10]                                    
10019c99c  ldr      x25, [sp, #0x10]                                    
10019c9a0  cbz      x8, 0x10019cab0 <__text+0x198ab0>                   
10019c9a4  mov      x0, x24                                             
10019c9a8  bl       0x100976d18 <_xmlXPathRegisterNs+0x100976d18>          ; _swift_bridgeObjectRetain
10019c9ac  adrp     x2, 0x100b1c000 <_xmlXPathRegisterNs+0x100b1c000>   
10019c9b0  ldr      x2, [x2, #0x7d0]                                    
10019c9b4  adrp     x3, 0x100018000 <__text+0x14000>                    
10019c9b8  add      x3, x3, #0xe88                                      
10019c9bc  mov      x0, x20                                             
10019c9c0  mov      x1, x26                                             
10019c9c4  mov      x20, x24                                            
10019c9c8  bl       0x10018c6c0 <__text+0x1886c0>                          ; (local/other) 0x10018c6c0
10019c9cc  tbz      w1, #0x0, 0x10019cab8 <__text+0x198ab8>             
10019c9d0  ldr      x8, [x24, #0x38]                                    
10019c9d4  ldr      x8, [x8, x0, lsl #3]                                
10019c9d8  bl       0x100976b2c <_xmlXPathRegisterNs+0x100976b2c>          ; _objc_retain_x8
10019c9dc  mov      x20, x0                                             
10019c9e0  mov      x0, x26                                             
10019c9e4  bl       0x100976d00 <_xmlXPathRegisterNs+0x100976d00>          ; _swift_bridgeObjectRelease
10019c9e8  mov      x0, x24                                             
10019c9ec  bl       0x100976d00 <_xmlXPathRegisterNs+0x100976d00>          ; _swift_bridgeObjectRelease
10019c9f0  ldp      x22, x21, [sp]                                      
10019c9f4  mov      x24, x21                                            
10019c9f8  cbnz     x21, 0x10019ca0c <__text+0x198a0c>                  
10019c9fc  mov      x0, x25                                             
10019ca00  bl       0x100976d18 <_xmlXPathRegisterNs+0x100976d18>          ; _swift_bridgeObjectRetain
10019ca04  mov      x22, x19                                            
10019ca08  mov      x24, x25                                            
10019ca0c  mov      x0, x21                                             
10019ca10  bl       0x100976d18 <_xmlXPathRegisterNs+0x100976d18>          ; _swift_bridgeObjectRetain
10019ca14  mov      x0, x22                                             
10019ca18  mov      x1, x24                                             
10019ca1c  bl       0x100974948 <_xmlXPathRegisterNs+0x100974948>          ; _$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF
10019ca20  mov      x21, x0                                             
10019ca24  mov      x0, x24                                             
10019ca28  bl       0x100976d00 <_xmlXPathRegisterNs+0x100976d00>          ; _swift_bridgeObjectRelease
10019ca2c  mov      x0, x19                                             
10019ca30  mov      x1, x25                                             
10019ca34  bl       0x100974948 <_xmlXPathRegisterNs+0x100974948>          ; _$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF
10019ca38  mov      x19, x0                                             
10019ca3c  mov      x0, #0x6f4c             ; =28492                    
10019ca40  movk     x0, #0x6163, lsl #16                                
10019ca44  movk     x0, #0x696c, lsl #32                                
10019ca48  movk     x0, #0x617a, lsl #48                                
10019ca4c  mov      x1, #0x6c62             ; =27746                    
10019ca50  movk     x1, #0x65, lsl #16                                  
10019ca54  movk     x1, #0xeb00, lsl #48                                
10019ca58  bl       0x100974948 <_xmlXPathRegisterNs+0x100974948>          ; _$sSS10FoundationE19_bridgeToObjectiveCSo8NSStringCyF
10019ca5c  mov      x22, x0                                             
10019ca60  adrp     x8, 0x100b64000 <_xmlXPathRegisterNs+0x100b64000>   
10019ca64  ldr      x1, [x8, #0xee8]                                    
10019ca68  mov      x0, x20                                             
10019ca6c  mov      x2, x21                                             
10019ca70  mov      x3, x19                                             
10019ca74  mov      x4, x22                                             
10019ca78  bl       0x100976964 <_xmlXPathRegisterNs+0x100976964>          ; _objc_msgSend
10019ca7c  mov      x29, x29                                            
10019ca80  bl       0x100976a54 <_xmlXPathRegisterNs+0x100976a54>          ; _objc_retainAutoreleasedReturnValue
10019ca84  mov      x23, x0                                             
10019ca88  bl       0x1009769b8 <_xmlXPathRegisterNs+0x1009769b8>          ; _objc_release_x20
10019ca8c  bl       0x1009769c4 <_xmlXPathRegisterNs+0x1009769c4>          ; _objc_release_x21
10019ca90  bl       0x1009769a0 <_xmlXPathRegisterNs+0x1009769a0>          ; _objc_release_x19
10019ca94  bl       0x1009769d0 <_xmlXPathRegisterNs+0x1009769d0>          ; _objc_release_x22
10019ca98  mov      x0, x23                                             
10019ca9c  bl       0x10097496c <_xmlXPathRegisterNs+0x10097496c>          ; _$sSS10FoundationE36_unconditionallyBridgeFromObjectiveCySSSo8NSStringCSgFZ
10019caa0  mov      x24, x0                                             
10019caa4  mov      x25, x1                                             
10019caa8  bl       0x1009769dc <_xmlXPathRegisterNs+0x1009769dc>          ; _objc_release_x23
10019caac  b        0x10019c958 <__text+0x198958>                       
10019cab0  mov      x0, x26                                             
10019cab4  b        0x10019cac4 <__text+0x198ac4>                       
10019cab8  mov      x0, x26                                             
10019cabc  bl       0x100976d00 <_xmlXPathRegisterNs+0x100976d00>          ; _swift_bridgeObjectRelease
10019cac0  mov      x0, x24                                             
10019cac4  bl       0x100976d00 <_xmlXPathRegisterNs+0x100976d00>          ; _swift_bridgeObjectRelease
10019cac8  mov      x0, x25                                             
10019cacc  bl       0x100976d18 <_xmlXPathRegisterNs+0x100976d18>          ; _swift_bridgeObjectRetain
10019cad0  mov      x24, x19                                            
10019cad4  b        0x10019c958 <__text+0x198958>                       
10019cad8  adrp     x0, 0x100b6a000 <_xmlXPathRegisterNs+0x100b6a000>   
10019cadc  add      x0, x0, #0x930                                      
10019cae0  adrp     x1, 0x10018b000 <__text+0x187000>                   
10019cae4  add      x1, x1, #0xf4                                       
10019cae8  bl       0x100977018 <_xmlXPathRegisterNs+0x100977018>          ; _swift_once
10019caec  b        0x10019c854 <__text+0x198854>                       
10019caf0  adrp     x0, 0x100b6a000 <_xmlXPathRegisterNs+0x100b6a000>   
10019caf4  add      x0, x0, #0x938                                      
10019caf8  adrp     x1, 0x10018b000 <__text+0x187000>                   
10019cafc  add      x1, x1, #0xd98                                      
10019cb00  bl       0x100977018 <_xmlXPathRegisterNs+0x100977018>          ; _swift_once
10019cb04  b        0x10019c990 <__text+0x198990>                       
```

#### (c) 控制流与数据流逐段解读（闭合）

**段 1 — 取 `AppLanguageStore.shared`（惰性全局，`swift_once` 守卫）**

```
10019c844  adrp x8, 0x100b6a000 ; 10019c848 ldr x8,[x8,#0x930]   ; x8 = *(0x100b6a930)
10019c84c  cmn  x8, #0x1                                         ; x8 == -1 ?（libdispatch dispatch_once_f 完成态 = ~0）
10019c850  b.ne 0x10019cad8                                      ; 不是 -1 → 已初始化，跳过
...
10019c868  ldr  x23, [x8, #0xc48]     ; x23 = *(0x100bd8c48) = AppLanguageStore.shared
10019cad8  adrp x0, 0x100b6a000 ; add x0,x0,#0x930                ; x0 = &once_pred(0x100b6a930)
10019cae0  adrp x1, 0x10018b000 ; add x1,x1,#0xf4                 ; x1 = 0x10018b0f4（初始化函数）
10019cae8  bl   0x100977018           ; swift_once(&pred, 0x10018b0f4)
10019caec  b    0x10019c854                                       ; 回到主路径重取 x23

10018b0f4  stp  x20,x19,[sp,#-0x20]! ; 10018b100 mov x0,#0 ; 10018b104 bl 0x10018baf4   ; = AppLanguageStore 元数据访问器
10018b108  ldr  w1,[x0,#0x30] ; 10018b10c ldrh w2,[x0,#0x34] ; 10018b110 bl 0x100976ca0 ; swift_allocObject(md,size,align)
10018b114  mov  x20,x0 ; 10018b118 bl 0x10018b7d8               ; 调 AppLanguageStore.init（0x10018b7d8）
10018b11c  adrp x8,0x100bd8000 ; 10018b120 str x0,[x8,#0xc48]   ; AppLanguageStore.shared ← 新实例
```
- 证据：`r402b_meta.py 0x100bd8c48` → `__DATA,__common`；`r402b_chain.py 0x100b6a930` → 不在任何 chained-fixup 链上（文件原值 0），与「`swift_once_t` 谓词」一致；任务书「`AppLanguageStore` 单例槽 `0x100bd8c48`、init `0x10018b7d8`」互相印证。
- 结论：**`0x10019c810` 依赖 `AppLanguageStore.shared`（同一单例，全 App 共用）**，不缓存副本。

**段 2 — 两次 `ObservationRegistrar.access`（`@Observable` 记账；证明本函数读的是「实时界面语言」）**

```
10019c86c  adrp x0,0x10097f000 ; add x0,x0,#0xda8
10019c874  bl   0x100976e98                 ; swift_getKeyPath(0x10097fda8) → x26
10019c87c  adrp x8,0x100b72000 ; 10019c880 ldr x22,[x8,#0xa78]   ; x22 = *(0x100b72a78) = 0（见 (d) 旁证）
10019c888  x0 = 0x100b7f1a0 ; x1 = 0x10018baf4 ; x2 = 0x10097fd88
10019c8a0  bl   0x100026200                 ; lazyWitnessTable(cacheSlot, mdAccessor, conformance) → Observable 见证表 x28
10019c8a8  add  x0, sp, #0x18                ; &(subject 临时)
10019c8ac  add  x20, x23, x22                ; swiftself = self + *(0x100b72a78) = self（ObservationRegistrar 指针）
10019c8b0  mov  x1,x26 ; 10019c8b4 mov x2,x28
10019c8b8  bl   0x100972b48                   ; ObservationRegistrar.access(&store, KeyPath, 见证表)
10019c8bc  mov  x0,x26 ; 10019c8c0 bl 0x100977030          ; swift_release(KeyPath)
10019c8c4  ldrb w26, [x23, #0x10]             ; w26 = store.selection（1 字节 raw）  ★补证35 §三.6 的 +0x10
10019c8c8  adrp x0,0x10097f000 ; add x0,x0,#0xdd0 ; bl swift_getKeyPath   ; 0x10097fdd0（第二个属性）
10019c8dc..10019c8f4  同上再 access 一次（同一 self，同一见证表 x28）
10019c8f8  ldr  x21, [x23, #0x18]             ; x21 = store.languages（数组/对象）
10019c8fc  mov  x0,x21 ; 10019c900 bl 0x100976d18          ; swift_bridgeObjectRetain
```
- **两个 KeyPath 的身份**（交叉印证，闭合）：
  - `0x10097fda8` = **`selection`（+0x10 字节）**：getter `0x10018b130` 用同一个 `swift_getKeyPath(0x10097fda8)` + `access` 后写 `10018b19c ldrb w0,[x19,#0x10]` 并 `ret`。
  - `0x10097fdd0` = **`languages`（+0x18 数组/对象）**：getter `0x10018b590` 用 `10018b5ac add x0,x0,#0xdd0` → `swift_getKeyPath` + `access` 后 `10018b5fc ldr x0,[x19,#0x18]; bl swift_bridgeObjectRetain; ret`。
- 说明：`0x10019c810` 读的是**两个属性**（`selection` 与 `languages`），所以 `@Observable` 记账发了两次 `access`（若只读一个属性只会发一次）。

**段 3 — 用 `0x10018aafc` 解「当前生效语言码」**

```
10019c904  mov  x1, x26                 ; x1 = selection（零扩展字节）
10019c908  bl   0x10018aafc             ; (x0 = languages 存储, x1 = selection) → (x0,x1) = 语言码 String
10019c90c  mov  x20, x0 ; 10019c910 mov x26, x1        ; 语言码 String 落到 (x20,x26)
10019c914  mov  x0,x21 ; 10019c918 bl 0x100976d00      ; swift_bridgeObjectRelease(languages)
```

`0x10018aafc`（函数边界 `0x10018aafc..0x10018acdc`，`0x1e0` B）正文要点：

```
10018ab18  mov  x19, x0
10018ab1c  x20 = 0x7375_6f69_7665_...  ; 小串 "system"（0xE6 计数 6，见 10018ab1c-10018ab24 的 movz/movk）
10018ab28  mov  x0, x1                 ; x0 = selection（raw 字节）
10018ab2c  bl   0x10018a4b0            ; raw → 语言码 String（36 项表，补证34 §2.4(e)）
10018ab30  cmp  x0,x20 ; 10018ab3c cmp x1,#0xE700…      ; 快路径：直接比 "system"
10018ab40  b.ne 0x10018ab50
10018ab44  swift_bridgeObjectRelease ; 10018ab4c b 0x10018ab80
10018ab50…  bl 0x100975ea8 (_stringCompareWithSmolCheck(…,"system")) ; 10018ab7c tbz w20,#0,0x10018acb8
10018ab80  mov  x28,#0 ; 10018ab84 ldr x25,[x19,#0x10]  ; ★ count = *(languages+0x10)
10018ab88  add  x26, x19,#0x28
10018ab90  x19 = [0x100b1d970]         ; = __swiftEmptyArrayStorage（GOT bind）
10018abb8  ldp  x23,x24,[x20,#-0x8]    ; 元素 i（16B String）在 languages+0x20+i*16
10018abcc  bl   0x10019b728            ; String → 1 字节 raw（0x10019b728..0x10019c810 区间内的前一个函数）
10018abe8  cmp  w21,#0x24 ; b.eq → 跳过     ; 0x24 = 无效/未知（与补证35「0x24 折成 0」同源）
10018ac88  ldr  x8,[x19,#0x10] ; cbz → 10018aca8      ; 过滤结果为空
10018ac90  ldrb w20,[x19,#0x20] ; 10018aca0 bl 0x10018a4b0 → 首个有效项的语言码
10018aca8  swift_bridgeObjectRelease ; 10018acb0 x1=0xE2…(小串) ; 10018acb4 mov w0,#0x6e65 ('en')  ; 空 → "en"
```
⇒ **语义**：`0x10018aafc(languagesStorage, selectionByte) -> String` = 「若 `selection` 映射到的语言码是 `system`，就遍历 `languages` 列表取**第一个被 36 项表承认的语言**（`0x10019b728` 返回字节 ≠ 0x24 者），全都不认就退 `"en"`；否则直接用 `selection` 自己的语言码」。**它用的正是「语言码表」（`0x10018a4b0` / 36 项）**，不是本族语名表。

**段 4 — 与字面量 `zh-Hans` 比较（分支决定用第 1 参还是走 bundle）**

```
10019c854..10019c860  x27 = 0x0073_6e61_482d_687a      ; LE 字节: 7a 68 2d 48 61 6e 73 00 = "zh-Hans\0"
10019c91c  cmp  x20,x27
10019c920  mov  x8, #-0x1900000000000000               ; 0xE700000000000000 = 小串头（count 7, ASCII）
10019c924  ccmp x26,x8,#0x0,eq
10019c928  b.eq 0x10019c948                            ; 相等 → 直接返回第 1 参
10019c92c  mov x0,x20 ; mov x1,x26 ; mov x2,x27 ; mov x3,#0xE7… ; mov w4,#0
10019c940  bl   0x100975ea8                            ; _stringCompareWithSmolCheck(code, "zh-Hans")
10019c944  tbz  w0,#0x0, 0x10019c980                    ; 不等 → 走 bundle 路线
10019c948  mov  x0,x25 ; bl swift_bridgeObjectRetain     ; retain a 的高字（对象）
10019c950  mov  x0,x26 ; bl swift_bridgeObjectRelease    ; release 语言码 String
10019c958  mov  x0,x24 ; mov x1,x25 ; ldp x29,x30,[sp,#0x70] ; ldp … ; 10019c978 add sp,sp,#0x80
10019c97c  ret                                                      ; ★ 唯一返回点（机器码 0xd65f03c0）
```
- **注意（与 dump 行数对齐）**：`0x10019c958..0x10019c97c` 十五条是共享尾声；`r326_dump` 数出 189 条而不是 190，是因为 `full.asm` 漏所有 `ret`（任务书口径），**被漏的正是 `0x10019c97c d65f03c0`**（本轮直接读镜像 4 字节确认：`0x10019c978=0x910203ff (add sp,sp,#0x80)`、`0x10019c97c=0xd65f03c0 (ret)`、`0x10019c980=0xd0004e68 (adrp)`）⇒ 函数边界 `0x10019c810..0x10019cb08` 与 190 槽 100% 对齐。
- 分支含义：**当且仅当「当前生效语言码 == zh-Hans」时，`0x10019c810` 原样返回第 1 参 `a`**（源串就是简体中文），否则进入段 5。

**段 5 — 查 `[String: NSBundle]` 全局字典（键 = 语言码）**

```
10019c980  adrp x8,0x100b6a000 ; 10019c984 ldr x8,[x8,#0x938]  ; *(0x100b6a938)
10019c988  cmn  x8,#0x1 ; 10019c98c b.ne 0x10019caf0          ; 惰性守卫（同段 1 套路）
10019caf0  x0 = &0x100b6a938 ; x1 = 0x10018bd98 ; bl swift_once ; 初始化函数 0x10018bd98
10019c990  adrp x8,0x100b72000 ; 10019c994 ldr x24,[x8,#0xa70] ; x24 = 字典存储（global 0x100b72a70）
10019c998  ldr  x8,[x24,#0x10]                                 ; _DictionaryStorage+0x10 = count
10019c99c  ldr  x25,[sp,#0x10]                                 ; 重装 b 的高字
10019c9a0  cbz  x8, 0x10019cab0                                ; 字典空 → 回退第 2 参
10019c9a4  mov  x0,x24 ; bl swift_bridgeObjectRetain
10019c9ac  adrp x2,0x100b1c000 ; ldr x2,[x2,#0x7d0]            ; x2 = GOT bind _$sSS4hash4intoys6HasherVz_tF = String.hash(into:)
10019c9b4  adrp x3,0x100018000 ; add x3,x3,#0xe88              ; x3 = 0x100018e88（findKey 特化）
10019c9bc  mov  x0,x20 ; 10019c9c0 mov x1,x26                 ; key = 语言码 String
10019c9c4  mov  x20,x24                                       ; swiftself = 字典存储
10019c9c8  bl   0x10018c6c0                                   ; 泛型字典查找 thunk（见下）
10019c9cc  tbz  w1,#0x0, 0x10019cab8                          ; w1 = found 位；未找到 → 回退
10019c9d0  ldr  x8,[x24,#0x38]                                ; _DictionaryStorage+0x38 = 值区
10019c9d4  ldr  x8,[x8,x0,lsl #3]                             ; 值 = NSBundle*（8 字节）
10019c9d8  bl   0x100976b2c                                   ; _objc_retain_x8
10019c9dc  mov  x20,x0                                        ; x20 = bundle
10019c9e0/9e8  swift_bridgeObjectRelease(语言码) / (字典存储)
```

`0x10018c6c0`（`0x78` B，4 个调用点 = `0x10019b360/0x10019b3b4/0x10019b514/0x10019b568/0x10019c9c8` 共 5 个）：
```
10018c6ec  ldr  x0,[x20,#0x28]            ; Hasher(seed: _DictionaryStorage._seed)
10018c6f4  bl   0x10097601c                 ; _$ss6HasherV5_seedABSi_tcfC  Hasher(seed:)
10018c6f8..10018c704 add x0,sp,#0x8 ; mov x1,x23 ; mov x2,x22 ; blr x19   ; 调 x2 传入的 hash 函数（String.hash(into:)）
10018c70c  bl   0x10097607c                 ; Hasher._finalize() → hash
10018c714  mov x0,x23 ; mov x1,x22 ; ldr x3,[sp] ; … ; br x3            ; 尾调 x3 = findKey 特化（x0/x1 = key，x2 = hash）
```
⇒ 这是**标准 Swift `Dictionary` 查找**（`Hasher(seed:)` + key hash + findKey），键类型 **String**、值类型 **8 字节对象（NSBundle）**。

**段 6 — 组 `key/value/table` 并调 `-[NSBundle localizedStringForKey:value:table:]`**

```
10019c9f0  ldp  x22,x21,[sp]              ; x22 = c.lo, x21 = c.hi
10019c9f4  mov  x24,x21
10019c9f8  cbnz x21, 0x10019ca0c          ; ★ c 非空 → key 用 c
10019c9fc  mov  x0,x25 ; bl swift_bridgeObjectRetain   ; c 空 → retain b.hi
10019ca04  mov  x22,x19 ; 10019ca08 mov x24,x25        ; key = b
10019ca0c  mov  x0,x21 ; 10019ca10 bl swift_bridgeObjectRetain
10019ca14  mov  x0,x22 ; mov x1,x24 ; 10019ca1c bl 0x100974948    ; String._bridgeToObjectiveC() → x21 = key: NSString*
10019ca24  mov  x0,x24 ; bl swift_bridgeObjectRelease
10019ca2c  mov  x0,x19 ; mov x1,x25 ; 10019ca34 bl 0x100974948    ; b → value: NSString* → x19
10019ca3c  mov  x0,#0x6f4c ; movk 0x6163(16) ; movk 0x696c(32) ; movk 0x617a(48)
10019ca4c  mov  x1,#0x6c62 ; movk 0x65(16) ; movk 0xeb00(48)      ; 小串 0xEB 计数 11
10019ca58  bl   0x100974948                                        ; "Localizable" → NSString* → x22
10019ca60  adrp x8,0x100b64000 ; 10019ca64 ldr x1,[x8,#0xee8]      ; selref 0x100b64ee8
10019ca68  mov  x0,x20 ; 10019ca6c mov x2,x21 ; 10019ca70 mov x3,x19 ; 10019ca74 mov x4,x22
10019ca78  bl   0x100976964                                        ; objc_msgSend(bundle, sel, key, value, table)
10019ca7c  mov  x29,x29 ; 10019ca80 bl 0x100976a54                ; objc_retainAutoreleasedReturnValue
10019ca84  mov  x23,x0
10019ca88..ca94  bl _objc_release_x20/x21/x19/x22                  ; 释放 bundle/key/value/table
10019ca98  mov  x0,x23 ; 10019ca9c bl 0x10097496c                  ; String(_unconditionallyBridgeFromObjectiveC:) → (x24,x25)
10019caa8  bl   _objc_release_x23
10019caac  b    0x10019c958                                        ; 返回新 String
```
- **选择子身份（闭合）**：`r402b_meta.py` + `FIX` rebase 解出 `0x100b64ee8 → 0x100ab73fd = "localizedStringForKey:value:table:"`。这是 `NSBundle` 的标准本地化 API（`localizedString(forKey:value:table:)` 的 ObjC 版）。
- **表名恒为 `Localizable`**（汇编直接拼的小串，非参数）⇒ **「nil 是否是默认值/表名/注释参数」的答案是：不存在 nil，表名不在参数里，注释参数（`NSLocalizedString` 的 `comment:`）根本没进代码**。

**段 7 — 三个回退口（都返回第 2 参 `b`）**

```
10019cab0  mov x0,x26 ; b 0x10019cac4            ; 字典空：release 语言码高字 → 转下
10019cab8  mov x0,x26 ; bl swift_bridgeObjectRelease
10019cac0  mov x0,x24 ; 10019cac4 bl swift_bridgeObjectRelease   ; 释放字典存储
10019cac8  mov x0,x25 ; bl swift_bridgeObjectRetain             ; retain b.hi
10019cad0  mov x24,x19                                        ; x24 = b.lo
10019cad4  b   0x10019c958                                    ; 返回 (x24,x25) = b
```
⇒ **三条回退（字典空 / 键未命中 / 无对应 bundle）统一返回第 2 参 `b`**（调用点里就是英文默认值）。

**语义伪代码（可直接实现）**

```swift
// 0x10019c810 —— 自由函数；无 self、无 varargs、无 nil
func L(_ zh: String, _ en: String, _ key: String = "") -> String {
    let store = AppLanguageStore.shared            // 0x100bd8c48，swift_once 谓词 0x100b6a930，init 0x10018b0f4
    _ = store.selection                            // ObservationRegistrar.access(\selection，kp 0x10097fda8)
    _ = store.languages                            // ObservationRegistrar.access(\languages，kp 0x10097fdd0)
    let code = resolveLanguage(store.languages, store.selection)   // 0x10018aafc
    if code == "zh-Hans" { return zh }             // 0x10019c948
    guard let bundle = l10nBundles[code] else { return en }        // 0x100b72a70 : [String: NSBundle]
    return bundle.localizedString(forKey: key.isEmpty ? en : key,
                                  value: en, table: "Localizable")  // 0x10019ca78
}
// 0x10018aafc：code = AppLanguage(rawByte: selection).code；若 == "system"：
//   取 languages 里第一个 0x10019b728(String)->UInt8 != 0x24 的项；空 → "en"
```
#### (d) 被查的全局：`0x100b72a70` = `[String: NSBundle]`（闭合，本轮新解）

`0x10019c994 ldr x24,[x8,#0xa70]`（adrp `0x100b72000`）→ 全局 `0x100b72a70`，位于 `__DATA,__data`（段 `0x100b4c000..`，页 9 无 chain start ⇒ 无 fixup、文件原值 0）。**唯一写点**（全 `full.asm` 扫描 `#0xa70]/#0xa78]` 的写指令，命中 1 条）：

```
10018c218  ldr x8,[sp,#0x18]
10018c21c  adrp x9, 0x100b72000 ; 10018c220 str x8,[x9,#0xa70]        ; ★ 唯一写点
```

它在 **`0x10018bd98`（尺寸 `0x4cc`，`0x10018bd98..0x10018c264`）** 里，而 `0x10018bd98` 正是 `swift_once` 谓词 `0x100b6a938` 的初始化函数（`10019caf0 x0=&0x100b6a938; x1=0x10018bd98; bl swift_once`）。函数体分两段：

**段 A（`0x10018bdb8..0x10018c054`）**：36 次循环（`cmp x22,#0x24`），源表 `x23 = 0x100b6af20`，`ldrb w26,[x8,#0x28]` ⇒ 取 **`0x100b6af48 + i`（36 字节乱序索引表）**，`x25 = 0x10018c264` 为 36 项 rel32 跳转表（`ldrsw x9,[x25,x26,lsl#2]; add x8,x8,x9; br x8`）。每个 case 拼出一个语言码小串（`"en" "lv" "ro" "et" "nl" "th" "uk" "de" "es" "ru" "ko" "el" "cs" "it"`、`"zh-Hant"`（`10018bec4..10018bed0`）、`"id" "tr" "sv" "fi" "pt-BR"`、`"pl" "vi" "hi" "da" "fr" "ja" "sl" "ms" "ar" "nb" "he" "sk" "hr" "hu"`），随后 `bl 0x100975ea8 (_stringCompareWithSmolCheck(…,"system"))`；**等于 "system" 的项被 `tbnz w21,#0, continue` 跳过**，其余把 **raw 字节** `strb w26,[x8,#0x20]` 追加进 `__swiftEmptyArrayStorage`（`x19 = [0x100b1d970]`）。⇒ 得到 35 个「语言 raw 字节」。

**段 B（`0x10018c058..0x10018c220`）**：遍历这 35 个 raw：
```
10018c060  ldr  x0,[0x100b65f88]              ; __objc_classrefs → BIND _OBJC_CLASS_$_NSBundle
10018c068  bl   0x10097697c                    ; _objc_opt_self  → x0 = NSBundle class
10018c09c  ldr  x1,[0x100b64618]               ; selref → "mainBundle"（r402b_meta：rebase 0x100ab7469）
10018c0a4  ldrb w23,[x20],#1                   ; raw 字节
10018c0ac  bl   0x100976964                    ; objc_msgSend(NSBundle, mainBundle) → x25 = main bundle
10018c0bc  mov  x0,x23 ; 10018c0c0 bl 0x10018a4b0   ; raw → 语言码 String（36 项表，补证34）
10018c0cc  bl   0x100974948                    ; String → NSString* (code)
10018c0dc..0e8  x0 = "lproj" 小串（0x6f4c/0x6f72/0x6a → 4c 70 72 6f 6a）
10018c0ec  bl   0x100974948                    ; "lproj" → NSString*
10018c0f8  ldr  x1,[0x100b64ef0]               ; selref → "pathForResource:ofType:"（rebase 0x100ab7bb3）
10018c108  bl   0x100976964                    ; objc_msgSend(mainBundle, pathForResource:code, ofType:@"lproj")
10018c124  cbz  x26, skip                      ; 路径为 nil → 跳过
10018c12c  ldr  x0,[0x100b65f88] ; 10018c130 bl 0x10097691c   ; _objc_allocWithZone(NSBundle)
10018c138  ldr  x1,[0x100b64ef8]               ; selref → "initWithPath:"（rebase 0x100ab6cb0）
10018c140  bl   0x100976964                    ; objc_msgSend(allocNSBundle, initWithPath:path)
10018c14c  cbz  x25, skip                      ; bundle 为 nil → 跳过
10018c150..0x10018c180 追加 (code:String, bundle:NSBundle) 到数组（元素 stride 0x18 = 3 字）
10018c1c4  x0 = 0x100b72b58 ; x1 = 0x10097fdf8 ; bl 0x1000260c8   ; swift_getTypeByMangledNameInContext2 缓存 thunk → 字典元数据
10018c1e0  bl   0x100975bd8                    ; _DictionaryStorage.allocate(capacity: count)
10018c1f8  swift_bridgeObjectRetain(数组)
10018c208  bl   0x10019b2f4                    ; Dictionary(uniqueKeysWithValues:)（内含 KEY_TYPE_OF_DICTIONARY_VIOLATES_HASHABLE_REQUIREMENTS 抛出路径 0x10019b3d0）
10018c218  str  x8,[0x100b72a70]               ; ★ 落盘
```
⇒ **`0x100b72a70` = `Dictionary<String, NSBundle>`，键 = 35 个语言码（36 槽去掉 `system`），值 = `NSBundle(path: Bundle.main.path(forResource: code, ofType: "lproj"))`；构造失败（path/bundle 为 nil）的语种直接不入表** ⇒ **查表失败 ⇔ 该语种没有 .lproj 资源**，此时 `0x10019c810` 回退第 2 参（英文）。这是「本地化未覆盖语种 → 显示英文」的静态依据。

**旁证：全局 `0x100b72a78` 的真实值**
- 文件原值 0；`r402b_chain.py` 判定不在任何 chained-fixup 链（页 9 无 page_start）；全 `full.asm` 只有 `ldr`（28 处 `0x100b72000 + #0xa78`，无写点；`str/strb #0xa78` 的 5+2 条都是写**别的对象**的 +0xa78：`0x10005f2f8`、`0x1000e4e84`、`0x1001054e0`、`0x100264dfc`、`0x1003840a0`、`0x1003bf748`、`0x1008fd2a0`）。
- ⇒ 运行期恒 0 ⇒ `add x20, x23, x22` 里的 `x20 = self + 0 = self`：`ObservationRegistrar.access` 的 swiftself 就是实例自身（`@Observable` 合成属性 `_$observationRegistrar` 偏移 0 的写法），本函数与 `0x10018b130/0x10018b590` 等 getter 用法完全一致（同一模式 20+ 处）。
- **动机未证实**：为什么编译器对偏移 0 还要走一个全局而不是立即数 0（可能与该类/该模块的 resilient 元数据布局或编译器的 field-offset 共享变量有关）。**不影响本函数的语义判定**（`r402b` 已证其为 0）。

#### (e) 全 App 调用点普查（465 站点，闭合）

命令：`python3 /tmp/txtr/r402b_sites.py 0x10019c810 > /tmp/txtr/r402b_sites.out`（流式、低内存）。输出 465 行 TSV（站点、所属 fstart、`bl`/`b`、x0..x5 形态）。

| 统计项 | 数值 | 判据 |
|---|---|---|
| 站点总数 | **465** | 451 `bl` + 14 尾调 `b`（与任务书「451 处调用」对 `bl` 完全一致，尾调是本轮补的） |
| 所属函数数 | **301** | 按 `r176_fstarts.json` 归属；最多的：`0x100320eec`(7)、`0x10032f674`(7)、`0x1000856e8`(6)、`0x1001e1264`(6)、`0x100297dd0`(6)、`0x10039f4e4`(6) |
| `x4=0 且 x5=0`（第三参空串） | **462** | 其中 454 由扫描器直接确认 `mov x4,#0/x5,#0`；另 8 个站点 `x4` 来自 `ldur/ldp`（`0x100212d50`、`0x10021b978`、`0x1002d5df8`、`0x1002d828c`、`0x10030b748`、`0x100317454`、`0x10036feb8`、`0x10013a4b4` 族的 x4 重载），但 **`x5 = 0`** ⇒ 合法 Swift String 必满足「hi=0 ⇒ lo=0」，故仍是空串（抽检 `0x1002d5df8`、`0x100212d50` 两例汇编，`x5` 均显式 `mov x5,#0`） |
| 第三参非空 | **3** | `0x10013a53c` / `0x10013a580` / `0x10013a5c4`（同属 `0x10013a4b4`，三条尾调 `b 0x10019c810`），第三参 = `tab.Library` / `tab.Records` / `tab.Settings` |
| 传 nil / `va_list` / 间接调用 | **0** | 465 个站点全部是直接 `bl/b` 同址，无 `blr`、无 `x4/x5` 取自可选值判空路径 |

**3 个非空第三参站点逐字解码（闭合）**

```
10013a4b4  and  w8,w0,#0xff ; cmp w8,#1 ; b.gt 0x10013a4fc ; cbnz w8, 0x10013a540
w0 == 0:
  x0 = 0xB69E_E6A6_????（6 字节 UTF-8，2 汉字）; x1 = 0xA6…（count 6, UTF-8）
  x2 = 0x694c|0x7262<<16|0x7261<<32|0x79<<48  → "Library"（count 0xE7，x3 = 0xE7<<56）
  x4 = 0x6174|0x2e62<<16|0x694c<<32|0x7262<<48 → "tab.Libr"
  x5 = 0x7261|0x79<<16|0xEB<<56               → "ary" + count 11   ⇒ c = "tab.Library"
  b  0x10019c810
w0 == 1:  x2 = "Records" ; x4/x5 → "tab.Records"（count 0xEB = 11）  ⇒ c = "tab.Records"
w0 == 2:  x2 = "Settings"（count 0xE8 = 8） ; x4/x5 → "tab.Settings"（count 0xEC = 12） ⇒ c = "tab.Settings"
```
⇒ 这三个站点证明**第三参的真实角色是「显式查表键（key）」**：Tab 文案的 key 用 `tab.*` 命名（`Localizable.strings` 里的键），而第 2 参 `Library/Records/Settings` 是**默认值（value）兼回退**；其余 462 个站点第三参空 ⇒ **key 直接用第 2 参（英文原句）**。

**代表性站点（形态样本）**

| 站点 | 所属函数 | x0/x1（a） | x2/x3（b） | x4/x5（c） | 说明 |
|---|---|---|---|---|---|
| `0x10018a72c` | `0x10018a6a4` | `跟随系统`（12 B UTF-8，`0xAC` 计数 12） | `System Default`（14 B ASCII，`0xEE` 计数 14） | 0 / 0 | 语言表 slot 0x00（唯一在 0x10018a6a4 内的站点） |
| `0x10019ccf8` | `0x10019cc70`（sibling 助手） | 大串（`0x100b2daf8` 常量对象，计数 60） | 同左 | 0 / 0 | 见 (f) |
| `0x100004298` | `0x100004000` | 长文本大串（`x0 = 0x1000_0000_0000_0054`，低 32 位计数 **84**；`x1 = x8 \| 0x8000…`） | 长文本大串（`x2 = 0x5E \| 0xD000<<48`，计数 **94**） | 0 / 0 | 大串形态（`orr x1,x8,#0x8000000000000000`） |
| `0x100034818` | `0x10003466c` | `返回书架`（`e8bf94 e59b9e e4b9a6 e69eb6`，`0xAC` 计数 12） | `Back to Library`（`0x42 61 63 6b 20 74 6f 20` + `4c 69 62 72 61 72 79`，`0xEF` 计数 15） | 0 / 0 | 典型「中文源串 / 英文回退」对 |
| `0x1000406b4` | `0x10003fde0` | `上一页`（`e4b88a e4b880 e9a1b5`，`0xA9` 计数 9） | `Previous Page`（`0x50 72 65 76 69 6f 75 73` + `20 50 61 67 65`，`0xED` 计数 13） | 0 / 0 | 小串 + `1000406a4 orr x1,x27,x26` 拼高字 |
| `0x10013a53c` | `0x10013a4b4` | 2 汉字 UTF-8（`0xA6` 计数 6） | `Library`（`0xE7` 计数 7） | `tab.Library`（`0xEB` 计数 11） | 3 个非空 key 之一 |
| `0x100412170` | `0x100412030` | 长 UTF-8 小串（`0x100412144..0x10041215c`，`0xAC` 计数 12） | 大串（`0x1009c570` + 计数 19，`x2 = x9\|8`） | **0 / 0**（`100412168 mov x4,#0; 10041216c mov x5,#0`） | 尾调 |

#### (f) sibling 助手 `0x10019cc70`（旁证，非点名项但直接相关）

- 边界：`0x10019cc70..0x10019ce7c`（`0x20c`）。它**唯一内部站点 `0x10019ccf8`** 也调 `0x10019c810`（`r402b_sites.out` 里 `x4=x5=0`、a/b 为同一个大串常量 `0x100b2daf8`，count 60 ⇒ 形如 `L(X, X, "")` 的恒等调用）。
- 与 `0x10019c810` 共享同一 `AppLanguageStore`/同一 `[String:NSBundle]` 路线（`0x10019cd30 ldr x28,[x8,#0xa78]` 同款 registrar 偏移），任务书「`0x10019c810` / `0x10019cc70` = 全 App 本地化助手（不是成员；451 / 45 处调用）」不变；**本轮未展开 `0x10019cc70` 主体**（不点名），只登记它与本函数的关系。

### 2.2（点名 2）`0x10018a6a4` slot 0x00 与本助手的衔接：**闭合**（并更正措辞）

#### (a) 函数边界与表（复核，未变）

| 项 | 值 | 来源 |
|---|---|---|
| `0x10018a6a4` 边界 | `0x10018a6a4..0x10018aafc`（`0x458`） | `r176_fstarts.json` |
| 前一个函数 | `0x10018a4b0..0x10018a6a4`（`0x1f4`，raw → 语言码 36 项表） | 同上 |
| 后一个函数 | `0x10018aafc..0x10018acdc`（`0x1e0`，语言码解析） | 同上 |
| 跳表 | `0x10097fbd4`（256×u16），块基址 `0x10018a6e0` | 补证35 §2.4(a)；本轮 dump 复核：`10018a6a8..10018a6dc` 与补证35 逐字一致（`mov x1,#0xe6ad…` → `0xAC00…`；`10018a6c8 adrp x9,0x10097f000; 10018a6cc add x9,x9,#0xbd4; 10018a6d0 adr x10,0x10018a6e0; 10018a6d4 ldrh w11,[x9,x8,lsl#1]; 10018a6d8 add x10,x10,x11,lsl#2; 10018a6dc br x10`） |
| 有效槽 | 36（0x00..0x23），`0x10097fbd4..0x10097fc1b` | 补证35 §2.4(c)，本轮未改 |

#### (b) slot 0x00 的 4/6 个实参（逐字，闭合）

```
10018a6e0  stp x29,x30,[sp,#-0x10]! ; 10018a6e4 mov x29,sp
10018a6e8  mov x0,#0xb7e8 ; movk x0,#0xe99f,16 ; movk x0,#0x8f9a,32 ; movk x0,#0xb3e7,48
           → x0 = 0xB3E7_8F9A_E99F_B7E8 → LE: e8 b7 9f e9 9a 8f e7 b3
10018a6f8  mov x1,#0xe7bb ; movk x1,#0x9fbb,16 ; movk x1,#0xac00,48
           → x1 = 0xAC00_0000_9FBB_E7BB → LE: bb e7 bb 9f | 00 00 00 ac   (计数 nibble = 0xC = 12, UTF-8)
           ⇒ a = e8b79f e99a8f e7b3bb e7bb9f = "跟随系统"（4 汉字 / 12 B UTF-8）
10018a704  mov x2,#0x7953 ; movk x2,#0x7473,16 ; movk x2,#0x6d65,32 ; movk x2,#0x4420,48
           → LE: 53 79 73 74 65 6d 20 44 = "System D"
10018a714  mov x3,#0x6665 ; movk x3,#0x7561,16 ; movk x3,#0x746c,32 ; movk x3,#0xee00,48
           → LE: 65 66 61 75 6c 74 00 ee = "efault" + 0（计数 nibble 0xE = 14, ASCII）
           ⇒ b = "System Default"（14 B）
10018a724  mov x4,#0x0 ; 10018a728 mov x5,#0x0        ; ⇒ c = 空串（不是 nil！）
10018a72c  bl  0x10019c810
10018a730  ldp x29,x30,[sp],#0x10 ; 后续接 slot 0x01 的块（10018a738 mov w8,#0x14 …）
```

#### (c) 链路闭合性判定

| 环节 | 证据 | 结论 |
|---|---|---|
| slot 0x00 → `0x10019c810` | 全函数内 **唯一**站点 `0x10018a72c`（`r402b_sites.out` 里 owner=`0x10018a6a4` 的站点集合 = {`0x10018a72c`}） | ✔ 单点衔接 |
| 是否查「本族语名表」（本函数自身） | slot 0x00 是 `bl 0x10019c810` 后直接 `ldp/ret`；`0x10019c810` 内部无任何对 `0x10018a6a4`/`0x10097fbd4` 的 adrp/ldr（全 dump 189 条里只有 `0x10018a4b0` 一处语言表调用） | ✔ 不递归、无交叉 |
| 是否用「当前语言」 | `0x10019c810` 读 `AppLanguageStore.shared.selection` + `.languages`，经 `0x10018aafc` 得生效语言码 | ✔ |
| 输出的实际内容 | `code == "zh-Hans"` ⇒ `跟随系统`；否则 `xx.lproj/Localizable` 的 `System Default` 键（value 默认 `System Default`）；无 .lproj ⇒ `System Default` | ✔ |
| 与「本族语名」的关系 | 槽 0x00 的产物**不是**「跟随系统」的本族语译名，而是**当前界面语言下的本地化文案**（简体中文时恰好= `跟随系统`；英文时= `System Default` 或 `Localizable` 里该键的值） | 见「三、更正 2」 |

**判定**：补证35 §2.4(b)「本地化块（槽 0x00）」一行的机制描述（`0x10018a6e0` 设 4 个串 + `bl 0x10019c810`，产出「跟随系统 / System Default」）**方向正确、细节需更正**：
1) 不是「4 个串」而是 **3 个 String（6 个寄存器）+ 第三参空串**；
2) 产物不是固定双语对，而是**随当前语言变化**；
3) 两串并非「双语文案」并列，而是 **`a` = 中文源串（仅 zh-Hans 用）/ `b` = 英文默认值兼查表键 / `c` = 显式 key（此处空）**。

### 2.3（点名 3）一行判定

| 条目 | 判定 | 依据 |
|---|---|---|
| §四-1 `Foundation.UUID` / `Foundation.Date` 的 VWT size/stride/flags | **外部 resilient ABI，lldb 域，不深挖**（本轮未碰，补证34 §2.5 / 补证35 §四-1 结论保持；镜像内静态元数据是 size=0 pattern 的现象仍成立） | 本轮所有 adrp/符号回收里未出现新的 UUID/Date 元数据证据；不点名，不做 |
| §四-4 `0x1000083b0` 的设备路径样本 | **已静态闭合，可选旁证，不做**（补证35 §三.4 已将 x0 定为「书文件 URL」并升为闭合） | 同上，本轮无新增、也无需设备样本 |

---

## 三、更正

1. **更正 `PDF与Markdown-补证35.md` §四-2 与 §2.4(b) 末行（「2 个串 + 2 个 nil（弱符号/可变参形态）」）**：
   `0x10019c810` 的真实 ABI 是 **`func L(_ a: String, _ b: String, _ c: String) -> String`，3 个 Swift String 占 x0..x5 六个寄存器**；`x4 = x5 = 0` 是 **空串**（Swift 小串 count=0），不是 `nil`，也不是「弱符号/可变参形态」。证据：`10019c830 stp x4,x5,[sp]` + `10019c834 str x3,[sp,#0x10]` 成对落盘；`10019c9f8 cbnz x21, 0x10019ca0c` 与 `10019c9fc/0x10019ca04` 用「c 高字为 0 ⇒ key 取 b」处理空串；全 465 个调用点无一 `va_list`、无一 `blr`。
2. **更正 `补证35` §2.4(b) 对槽 0x00 产物的定性（「本地化块 … ⇒ 跟随系统 / System Default 双语文案」）**：
   实际不是双语并列而是**条件单选**：`zh-Hans` → 返回第 1 参「跟随系统」；其它语言 → `NSBundle localizedStringForKey:@"System Default" value:@"System Default" table:@"Localizable"`（无 .lproj 资源则回退 `System Default`）。**因此 36 槽里只有槽 0x00 是「跟界面语言走」的，其余 35 槽是本族语名字面量**（补证35 表本身对 35 槽的判定不变）。
3. **补充（不是推翻）`补证35` §2.4(c) 的「非空槽计数 = 36」**：本轮从 `0x10018bd98` 侧独立复核同一结论 —— 该初始化器以 36 项乱序索引表 `0x100b6af48` + 36 项跳转表 `0x10018c264` 生成 36 个语言码、剔除 `system` 后恰好 **35** 个 `.lproj` 语种入 `[String: NSBundle]`。
4. **更正任务书旧条目一个小口径**：任务书「`0x10019c810` / `0x10019cc70` = 全 App 本地化助手（不是成员；**451** / 45 处调用）」中的 451 只算了 `bl`；本函数另有 **14 处尾调 `b`**，合计 **465 站点**（`0x10019cc70` 的尾调数本轮未统计，不点名列）。「不是成员」判定维持：本函数无 swiftself 入参，x0 直接是第一个 String。
5. **更正/细化 `补证35` §2.4(a) 的附带结论**：`0x10019c810` 里 `swiftself x20 = self + *(0x100b72a78)`，而 `*(0x100b72a78)` 在镜像里**恒为 0**（文件原值 0、不在 chained-fixup 链、无写点）⇒ 该表达式等价 `x20 = self`。这不是「偏移未知」，是**偏移恰为 0**（`@Observable` 合成 registrar 在实例首偏移的写法）。

---

## 四、未证实

1. **`0x100b72a78` 为何要走全局（而非立即数 0）**：静态上已是 0（写点 0、fixup 0），但**编译器为什么这么发**（是否属「field-offset 共享变量」或该类为 resilient 布局）未证实。**不影响语义**（值已定）。建议：若要收口，可查该类的 FieldDescriptor 与 `swift_getFieldAt` 调用面（低优先）。
2. **8 个 `x4` 来自 `ldur/ldp` 的站点**（`0x100212d50`、`0x10021b978`、`0x1002d5df8`、`0x1002d828c`、`0x10030b748`、`0x100317454`、`0x10036feb8` 及 `0x10013a4b4` 族的一处误报）：已用「`x5 = 0` ⇒ 合法 String 必为 `lo=0`」判为**空串**（并抽检 `0x1002d5df8`、`0x100212d50` 的 `mov x5,#0`），但**逐站点的 `x4` 真值**未逐条落地（低优先；若有反例会破坏「合法 String 不变量」，目前无不变量被破的证据）。
3. **`0x10019b728`（String → 1 字节 raw）内部的 36 项映射与「0x24 = 无效」边界**：本轮只用其返回字节的用途（`0x10018aafc` 里 `cmp w21,#0x24; b.eq 跳过`），**未读它 0x10e8 B 的函数体**（不点名；补证34/35 只覆盖 `0x10018a4b0` 方向的表）。
4. **`0x10019cc70`（sibling 助手）主体**：只登记它 1 处调用 `0x10019c810`（`0x10019ccf8`，`L(X,X,"")` 形态），**未展开**（不点名）。
5. **`Localizable.strings` 的真实键集合**：`tab.Library` / `tab.Records` / `tab.Settings` / `System Default` 四个键已从代码侧反推出，但 **App 包内 .strings 未列**（未在 /tmp/txtr 素材里，需解包资源，不点名）。若实现端要 1:1 复刻，需另开「resources 解包」条目。

---

## 五、本轮新脚本清单（前缀 `r402b_`，均 `/tmp/txtr/`）

| 文件 | 说明 |
|---|---|
| `r402b_ann.py` | ★ 区间 dump 注解器：`python3 r402b_ann.py <lo> <hi> [--pick regex]`，逐行给 `bl/b/cond` 打 `r368_stubmap.json` 符号名（修正 `r402b` 早期把 mnemonic 写进正则导致注解丢失的 bug）。 |
| `r402b_meta.py` | ★ 地址身份解析：`__objc_selrefs` → 选择子串（走 rebase）、GOT → `r171_fixups.pkl` bind 名、`__objc_classrefs` → 类名、其它 → 原始串/u64。例：`python3 r402b_meta.py 0x100b64618 0x100b64ee8`。 |
| `r402b_chain.py` | ★ `LC_DYLD_CHAINED_FIXUPS` 解析器（ptr_fmt=6）：判定某地址是否在指针链上并解码 rebase/bind。用于证明 `0x100b72a78`、`0x100b6a930/938` 为「无 fixup 的纯数据全局」。 |
| `r402b_sites.py` | ★ 调用点普查器（流式，低内存）：`python3 r402b_sites.py 0x10019c810 > r402b_sites.out`，465 站点 TSV（站点/所属 fstart/bl-b/x0..x5 回溯形态）。 |
| `r402b_f0.txt` / `r402b_f0.ann.txt` | `0x10019c810..0x10019cb08` 原始 dump / 注解版（189 行）。 |
| `r402b_init2.ann.txt` | `0x10018bd98..0x10018c264`（`[String:NSBundle]` 初始化器）注解 dump（307 行）。 |
| `r402b_sites.out` | `0x10019c810` 全 App 调用点 465 行明细。 |
| `r402b_sites.sum.txt` | 站点参数形态汇总（(x4zero,x5zero) 计数 + 11 条非零候选明细）。 |

复算命令（关键 6 条）：
```
cd /tmp/txtr
python3 r326_dump.py 0x10019c810 0x10019cb08 | head -20          # 签名 6 寄存器成对落盘
python3 r402b_ann.py 0x10019c810 0x10019cb08 --pick 'bl |b\.'    # 全 bl 名单
python3 r402b_meta.py 0x100b64ee8 0x100b64618 0x100b64ef0 0x100b64ef8   # 4 个选择子
python3 r402b_chain.py 0x100b72a78 0x100b6a930 0x100b6a938
python3 r402b_sites.py 0x10019c810 | tail -1                      # # sites=465
```

---

## 六、下轮可接残线

1. `0x10019cc70`（`0x20c` B，45 处调用）主体：与 `0x10019c810` 的差异（猜测是「四参：含 bundle/table 覆盖」或「带 `%@` 替换」——**本轮未验证，勿引用**）。1 条命令即可：`python3 r402b_ann.py 0x10019cc70 0x10019ce7c`。
2. `0x10019b728`（`0x10e8` B，`String → UInt8 raw`）的 36 项映射与 `0x24` 语义：接 `0x10018a4b0` 的逆表。
3. `0x10018b7d8`（`AppLanguageStore.init`，`0xe8` B）：`languages` 初值从哪来（是否 `Locale.preferredLanguages` 或 UserDefaults）——决定「跟随系统」时的回退行为。
4. 若要做「1:1 复刻本地化」，需解包 `Payload/txt-reader.app` 内 `*.lproj/Localizable.strings`，核对 `tab.Library/tab.Records/tab.Settings/System Default` 四键（本轮未碰资源）。

---

*本轮成稿：开工 5 分钟落草稿，逐节 file_edit。3 条点名：**闭合 3/3**（① `0x10019c810` = 三参本地化助手 `L(zh,en,key="")`，含 465 站点普查；② `0x10018a6a4` slot 0x00 链路闭合 + 措辞更正；③ §四-1/§四-4 一行判定）。5 条更正、5 条未证实（全部低优先、均不影响实现）。*
