# EPUB 完整实现 · 补证55（第427c轮）

> 目标：静页阅读（txt-reader 1.2.10，iOS arm64）的纯静态反汇编取证。二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`；镜像基址 `0x100000000`，故 `fileoff = vaddr - 0x100000000`。本轮窄化至 `__swift5_typeref` 的一条 substitution 建表，以及 `0x100409dec` 的动态 `x1`/线程入口问题。
>
> 证据纪律：symbolic reference 固定按 `kind(1)+rel32(4)` 解析，绝不以该 rel32 中的 `00` 截断；记录终止 NUL 仅在结构化跳过全部 symbolic reference 后识别。地址均为 vaddr。

## 一、结论速览

| 点名条目 | 结论 | 闭合度 |
|---|---|---|
| 1. `0x100a796cc..0x100a797da` 结构表 | **闭合。** 它是从 `0x100a796cc` 起、在 `0x100a797da` 才 NUL 终止的一条 270 B symbolic mangled record；中间 29 个 `00` 都是 `kind=01/02` 的 rel32 高字节，不是 NUL。 | 闭合 |
| 2. substitution 逐槽与 `A0_`/`A2_` 实体 | **数值闭合，实体未证实。** `A0_ → #27`、`A2_ → #29` 由 Swift `Demangler.cpp:1276-1283` 直接闭合；但完整 resolver-aware AST stack 未能在纯静态材料中运行，不能诚实指定 #27/#29 的实体或伪造 0..N 表。 | 部分闭合；核心实体未证实 |
| 3. `0x100409dec` dynamic `x1` / 线程入口 | **静态引用链闭合，动态数值未证实。** `0x100a796c5:07` 经 rel32 直达该函数；它复制动态 `x1+0x10` 32 B 并调用 `_swift_getOpaqueTypeConformance2(desc=0x1009dbe00,index=1)`。app 内无 direct caller，故它不是可静态上溯的线程入口。 | 部分闭合；动态 x1/线程待 lldb |

本轮可计为**闭合点名条目 1 条**（结构记录）；另有 2 条得到可复核的静态边界，但各含明确的动态/AST 未证实项。

## 二、证据链

本节将依序记录原始 bytes、record 语法、substitution 入槽事件、函数控制流与数据流。所有表格中的“字节依据”均保持地址与原文，保证可由同一二进制复算。

## 三、更正

### 更正 1：`__swift5_typeref` 的 NUL 不是“字符串截断器”，而是结构解析后的 record terminator

旧式读取若执行 `D.find(b'\0', start)`，对本条会在 `0x100a796d0` 停止，只得到首项 `02 0b 18 0a`，随后错误丢掉 269 B。现按 `Demangler.cpp:172-179`（kind `01..17` 先跨 4 B）重算，`0x100a796d0` 属第一个 rel32 payload；真正终止符是 `0x100a797da`。本报告 §2.1 的长度、引用数、token 骨架均以此修正后的边界为准。

### 更正 2：前轮“`A0_`/`A2_` 可由附近 nominal 推定实体”的缺口仍存在，不能以 substitution 数值闭合冒充实体闭合

`A0_` = slot 27 与 `A2_` = slot 29 已有 `Demangler.cpp:1276-1283` 的源码铁证；但 AST 的 substitution 入表顺序不是字节线性顺序。`Demangler.cpp:2261-2267` 显示 bound generic 在 `y…G` **完成之后**才 `addSubstitution`，故“第 N 个 `02` 就是 #N”被排除。除非运行 resolver-aware demangler / 还原同一套 Node stack，本报告不声明 #27 或 #29 的实体。

### 更正 3：`0x100409dec` 不是 app 线程入口

地址 `0x100a796c5` 的 `07` 在 mangling grammar 中是 `associated-conformance-access-function`，其 `rel32` 指向 `0x100409dec`；函数内唯一外部调用是 Swift runtime `_swift_getOpaqueTypeConformance2`。`full.asm` 没有 `bl/b 0x100409dec`，引用索引也没有 ADRP caller。正确表述为“runtime 经 symbolic reference 调用的 associated conformance accessor”；它的调用线程和动态 context 需运行时停点取得。


## 四、未证实

### U-55-1：`A0_` 的槽 #27 实体、`A2_` 的槽 #29 实体，以及全量 `0..N` substitution 表

**未证实。** 已排除的错误路径：

