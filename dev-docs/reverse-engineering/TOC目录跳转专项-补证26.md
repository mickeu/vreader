# TOC 目录跳转专项 · 补证26（第 414 轮 a 支）

> 承接 `TOC目录跳转专项-补证25.md` §四 未证实：U-25-A / U-25-B / U-25-C / U-25-D / U-25-E + U-23-B、U-24-B 一行判定。
> 素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，vaddr = 0x100000000 + fileoff）；全量反汇编 `/tmp/txtr/full.asm`（上界 0x100977344，漏 `ret` 0xd65f03c0）；函数边界只用 `/tmp/txtr/r176_fstarts.json`（30460 条）；符号用 `r368_stubmap.json` / `r358_binds.json` / `r171_fixups.pkl` / `r313_mdacc.json`。
> 本轮只做点名 6 条，不涉其它领域；未联网；共享目录只用 file_write / file_edit，未用 `sed -i`；文件扫描全程 `rg`；禁用工具（r261_dump / r197_dump2 / r214_fast / r251_typeref / r238_fields）未用。

## 一、本轮点名条目结论

| # | 点名项 | 结论 | 闭合度 |
| --- | --- | --- | --- |
| 1 | **U-25-A** `EbookCatalogEntry` 精确字段偏移静态验证 + `pdfPoint` 类型 | **闭合（6/6 MATCH，size/stride 也 MATCH，pdfPoint = `CGPoint?`）**。desc `0x1009d7d58`（kind 17 struct，NumFields 6，FOVOff 2，FD `0x100aa2f74`，recsize 12）静态 md `0x100b20680`（word0 = 0x200），VWT `0x100b20618`：**size=0x49、stride=0x50**，**FOV = [0x0, 0x8, 0x18, 0x20, 0x28, 0x38]** 与补证25 由 `0x100054218` 反推的 `id@0 / title@8 / section@0x18 / depth@0x20 / fragment@0x28 / pdfPoint@0x38`（+ tag@0x48）**逐项一致**：`id@0 MATCH、title@8 MATCH、section@0x18 MATCH、depth@0x20 MATCH、fragment@0x28 MATCH、pdfPoint@0x38 MATCH、size 0x49 MATCH`。`pdfPoint` 类型流 = `02 57 14 0c 00 53 67 00` = **SR2(kind2) → 槽 `0x100b1e418`（rebase → desc `0x1009d73b8` = `CGPoint`）+ 尾缀 `Sg` = `Optional<CGPoint>`**；`CGPoint` = 2 × `CGFloat`（x/y）= 16 B，故 `pdfPoint: CGPoint?` = **16 B payload @+0x38 + 1 B tag @+0x48**，总 0x49 与 VWT size 完全吻合；同型旁证：`EbookLocation.pdfPoint`（desc `0x1009d737c`）同一类型流、FOV `[0,8,0x10,0x20,0x30]`、size 0x41，其 `assignWithTake` `0x1000268c8` 正是「`[+0x30]` 一次 `ldr q0/str q0`（16 B）+ `[+0x40]` 一个 `ldrb/strb` tag」 | **闭合** |
| 2 | **U-25-B** `0x1000ad2d4` 的精确原型 | **闭合（不是 init，也不是 State setter）**。`0x1000ad2d4..0x1000ad310`（0x3c B，15 条指令）：硬编码 md = `0x100b1e7f8`（→ desc `0x1009d737c` = **EbookLocation**，VWT `0x100b1e790` size 0x41 / stride 0x48），取 `VWT+0x28` = **`0x1000268c8` = `EbookLocation.assignWithTake`**（已反汇编核对：拷 0x41 B 并对旧 `fragment` 做 `_swift_bridgeObjectRelease`）。寄存器序：`x19=x1；x1=x0；x2=md；x8=VWT[0x28]；x0=x19；blr x8；return x0=x19` ⇒ 原型 **`@convention(thin) (src: EbookLocation* /*x0*/, dst: EbookLocation* /*x1*/) -> EbookLocation*`**（注意它与 VWT 原生序相反：包装层把 `dst` 放 x1 并回填 x0）。**在 `0x100043d44` 的用途**（`0x100043fe8 bl 0x1000ad2d4`）：x0 = `x25` = goto 第 1 实参 `&新 EbookLocation`（src），x1 = `x22+0x10` = `(x19+0x160)+0x10` = **`State<EbookReadingState>.wrappedValue.getter`（`0x100043fdc bl 0x1009740e4`）返回的 `EbookReadingState` 临时值里 `location` 字段的地址**（`EbookReadingState` desc `0x1009d7728`，FOV `[0x0, 0x10, 0x58]`，VWT size/stride 0x60 ⇒ `location@+0x10` ✓）；即该 bl = **`tmpState.location = 新 location`（assignWithTake）**，随后 `0x100044030 bl 0x1009740f0`（`State.wrappedValue.setter`）提交 `_state`。4 个调用者：`0x1000362b4`(fn `0x100035ed4`)、`0x100043fe8`(fn `0x100043d44`)、`0x10004c894`(fn `0x10004c534`)、`0x100098c3c`(fn `0x10009859c`)，都是「写 EbookLocation 到某目标」的同一枚 outlined 助手 | **闭合** |
| 3 | **U-25-C** `onDeleteBookmark` 本体 `0x100054598` 内部 + `x2=0x1000c66a4` 语义 | **闭合**。① `0x100054598..0x1000549a0`（0x408 B，258 行全读）入口：`x0=EbookBookmark*`（`bl 0x10002aac4` = `EbookBookmark.Ma`）、`x1=&EbookReaderView`、`x2=0x1000c66a4`；全函数**唯一 FOV 读 = idx 15 `_state`**（`0x100054650 ldrsw x8,[x0,#0x4c]`，md 来自 `0x1000a1a40`）。语义 = **`state.bookmarks.removeAll { $0.id == bookmark.id }` → 写回 `_state` → 调 `0x100049a6c`（落盘/保存例程，= `goto` 尾同一枚，0x36c B，9 个调用者）**。**无 `bl 0x100043d44`、无 `bl 0x10003b9b8` ⇒ 删除书签不跳转**。② `x2 = 0x1000c66a4` 语义：`0x1000c66a4`（0x18 B）= `bl 0x1000b0134; and w0,w0,#1; ret` = **Bool 规范化包装**（只剥 0/1 以外的位）；`0x1000b0134`（0x2c B，唯一 caller = `0x1000c66a4`）= `ldr x1,[x20,#0x10]; bl 0x1009727f4 (Foundation UUID.==); and w0,#1` = **谓词闭包本体**；`[x20(swiftself ctx),#0x10]` 在 `0x100054598` 里由 `0x100054640 str x20,[x19,#0x38]; 0x100054644 str x20,[x19,#0x60]`（x20=入参 bookmark）灌进栈上 ctx（`x19+0x50`，`+0x10` → `x19+0x60`）⇒ 谓词 = **`{ (elem: EbookBookmark) in elem.id == bookmark.id }`**（`id` 在 `EbookBookmark` 字段 #0，desc `0x1009d7830` 字段序 `id/location/label/createdAt`；两处 UUID.== 都以 `(&elem 值首址, bookmark 指针)` 直传）。③ 判据链：`0x1000546f4 bl 0x1002c8688` = **`Array.firstIndex(where:)` 的按元素展开（x3=Ma）**（body `0x1002c86dc`：count=[x2+0x10]，逐元素 `blr x22`（x0=&elem[i]，x20=ctx），返回 `x0=index, w1=notFound`）；命中 → `0x100054708 x21=index+1`、`writeIdx=[x19,#0x48]←index`；未命中 → `x21=count` 直奔尾部（空操作）。随后 0x100054728..0x100054858 紧缩循环：命中 `UUID.==`（`0x100054788`，inline）则跳过；未命中且 `i != writeIdx` 则用两枚临时缓冲做交换式搬移（`0x100029670` ×2 + `isUniquelyReferenced_nonNull_native` + `0x1000adf1c` ×2 = 通用 `assignWithTake`(x2=Ma)）；尾部 `0x1000548c0 bl 0x100434d94(x0=writeIdx, x1=count, x2=0)` = 截掉 `writeIdx..<count`。再 `0x100054918 bl 0x1009740f0 State.wrappedValue.setter` 写回 `_state`，`0x100054958 bl 0x100049a6c` 保存 | **闭合** |
| 4 | **U-25-D** `0x1000539b0` 里读到的 FOV[19] / FOV[23] 用途 | **闭合 + 一处更正**。`r408a_scan` 把两处 `ldrsw [#0x5c]` 记成 EbookReaderView FOV[19] 是**只按立即数归类**所致：<br>• `0x100053ab8 ldrsw x8,[x0,#0x5c]` / `0x100053d10 ldrsw x8,[x0,#0x5c]`：x0 来自 **`0x100053ab0 bl 0x1001bf3b0` = `Book.Ma`**（`adrp 0x100b73000 + #0x880`，desc `0x1009d8f2c`）⇒ 槽值是 **`Book.format`（desc 字段 #19，`BookFormat` 枚举）的偏移**；紧接 `0x100053abc ldrb w8,[x28,x8]` / `0x100053d14 ldrb w23,[x28,x8]` 以 `x28 = &self`（`0x1000539d8 mov x28,x1`）为基址读 1 字节——成立是因为 `EbookReaderView` 字段 #0 就是 `book: Book`（offset 0，见 `0x100053a28 bl 0x1000a1a40` 后 `str x0,[x19,#0x18]` 的 md）。**即 = `self.book.format.rawValue`，与 `_showMarks` 无关**；用途 = 按 `BookFormat` 枚举值挑格式显示小串（立即数直读：`0x5854|0x54<<16`="TXT"、`0x444d`="MD"、`0x4f4d|0x4942<<16`="MOBI"、`0x5045|0x4255<<16`="EPUB"、`0x5a41|0x57<<16`="AZW"、`0x5a41|0x3357<<16`="AZW3"；raw=1 直接短路），再 `0x100053b64/0x100053dc0 bl 0x100975ea8 stringCompareWithSmolCheck(lhs=该小串, rhs="PDF"（`0x4450|0x46<<16`）)` 判定是否 PDF。<br>• `0x100053bd0` / `0x100053e2c`：`0x100053bcc ldr x8,[x19,#0x18]`（= `0x100053a2c` 存的 **EbookReaderView md**）→ `0x100053bd0 ldrsw x8,[x8,#0x6c]` ⇒ **正是 FOV[23] = `_pageCount`**（`(0x6c-0x10)/4=23`）；`0x100053bd4 ldr q0,[x28,x8]` 把 16 B 的 `State<Int>` 包装器拷到 `x25`（`x19+0x120`），`0x100053bf8 bl 0x1009740e4 State.wrappedValue.getter` 取 `wrappedValue`，`0x100053c0c cmp x8,#1 ; csinc x8,x8,xzr,gt` = **`max(pageCount,1)`**，塞进 `[x24,#0x48]` 作 CVarArg，再 `0x100053c5c / 0x100053eb8 bl 0x10019cc70`（本地化+格式化助手，补证37 §一）用模板 A `"第 %d / %d 页"`（`x0=0x202f6425_20acace7`→`e7 ac ac 20 25 64 20 2f`，`x1=0xafb5a1e9_20642520`→`20 25 64 20 e9 a1 b5`+flag `0xaf`）与模板 B `"Page %d of %d"`（`x2=0x20642520_65676150`→`50 61 67 65 20 25 64 20`，`x3=0xed002564_20252066`→`66 20 25 64 20`+flag `0xed`）拼文案；第 1 个 `%d` 来自 `0x100053ba4 ldr x8,[x19,#0x208]; adds x8,#1; str x8,[x0,#0x20]` = **`entry.section + 1`**（`[x19+0x1f0]` 是 entry 拷贝，`+0x18` = `section`，FOV 表 `section@0x18`）。⇒ 生成的串 = `"第 {entry.section+1} / {max(_pageCount,1)} 页"` / `"Page {section+1} of {max(pageCount,1)}"`（两处对称分支 0x100053aa0..c64 与 0x100053d08..ebc 各做一遍，前者是 `x26(title 长度)==0` 时的氛围块，最后都走同一个 0x100053fa0 汇流） | **闭合** |
| 5 | **U-25-E** `0x1000542e4 sturb w9,[x29,#-0x38]` 的消费方 | **闭合（结论 = 死写，无消费方）**。`r313_slots.py 0x100054218 0x100054368` 全函数 **83/84 条指令逐槽**（`r414a_slots_54218.txt`）：`[x29,#-0x38]` 只出现这一次（写），**0 条读**（无 `ldur/ldrb/ldr [x29,#-0x38]`）、**0 条取址**（无 `sub xN,x29,#0x38`），也没有任何指针实参等于该槽。两个消费级调用都只拿别的地址：`0x100054338 bl 0x100043d44` 的 `x0 = sub x0,x29,#0x80`（EbookLocation 临时值首址）、`0x100054348 bl 0x100029a38` 的 `x0 = x23`（`Optional<EbookSearchTarget>` 动态缓冲）；callee `0x100043d44` 只读 `[x25]`（section）并把 0x41 B 拷/赋值（`0x100028350`、`0x1000ad2d4`→`0x1000268c8` 都止于 `+0x40` 的 tag 字节，无 `+0x48` 读）。写入的值 `w9` = `0x1000542d8 ldrb w9,[x24,#0x48]`（entry.pdfPoint tag），而同一个 w9 在 `0x100054300 sturb w9,[x29,#-0x40]` 写进**真正的** `loc.pdfPoint` tag（`-0x80+0x40=-0x40`）：两次写之间**无任何指令写 w9**，也无 `storeEnumTagSinglePayload` 调用 ⇒ `0x1000542e4` 只是「影子 tag 写」，落点 `loc+0x48` 恰为 `EbookLocation` 的 stride（0x48，见 §2.1 VWT）。对照：同一 `goto` 的其它调用点（`0x100049a3c` 书签 / `0x100054568` 打开已存书签）只写 `loc+0x40` tag，**不写** `-0x38`；全镜像 `sturb w?, [x29, #-0x38]` 仅 7 处，与 EbookLocation 构造同块出现的只有 `0x1000542e4` 与 `0x100038dcc`（后者同值 1、同布局）两处 ⇒ 编译器内联折叠后遗留的重复/死写 | **闭合（死写）** |
| 6a | **U-23-B** 一行判定 | **仍属 lldb 域，不深挖**：`Environment<DismissAction>.Content` / `<ScenePhase>.Content` 的 size/stride 静态不可得（`…Mn`/VWT 是 import 符号，补证22/23/24/25 已钉死），本轮无新增静态证据；照旧 lldb 断 `0x1000aa8c4` / `0x1000aa900` 读 `$x8` 的 `{size,stride,flags,xi}` | **未证实（lldb 域）** |
| 6b | **U-24-B** 一行判定 | **仍未证实（不深挖）**：`epub.bookmark.open.`(0x1009b2e70) / `.delete.`(0x1009b2e90) 两条串仍只有「在 `0x10008e658` 体内拼成并存入闭包上下文盒」级证据，消费方（埋点/accessibility id）本轮无推进；本轮 `onDeleteBookmark` 线（`0x100054598`）**未引用这两条串**（bl 21 条、0 条 cstring，见 `r414a_s_54598.txt`），排除「删除书签本体消费 `.delete.`」这一支 | **未证实（排除一支）** |