1. 以首次 `00` 断串；`0x100a796d0` 只是 `02 0b 18 0a 00` 的 rel32 高字节。
2. 线性数 `01`/`02` 的出现次数；bound generic 的 `addSubstitution` 发生在 `Demangler.cpp:2261-2267` 的 AST 完成点，不在 token 读入点。
3. 用 `A0_` / `A2_` 周围的 `RoundedRectangle`、`_AppearanceActionModifier` 等可读名作“最近邻”猜测；substitution 是整条 record 的 state，不是滑动窗口。
4. 将 `A0_` 误判为 generic parameter；generic parameter 在 grammar 中用 `x`、`q_`、`qd__`，而 `A0_` 明确走 `demangleMultiSubstitutions` 的大索引分支。

缺少的是可把 Mach-O kind `01/02` targets 转成真实 `Node` 的 `SymbolicReferenceResolver`，再调用 Swift Demangler 的完整 `parseAndPushNodes`。下一步首选：为 `/tmp/r425d_sw/Demangler.cpp` 编译一个最小宿主或在 Swift runtime 中 hook `swift_getTypeByMangledNameInContext2`，resolver 以 `r358_binds.json` / descriptor parser 提供节点；其次在 lldb 对带该 typeref 的 metadata accessor 断点，取得 runtime demangle tree。验收输出必须逐 slot 打印 `index、Node kind、实体、首次入表字节`，再将 #27/#29 与两个回引逐字核对。

### U-55-2：`0x100409dec` 的动态 `x1` 值、四个 copied args 和首次线程/Swift task entry

**未证实。** 已排除：app image 内 direct `bl/b` caller、ADRP 取址 caller、常量绝对/相对 pointer caller。`0x100a796c5` 的 kind `07` 已确定它由 Swift runtime 的 associated-conformance access path 调度；故静态文件不能给任意一次实际 `x1` 一个值。

下一步按 §2.3.4 lldb 脚本在 `0x100409dec` 断下，记录 `x1`、`[x1+0x10,+0x30)`、`sp` 拷贝区及 `thread backtrace all`。只有 backtrace 显示任务/线程创建链后，才能报告“线程入口”；只有 memory 比对通过，才能给 `x1` 的四 arg 字段命名。

### U-55-3：kind `02` 的 resolver node identity 与“同目标是否形成同一 substitution”

**未证实。** 例如 `0x100a79724`、`0x100a7972d` 都指向 GOT `0x100b1bea8` 的同一 `View.onChange` context，但 `Demangler.cpp:1062-1070` 的入表条件依赖 resolver 返回的 `NodePointer` 和完整 parsing context。仅以目标地址相同推断 slot 去重或不去重都不满足证据要求。需同 U-55-1 的 resolver-aware demangle 输出裁决。

## 五、脚本与产物清单

### 5.1 本轮新增脚本

| 路径 | 实际用途 |
|---|---|
| `/tmp/txtr/r427c_typeref.py` | 结构感知 `__swift5_typeref` 扫描：在 `01..17` kind 后固定跨越 rel32，输出 kind 地址、原始字段、目标与 bind/descriptor 注解，避免 NUL 误截断。 |
| `/tmp/txtr/r427c_typeref.out` | 上脚本针对 `0x100a796cc..0x100a797da` 的实际扫描输出。 |
| `/tmp/txtr/r427c_fn409dec.txt` | `r426b_rd.py` 对目标函数邻域的直读产物。 |
| `/tmp/txtr/r427c_fn.out` | `r408a_fn.py 0x100409dec 0x100409e20` 的函数全体反汇编和 runtime stub 注解。 |

### 5.2 复用材料与复现命令

复用 `r393a_mangling.rst`、`r176_fstarts.json`、`full.asm`、`r171_fixups.pkl`、`r358_binds.json`、`r368_stubmap.json`、`r408a_fn.py`、`r426b_rd.py`、`r426a_ref.py`、补证53/54、返回书架动画补证56 §二，以及本机 Swift compiler source `/tmp/r425d_sw/Demangler.cpp` / `BasicMangler.h` / `Mangler.cpp`。

```sh
cd /tmp/txtr
python3 r427c_typeref.py 0x100a796cc 0x100a797da
python3 r408a_fn.py 0x100409dec 0x100409e20
python3 r426a_ref.py find 0x100409dec 0x100a796c5
rg -n -F '100409dec' full.asm
```

共享目录报告仅由 Minis `file_write/file_edit` 创建和更新；未用 `sed -i`、`cp` 或 `mv`。

### 2.3 点名条目 3：`0x100409dec` 的动态 `x1` 与线程入口（静态链闭合；动态值未证实）

#### 2.3.1 函数体、ABI 数据流与 descriptor index

`r176_fstarts.json` 明确 `0x100409dec` 是函数起点、下一起点为 `0x100409e20`，长度 `0x34`。全体反汇编如下（`r408a_fn.py` 输出；stub 由 `r368_stubmap.json` 注解）：

```asm
0x100409dec: sub  sp, sp, #0x30
0x100409df0: stp  x29, x30, [sp, #0x20]
0x100409df4: add  x29, sp, #0x20
0x100409df8: ldp  q0, q1, [x1, #0x10]
0x100409dfc: stp  q0, q1, [sp]
0x100409e00: adrp x1, 0x1009db000
0x100409e04: add  x1, x1, #0xe00             ; x1 = 0x1009dbe00
0x100409e08: mov  x0, sp
0x100409e0c: mov  w2, #0x1
0x100409e10: bl   0x100976ed4                ; _swift_getOpaqueTypeConformance2
0x100409e14: ldp  x29, x30, [sp, #0x20]
0x100409e18: add  sp, sp, #0x30
0x100409e1c: ret
```

事实与中文解释：

1. **地址 `0x100409df8` / 指令 `ldp q0,q1,[x1,#0x10]`**：读取调用时动态传入的 `x1+0x10..+0x2f` 共 32 B；`q0/q1` 只是一次搬运四个 8-byte word，`0x100409dfc` 将其写到本帧 `[sp..sp+0x1f]`。因此静态可确认 “`x1` 指向至少有 `+0x30` 可读的 runtime context”，不能从本指令得出该指针的固定绝对地址。
2. **地址 `0x100409e00/04` / `adrp; add`**：常量构造 `0x1009dbe00`。该处原始 descriptor 前 64 B 从镜像读取为：`c4 00 02 00 e0 fb ff ff 03 00 03 00 06 00 00 00 80 80 80 … 94 d8 09 00 d4 38 0a 00`；其中 `+0x3c` 的 `d4 38 0a 00` 指到 `0x100a7f710`，与补证54的 opaque `UnderlyingTypeArguments[1]` 闭合结论相符。
3. **地址 `0x100409e08/0c/10`**：ABI 调用实参固定为 `x0=sp`（刚复制的 args buffer）、`x1=0x1009dbe00`（opaque descriptor）、`w2=1`（第二个 opaque underlying/type-conformance index）。`0x100976ed4` 的三条 stub 是 `adrp x16,0x100b1d000; ldr x16,[x16,#0xaf0]; br x16`，GOT `0x100b1daf0` bind 为 `_swift_getOpaqueTypeConformance2`，故不是 app 内部实现。

C 风格伪代码（只陈述指令可证的读写，不臆测 Swift runtime 结构体名）：

```c
// 0x100409dec; 实际 ABI 类型名待 runtime headers / lldb 验证
void associated_conformance_accessor(void *arg0, const uint8_t *dynamic_x1) {
    uint64_t copied_args[4];
    memcpy(copied_args, dynamic_x1 + 0x10, 32);          // ldp q0,q1; stp q0,q1
    return swift_getOpaqueTypeConformance2(copied_args,
                                           (void *)0x1009dbe00,
                                           1);
}
```

#### 2.3.2 `0x100a796c5:07` 的引用链：直接指向本函数，且不是 NUL 截断的副产物

地址 / 字节 / 算式：

```text
0x100a796c3: 00                         前一 typeref record 的 terminator
0x100a796c4: ff                         alignment padding
0x100a796c5: 07                         associated-conformance-access-function kind
0x100a796c6: 26 07 99 ff               int32 = -0x0066f8da
0x100a796ca: 00 00                      record terminator + align

0x100a796c6 + int32(0xff990726) = 0x100409dec
```

`r393a_mangling.rst:99-100` 的原文是：`associated-conformance-access-function ::= '\x07' .{4} // Reference points directly to associated conformance access function relative to the protocol`。故 `07` 的**实体**是此处的 associated conformance access function，rel32 字段自身为基址；目标正好落在 `r176_fstarts.json` 函数起点 `0x100409dec`。这条记录的 padding、kind、rel32、NUL 必须整体处理，不能以 rel32 内的 `00` 或临近 record 的 `00` 切开。

本轮复核了前轮的静态反向路径：

```text
0x1009dbe00 + 0x3c  (d4 38 0a 00) ─rel32→ 0x100a7f710
0x100a7f710: ff 09 32 05 99 ff 00       kind=09 metadata-access-function → 0x10040fc44
0x100a7f718: ff 09 62 0a 99 ff 00       相邻但独立 record，kind=09 → 0x10041017c
0x100410198: add x2,x2,#0x938          → __const slot 0x10098e938
0x10098e938: rel32                     → typeref record 0x100a795a4
0x100a796c5: 07 26 07 99 ff             → 0x100409dec
0x100409e10: bl _swift_getOpaqueTypeConformance2(desc=0x1009dbe00,index=1)
```