## 二、逐条证据

### 2.1 U-25-A：`EbookCatalogEntry` 静态布局（脚本 `r414a_a_catentry.py`，产物 `r414a_a_catentry.out`）

**(a) 描述符与字段描述符原始字节**

```
desc 0x1009d7d58 raw: 51 00 00 00 08 f5 ff ff a0 3c fa ff 3c a0 6c ff 0c b2 0c 00 06 00 00 00 02 00 00 00
  flags=0x00000051 kind=17(struct) mi=0 ; name=EbookCatalogEntry ; NumFields(desc)=6 ; FOVOff=2
  +0x04 Parent rel32=-2808 -> 0x1009d7264 ; +0x0c AccessFn rel32-> 0x1000a1da0
  +0x10 Fields rel32=832012 -> FieldDescriptor 0x100aa2f74
FD 0x100aa2f74 raw: 82 82 f4 ff 00 00 00 00 00 00 0c 00 06 00 00 00
  MangledTypeName rel32 -> 0x1009eb1f6 ; Superclass=0 ; Kind=0 ; FieldRecordSize=12 ; NumFields=6
```

**(b) 6 条 FieldRecord（名字 / flags / 类型流）**

| # | 名字 | flags | 类型流（FieldRecord 直读） | 解码 |
| --- | --- | --- | --- | --- |
| 0 | `id` | 0x0 | `53 69 00` @0x1009ea59c | `Si` = `Int` |
| 1 | `title` | 0x0 | `53 53 00` @0x1009ea5de | `SS` = `String` |
| 2 | `section` | 0x0 | `Si` @0x1009ea59c | `Int` |
| 3 | `depth` | 0x2 | `Si` @0x1009ea59c | `Int` |
| 4 | `fragment` | 0x2 | `SSSg` @0x100a5ce5c | `Optional<String>` |
| 5 | `pdfPoint` | 0x2 | `02 57 14 0c 00 53 67 00` @0x100a5cfc0 | `<SR2 slot=0x100b1e418 → 0x1009d73b8 CGPoint>` + `Sg` = **`Optional<CGPoint>`** |