其中 `0x10041017c` 的 `0x100410184..1a4` 已由前轮读体：把 `0x10098e938` 作为 x2、`VStack<τ_0_0>:View` 的 witness/conformance 作为 x3，调用缓存 thunk `0x100029b60`。所以该链静态上把 opaque descriptor、metadata access function、typeref、associated conformance access function 连接为一闭环；它不是线程函数或 app 的显式 `bl` 调用树。

#### 2.3.3 已排除路径（结果均为 0）与静态终点

对 `0x100409dec` 做如下反向扫描，结果不含 app 代码 caller：

| 路径 | 检查原文 / 工具 | 结果 | 结论 |
|---|---|---|---|
| 直接 branch | `rg -n -F '100409dec' full.asm` | 仅函数首行 | 无 `bl/b 0x100409dec` |
| ADRP 取址 | `r426a_ref.py find 0x100409dec` | 空 | 无 `adrp+add/ldr` app 引用 |
| fstarts | `r176_fstarts.json` | 本体边界 `dec..e20` | 不是落在另一 app 函数中段的普通标签 |
| kind=07 record | 原字节 `0x100a796c5..ca` | 1 个确定 rel32 | 由 Swift runtime symbolic-reference resolver 调度 |
| runtime import | stub `0x100976ed4` | GOT bind `_swift_getOpaqueTypeConformance2` | 最终控制权越过 app image |

因此，**静态上溯的终点是“descriptor/typeref 数据登记”而非线程入口**：Swift runtime 解析 kind `07` 后，按其 associated conformance ABI 以动态 context 调这个 accessor。本镜像没有 app 侧 `bl` caller，也没有可由 `r176_fstarts.json` 导出的线程 entrypoint。把 `0x100409dec` 命名为 “线程入口” 是错误的，现已排除。

#### 2.3.4 动态 `x1`：未证实的事实边界及 lldb 停点

**未证实：某一次实际执行中 `x1` 的数值、其 `+0x10` 四 word 的内容、以及最早创建该 context 的线程/Swift task。** 已知的仅是上节三条指令级事实：runtime 调入、函数复制 `x1+0x10` 的 32 B、再将它交给 opaque conformance runtime API。没有 app 内 direct caller 就不能从静态二进制恢复一个特定的寄存器值。

建议的 lldb 最小验证序列（须在真机/可调试重签名包运行，非本轮静态结论）：

```lldb
breakpoint set --address 0x100409dec
breakpoint command add
  register read x0 x1 x2 x3 sp pc lr
  memory read --format x --size 8 --count 8 `$x1`
  memory read --format x --size 8 --count 4 `$x1+0x10`
  thread backtrace all
  continue
DONE

# 在 runtime 入口处确认调用交接（ASLR 下应改为 image load address + file-relative offset）
breakpoint set --name swift_getOpaqueTypeConformance2
```

验收条件：命中 `0x100409dec` 时，`x1+0x10..+0x2f` 的四 word 必须逐字与随后 `sp..sp+0x1f` 相同；backtrace 需显示 Swift runtime resolver 帧而非一个未发现的 app `bl` caller。若反汇编地址有 ASLR，使用 `image lookup -a` 或模块基址加 `0x409dec` 重算，禁止直接硬编码运行时虚址。


### 2.2 点名条目 2：substitution 的共享槽表，及 `A0_` / `A2_` 指向的实体（部分闭合）

#### 2.2.1 规则先于计数：本串不能把 “每个 `02`” 简化为“每个字符串名”

本轮采用两层源码规则，而非早期的“肉眼数 type name”办法。

* `/tmp/r425d_sw/Demangler.cpp:1062-1070` 原文：`Types register as substitutions even when symbolically referenced.`；条件为 `Context` / `ObjectiveCProtocol` 的 resolved node（opaque type descriptor / opaque return type 除外）调用 `addSubstitution(resolved)`。因此本 record 的 `01`/`02` **被解析成 type/context 后会入 substitution 表**；rel32 payload 不可被当文本，也不是零长度/无副作用 token。
* `/tmp/r425d_sw/Demangler.cpp:1435-1439` 在首次 identifier 后 `addSubstitution(Ident)`；`:1660-1665` 在 nominal type 建成后 `addSubstitution(NTy)`；`:2261-2267` 在 bound generic 建成后 `addSubstitution(NTy)`。这与返回书架动画补证56 §2.2.1 引的 mangler 端 `StringSubstitutions`、`Substitutions` 和共享 `NextSubstitutionIndex` 相互验证。
* `Demangler.cpp:1115-1123`：`0xff` 被跳过，`0x01..0x0c` 分派至 `demangleSymbolicReference`，所以 reference 的五个字节是一个 AST node，不是五个可独立终止/入表字符。
* `r393a_mangling.rst:1242-1247`：`'A' INDEX` 对应大下标；`r393a_mangling.rst:1291-1293`：`INDEX ::= '_' | NATURAL '_'`。**实现的最终算式以 Demangler 为准：`Demangler.cpp:1276-1283` 对数字支计算 `Idx = RepeatCount + 27`。** 所以 `A0_`=`27`，`A2_`=`29`，不再依赖 rst 对 `NATURAL` 是否允许 `0` 的文字歧义。Mangler 端 `/tmp/r425d_sw/BasicMangler.h:87-90` 同样明确 `Index(n)` 写 `n-1` 后再写 `_`。

#### 2.2.2 逐槽问题的严格结论：**不能用字节线性顺序建表；本轮仅闭合已出现的回引槽，不伪造 0..N 表**

这里必须明确更正本节上一稿的风险：symbolic reference 被读取到的先后顺序，**不等于** AST node 完成、`addSubstitution` 的先后顺序。典型反例是 bound generic：字节先给 nominal / arguments，`Demangler.cpp:2261-2267` 却在解析完整 `y…G`、得到 `BoundNode` 后才 `addSubstitution(NTy)`；而 tuple、nested generic level、context stack 又会改变 node 出栈时机。因此不能把 `0x100a796cc` 的第 1 个 `02` 机械写为 “slot #0”，也不能把第 28/30 个符号引用分别写为 #27/#29。

这是本轮从“结构正确解析”得到的一个**排除性结论**：下列直线编号法已排除，理由均有源码和字节依据：

| 已排除的作法 | 为什么错误 | 依据 |
|---|---|---|
| 遇 `00` 截断，再只数首段 token | 第一项 `02 0b 18 0a 00` 的 `00` 是 rel32 高位 | `0x100a796cc..d0`；`Demangler.cpp:172-179` |
| 每个 `02` 在读到 kind 时立刻占一槽 | `demangleSymbolicReference` 是 node；generic / nominal 的 `addSubstitution` 在 parse stack 的特定完成点发生 | `Demangler.cpp:1052-1070`、`:1660-1665`、`:2261-2267` |
| 以 byte order 给 `A0_` 前后出现的 nominal 编号 | `A0_`、`A2_` 读取时要从既有 `Substitutions[27/29]` 取 node；它们前面的嵌套 `G` 会制造复合 type substitutions | `Demangler.cpp:1253-1292`；现场 `0x100a7979a..d9` |
| 把相同 GOT target 合并 | `0x100a79724` 和 `0x100a7972d` 均为同一 `0x100b1bea8`，但各自是独立的 symbolic-reference token；是否合并由 node identity / resolver 而非目标地址文字决定 | 两组 `02` 字节；`Demangler.cpp:1062-1070` |

因此，本轮给出能经字节及源码硬复算的**表槽约束**，而不冒充完整表：

| 回引 | 地址 / 原文 | Demangler 算式 | 确定指向的槽号 | 可确定的 AST 角色 | 实体 |
|---|---|---|---:|---|---|
| `AA` | `0x100a796d8: 41 41` | 大写 `A` → index `0` | 0 | `ModifiedContent` 的重复/内层 type node | **未证实具体 node identity**；需完整 resolver-aware stack |
| `AC` | `0x100a796f1: 41 43` | `C-'A'=2` | 2 | 已建 type substitution | **未证实** |
| `AE` | `0x100a796ff: 41 45` | `E-'A'=4` | 4 | 已建 type substitution | **未证实** |
| `AU` | `0x100a79765: 41 55` | `U-'A'=20` | 20 | 内层 generic argument 的既有 substitution | **未证实** |
| **`A2_`** | **`0x100a7979b: 41 32 5f`** | `RepeatCount=2`；`2+27` | **29** | `_PreferenceActionModifier` 的 `y…G` 内 generic argument | **未证实** |
| `AL` | `0x100a797be: 41 4c` | `L-'A'=11` | 11 | 此时栈中的既有 substitution | **未证实** |
| **`A0_`** | **`0x100a797c6: 41 30 5f`** | `RepeatCount=0`；`0+27` | **27** | `_InsettableBackgroundShapeModifier` 的 `y…G` 内 generic argument | **未证实** |

注意：这里“未证实”不代表没有候选。`A2_` 周围的 `Sa y AU G Qo_` 与 `A0_` 周围的 `y A0_ <RoundedRectangle> …` 限定了它们分别参与的 bound-generic type argument，但在没有 resolver-aware demangle tree 的情况下，候选不能升级为“实体”。这比前轮的“临近类型猜测”更窄、更严格。