- `pdfPoint` 类型流解码细节：首字节 `0x02` = 符号引用 kind 2，其后的 rel32 从该 rel 字段自身地址 `0x100a5cfc1` 起算：`0x100a5cfc1 + 0x000c1457 = 0x100b1e418`；`r171_fixups` 对 `0x100b1e418` 的记录是 `('rebase', 0x1009d73b8)`（槽值原样 `b8 73 9d 00 00 00 10 00`），`0x1009d73b8` 的描述符名 = **`CGPoint`**（flags 0x00020011 kind 17 struct，2 字段 `x`/`y` 均 `CGFloat`，`r389a_ty2 --fields 0x1009d73b8`）；SR 之后的 `53 67 00` = `Sg` = `Optional` 施加记号 ⇒ `CGPoint?`。（`r389a_ty2 --fields 0x1009d7d58` 同一结论：`<SR2 0x100b1e418 REBASE->0x1009d73b8(struct,CGPoint)>Sg`。）
- 注：`flags=0x2`（depth/fragment/pdfPoint）与 `0x0`（id/title/section）的系统语义本轮未单独取证，仅记录差异，不作结论（列入 §四）。

**(c) 静态 md / VWT / FOV（fixup 反查：两个 rebase 到该 desc 的槽中，仅 `0x100b20688` 的 md `0x100b20680` 以 0x200 kind word 开头）**

```
md 0x100b20680: word0=0x0000000000000200 (struct) ; md+8 fixup rebase -> desc 0x1009d7d58
md+0x10..: 00 00 00 00 | 08 00 00 00 | 18 00 00 00 | 20 00 00 00 | 28 00 00 00 | 38 00 00 00
VWT 0x100b20618: size=0x49 stride=0x50 flags=0x02030007 xi=0x7fffffff
```

**(d) 与 `0x100054218` 反推逐项比对（全部 MATCH）**

| 字段 | 静态 FOV | 反推（补证25 §2.4e） | 判 | `0x100054218` 本体的读法 |
| --- | --- | --- | --- | --- |
| `id` | 0x0 | 0x0 | MATCH | `0x10005427c ldr x20,[x24]`（→ `State<Int>` setter 新值） |
| `title` | 0x8 | 0x8 | MATCH | 不可 goto 路径未用（本函数不读） |
| `section` | 0x18 | 0x18 | MATCH | `0x1000542d4 ldr x8,[x24,#0x18]` → `0x1000542ec stur x8,[x29,#-0x80]`（loc.section） |
| `depth` | 0x20 | 0x20 | MATCH | 本函数不读（`0x100053fb8` 读一次：`ldr x8,[x19,#0x210]` → `[x19,#0x30]`，行构造用） |
| `fragment` | 0x28 | 0x28 | MATCH | `0x1000542f4 ldur q0,[x24,#0x28]` → `stp q0,q1,[x29,#-0x60]`（loc@+0x20） |
| `pdfPoint` | 0x38 | 0x38 | MATCH | `0x1000542f8 ldur q1,[x24,#0x38]`（payload 16 B → loc@+0x30）+ `0x1000542d8 ldrb w9,[x24,#0x48]`（tag → loc@+0x40） |
| 总尺寸 | size 0x49 / stride 0x50 | 0x49 | MATCH | 盒拷贝 `0x100054030 ldur q0,[x27,#0x39]; stur q0,[x8,#0x39]`（`0x39+0x10=0x49` B）+ `0x100054024 add x8,x20,x23`（entry 槽起点） |