#### 2.2.3 `A2_` / `A0_` 的数值闭合，实体仍未证实

* **地址 `0x100a7979b..9d`，原文 `41 32 5f`（`A2_`）**：`Demangler.cpp:1276-1283` 明确 `RepeatCount=2` 后遇 `_` 取 `Idx=2+27=29`。语法位置是 `0x100a7979a:79 ('y') A2_ G`，即 `_PreferenceActionModifier` 的一个 generic argument。
* **地址 `0x100a797c6..c8`，原文 `41 30 5f`（`A0_`）**：同一实现取 `Idx=0+27=27`。语法位置是 `0x100a797c5:79 ('y') A0_`，即 `_InsettableBackgroundShapeModifier` 的一个 generic argument。

**未证实：本 record 内 #27 / #29 的最终实体，及完整 0..N slot table。** 原因不是缺少 `A0_`/`A2_` 的编码规则，而是构成表的 AST push/pop 顺序需完整执行 `Demangler::parseAndPushNodes`，其中 `symbolicReferenceResolver` 必须能把 30 个 kind=01/02 的 Mach-O target 实际还原为 `Node`；普通文本 demangler 对未解析 symbolic reference 按 `Demangler.cpp:1058-1060` 必然拒绝继续。上一轮只凭邻近 token 写实体的路径，以及本节上一稿的线性编号路径，均已排除。


### 2.1 点名条目 1：`0x100a796cc..0x100a797da` 的结构化 record（闭合）

#### 2.1.1 先纠正 record 边界：这一整段不是“每遇 `00` 就结束”的 C 字符串

**结论：`0x100a796cc` 是一条单独的、长度 `0x10e`（270 B）的 symbolic mangled type record；终止 NUL 是 `0x100a797da`，随后 `0x100a797db=00` 是为了 4-byte 边界的填充。** 中间所有看似 NUL 的字节都处于 `kind=0x02` 的 4-byte rel32 payload，不能作为终止符。

地址 / 原始字节 / 解释如下。

```text
vaddr                 16-byte dump                                      ASCII（仅可打印字节）
0x100a796c0  74 47 47 00 ff 07 26 07 99 ff 00 00 02 0b 18 0a 00  tGG...&.........
0x100a796d0  79 02 95 25 0a 00 79 41 41 79 41 41 79 02 79 2a 0a  y..%..yAAyAAy.y*.
0x100a796e0  00 79 02 d3 2c 0a 00 79 02 c5 29 0a 00 79 41 43  y..,..y..) ..yAC
0x100a796f0  79 02 74 23 0a 00 5f 02 26 2a 0a 00 41 45 74 47  y.t#.._.&*..AEtG
0x100a79700  47 5f 02 b3 1c 0a 00 79 41 41 79 41 41 79 41 45  G_.....yAAyAAyAE
0x100a79710  02 15 19 0a 00 47 02 37 17 0a 00 47 02 91 18 0a  .....G.7...G....
0x100a79720  00 79 02 83 27 0a 00 79 41 41 79 02 7a 27 0a 00  .y..'..yAAy.z'..
0x100a79730  79 41 41 79 41 41 79 02 a6 12 0a 00 79 41 41 79  yAAyAAy.....yAAy
0x100a79740  02 4d 12 0a 00 79 02 df 2a 0a 00 79 53 61 79 78  .M...y..*..ySayx
0x100a79750  47 32 49 44 02 e1 39 0a 00 51 7a 02 6a 29 0a 00  G2ID..9..Qz.j)..
0x100a79760  79 71 5f 41 55 47 47 47 02 1d 1c 0a 00 79 02 f7  yq_AUGGG.....y..
0x100a79770  15 0a 00 79 41 41 79 02 f6 27 0a 00 02 a9 1f 0a  ...yAAy..'......
0x100a79780  00 79 01 9f 25 f6 ff 47 47 47 47 47 47 02 48 14  .y..%..GGGGGG.H.
0x100a79790  0a 00 47 02 5a 1f 0a 00 79 41 32 5f 47 47 5f 53  ..G.Z...yA2_GG_S
0x100a797a0  61 79 41 55 47 51 6f 5f 02 15 1f 0a 00 47 5f 41  ayAUGQo_.....G_A
0x100a797b0  55 53 67 51 6f 5f 47 47 74 47 47 41 4c 47 02 6f  USgQo_GGtGGALG.o
0x100a797c0  20 0a 00 79 41 30 5f 02 ce 17 0a 00 47 47 5f 51   ..yA0_.....GG_Q
0x100a797d0  6f 5f 02 2b 20 0a 00 47 00 00 ff 07 42 06 99 ff  o_.+ ..G....B...
```

* **地址 `0x100a796cc`，字节 `02 0b 18 0a 00`**：`0x02` 是 grammar `symbolic-reference ::= [\x01-\x17] .{4}` 的 indirect context reference；rel32 字段从 **`0x100a796cd`** 起，LE 值 `0x000a180b`，目标 `0x100a796cd+0x000a180b = 0x100b1aed8`。`r358_binds.json` 解析该 GOT 槽为 `_$s7SwiftUI15ModifiedContentVMn`。特别是末字节 `0x00` 是 rel32 的最高字节，**不是记录终止**。
* **地址 `0x100a796d1`，字节 `79`**：`y`，`r393a_mangling.rst:727` 的 bound-generic argument list start。它属于上一项 `ModifiedContent` 的泛型实参编码。
* 每个 `02 xx xx xx 00` 都同理占 5 B；结构解析器必须从 kind 位置一次跳 5 B，才会落到下一个 token。扫描结果中的 NUL 地址（如 `0x100a796d6`、`0x100a796e2`）均恰为这种 rel32 的第 4 字节，已逐项排除为记录边界。
* **地址 `0x100a797da`，字节 `00`**：仅在上一个 token `0x100a797d9='G'` 被语法消费后，才是本 record 的真正 terminator。**`0x100a797db=00`** 是 4-byte 对齐 padding；下条 record 从 `0x100a797dc=ff` 开始（其 `ff 07 42 06 99 ff 00` 另属后续 `associated-conformance-access-function` 记录）。

这一判据直接对应本机 Swift Demangler 源码 `/tmp/r425d_sw/Demangler.cpp:172-179`：`while (*end != '\0')` 时，若当前字节在 `\x01..\x17`，先 `end += sizeof(uint32_t)`，循环再 `++end`；即每个相对 symbolic reference 消耗 1+4 B 后才检查下一 token。`Demangler.cpp:1115-1122` 又明确 `0xff` 是 alignment padding、跳过。因此，按原始 `find(b'\0')` 截断的旧办法在本串首项即失败。

#### 2.1.2 全部 symbolic reference 的字段表（地址、rel32 目标、实体）

下表是 `r427c_typeref.py 0x100a796cc 0x100a797da` 的结构化扫描结果；rel32 的基址一律是**4-byte 字段自身**（即 kind 后一字节），与 Swift Demangler `at = Text.data()+Pos` 后 `value` 的解释一致。`0x02` 的目标是 GOT/bind slot；`0x01` 是直接 context descriptor。