**(e) `CGPoint?` = 16 B payload + 1 B tag 的第二证据（同型 `EbookLocation.pdfPoint`）**

- `EbookLocation`（desc `0x1009d737c`）：字段 0..4 = `section Si / fraction Sd / chapterFraction SdSg / fragment SSSg / pdfPoint <SR2 0x100b1e418 CGPoint>Sg`，FOV `[0x0, 0x8, 0x10, 0x20, 0x30]`，VWT `0x100b1e790` size=0x41 stride=0x48。
- 其 `assignWithTake`（`0x1000268c8`，`r414a_w_268c8.txt`）：`ldr q0,[x1,#0x30]; str q0,[x0,#0x30]`（16 B）+ `ldrb w8,[x1,#0x40]; strb w8,[x0,#0x40]`（1 B）⇒ `pdfPoint` = 16 B + tag@+0x40，与 `0x1000542d8/0x100054300` 的读法一致。
- `0x100049934`（`onBookmark` 本体）读 `EbookBookmark.location.pdfPoint` 亦为 `ldrb w9,[x8,#0x40]`（补证25 §2.2c），三处一致。

### 2.2 U-25-B：`0x1000ad2d4` 逐条（脚本 `r414a_b_ad2d4.py`，产物 `r414a_b.out`、`r414a_f_ad2d4.txt`）

**(a) 全段 15 条指令（`0x1000ad2d4..0x1000ad310`，0x3c B；函数起点 `r176_fstarts` = 0x1000ad2d4 本身，下一起点 0x1000ad310）**

```
1000ad2d4: stp  x20,x19,[sp,#-0x20]!
1000ad2d8: stp  x29,x30,[sp,#0x10]
1000ad2dc: add  x29,sp,#0x10
1000ad2e0: mov  x19,x1                 ; x19 = dst
1000ad2e4: mov  x1,x0                  ; x1 = src
1000ad2e8: adrp x2,0x100b1e000 ; add x2,x2,#0x7f8  ; x2 = md 0x100b1e7f8
1000ad2f0: ldur x8,[x2,#-0x8]          ; VWT 0x100b1e790
1000ad2f4: ldr  x8,[x8,#0x28]          ; VWT+0x28 = assignWithTake (0x1000268c8)
1000ad2f8: mov  x0,x19                 ; x0 = dst
1000ad2fc: blr  x8                     ; assignWithTake(dest=dst, src=src, md=EbookLocation)
1000ad300: mov  x0,x19                 ; 返回 dst
1000ad304: ldp  x29,x30,[sp,#0x10] ; ldp x20,x19,[sp],#0x20 ; ret
```

**(b) md 反查（`r414a_b.out`）**

```
md 0x100b1e7f8: word0=0x200 ; md+8 -> desc 0x1009d737c "EbookLocation" ; md-8 -> VWT 0x100b1e790
VWT: +0x00 0x10002b868 / +0x08 0x1000267cc(destroy) / +0x10 0x1000267d4 / +0x18 0x100026828
     +0x20 0x1000268a4(initializeWithTake) / +0x28 0x1000268c8(assignWithTake) / +0x30 0x10002692c / +0x38 0x100026988
     size=0x41 stride=0x48
0x1000268c8: [x1+0x00]8 [x1+0x08]8 [x1+0x10]8/tag@0x18 [x1+0x20]16(+_swift_bridgeObjectRelease 旧值) [x1+0x30]16/tag@0x40 -> 写 [x0+...]
```

**(c) `0x100043d44` 内的现场（`r414a_43d44_head.txt` 行 100–135）**

```
100043f44: ldrsw x8,[x23,#0x4c]        ; EbookReaderView FOV[15] = _state
100043f48: add  x8,x21,x8              ; &self._state（0x68 B = State<EbookReadingState>）
100043f4c..f8c: 0x68 B 拷到栈副本 x19+0xf0 与 x19+0x1c0
100043fdc: bl 0x1009740e4              ; State.wrappedValue.getter（x8=返回缓冲 x19+0x160，x20=self 副本）
100043fe0: add x1,x22,#0x10            ; x1 = (x19+0x160)+0x10 = &tmpEbookReadingState.location
100043fe4: mov x0,x25                  ; x0 = goto 第 1 实参 = &新 EbookLocation
100043fe8: bl 0x1000ad2d4              ; assignWithTake(dst=tmp.location, src=新 location)  ★
100043fec..0x100044020: 0x60 B 值 + 状态元数据搬回 x19+0x20/x19+0x80
100044030: bl 0x1009740f0              ; State.wrappedValue.setter（提交 _state）
```

- `EbookReadingState`（desc `0x1009d7728`，3 字段 `printCompatibilityVersion@0`/`location@0x10`/`bookmarks@0x58`，VWT `0x100b1f258` size/stride 0x60）由 `0x1000260c8(0x100b6eca0, 0x10097bed0)` 解析出 md（`x0` 载 md、`x8` 载返回缓冲的 Swift 约定与 `0x100043e68` 对 `_foregroundPaintTask` 的同型调用互证：见补证25 §2.5a 与本节 §2.3(a)）。
- `State<EbookReadingState>` 尺寸 0x68 = 值 0x60 + 8 B location 指针（`0x100043f44` 的整块拷贝长度即 0x68）。
- 结论：`0x1000ad2d4` = **`EbookLocation` 专用 outlined `assignWithTake(src, dst) -> dst`**（`src` 在 x0、`dst` 在 x1），**不是** `EbookReadingState` 的 initWithTake/init/setter；`0x100043fe8` 处的效果 = 「把 goto 的新 `location` 写进 `_state` 的 `EbookReadingState.location`」。

### 2.3 U-25-C：`onDeleteBookmark` 本体 `0x100054598`（`r414a_s_54598.txt` / `r414a_f_54598.txt`）

**(a) 21 条 bl 清单（`r408a_scan.py 0x100054598`）**

```
0x1000545cc bl 0x10002aac4   ; EbookBookmark.Ma（VWT → 动态栈缓冲）
0x10005464c bl 0x1000a1a40   ; EbookReaderView.Ma
0x1000546bc bl 0x100029c5c   ; 泛型 initializeWithCopy 包装（md=State<EbookReadingState>：0x100b6eca0/0x10097bed0）
0x1000546c8 bl 0x1000260c8   ; metadata 解析（同上型）
0x1000546dc bl 0x1009740e4   ; State.wrappedValue.getter（副本 self = x19+0x1b0）
0x1000546f4 bl 0x1002c8688   ; Array.firstIndex(where:) 展开（x0=fn 0x1000c66a4, x1=ctx x19+0x50, x2=数组, x3=EbookBookmark.Ma）
0x10005477c bl 0x100029670   ; initializeWithCopy(src=&elem[i], dst=temp1, Ma)
0x100054788 bl 0x1009727f4   ; Foundation UUID.==（x0=temp1, x1=[x19,#0x38]=bookmark）★ 内联谓词
0x100054798 bl 0x1000295f0   ; destroy(temp1, Ma)（VWT+0x08）
0x1000547d8 bl 0x100029670   ; initCopy(&elem[writeIdx] → temp2)
0x1000547f8 bl 0x100029670   ; initCopy(&elem[i] → temp3)
0x100054800 bl 0x100977000   ; _swift_isUniquelyReferenced_nonNull_native(数组缓冲)
0x100054818 bl 0x1000adf1c   ; 通用 assignWithTake(dst=&elem[writeIdx], src=temp3, fn=Ma)
0x100054834 bl 0x1000adf1c   ; 通用 assignWithTake(dst=&elem[i], src=temp2, fn=Ma)
0x100054850 bl 0x1000ed7b8   ; 非唯一缓冲时的 copy 入口（转发 0x1001969bc）
0x100054888 bl 0x100977000   ; isUniquelyReferenced（尾部缩减前）
0x1000548b0 bl 0x1001969bc   ; 数组缓冲 replace/copy 展开（x4=0x100b72d78, x6=Ma, x7=_swift_bridgeObjectRelease）
0x1000548cc bl 0x100434d94   ; 截尾（x0=writeIdx, x1=count, x2=0, x3=Ma → 0x10043542c）
0x100054918 bl 0x1009740f0   ; State.wrappedValue.setter（写回 _state）
0x100054950 bl 0x100029a38   ; destroy(State 临时值)
0x100054958 bl 0x100049a6c   ; ★ 保存/落盘例程（与 0x100043d44 尾 0x1000440c4 同一枚）
```

- FOV 读只有 1 条：`0x100054650 ldrsw x8,[x0,#0x4c]`（基址 x0 = EbookReaderView md ⇒ idx 15 = `_state`）。**无 `0x100043d44`（goto）、无 `0x10003b9b8`（closeAllPanels）⇒ 删除书签不跳转**。

**(b) `Array.firstIndex(where:)` 展开 `0x1002c86dc`（0xac B）本体**

```
1002c86f4: ldr  x25,[x2,#0x10]        ; count
1002c86f8..700: w24=(count==0) ; cbz count -> 0x1002c8760
1002c8704..18: x23=x2(数组) ; x20=x1(ctx) ; x22=x0(fn) ; x0=0 ; blr x3(Ma) -> VWT
1002c8724..38: x23 += alignUp(0x20, align) ; x26 = stride
1002c873c: mov x0,x23 ; 1002c8740: blr x22   ; 谓词(fn)(x0=&elem[i], swiftself x20=ctx)
1002c8748: tbnz w0,#0 -> 0x1002c8764（命中）
1002c874c..5c: i++ ; &elem += stride ; w24=(i==count) ; loop
1002c8764: and w1,w24,#1
1002c876c: mov x0,x19（index）; ret
```
⇒ 返回 `(x0 = index, w1 = notFound)`。调用侧：`0x1000546f8 tbz w1,#0, 0x100054708`（`w1==0` = 命中）→ `adds x21,x0,#1`（i=index+1）+ `str x0,[x19,#0x48]`（writeIdx=index）；未命中（`w1==1`）→ `ldr x21,[x24,#0x10]`（count）`b 0x100054874` 空操作。

**(c) `x2 = 0x1000c66a4` 与 `0x1000b0134`**

```
1000ad448: adrp x1,0x1000c6000 ; add x1,x1,#0x6a4    ; x1 = 0x1000c66a4
1000ad450: b 0x1000ad454
1000ad454: x19=x1 ; x21=x0 ; x0=0 ; bl 0x1000a1a40（EbookReaderView.Ma）
1000ad474..84: alignUp(0x10, align) -> x1 = x20+off（&捕获的 EbookReaderView 副本） ; x0 = x21（bookmark） ; x2 = x19（0x1000c66a4）
1000ad490: bl 0x100054598
```
```
1000c66a4: stp x29,x30,[sp,#-0x10]! ; mov x29,sp ; bl 0x1000b0134 ; and w0,w0,#0x1 ; ldp x29,x30 ; ret   (0x18 B)
1000b0134: str x19,[sp,#-0x20]! ; stp x29,x30,[sp,#0x10] ; add x29,sp,#0x10
1000b0140: mov x19,x21
1000b0144: ldr x1,[x20,#0x10]         ; swiftself ctx[+0x10] = bookmark（0x100054644 str x20,[x19,#0x60]）
1000b0148: bl  0x1009727f4            ; UUID.==(x0=&elem(值首址), x1=bookmark)
1000b014c: and w0,w0,#0x1 ; mov x21,x19 ; ret   (0x2c B)
```
- `0x1000b0134` 唯一 caller = `0x1000c66a4`；`0x1000c66a4` 的 bl 调用者 = 0（仅被 `0x1000ad448` 以 `adrp+add` 当函数指针取出当 x2 传下）。⇒ 语义固化：**「`(EbookBookmark) -> Bool`，判 `$0.id == bookmark.id`，结果规范化成 Swift Bool」**。

**(d) 等价伪代码（可直接实现）**

```swift
// 0x100054598  ——  EPUBMarksLibraryView.onDeleteBookmark 的注入实现（EbookReaderView 侧）
// 入参：x0 = bookmark: EbookBookmark；x1 = &self（EbookReaderView 副本）；x2 = 谓词 0x1000c66a4（为编译器嵌套函数提供）
{ (bookmark: EbookBookmark) in
    var s = self._state.wrappedValue                    // 0x1000546dc State.wrappedValue.getter（State<EbookReadingState>，值 0x60）
    if let idx = s.bookmarks.firstIndex(where: { $0.id == bookmark.id }) {   // 0x1000546f4 → 0x1002c8688/0x1002c86dc
        var w = idx                                     // writeIdx=[x19,#0x48]
        var i = idx + 1
        while i < s.bookmarks.count {
            if s.bookmarks[i].id == bookmark.id { i += 1; continue }         // 0x100054788 UUID.==
            if i != w { swap(&s.bookmarks[w], &s.bookmarks[i]) }             // 0x1000547d8/7f8/818/834（双临时 + assignWithTake）
            w += 1; i += 1
        }
        s.bookmarks.removeSubrange(w..<s.bookmarks.count)                    // 0x1000548c0 bl 0x100434d94（截尾）
    }
    self._state.wrappedValue = s                        // 0x100054918 State.wrappedValue.setter
    self.saveReadingState()                             // 0x100054958 bl 0x100049a6c（落盘，同 goto 尾）
}
```
（注：`0x100054598` 的语义就是 `removeAll(where:)` 的 stdlib 展开形态；`x2` 提供的谓词与循环内联谓词等价，都是 `id == bookmark.id`。）

### 2.4 U-25-D：`0x1000539b0` 的 FOV[19] / FOV[23] 逐条展开（`r414a_s_539b0.txt` / `r414a_f_539b0.txt` / `r414a_d_539b0_a.txt`）

**(a) 前提：该行构造器是闭包第 1 实参 = entry，x1 = &self，x2 = &ReaderSettings**