| kind 地址 | 5 B 原文 | rel32 字段 / 目标 | bind 或 descriptor 实体 | 中文解释 |
|---|---|---|---|---|
| `0x100a796cc` | `02 0b 18 0a 00` | `0x100a796cd + 0x000a180b = 0x100b1aed8` | `SwiftUI.ModifiedContentVMn` | outer nominal |
| `0x100a796d2` | `02 95 25 0a 00` | →`0x100b1bc68` | `ViewPAAE20accessibilityElement…FQOMQ` | accessibilityElement 扩展上下文 |
| `0x100a796de` | `02 79 2a 0a 00` | →`0x100b1c158` | `SwiftUI.VStackVMn` | nominal |
| `0x100a796e4` | `02 d3 2c 0a 00` | →`0x100b1c3b8` | `SwiftUI.TupleViewVMn` | nominal |
| `0x100a796ea` | `02 c5 29 0a 00` | →`0x100b1c0b0` | `SwiftUI.HStackVMn` | nominal |
| `0x100a796f3` | `02 74 23 0a 00` | →`0x100b1ba68` | `SwiftUI.TextVMn` | nominal |
| `0x100a796f9` | `02 26 2a 0a 00` | →`0x100b1c120` | `SwiftUI.SpacerVMn` | nominal |
| `0x100a79704` | `02 b3 1c 0a 00` | →`0x100b1b3b8` | `SwiftUI._ConditionalContentVMn` | nominal |
| `0x100a79712` | `02 15 19 0a 00` | →`0x100b1b028` | `SwiftUI._FlexFrameLayoutVMn` | nominal |
| `0x100a79718` | `02 37 17 0a 00` | →`0x100b1ae50` | `SwiftUI._PaddingLayoutVMn` | nominal |
| `0x100a7971e` | `02 91 18 0a 00` | →`0x100b1afb0` | `SwiftUI.ScrollViewReaderVMn` | nominal |
| `0x100a79724` | `02 83 27 0a 00` | →`0x100b1bea8` | `View.onChange(of:initial:_:)` context | extension context |
| `0x100a7972d` | `02 7a 27 0a 00` | →`0x100b1bea8` | 同上 | 同一 context 第二次直接符号引用 |
| `0x100a79739` | `02 a6 12 0a 00` | →`0x100b1a9e0` | `SwiftUI.ScrollViewVMn` | nominal |
| `0x100a79742` | `02 4d 12 0a 00` | →`0x100b1a990` | `SwiftUI.LazyVStackVMn` | nominal |
| `0x100a79748` | `02 df 2a 0a 00` | →`0x100b1c228` | `SwiftUI.ForEachVMn` | nominal |
| `0x100a79756` | `02 e1 39 0a 00` | →`0x100b1d138` | `Swift.IdentifiableMp` | protocol |
| `0x100a7975d` | `02 6a 29 0a 00` | →`0x100b1c0c8` | `SwiftUI.IDViewVMn` | nominal |
| `0x100a7976a` | `02 1d 1c 0a 00` | →`0x100b1b388` | `SwiftUI._BackgroundModifierVMn` | nominal |
| `0x100a79770` | `02 f7 15 0a 00` | →`0x100b1ad68` | `SwiftUI.GeometryReaderVMn` | nominal |
| `0x100a79779` | `02 f6 27 0a 00` | →`0x100b1bf70` | `SwiftUI.ColorVMn` | nominal |
| `0x100a7977e` | `02 a9 1f 0a 00` | →`0x100b1b728` | `SwiftUI._PreferenceWritingModifierVMn` | nominal |
| `0x100a79784` | `01 9f 25 f6 ff` | `0x100a79785 - 0x0009da61 = 0x1009dbd24` | `ReaderCatalogContentHeightKey` | local direct context descriptor |
| `0x100a7978f` | `02 48 14 0a 00` | →`0x100b1abd8` | `SwiftUI._FrameLayoutVMn` | nominal |
| `0x100a79795` | `02 5a 1f 0a 00` | →`0x100b1b6f0` | `SwiftUI._PreferenceActionModifierVMn` | nominal |
| `0x100a797aa` | `02 15 1f 0a 00` | →`0x100b1b6c0` | `SwiftUI._AppearanceActionModifierVMn` | nominal |
| `0x100a797c0` | `02 6f 20 0a 00` | →`0x100b1b830` | `SwiftUI._InsettableBackgroundShapeModifierVMn` | nominal |
| `0x100a797c9` | `02 ce 17 0a 00` | →`0x100b1af98` | `SwiftUI.RoundedRectangleVMn` | nominal |
| `0x100a797d4` | `02 2b 20 0a 00` | →`0x100b1b800` | `SwiftUI.AccessibilityAttachmentModifierVMn` | nominal |

**padding 结论。** 本 record 内无独立 `0xff` padding；`0xff` 仅出现在两个负 rel32 的 payload（`0x100a79787` / 其相邻字节），不能标成 padding。紧邻 record 前的 `0x100a796c4=ff`、紧邻 record 后的 `0x100a797dc=ff` 才是 `Demangler.cpp:1115-1119` 所说的 alignment padding，且分别属于前/后 record，不属于本 record。

#### 2.1.3 token 骨架与语义边界

去掉上表 30 个 5-byte symbolic reference，剩余字符 token 串是（符号引用用 `<Rnn>` 代替）：

```text
<R0> y <R1> y AA y AA y <R2> y <R3> y <R4> y AC y <R5> _ <R6> AE t G G _
<R7> y AA y AA y AE <R8> G <R9> G <R10> y <R11> y AA y <R12> y AA y AA y <R13> y AA y <R14> y Sa y x G 2ID <R15> Qz <R16> y q_ AU G G G
<R17> y <R18> y AA y <R19><R20> y <R21> G G G G G G <R22> G <R23> y A2_ G G _ Sa y AU G Qo_ <R24> G _ AU Sg Qo_ G G t G G AL G <R25> y A0_ <R26> G G _ Qo_ <R27> G \0
```

其中 `y…G` 的边界采用 `r393a_mangling.rst:727` 的 `bound-generic-type ::= type 'y' (type* '_')* type* … 'G'`；`Sa` 是标准 `Swift.Array`，`Sg` 是 `Swift.Optional`，按返回书架动画补证56 §2.2.1 所引 `tryAppendStandardSubstitution`，它们不调用 `addSubstitution`。本表为下一节“入槽事件”的语法底稿；它也解释为什么单靠可见 `A` 回引无法反推表——本串先后有 direct/indirect symbolic references、identifier、nominal type、bound generic type 的隐式入槽。