- `0x1000b1e9c`（0x60 B，重抽象 thunk）：`x19=x0`（第 1 实参 = ForEach element）、`x21=x8`（返回缓冲）、`bl 0x1000a1a40`（EbookReaderView.Ma）→ `x1 = box + alignUp(0x10,align)`（&self）、`x2 = box + align8(alignUp(0x10,align)+sizeof(EbookReaderView))`、`x8 = x21`、`b 0x1000539b0`。
- 行闭包盒（在 `0x10003f3c0` 内建）：`0x10003f754..64`（`adrp x0,0x100b20000 ; add x0,#0xf78` @754/758；**`0x10003f75c add x1,x23,#0xc2`**；`0x10003f764 bl 0x100976ca0`） ⇒ 盒元数据 `0x100b20f78`、**size = x23 + 0xc2**，随后 `0x10003f77c add x8,x22,x23; ... stp/stur` 把 **ReaderSettings（0xc2 B）** 拷进第二捕获槽 ⇒ 行闭包捕获 = `EbookReaderView + ReaderSettings`（`0x1000539e4..a20` 的 0xc2 字节整块拷贝即来自 x2 = 该 ReaderSettings 副本）。
- 在 `0x1000539b0` 里：`x20=x0`（entry，`0x100053a5c..70` 拷 0x49 B 到 `x27 = x19+0x1f0`）、`x28=x1`（&self）、`x21=x2`（&ReaderSettings，拷到 `x19+0x240`）、`x22=x8`（返回缓冲）、`0x100053a2c str x0,[x19,#0x18]`（**EbookReaderView md**）。

**(b) 读点 1/3：`0x100053ab8`（Book md FOV[19]）与 `0x100053abc`**

```
100053ab0: mov x0,#0 ; bl 0x1001bf3b0        ; Book.Ma（adrp 0x100b73000+#0x880, desc 0x1009d8f2c）
100053ab8: ldrsw x8,[x0,#0x5c]               ; Book FOV[(0x5c-0x10)/4=19] = Book.format 偏移
100053abc: ldrb  w8,[x28,x8]                 ; self.book.format.rawValue（self.book 是 EbookReaderView 字段#0 @0）
100053ac0..0x100053b74: cmp w8 0..5 分支 → 小串标签 → 0x100975ea8 stringCompareWithSmolCheck(lhs, "PDF")
100053b78..c5c: 组 [CVarArg] 盒 → 0x10019cc70（本地化格式）
```

**(c) 读点 2/4：`0x100053bd0`（EbookReaderView FOV[23] = `_pageCount`）与 `0x100053bd4/bf8`**

```
100053bcc: ldr  x8,[x19,#0x18]               ; EbookReaderView md（0x100053a2c 存入）
100053bd0: ldrsw x8,[x8,#0x6c]               ; FOV[(0x6c-0x10)/4=23] = _pageCount
100053bd4: ldr  q0,[x28,x8] ; 100053bd8: str q0,[x25]   ; 拷 16 B State<Int> 到 x19+0x120
100053bf8: bl 0x1009740e4 (State.wrappedValue.getter) ; self = x19+0x120
100053bfc..c14: x8 = 取回的 pageCount ; cmp #1 ; csinc x8,x8,xzr,gt（= max(pageCount,1)）; str x8,[x24,#0x48]
100053c5c: bl 0x10019cc70                    ; 模板 A "第 %d / %d 页" / B "Page %d of %d"
```
- 第 1 个 `%d`：`0x100053ba4 ldr x8,[x19,#0x208]; adds x8,x8,#1; b.vs trap; 0x100053bc8 str x8,[x0,#0x20]`。`x19+0x208 = (x19+0x1f0)+0x18` = **`entry.section`**（entry 拷贝 @0x1f0；`section@0x18` 见 §2.1 静态 FOV）。
- 读点 3/4（`0x100053d10`/`0x100053d14`）与 4/4（`0x100053e2c`/`0x100053e30`）是同一序列在第二分支（`x26 != 0`，即 title 非空路径，`0x100053aa8 bridgeObjectRetain ; b 0x100053d08`）的重复：`0x100053d08 bl 0x1001bf3b0` → Book FOV[19] → `ldrb w23,[x28,x8]`；`0x100053e28 ldr x8,[x19,#0x18]` → `ldrsw [#0x6c]` → `ldr q0,[x28,x8]` → `0x100053e5c bl 0x1009740e4` → `max(pageCount,1)` → `0x100053eb8 bl 0x10019cc70`。
- **`_showMarks`（EbookReaderView FOV[19]）在本函数里根本没有被读**：`r408a_scan` 的两条 "idx 19 @0x5c" 是 Book 的槽（因两类型 FOV 表都从 md+0x10 起算、`0x5c` 这个立即数巧合相同）。

### 2.5 U-25-E：`0x1000542e4` 无消费方（`r414a_slots_54218.txt`、`r414a_e_slot.py` / `r414a_e.out`）

**(a) 该写点与相邻同源写点（`0x1000542d4..0x100054300`）**

```
1000542d4: ldr  x8,[x24,#0x18]        ; entry.section
1000542d8: ldrb w9,[x24,#0x48]        ; entry.pdfPoint tag
1000542dc: mov  w10,#0x1
1000542e0: sturb w10,[x29,#-0x90]     ; （上一临时 State<Int> 的 tag，与 loc 无关）
1000542e4: sturb w9,[x29,#-0x38]      ; ★ 本条目：loc_base(x29-0x80)+0x48
1000542e8: stp  xzr,xzr,[x29,#-0x78]  ; loc.fraction=0 ; loc.chapterFraction payload=0
1000542ec: stur x8,[x29,#-0x80]       ; loc.section
1000542f0: sturb w10,[x29,#-0x68]     ; loc.chapterFraction tag=1(nil)
1000542f4: ldur q0,[x24,#0x28]        ; entry.fragment
1000542f8: ldur q1,[x24,#0x38]        ; entry.pdfPoint payload
1000542fc: stp  q0,q1,[x29,#-0x60]    ; loc.fragment @+0x20 ; loc.pdfPoint @+0x30
100054300: sturb w9,[x29,#-0x40]      ; loc.pdfPoint tag @+0x40（真 tag）
```

**(b) 判据**

1. `r313_slots.py 0x100054218 0x100054368` 全函数 83 行：`#-0x38` 只出现于 `0x1000542e4` 这一行（写）；**读 0 条、`sub xN,x29,#0x38` 取址 0 条**（`r414a_e.out` (1) 段）。
2. 该槽不落在任何被传出的指针范围：`0x100054338 bl 0x100043d44` 的 `x0 = x29-0x80`；`0x100054348 bl 0x100029a38` 的 `x0 = x23`（`Optional<EbookSearchTarget>` 动态缓冲，`sub x23,x9,x8` 在 `x29-0x90` 之下）；`0x10005434c bl 0x10003b9b8` 无参指针。
3. callee `0x100043d44` 对入参 `x25` 的访问只有 `0x100043e0c ldr x22,[x25]`（section）与两次整值拷贝/赋值（`0x100028350`、`0x1000ad2d4`→`0x1000268c8`，均止于 `+0x40` tag 字节）；不存在 `+0x48` 读（`r414a_e.out` (2) 段）。
4. `w9` 在 `0x1000542d8`（ldrb）→ `0x100054300`（sturb）之间无任何写 w9 的指令 ⇒ `0x1000542e4` 是同一寄存器值的第二次落栈（重复写）。
5. 横比：书签 goto（`0x100049a3c`）与打开已存书签（`0x100054568`）都不写 `-0x38`；全镜像 `sturb w?, [x29,#-0x38]` 7 处中，与 EbookLocation 构造同块出现的只有 `0x1000542e4` 与 `0x100038dcc` 两处，后者同值 = 1、同位置（loc+0x48）⇒ 编译器 artifact。
6. `loc+0x48` 恰好等于 `EbookLocation` stride(0x48)（VWT 0x100b1e790，见 §2.1e）；本处**没有** `storeEnumTagSinglePayload` 调用 ⇒ 不是 `Optional<EbookLocation>` 的真正构造，只是直接字节写。

### 2.6 一行判定依据

- **U-23-B**：补证24 §2.3 / 补证25 §2.7b 的结论不变（`Environment<…>.Mn` 与 VWT 全为 import、SwiftUI dylib 无静态字节；`0x1000aa8b0/0x1000aa8e4 bl 0x100077fe4` 只得到「TypeLayout* 落在 x8」级），本轮未触碰该域。
- **U-24-B**：本轮只做了「是否被 `onDeleteBookmark` 消费」的否证——`r408a_scan.py 0x100054598` 的 cstrings = 0、bl 21 条无一指向 `0x10008e658` 或 track 桩；两条串的消费方仍需按补证24 §四路径（进 `0x10008eab8/0x10008eb30` 两盒的上下文字段偏移）继续。

## 三、更正

| # | 旧说法（来源） | 本轮实测 | 依据 |
| --- | --- | --- | --- |
| C-26-1 | 补证25 §2.4(b)：「行闭包 `0x1000b1e9c` → `0x1000539b0`：`x1 = &self` 拷贝，`x2 = &EbookCatalogEntry` 拷贝；`0x10003f3c0` 造行闭包盒」 | **更正**：行闭包盒（`0x10003f3c0` 内建，元数据 `0x100b20f78`，size = `x23 + 0xc2`）**捕获的是 `EbookReaderView` + `ReaderSettings`(0xc2 B)**；`EbookCatalogEntry`(0x49 B) 是闭包的**第 1 实参**（ForEach element，x0），由 `0x100053a5c..70` 拷进 `x19+0x1f0`。另：`onSelect` 的厚闭包盒才是 `EbookReaderView + EbookCatalogEntry(0x49)`（`0x10005400c` 元数据 `0x100b20fa0`，size `x23+0x49`，与补证25 §2.7 表一致，不改） | `0x10003f754..64 add x1,x23,#0xc2`；`0x1000539e4..a20` 0xc2 B 拷贝自 x2；`0x100053a5c..70` 0x49 B 拷贝自 x0 |
| C-26-2 | 补证25 §四 U-25-D / §2.4(b) 的 `r408a_scan` 归因：「`0x1000539b0` 读到 EbookReaderView FOV[19]（`_showMarks`）」 | **更正**：`0x100053ab8` / `0x100053d10` 的 `ldrsw [#0x5c]` 基址是 **`Book` md**（`0x1001bf3b0` = `Book.Ma`）⇒ 是 `Book.format`（Book 字段 #19），被施加到 `&self` 上是因为 `EbookReaderView.book` 是字段 #0 @0；`_showMarks`（EbookReaderView idx 19）**未被读**。`0x100053bd0` / `0x100053e2c` 才是 EbookReaderView FOV[23] = `_pageCount` | §2.4(a)(b)(c) |
| C-26-3 | 补证25 §2.3 表：「`onDeleteBookmark` … 尾随 `x2=0x1000c66a4`（`bl 0x1000b0134` = 比较器）」 | **补齐/收窄**：`0x1000c66a4` 不是比较器本体，而是 **Bool 规范化包装**（`and w0,w0,#1`）；比较器本体 = `0x1000b0134`（`ldr x1,[x20,#0x10]; bl UUID.==; and w0,#1`），ctx[+0x10] = `bookmark`（`0x100054644 str x20,[x19,#0x60]`）⇒ 谓词 = `{ $0.id == bookmark.id }`。另：`0x100054598` **不跳转**（无 `bl 0x100043d44` / `0x10003b9b8`），它只 `removeAll(where:)` + 写回 `_state` + `0x100049a6c` 保存 | §2.3 |
| C-26-4 | 补证25 §四 U-25-B：「`0x1000ad2d4` 可能是 `EbookReadingState` 的 init/setter」 | **更正**：它是 **`EbookLocation` 的 outlined `assignWithTake(src,dst)->dst`**（VWT+0x28 → `0x1000268c8`）；在 `0x100043fe8` 的用途 = 写 `tmpEbookReadingState.location`（`EbookReadingState` FOV[1] @+0x10） | §2.2 |
| C-26-5 | （工具口径更正）`r408a_scan.py` 的 "ldrsw FOV slots" 只按 `(imm-0x10)/4` 归类，**不校验基址寄存器属于哪个 md** | 本轮实例：`0x100053ab8` 被记成「EbookReaderView FOV[19]」，实为 Book FOV[19]（基址 x0 来自 Book.Ma）。今后读 `r408a_scan` 的 FOV 列表须回看 `bl <Type>.Ma` 归属 | §2.4、C-26-2 |

## 四、未证实

| 编号 | 项 | 现状 | 下一步（可执行） |
| --- | --- | --- | --- |
| U-26-A | `FieldRecord.flags` 位域语义（本轮实测 `EbookCatalogEntry` 的 `depth/fragment/pdfPoint` = 0x2、`id/title/section` = 0x0；`EbookLocation` 5 字段全 0x2；`EbookBookmark` 4 字段全 0x2） | 未证实（未读 Swift ABI 文档/无源码） | 查 `/tmp/swift_src/` 的 `FieldDescriptor.h`（FieldRecord Flags）或离线 docs；不影响偏移结论 |
| U-26-B | `EbookReaderView`（resilient，desc flags 0x10051）**运行期** FOV 表全表（静态 md `0x100b6e810` 的 FOV 槽与 VWT 占位全 0） | 未证实（静态不可得；`book@0` 由字段序 + `0x100053abc` 的索引成功反证为强推断） | 逐字段已有代码侧反推（补证25 表 + 补证30 70 字段表）；若需硬核：lldb 打印 `md 0x100b6e810` 的 FOV 区 |
| U-26-C | `0x1000542e4` 死写的「来源级」解释（是否某个 `Optional<EbookLocation>`/`if let` 内联折叠残留；Swift 对非 resilient 单载荷枚举的 tag 偏移是否 stride） | **仅静态判为死写**（无消费方 = 已证实）；「为何生成」= 推断 | 若要定论：查 `/tmp/swift_src/` 的 `swift_initEnumMetadataSinglePayload` 布局公式，或造同形 Swift 源编译比对；对功能无影响 |
| U-26-D | `0x1000539b0` 里 `BookFormat` 枚举的 raw→case 映射（0=TXT、1=PDF(?)、2=EPUB、3=MD、4=MOBI、5=AZW、else=AZW3）：由字符串立即数与「raw=1 跳过 stringCompareWithSmolCheck」推得 | 推断（未取 `BookFormat` 描述符 case 表静态核对） | `r413c_*` 读 enum desc（`0x1009d9118`，见 §2.1 引用）的 `__swift5_typeref`/enum payload record 或 `BookFormat` 的 `description` 实现 |
| U-25-B 之外 | `0x100043d44` 里 `0x100043f44..f8c` 与 `0x100043fec..0x100044020` 的 0x68 B `State<EbookReadingState>` 搬移细节（哪 8 字节是 State 的 location 指针/哪 0x60 是值） | 未逐字节核对（不影响 `location@+0x10` 结论） | 用 `r400a_struct.py` 查 `SwiftUI.State` 布局（import，需 lldb 才有 VWT） |
| **U-23-B** | `Environment<DismissAction>.Content` / `<ScenePhase>.Content` size/stride | 未证实（lldb 域） | lldb 断 `0x1000aa8c4` / `0x1000aa900` 读 `$x8` 的 TypeLayout |
| **U-24-B** | `epub.bookmark.open.` / `.delete.` 两条串的消费方 | 未证实（本轮仅排除 `0x100054598`） | 见补证24 §四 U-24-B（`0x10008eab8/0x10008eb30` 两盒上下文布局） |

## 五、本轮新脚本与产物（前缀 `r414a_`，全部在 `/tmp/txtr/`）

| 文件 | 用途 |
| --- | --- |
| `r414a_a_catentry.py` | **U-25-A 验证脚本**：直读 desc `0x1009d7d58` / FD `0x100aa2f74` / 6 条 FieldRecord（名字+类型流解码，含 SR2 槽 → rebase 目标解析）/ 静态 md `0x100b20680` 的 FOV + VWT(size/stride/flags) / 与反推偏移逐项 MATCH 判定；`python3 r414a_a_catentry.py` |
| `r414a_a_catentry.out` | 上述脚本输出（`ALL MATCH`、`pdfPoint type = <SR2 slot=0x100b1e418 -> 0x1009d73b8 CGPoint>Sg`） |
| `r414a_b_ad2d4.py` | **U-25-B 取证脚本**：解析 `0x1000ad2d4` 硬编码 md `0x100b1e7f8` → desc `EbookLocation` + VWT 表逐项（+0x00..+0x38）→ 判定 VWT+0x28 的号；打印原型与 4 个调用者归属 |
| `r414a_b.out` | 上述脚本输出 |
| `r414a_e_slot.py` | **U-25-E 取证脚本**：在 `r313_slots` 的 `0x100054218` 逐槽 dump 里查 `[x29,#-0x38]` 读/取址计数；检查 callee `0x100043d44` 对入参 `x25` 的偏移访问；对照 `0x100049a3c` 等写点 |
| `r414a_e.out` | 上述脚本输出（读 0 / 取址 0 / callee 读 0） |
| `r414a_f_ad2d4.txt` | `r408a_fn.py 0x1000ad2d4 0x1000ad3b0`：U-25-B 全段 15 条指令 + 后续邻接函数（0x1000ad310/374/388/39c） |
| `r414a_43d44_head.txt` | `r408a_fn.py 0x100043d44 0x100043f80`：goto 前段（参数、栈帧、x25=arg0、`0x100043e70` getter、`0x100043e9c` Task.cancel 等） |
| `r414a_43d44_ctx.txt` | `r408a_fn.py 0x100043f80 0x100044040`：U-25-B 现场（`0x100043fdc` getter → `0x100043fe8 bl 0x1000ad2d4` → `0x100044030` setter） |
| `r414a_f_43d44.txt` | `r408a_fn.py 0x100043d44 0x1000440e8`：goto 全段 0x3a4 B（用于核对入参 x25 无 `+0x48` 读） |
| `r414a_w_268c8.txt` | `r408a_fn.py 0x1000268c8 0x10002692c`：`EbookLocation.assignWithTake` 本体（0x41 B 布局 + tag@0x18/0x40 + bridgeObjectRelease） |
| `r414a_f_ad454.txt` | `r408a_fn.py 0x1000ad454 0x1000ad4a4`：`onDeleteBookmark` 的重抽象 thunk（x1=&self、x2=0x1000c66a4 的来源） |
| `r414a_s_54598.txt` | `r408a_scan.py 0x100054598` 摘要：21 bl / 0 cstring / FOV 槽仅 idx 15 |
| `r414a_f_54598.txt` | `r408a_fn.py 0x100054598 0x1000549a0`：onDeleteBookmark 本体 258 行全段 |
| `r414a_s_539b0.txt` | `r408a_scan.py 0x1000539b0` 摘要：34 bl / 4 条 `ldrsw`（idx 19×2、idx 23×2） |
| `r414a_f_539b0.txt` | `r408a_fn.py 0x1000539b0 0x100054218`：行构造器 538 行全段（含 `0x100053a28` md 存槽、`0x100053ab0`/`0x100053d08` Book.Ma、`0x100053bd0`/`0x100053e2c` `_pageCount`、`0x10005400c` onSelect 盒） |
| `r414a_d_539b0_a.txt` | `r408a_fn.py 0x100053a80 0x100053c40`：U-25-D 前半（Book.format 分支 + `_pageCount` 读 + `0x10019cc70` 调用的模板常量） |
| `r414a_slots_54218.txt` | `r313_slots.py 0x100054218 0x100054368`：U-25-E 的逐槽追踪（83 行，含 md-accessor 标注 `_selectedCatalogID`、`EbookSearchTarget`） |

**复用但未改动的工具/索引**：`r413c_fmd.py`（desc/FD/FieldRecord/FOV 直读）、`r389a_ty2.py`（`--fields` / `--scan` 字段表与类型流解码；用于 `EbookCatalogEntry`/`EbookLocation`/`EbookReadingState`/`EbookReaderView`/`EbookBookmark`/`CGPoint`）、`r412c_typeref.py s`（试解类型流，用于确认 SR 首字节口径）、`r408a_fn.py`、`r408a_scan.py`、`r313_slots.py`、`r369_callgraph.py callers`、`r176_fstarts.json`（边界唯一来源）、`r171_fixups.pkl`、`r313_mdacc.json`（md 访问器名）、`r368_stubmap.json`、`r358_binds.json`、`full.asm`（`rg`）。禁用工具（`r261_dump.py` / `r197_dump2.py` / `r214_fast.py` / `r251_typeref.py` / `r238_fields.py`）全程未用；未用 `sed -i`；未联网。
