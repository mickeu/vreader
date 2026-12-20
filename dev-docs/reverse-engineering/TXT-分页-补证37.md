# 静页阅读反汇编取证 · TXT 分页 补证37

（第 399 轮 A 支，脚本前缀 `r399a_`，全部在 `/tmp/txtr/`。承接 `TXT-分页-补证36.md` §四 未证实-3 与 未证实-5 两条主攻；未证实-1（SwiftUI onChange/onAppear 官方 ABI 命名）与 未证实-4（SwiftUI 侧预填缓冲）**本镜像不可证，不深挖**。二进制 `/tmp/txtr/Payload/txt-reader.app/txt-reader`，全量反汇编 `/tmp/txtr/full.asm`，函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。本轮未联网、未装包、未做 EPUB/PDF/卷曲/设置/进度/签名/安装/设备操作。）

## 一、结论汇总表

| 点名项（补证36 §四） | 本轮结论 | 闭合度 |
|---|---|---|
| **1-a `0x1002c7504` 是什么** | **`BookSearchDraftField` 的 ValueWitnessTable `+0x10` = `initializeWithCopy`**（VWT `0x100b2b6f8`，槽位 `0x100b2b708` rebase→`0x1002c7504`；同表 `+0x08`=`destroy`=`0x1002c74ac`、`+0x18`=`assignWithCopy`=`0x1002c75b0`）。函数体 = 逐字段「按位拷 + 对含引用字段 `swift_retain`/`swift_bridgeObjectRetain`」，无旧值 release ⇒ **是「struct 整体复制」的 VWT 真身**，不是 `@Binding` 投影取值。 | **闭合** |
| **1-b `0x1002c7a18` 是什么** | **IRGen「outlined copy」助手**（Swift 6.2.1 `lib/IRGen/Outlining.cpp` 的 `getOrCreateOutlinedCopyAddrHelperFunction`，`mangleOutlinedInitializeWithCopyFunction(BookSearchDraftField)`）。签名 **`(x0=src, x1=dest) -> x0=dest`**，md 硬编码 `0x100b2b760`（= `BookSearchDraftField` 静态 metadata），体内只 `bl 0x1002c7504`。⇒ 任务书里「x0=self、x1=&[x29,#-0xe0]、x2=md」的读法**正确**：x0=self 是 src、x1=缓冲是 dest、x2 被函数体覆盖（冗余）。 | **闭合** |
| **1-c `0x10002992c` / `0x100029998` 是什么** | 三族同构的 IRGen outlined 值操作（同一 ABI：`(src, dest, [多态 metadata 参数…]) -> dest`）：<br>• **`0x10002992c` = outlined `initializeWithCopy`（`String`）**：md 来自 GOT bind **`_$sSSN`**（`0x100b1c938`），槽 `VWT+0x10`；<br>• **`0x100029c5c` = outlined `initializeWithCopy`（泛型：md 由 `0x1000260c8(ctx, mangled)` 现查）**，槽 `VWT+0x10`；<br>• **`0x100029998` = outlined `initializeWithTake`（泛型）**，槽 `VWT+0x20`。<br>**本 body 内 `0x100029998` 调用次数 = 0**（补证36 那句「紧接 bl 0x10002992c / bl 0x100029998」需更正，见 §三-2）。 | **闭合** |
| **1-d 4 个调用点（`1002acfd4 / 1002ad040 / 1002ad214 / 1002ad28c`）的语义** | 4 处都是 `outlined copy(self → [x29,#-0xe0])`，**返回的 x0(=dest) 在 4 处全部立即被下一条指令覆写 ⇒ 结果值是死值**；每处都**紧邻一次 `swift_allocObject(…, 0x78, 7)` 闭包上下文分配**（2 个 arm × get/set 两个闭包 = 4 个 ctx）。⇒ 这 4 次是 SIL `copy_value self` 的所有权副产物（为闭包捕获 self 而复制），闭包上下文体实际从 **x26(self)** 直接填字段（`ldp q0,q1,[x26,#0x20]` 等）。 | **闭合（结构面）/ 强推断（SIL 动机面）** |
| **1-e 复核 §未证实-2 的 x4 取值来源** | **成立**：`x4 ← [x29,#-0xf8] ← 0x1002ade98 stp x8,x0,[x29,#-0x100]`，其前一条 `0x1002ade90 bl 0x1000260c8(0x100b78748, 0x100987b98)` = `swift_getTypeByMangledNameInContext2(ctx, mangled)`，`0x100987b98` 记录 self 字段 `len=760`（`02 a9 11 0e 00 …` 开头的巨型 `ModifiedContent<…>` 链）；同处 `[x29,#-0x100]` 存其 VWT 并立刻用 `VWT+0x40`(size) 做栈分配。⇒ **x4 确实是「一个 metadata 指针」**（取值来源支撑）；但「它是 `onChange` 的『返回类型元数据』形参」这一**语义命名**仍属 SwiftUI 侧，不证。 | **取值来源闭合 / 语义命名未证实** |
| **2-a `flags 0x10051` 的 bit16** | **`typeflags = 0x0001` ⇒ `TypeContextDescriptorFlags.MetadataInitialization = 1 = SingletonMetadataInitialization`**（该字段占 bit16..17、宽 2；bit16 是它的低位）。含义：该 struct 的 metadata 不是静态发出的，而是「**单例 + 完成函数**」惰性初始化：访问器走 `swift_getSingletonMetadata`，首次访问时由 `CompletionFunction` 填 FOV。对照 `BookSearchDraftField` flags `0x51`（typeflags=0，NoMetadataInitialization，静态 metadata `0x100b2b760`）。 | **闭合** |
| **2-b `BookTextSearchView` 的 FOV 机制** | **闭合到「机制」层**：`desc+0x24` 相对指针 → **CompletionFunction `0x1002acb30`**（`flags&0xffff==1` 的那条 3 个 rel32 尾巴：`+0x1c` Cache→`0x100b77e78`、`+0x20` Incomplete→`0x100b77ea0`、`+0x24` Completion→`0x1002acb30`）；该函数构造 **25 个 `TypeLayout*`** 于 `sp+0x8..sp+0xc8`，并 `0x1002accf0 bl 0x100976fb8 swift_initStructMetadata(md, flags=0x100, numFields=0x19=25, fieldTypes=sp+8, fieldOffsets=md+0x10)`。**25 = desc.NumFields = 1 致**。 | **闭合** |
| **2-c 25 字段表（独立复核）** | **闭合**：本轮从 **FieldDescriptor `0x100aa7314`** 直接读 25 条 FieldRecord（名字 C 串 + mangled 类型流逐字节解码）+ 从 CompletionFunction 的 25 条 `TypeLayout*` 读 size/stride/flags。**20/25 字段的 size/align 已得**（19 条静态 TypeLayout 记录 + `UUID` 16B 外部 ABI 值）；**5 个待定**（`Book` / `Environment<DismissAction>` / `State<Book?>` / `State<UUID?>` / `State<PendingTXTEdit?>`，它们的 `TypeLayout*` 来自外部 dylib 元数据或本地 `Ma` 访问器回值）。 | **字段名/类型闭合；FOV 数值 20/25 闭合，5 个待定** |
| **2-d body 读点 index→字段名 交叉核对** | **闭合（5 个读点）**：`BookTextSearchView.body`（fn `0x1002ada84..0x1002ae908`）里 `md` 寄存器 = **x22**（`0x1002adaf0 bl 0x1002acb1c` 的返回）或其栈副本 `[x29,#-0xc0]`（`0x1002adf4c stp x22,x21,[x29,#-0xc0]` 存 md/self）。此类 `ldrsw [md,#off]` 共 **5 处**，折算 `index=(off-0x10)/4`：`0x18→2 settings`、`0x24→5 initialQueryID`、`0x64→21 _pendingEdit`、`0x68→22 _editPreviewTask`、`0x6c→23 _isApplyingEdit`。四处有**独立语义旁证**（见 §2-2(g)）。 | **闭合** |
| 剩余未证实 | 5 个 size 待定 → FOV 数值表留 5 个符号位；`x4` 语义命名；SwiftUI 侧两条（未证实-1 / -4） | — |

## 二、逐条证据

### 2-1 点名项 1（补证36 §四-3）：`0x1002c7504` 与 `0x1002c7a18` 的语义

#### (a) 函数边界（唯一来源 `r176_fstarts.json`）

| 请求 | 是否精确落在 fn 起点 | 下一起点 | 函数长度 |
|---|---|---|---|
| `0x1002c74ac` | ✔ | `0x1002c7504` | `0x58`（22 insn） |
| **`0x1002c7504`** | ✔ | `0x1002c75b0` | **`0xac`（43 insn）** |
| `0x1002c75b0` | ✔ | `0x1002c7718` | `0x168` |
| `0x1002c7a18` | ✔ | `0x1002c7a4c` | **`0x34`（13 insn）** |
| `0x1002c7a4c` | ✔ | `0x1002c7a50` | `0x4`（`b 0x1002c7ab4`） |
| `0x1002c7a50` | ✔ | `0x1002c7a54` | `0x4`（`b 0x1002c7a60`，get 闭包 thunk） |
| `0x1002c7a54` | ✔ | `0x1002c7a60` | `0xc`（set 闭包入口，尾调 `0x1002acd18`） |
| `0x10002aad8` | ✔ | `0x10002ab08` | `0x30`（singleton metadata accessor 通用体） |

```sh
python3 -c "import json,bisect; d=sorted(set(json.load(open('/tmp/txtr/r176_fstarts.json')))); ..."
# 0x1002c7504 exact next 0x1002c75b0 size 0xac
# 0x1002c7a18 exact next 0x1002c7a4c size 0x34
```

#### (b) 决定性证据：`0x1002c7504` 就写在 `BookSearchDraftField` 的 VWT 槽 `+0x10`

`r399a_vwt.py 100b2b6f8`（脚本本轮新增，把 `r171_fixups.pkl` 的 chained-fixup 逐槽 rebase 解出来）：

```
== VWT @0x100b2b6f8
  +0x00 initializeBufferWithCopyOfBuffer @0x100b2b6f8  rebase -> 0x10002b868
  +0x08 destroy                        @0x100b2b700  rebase -> 0x1002c74ac
  +0x10 initializeWithCopy             @0x100b2b708  rebase -> 0x1002c7504
  +0x18 assignWithCopy                 @0x100b2b710  rebase -> 0x1002c75b0
  +0x20 initializeWithTake             @0x100b2b718  rebase -> 0x10012691c
  +0x28 assignWithTake                 @0x100b2b720  rebase -> 0x1002c7718
  +0x30 getEnumTagSinglePayload        @0x100b2b728  rebase -> 0x1002c77f4
  +0x38 storeEnumTagSinglePayload      @0x100b2b730  rebase -> 0x1002c783c
  +0x40 size                           @0x100b2b738  88
  +0x48 stride                         @0x100b2b740  88
  +0x50 flags                          @0x100b2b748  0x02030007  (align=8)
  +0x54 extraInhabitants               @0x100b2b74c  2147483647
```

槽位语义取自 `ValueWitness.def`（任务书「ValueWitness 枚举（ValueWitness.h:66-72）」已录：0 InitializeBufferWithCopyOfBuffer、1 Destroy、2 InitializeWithCopy、3 AssignWithCopy、4 InitializeWithTake、5 AssignWithTake、6/7 enum tag 两见证、8 Size、9 Stride、10 Flags、11 ExtraInhabitantCount）。

⇒ **`0x1002c7504` = `BookSearchDraftField.initializeWithCopy`（VWT 第 2 槽）**；其邻居 `0x1002c74ac` = `destroy`、`0x1002c75b0` = `assignWithCopy`，三枚正好「一簇」，这也解释了它们为何地址相邻（IRGen 按槽序发出）。

#### (c) `0x1002c7504` 逐指令（`r396b_seq.py 1002c7504 1002c75b0`）

| 地址 | 指令原文 | 中文解释 |
|---|---|---|
| `1002c7504..514` | `stp x24,x23,[sp,#-0x40]!` / `stp x22,x21,[sp,#0x10]` / `stp x20,x19,[sp,#0x20]` / `stp x29,x30,[sp,#0x30]` / `add x29,sp,#0x30` | 标准尾调用帧（4 对 callee-saved） |
| `1002c7518` | `mov x20, x1` | **x20 = src**（第 2 实参） |
| `1002c751c` | `mov x19, x0` | **x19 = dest**（第 1 实参） |
| `1002c7520..524` | `ldp x8,x0,[x1]` / `stp x8,x0,[x19]` | 拷 `src+0x00..0x10`（16 B）→ `dest+0`：**`title: String`@0x00** |
| `1002c7528..52c` | `ldp x22,x23,[x1,#0x10]` / `stp x22,x23,[x19,#0x10]` | 拷 `src+0x10..0x20` → `dest+0x10`：**`_value: Binding<String>` 前 16 B** |
| `1002c7530..534` | `ldp x8,x24,[x1,#0x20]` / `stp x8,x24,[x19,#0x20]` | 拷 `src+0x20..0x30` → `dest+0x20`：`_value` 的后 16 B |
| `1002c7538` | `ldr x21,[x1,#0x38]` | 取 `src+0x38`（`focus` 载荷第 2 字）→ 后面判空用 |
| `1002c753c` | `bl 0x100976d18`（STUB **`_swift_bridgeObjectRetain`**） | 对 `ldp x8,x0,[x1]` 留下的 **x0 = String 的 bridge object 字**做 retain |
| `1002c7540..554` | `mov x0,x22` / `bl 0x100977048`(STUB **`_swift_retain`**) / `mov x0,x23` / `bl 0x100977048` / `mov x0,x24` / `bl 0x100976d18` | 依次 retain：`_value+0x10` 的类引用、`_value+0x18` 的类引用、`_value+0x28` 的 bridge object（= `Binding` 的 location / transaction 两引用 + 第 2 字） |
| `1002c7558` | `cbz x21, 0x1002c757c` | **`focus` tag 判定**：`src+0x38 == 0` ⇒ Optional 为 nil（走快拷路径） |
| `1002c755c..568`（非 nil 径） | `ldr x0,[x20,#0x30]` / `stp x0,x21,[x19,#0x30]` / `ldrb w8,[x20,#0x40]` / `strb w8,[x19,#0x40]` | 拷 `focus` 16 B 载荷 + **tag 字节 `src+0x40`**（17 B 字段，与补证36 §2-1(d) 的 17 B 结论一致） |
| `1002c756c..574` | `bl 0x100977048` / `mov x0,x21` / `bl 0x100977048` | `focus` 的两个类引用 retain（`FocusState<Bool>.Binding` 的两字） |
| `1002c757c..588`（nil 径） | `ldur q0,[x20,#0x30]` / `stur q0,[x19,#0x30]` / `ldurb w8,[x20,#0x40]` / `sturb w8,[x19,#0x40]` | nil 时按位拷 16 B + tag（无 retain 需要） |
| `1002c758c..590` | `ldp x8,x0,[x20,#0x48]` / `stp x8,x0,[x19,#0x48]` | 拷 `onEdit` 的 `{fn@0x48, ctx@0x50}` |
| `1002c7594` | `bl 0x100977048` | retain 闭包上下文 x0 |
| `1002c7598..5ac` | `mov x0,x19` / `ldp x29,x30,[sp,#0x30]` / … / `ret` | **返回 `dest`（x0）** ← VWT 标准 ABI 里 `initializeWithCopy` 的返回值是 `OpaqueValue*`=dest |

**判据小结**：① 只读 src 写 dest、**不对 dest 旧值做 release** ⇒ 不是 assignWithCopy（后者在 `0x1002c75b0`，明显有 `ldr x21,[x19,#0x8]` + `bl _swift_bridgeObjectRelease` 的旧值释放段）；② 对含引用字段逐字段 retain ⇒ POD 型拷贝不含这种序列；③ VWT 槽位硬证据（b）。**三项互证 ⇒ `initializeWithCopy`，闭合。**

#### (d) `0x1002c7a18` 逐指令（全部 13 条）

```
1002c7a18: stp x20,x19,[sp,#-0x20]!
1002c7a1c: stp x29,x30,[sp,#0x10]
1002c7a20: add x29,sp,#0x10
1002c7a24: mov x19, x1                 ; x19 = arg1 = dest
1002c7a28: mov x1, x0                  ; x1  = arg0 = src
1002c7a2c: adrp x2, 0x100b2b000
1002c7a30: add x2, x2, #0x760          ; x2 = 0x100b2b760 = BookSearchDraftField 静态 metadata
1002c7a34: mov x0, x19                 ; x0 = dest
1002c7a38: bl 0x1002c7504              ; VWT initializeWithCopy(dest=x0, src=x1, md=x2)
1002c7a3c: mov x0, x19                 ; 返回 dest
1002c7a40: ldp x29,x30,[sp,#0x10]
1002c7a44: ldp x20,x19,[sp],#0x20
1002c7a48: ret
```

⇒ **`0x1002c7a18(src, dest) -> dest`**，md 硬编码。**因此调用点的「x2 = 0x100b2b760」是冗余参数**（任务书给的统一形态 `x2=0x100b2b760(md)` 只是与调用约定吻合，函数体并不读 x2）。

#### (e) 源码级判据：这就是 Swift 6.2.1 IRGen 的 **outlined value operation**

本地源码副本 `/tmp/irgen_dl/Outlining.h` + `/tmp/irgen_dl/Outlining.cpp`：

```cpp
// Outlining.cpp:338-368
void OutliningMetadataCollector::emitCallToOutlinedCopy(Address dest, Address src,
        SILType T, const TypeInfo &ti, IsInitialization_t isInit, IsTake_t isTake) const {
  llvm::SmallVector<llvm::Value *, 4> args;
  args.push_back(... src ...);      // ← 第一个实参是 src
  args.push_back(... dest ...);     // ← 第二个实参是 dest
  addPolymorphicArguments(args);
  ...
  outlinedFn = IGF.IGM.getOrCreateOutlinedInitializeWithCopyFunction(T, ti, *this);
  ... CreateCall(outlinedFn, args);
}

// Outlining.cpp:488-520（getOrCreateOutlinedCopyAddrHelperFunction）
  paramTys.push_back(ptrTy);   // #1 = src
  paramTys.push_back(ptrTy);   // #2 = dest
  collector.addPolymorphicParameterTypes(paramTys);
  return getOrCreateHelperFunction(funcName, /*ReturnType=*/ptrTy, paramTys, [&](IRGenFunction &IGF) {
        auto params = IGF.collectParameters();
        Address src  = ti.getAddressForPointer(params.claimNext());   // 取 #1
        Address dest = ti.getAddressForPointer(params.claimNext());   // 取 #2
        collector.bindPolymorphicParameters(IGF, params);
        generator(IGF, dest, src, T, ti);          // → emitInitializeWithCopyCall(dest,src)
        IGF.Builder.CreateRet(dest.getAddress());  // 返回 dest
  });
```

`Outlining.cpp:421` 的 `getOrCreateOutlinedInitializeWithCopyFunction` 用 `IRGenMangler::mangleOutlinedInitializeWithCopyFunction` 生成名字（**private/linkonce 局部符号**，所以 `llvm-nm -C` 里无名字，只能看到 `__text+0x2c3a18`）。

**与汇编逐项对齐**：参数顺序（src=x0, dest=x1）、把 `dest` 拷回 `x0` 作返回值、把 md 常量喂给 VWT 槽 +0x10 —— 完全同构。⇒ **身份闭合**。

> 注：`emitCallToOutlinedCopy` 的形参表写成 `(dest, src, …)`，但**实参 push 序是 src 先**，所以寄存器位置是 x0=src、x1=dest —— 这是本 ABI 的坑；本轮以此解释了任务书里「x0=self、x1=&[x29,#-0xe0]」为何是「**src=self、dest=缓冲**」。

#### (f) `0x10002992c` / `0x100029998` / `0x100029c5c` 的语义（同一 Outlining 家族）

```
10002992c: stp x20,x19,[sp,#-0x20]! ; mov x19,x1 ; mov x1,x0
100029940: adrp x2,0x100b1c000 ; ldr x2,[x2,#0x938]     ; ← GOT bind _$sSSN（Swift.String.Mn）
100029948: ldur x8,[x2,#-0x8]   ; VWT
10002994c: ldr x8,[x8,#0x10]    ; slot +0x10 = initializeWithCopy
100029950: mov x0,x19 ; blr x8  ; initWC(dest=arg1, src=arg0, md=String)
100029958: mov x0,x19 ; ret     ; 返回 dest

100029998: ... x0=x2, x1=x3 ; bl 0x1000260c8      ; md = swift_getTypeByMangledNameInContext2(ctx, mangled)
1000299bc: ldur x8,[x0,#-0x8] ; ldr x8,[x8,#0x20] ; slot +0x20 = initializeWithTake
1000299c4: mov x0,x19 ; mov x1,x20 ; blr x8 ; mov x0,x19 ; ret

100029c5c: 同上但 ldr x8,[x8,#0x10]                ; slot +0x10 = initializeWithCopy（泛型）
```

`r171_fixups.pkl`：`0x100b1c938` → `('bind', 1963, '_$sSSN')`；`0x100b1dfd8` → `_$sScMMa`；`0x100b1dfe0` → `_$sScMScAsMc`。

⇒ **`0x10002992c` = 「拷贝一个 `String`」的 outlined initializeWithCopy**（md 走静态 GOT bind `_$sSSN`，不必现查）；**`0x100029c5c` = 泛型式 outlined initializeWithCopy**；**`0x100029998` = 泛型式 outlined initializeWithTake**。全镜像调用量：`0x10002992c` 46 / `0x100029c5c` 1850 / `0x100029998` 558 / `0x1000299e0` 140（outlined `String.destroy`）/ `0x1000298f8` 10 ⇒ 都是「编译器共用小助手」，不是业务函数。

**「是不是 @Binding 投影取值」——不是**：`@Binding` 投影取值在 SwiftUI 侧走 `Binding.projectedValue` / `Binding.init(get:set:)` 那类 stub（`0x100974204`、`0x1009741d4`），而这两枚是新造 VWT 值操作，与 `_value` 字段的 32 B 布局**无关**（它们拷贝的是**整个 88 B struct**，见 (c) 的 `dest+0x00..0x48` 全覆盖）。

#### (g) 4 个调用点：实参、返回值死活、与闭包上下文的 1:1 关系

| 站点 | 指令原文（前后） | 语义 |
|---|---|---|
| `1002acfcc..fd4` | `sub x1,x29,#0xe0` / `mov x0,x26` / `bl 0x1002c7a18` | **dest=`[x29,#-0xe0]`，src=x26(self)**；下一条 `bl 0x100975050`(`MainActor.shared`) ⇒ **返回的 x0 未被使用** |
| `1002ad038..040` | `sub x1,x29,#0xe0` / `mov x0,x26` / `bl 0x1002c7a18` | 同上；下一条 `bl 0x100975050` ⇒ x0 死 |
| `1002ad20c..214` | `sub x1,x29,#0xe0` / `mov x0,x26` / `bl 0x1002c7a18` | 同上；下一条 `sub x0,x29,#0x80` ⇒ x0 死 |
| `1002ad284..28c` | `sub x1,x29,#0xe0` / `mov x0,x26` / `bl 0x1002c7a18` | 同上；下一条 `bl 0x100975050` ⇒ x0 死 |

**「x26 恒为 self」核验**：`1002ace84 mov x26,x20`（入口 `x20 = swiftself`）→ 全函数 27 处 x26 引用中只有 `1002ad0b4 ldp x24,x26,[x29,#-0xd0]` 与 `1002ad300 ldp x24,x26,[x29,#-0xd0]` 是「恢复」（x26 曾被借作临时寄存器并存入 `-0xd0`），其余全部是 `ldp/ldr [x26,…]` 读 self 字段 ⇒ 4 个站点的 x0 都是 self。

**为什么「拷了却不用」？——闭包捕获的所有权副产物**（强推断，有结构支撑）：

| 站点之后 | 指令 | 说明 |
|---|---|---|
| `1002acfd8..`（站点 1 之后） | `bl 0x100975050`(MainActor.shared) → `bl 0x100026200(0x100b70e00, _$sScMMa, _$sScMScAsMc)` → **`1002ad00c bl 0x100976ca0 swift_allocObject(0x100b2b7e0, 0x78, 7)`** → `1002ad014 stp x19,x23,[x0,#0x10]`（actor 对）+ `1002ad018..034` 从 **x26** 拷贝 self 到 `ctx+0x20..0x78` | 闭包 ctx #1（get 闭包） |
| 站点 2 之后 | `1002ad05c bl 0x100976ca0 swift_allocObject(0x100b2b808, 0x78, 7)` + `1002ad064..084` 同样从 **x26** 填 | 闭包 ctx #2（set 闭包）；随后 `1002ad0ac bl 0x100974204 Binding.init(get:0x1002c8104, set:0x1002c801c)` |
| 站点 3 之后 | `1002ad258 swift_allocObject(0x100b2b790, 0x78, 7)` + 从 x26 填 | 闭包 ctx #3 |
| 站点 4 之后 | `1002ad2a8 swift_allocObject(0x100b2b7b8, 0x78, 7)` + 从 x26 填；`1002ad2f8 bl 0x100974204` | 闭包 ctx #4 |

⇒ **4 个 `copy self` 站点 ↔ 4 个闭包上下文分配（1:1）**；每一处的 `dest` 都是同一个 `[x29,#-0xe0]`，且该缓冲随后被 `Binding.init` 的 32 B 结果覆写（`1002ad0b0`/`1002ad2fc`）或（arm 1）被 `1002ad0b8/0bc ldur q0,[x29,#-0x80]; stur q0,[x29,#-0xe0]` 覆写 ⇒ **拷贝结果从未被消费**。这正是 SIL `copy_value %self`（为 `partial_apply` 捕获 self 取 @owned 副本）在「闭包实际直接从 %self 读字段」优化后留下的**纯所有权副作用调用**（不透明 call，LLVM 不能删）。它也解释了「同一 `-0xe0` 被 3 次 initializeWithCopy 重复初始化」的怪景（arm 1：`-0x70→-0xe0`@`1002acfbc`、`-0x80→-0xe0`@`1002acfc8`、`self→-0xe0`@`1002acfd4`；arm 2：`self→-0xe0`@`1002ad214` 然后 `-0x80→-0xe0`@`1002ad220`）——**LLVM 栈槽着色复用了已死副本的槽**，不是逻辑错。

#### (h) 复核补证36 §未证实-2：`x4` 的取值来源（`0x100987b98` 那条巨型 `ModifiedContent` 记录）

复核落在 `BookTextSearchView.body`（`0x1002ada84..0x1002ae908`）：

```
1002ade80: adrp x0, 0x100b78000 ; 1002ade84: add x0, x0, #0x748     ; ctx  = 0x100b78748
1002ade88: adrp x1, 0x100987000 ; 1002ade8c: add x1, x1, #0xb98     ; mangled = 0x100987b98
1002ade90: bl 0x1000260c8                                           ; → metadata (x0)
1002ade94: ldur x8, [x0, #-0x8]                                     ; x8 = VWT
1002ade98: stp x8, x0, [x29, #-0x100]                               ; [x29-0x100]=VWT, [x29-0xf8]=md
1002ade9c: ldr x9, [x8, #0x40]                                      ; VWT+0x40 = size
1002adea0..b0: … 加 15 / 与 -16 / 调 GOT[0x100b19f28]=___chkstk_darwin … ; 动态 alloca
...
1002ae840: ldur x8, [x29, #-0xe0]        ; onChange 的 x8（入口 x8，见补证36 §2-3）
1002ae84c: ldur x21, [x29, #-0xf8]       ; ← x4 的源
1002ae850: mov x4, x21
1002ae860: bl 0x100973f64                ; View.onChange(of:initial:_:) stub
```

记录 `0x100987b98`：`[i32 rel=+741432][u32 len=760]` → 串首 `02 a9 11 0e 00 79 02 e3 02 0e 00 79 41 41 79 …`（本轮直读）。**取值来源复核结论：支撑**——x4 是 `swift_getTypeByMangledNameInContext2` 的返回值（metadata 指针），同处 `[x29,#-0x100]` 存其 VWT 并立刻用 `VWT+0x40` 做栈分配，形态与「按该类型开栈临时量」一致。**但「它是 onChange 的『返回类型元数据』形参」这句语义命名仍属 SwiftUI 侧** ⇒ 只有「取值来源」这一半闭合，命名仍是强推断。

### 2-2 点名项 2（补证36 §四-5）：`BookTextSearchView`（desc `0x1009da400`）的 FOV 与 flags `0x10051` 的 bit16

#### (a) `flags 0x10051` 位域：`typeflags=0x0001` ⇒ **SingletonMetadataInitialization**

```
0x10051 = 0b 0000_0000_0000_0001_0000_0000_0101_0001
            └──── typeflags = 0x0001 ────┘ └─ 0x51 ─┘
            0x51 = 0b 0101_0001，按 ContextDescriptorFlags：
              bits 0..4 = Kind = 0b10001 = 17 = Struct（ContextDescriptorKind：Class=16 / Struct=17 / Enum=18）
              （`0x51 & 0x1F == 0x11 == 17`，补证36 §2-1 已立）
```

（`0x51` 里剩余的 `0x40` 位属 `ContextDescriptorFlags` 的通用段，不在本轮点名范围，不展开。）

**bit16 的源码依据**（`/tmp/r380/swift_MetadataValues.h:1927-2035`，逐字抄录）：

```cpp
class TypeContextDescriptorFlags : public FlagSet<uint16_t> {
  enum {
    MetadataInitialization = 0,            // ← 该字段：位偏移 0，宽 2
    MetadataInitialization_width = 2,
    HasImportInfo = 2,
    HasCanonicalMetadataPrespecializationsOrSingletonMetadataPointer = 3,
    HasLayoutString = 4,
    // WARNING: 5 is the last bit!
    Class_HasDefaultOverrideTable = 6, Class_IsActor = 7, ...
  };
  enum MetadataInitializationKind {
    NoMetadataInitialization = 0,
    SingletonMetadataInitialization = 1,        // "in-place" code pattern
    ForeignMetadataInitialization = 2,
  };
```

`/tmp/r380/swift_Metadata.h:4033-4041`：`TypeContextDescriptorFlags getTypeContextDescriptorFlags() const { return TypeContextDescriptorFlags(this->Flags.getKindSpecificFlags()); }` ⇒ typeflags 就是 desc 首字的高 16 位。

⇒ **desc 首字 bit16 = `TypeContextDescriptorFlags` 的位 0 = `MetadataInitialization` 的最低有效位**。`0x10051` 的 typeflags 恰为 `0x0001` ⇒ `MetadataInitialization = 1` = **`SingletonMetadataInitialization`**（注释原文：「The type requires non-trivial singleton initialization using the "in-place" code pattern.」）。

**逐条对照（同一结论的三路证据）**：

| 类型（desc） | 首字 | typeflags | MetadataInitialization | desc 尾部 | metadata 获取方式 |
|---|---|---|---|---|---|
| `BookSearchDraftField` `0x1009da460` | `0x51` | `0x0000` | **0 = NoMetadataInitialization** | 无有效尾部 | `0x1002c7890`：`adrp/add 0x100b2b760` + `mov x1,#0` + `b 0x1002be59c` → **静态 metadata**（补证36 §三-3 已立，本轮 VWT 直读复证） |
| **`BookTextSearchView` `0x1009da400`** | **`0x10051`** | **`0x0001`** | **1 = SingletonMetadataInitialization** | `+0x1c` Cache `0x100b77e78`、`+0x20` Incomplete `0x100b77ea0`、**`+0x24` Completion `0x1002acb30`** | `0x1002acb1c`：`adrp x1,0x100b77000; add x1,#0xe78`（=Cache `0x100b77e78`）/ `adrp x2,0x1009da000; add x2,#0x400`（=desc `0x1009da400`）/ **`b 0x10002aad8`** → `swift_getSingletonMetadata` |

访问器 `0x1002acb1c` 原样（`r396b_seq.py 1002acb1c 1002acb30`）：

```
1002acb1c: adrp x1, 0x100b77000 ; 1002acb20: add x1, x1, #0xe78     ; x1 = 0x100b77e78 (Cache 槽)
1002acb24: adrp x2, 0x1009da000 ; 1002acb28: add x2, x2, #0x400     ; x2 = 0x1009da400 (本描述符)
1002acb2c: b 0x10002aad8
```

`0x10002aad8` 本体（`r396b_seq.py 10002aad8 10002ab08`，本轮补全）：

```
10002aad8: mov x8, x0
10002aadc: ldr x0, [x1]          ; 读 Cache 槽
10002aae0: cbz x0, 0x10002aaec
10002aae4: mov x1, #0x0          ; fast path：已缓存 → (md, state=0=complete)
10002aae8: ret
10002aaec: … 10002aaf4 mov x0,x8 ; 10002aaf8 mov x1,x2
10002aafc: bl 0x100976eec        ; STUB _swift_getSingletonMetadata(request, descriptor)
```

⇒ **补证36 的「`0x1002acb1c` 是 `b 0x10002aad8` 的运行期 metadata request」方向对，本轮精确化**：不是泛泛的 metadata request，而是**单例 metadata 访问器**（快路径读 `0x100b77e78`，慢路径 `swift_getSingletonMetadata(request, desc=0x1009da400)`，建元数据并调完成函数）。这同时**闭合**了「为什么 BookTextSearchView 的 FOV 拿不到」：metadata（含 FOV）要等 `CompletionFunction 0x1002acb30` 跑完才有。

#### (b) desc 头部原样读出（`r399a_fov.py 1009da400`）

```
raw 40B @0x1009da400:
51 00 01 00 60 ce ff ff 18 cc fa ff 10 27 8d ff 04 cf 0c 00 19 00 00 00 02 00 00 00 5c da 19 00 80 da 19 00 0c 27 8d ff
Flags=0x10051 kind=17 Parent=0x1009d7264 Name="BookTextSearchView"
AccessFn=0x1002acb1c  Fields=0x100aa7314  NumFields=25  FOVOff=2
+0x1c u32=0x0019da5c (rel) → Cache             = 0x1009da41c + 0x19da5c = 0x100b77e78
+0x20 s32=0x0019da80 (rel) → IncompleteMetadata = 0x1009da420 + 0x19da80 = 0x100b77ea0
+0x24 s32=0xff8d270c (rel) → CompletionFunction = 0x1009da424 + (-0x72d8f4) = 0x1002acb30
```

（`+0x24` 的 rel `0xff8d270c` 按有符号解 = `-0x72d8f4`；算出的 `0x1002acb30` 恰落在 `r176_fstarts.json` 的 fn 起点上 ⇒ 自证）

#### (c) CompletionFunction `0x1002acb30..0x1002acd18`（0x1e8 = 122 insn）关键段

```asm
; ── 逐类型取 TypeLayout*（每段形如：bl <Ma 访问器> ; cmp x1,#0x3f ; b.hi 失败 ;
;     ldur x8,[x0,#-0x8] ; add x8,x8,#0x40  → &VWT.Size = TypeLayout*）
1002acb48: mov w0, #0x13f          ; MetadataRequest = LayoutComplete(0x3f)|NonBlocking(0x100)
1002acb4c: bl  0x1001bf3b0         ; Book.Ma           → x8 = VWT(Book)+0x40
1002acb58: ldur x8,[x0,#-0x8] ; 1002acb5c: add x8,x8,#0x40
1002acb60..b68: ldr x9,[GOT 0x100b1c528]=_$sBbWV ; add x9,x9,#0x40   ; Builtin.BridgeObject
1002acb6c..b78: x10=0x100987038 ; x11=0x100987050                    ; 静态 24B TypeLayout 记录
1002acb7c: stp x8,x9,[sp,#0x8]     ; fieldTypes[0],[1]
1002acb80: stp x10,x11,[sp,#0x18]  ; [2],[3]
1002acb84..b8c: x21=0x100986eb8 ; str x21,[sp,#0x28]                 ; [4]
1002acb90..b98: bl 0x100972824     ; STUB _$s10Foundation4UUIDVMa      ; [5]
1002acba8..bb4: x9=GOT[0x100b1d968]=_$syycWV(+0x40) ; stp x8,x9,[sp,#0x30]  ; [6]
1002acbb8: str x9,[sp,#0x40]                                        ; [7]
1002acbbc..bd8: bl 0x100077fe4(x1=0x100b70f90, x2=GOT[0x100b1ac50], x3=GOT[0x100b1a98])  ; [8]
1002acbf4: stp x8,x9,[sp,#0x48]   ; 1002acbf8..bfc: x20=0x100986fb0
1002acc00: stp x21,x20,[sp,#0x58] ; 1002acc04: str x21,[sp,#0x68]
1002acc08..c2c: bl 0x10027bd04(x1=0x100b71e00,x2=0x100b6e650,x3=0x10097e4f0,x4=GOT[0x100b1c060]=State.Ma) ; [13]
1002acc40: stp x8,x20,[sp,#0x70]  ; 1002acc44..c50: x8=0x100987068 ; stp x20,x8,[sp,#0x80] ; str x20,[sp,#0x90]
… 另外 3 次 bl 0x10027bd04（同一 State.Ma 家族的三个特化）…
1002acc94: stp x8,x9,[sp,#0x98]   ; 1002acc98: str x20,[sp,#0xa8]
1002accd4: stp x8,x20,[sp,#0xb0]
1002accd8: stp x20,x20,[sp,#0xc0]
; ── 收尾：刷 FOV
1002accdc: add x3, sp, #0x8       ; fieldTypes[]  (25 个 TypeLayout*)
1002acce0: add x4, x19, #0x10     ; fieldOffsets = metadata + 0x10  ← FOVOff=2 ⇒ md+8*2
1002acce4: mov x0, x19            ; metadata
1002acce8: mov w1, #0x100         ; flags
1002accec: mov w2, #0x19          ; numFields = 25
1002accf0: bl  0x100976fb8        ; STUB _swift_initStructMetadata
1002accf4..cfc: mov x0,#0 ; mov x1,#0 ; b 0x1002acd04   ; 成功返回 (0,0)
1002acd00: mov w1, #0x3f                               ; 失败返回 state=0x3f
```

**要点**：① 每个字段类型都先算 `&VWT.Size`（`md-8` 再 `+0x40`）= `TypeLayout` 地址（`TypeLayout` = {u64 size, u64 stride, u32 flags, u32 xis}，就是 VWT 尾部 24 B）；外部/无 VWT 的（Foundation.UUID、SwiftUI 泛型）走其 `Ma`。② 第 5 个实参 = `md+0x10` ⇒ **本类型 FOV 基址 = `md+0x10`（FOVOff=2，非泛型），槽距 4 B**（与补证36 §三-7 规则一致）。③ **`w2 = 0x19 = 25`** ⇔ `desc.NumFields = 25` ⇒ 字段数三方一致（desc / FD / 完成函数）。

#### (d) `fieldTypes[25]` 逐槽还原（`r399a_symrun.py 1002acb30 1002acd18`，本轮新脚本，纯符号执行）

| idx | slot | 符号值 | TypeLayout（size / stride / flags / xis） |
|---|---|---|---|
| 0 | sp+0x08 | `VWT+0x40(local 0x1001bf3b0 = Book.Ma)` | **size=待定 A**（Book） |
| 1 | sp+0x10 | `VWT+0x40(_$sBbWV)`=Builtin.BridgeObject | 8 / 8 |
| 2 | sp+0x18 | `static_TL@0x100987038` | **194** / 200 / 0x02030007 / Max |
| 3 | sp+0x20 | `static_TL@0x100987050` | **9** / 16 / 0x00200007 / 0 |
| 4 | sp+0x28 | `static_TL@0x100986eb8` | **16** / 16 / 0x00010007 / Max |
| 5 | sp+0x30 | `VWT+0x40(_$s10Foundation4UUIDVMa)` | 16（Foundation.UUID，外部 ABI 值） |
| 6 | sp+0x38 | `VWT+0x40(_$syycWV)` = `() -> ()` | 16 / 16 |
| 7 | sp+0x40 | 同上（`() -> ()`；throwing 闭包同宽） | 16 / 16 |
| 8 | sp+0x48 | `VWT+0x40(local 0x100077fe4)` | **size=待定 B**（`Environment<DismissAction>`） |
| 9 | sp+0x50 | `static_TL@0x100986fc8` | **17** / 24 / 0x00010007 / Max−1 |
| 10 | sp+0x58 | `static_TL@0x100986eb8` | **16** / 16 / 0x00010007 |
| 11 | sp+0x60 | `static_TL@0x100986fb0` | **16** / 16 / 0x00210007 / Max−1 |
| 12 | sp+0x68 | `static_TL@0x100986eb8` | **16** |
| 13 | sp+0x70 | `VWT+0x40(local 0x10027bd04)` | **size=待定 C**（`State<Book?>`） |
| 14 | sp+0x78 | `static_TL@0x100986fb0` | **16** |
| 15 | sp+0x80 | `static_TL@0x100986fb0` | **16** |
| 16 | sp+0x88 | `static_TL@0x100987068` | **24** / 24 / 0x02010007 |
| 17 | sp+0x90 | `static_TL@0x100986fb0` | **16** |
| 18 | sp+0x98 | `VWT+0x40(local 0x10027bd04)` | **size=待定 D**（`State<UUID?>`） |
| 19 | sp+0xa0 | `static_TL@0x100987080` | **24** / 24 / 0x02010007 / Max |
| 20 | sp+0xa8 | `static_TL@0x100986fb0` | **16** |
| 21 | sp+0xb0 | `VWT+0x40(local 0x10027bd04)` | **size=待定 E**（`State<PendingTXTEdit?>`） |
| 22 | sp+0xb8 | `static_TL@0x100986fb0` | **16** |
| 23 | sp+0xc0 | `static_TL@0x100986fb0` | **16** |
| 24 | sp+0xc8 | `static_TL@0x100986fb0` | **16** |

静态 24B 记录原始字节（本轮直读，`u64 size | u64 stride | u32 flags | u32 xis`）：

```
0x100987038: c2 00 00 00 00 00 00 00 | c8 … | 07 00 03 02 | ff ff ff 7f  → 194/200/0x02030007/Max
0x100987050: 09 …                    | 10 … | 07 00 20 00 | 00 00 00 00  → 9/16/0x00200007/0
0x100986eb8: 10 …                    | 10 … | 07 00 01 00 | ff ff ff 7f  → 16/16/0x00010007
0x100986fc8: 11 …                    | 18 … | 07 00 01 00 | fe ff ff 7f  → 17/24/0x00010007
0x100986fb0: 10 …                    | 10 … | 07 00 21 00 | fe ff ff 7f  → 16/16/0x00210007
0x100987068: 18 …                    | 18 … | 07 00 01 02 | fe ff ff 7f  → 24/24/0x02010007
0x100987080: 18 …                    | 18 … | 07 00 01 02 | ff ff ff 7f  → 24/24/0x02010007
```

（`flags & 0xff = 7` ⇒ **25 个字段全部 align 8**；`0x200000`=HasEnumWitnesses 只表示「有富余位/额外 inhabitant 见证」，不代表字段是 enum。）

#### (e) 25 字段表（**独立复核**：名字/类型来自 FD `0x100aa7314`，尺寸来自 (d)）

`r399a_ty2.py 1009da400`（本轮新脚本，逐字节走 mangled 流；`{R:x}`=GOT rebase 到本镜像描述符、`{G:x}`=GOT bind 到符号、`{D:x@addr}`=直连本地描述符）：

```
 0 book                     {R:Book}
 1 textBlocks               Say {R:TextBlock} G
 2 settings                 {R:ReaderSettings}
 3 currentReadingOffset     {G:s6UInt64} Sg
 4 initialQuery             SS                                    (FieldRecord flags=0x2 → var)
 5 initialQueryID           {G:10Foundation4UUID}                (flags=0x2)
 6 onSelectResult           y {R:BookTextSearchResult} c
 7 onEditResult             y {R:TextEditResult} Kc
 8 _dismiss                 {G:7SwiftUI11Environment} y {G:7SwiftUI13DismissAction} G
 9 _searchFocused           {G:7SwiftUI10FocusState} ySbG
10 _inputDraft              {G:7SwiftUI5State} y {D:BookSearchInputDraft@0x1009da33c} G
11 _queryIsEmpty            {G:7SwiftUI5State} ySbG
12 _results                 {G:7SwiftUI5State} ySay {R:BookTextSearchResult} GG
13 _workingBook             {G:7SwiftUI5State} y {R:Book} SgG
14 _workingTextBlocks       {G:7SwiftUI5State} ySay {R:TextBlock} GSgG
15 _isSearching             {G:7SwiftUI5State} ySbG
16 _editMessage             {G:7SwiftUI5State} ySSSgG
17 _searchTask              {G:7SwiftUI5State} yScTyyt {G:s5NeverO} GSgG
18 _appliedInitialQueryID   {G:7SwiftUI5State} y {G:10Foundation4UUID} SgG
19 _searchedQuery           {G:7SwiftUI5State} ySSG
20 _userSubmittedSearch     {G:7SwiftUI5State} ySbG
21 _pendingEdit             {G:7SwiftUI5State} y {D:PendingTXTEdit@0x1009da38c} SgG
22 _editPreviewTask         {G:7SwiftUI5State} yScTyyt {G:s5NeverO} GSgG
23 _isApplyingEdit          {G:7SwiftUI5State} ySbG
24 _searchViewIsVisible     {G:7SwiftUI5State} ySbG
```

**字段表（合并版，20/25 已知尺寸）**：

| idx | 名字 | 类型（解码后） | `var`? | size | align | 依据 |
|---|---|---|---|---|---|---|
| 0 | `book` | `Book` | let | **待定 A** | 8 | 本地 `Ma 0x1001bf3b0` → desc `0x1009d8f2c`(Book) |
| 1 | `textBlocks` | `[TextBlock]` | let | 8 | 8 | `Builtin.BridgeObject` VWT+0x40 |
| 2 | `settings` | `ReaderSettings` | let | **194** | 8 | static TL 0x100987038 |
| 3 | `currentReadingOffset` | `UInt64?` | let | **9** | 8 | static TL 0x100987050 |
| 4 | `initialQuery` | `String` | var | 16 | 8 | static TL 0x100986eb8 |
| 5 | `initialQueryID` | `UUID` | var | 16 | 8 | `_$s10Foundation4UUIDVMa` |
| 6 | `onSelectResult` | `(BookTextSearchResult) -> Void` | let | 16 | 8 | `_$syycWV` |
| 7 | `onEditResult` | `(TextEditResult) throws -> Void` | let | 16 | 8 | 同上（补证36 `K`=throws 已闭合） |
| 8 | `_dismiss` | `Environment<DismissAction>` | var | **待定 B** | 8 | SwiftUI 泛型 `Ma 0x100077fe4` |
| 9 | `_searchFocused` | `FocusState<Bool>` | var | **17** | 8 | static TL 0x100986fc8 |
| 10 | `_inputDraft` | `State<BookSearchInputDraft>` | var | 16 | 8 | static TL 0x100986eb8 ⇒ `sizeof(BookSearchInputDraft) ≤ 8` |
| 11 | `_queryIsEmpty` | `State<Bool>` | var | 16 | 8 | static TL 0x100986fb0 |
| 12 | `_results` | `State<[BookTextSearchResult]>` | var | 16 | 8 | static TL 0x100986eb8 |
| 13 | `_workingBook` | `State<Book?>` | var | **待定 C** | 8 | `State.Ma` 特化 `0x10027bd04` |
| 14 | `_workingTextBlocks` | `State<[TextBlock]?>` | var | 16 | 8 | static TL 0x100986fb0（`Optional<Array>` 用指针富余位，不增 tag） |
| 15 | `_isSearching` | `State<Bool>` | var | 16 | 8 | static TL 0x100986fb0 |
| 16 | `_editMessage` | `State<String?>` | var | **24** | 8 | static TL 0x100987068 |
| 17 | `_searchTask` | `State<Task<Void, Never>?>` | var | 16 | 8 | static TL 0x100986fb0 |
| 18 | `_appliedInitialQueryID` | `State<UUID?>` | var | **待定 D** | 8 | `State.Ma` 特化 |
| 19 | `_searchedQuery` | `State<String>` | var | **24** | 8 | static TL 0x100987080 |
| 20 | `_userSubmittedSearch` | `State<Bool>` | var | 16 | 8 | static TL 0x100986fb0 |
| 21 | `_pendingEdit` | `State<PendingTXTEdit?>` | var | **待定 E** | 8 | `State.Ma` 特化 |
| 22 | `_editPreviewTask` | `State<Task<Void, Never>?>` | var | 16 | 8 | static TL 0x100986fb0 |
| 23 | `_isApplyingEdit` | `State<Bool>` | var | 16 | 8 | static TL 0x100986fb0 |
| 24 | `_searchViewIsVisible` | `State<Bool>` | var | 16 | 8 | static TL 0x100986fb0 |

**尺寸自洽校验**（任务书规则 `State<T> = alignUp(sizeof T,8)+8`；`Optional<指针类>` 靠富余位不增字节）：`State<Bool>`=alignUp(1,8)+8=**16** ✔（5 处）；`State<[X]>`=16 ✔；`State<[X]?>`=16 ✔；`State<String>`=**24** ✔；`State<String?>`（`Optional<String>`=16）=**24** ✔；`State<Task?>`（类引用 8，`Optional<Task>`=8）=**16** ✔（2 处）；`FocusState<Bool>`=**17** ✔；`ReaderSettings`=**194** ✔；`State<BookSearchInputDraft>`=16 ⇒ **`sizeof(BookSearchInputDraft) ∈ [1,8]`（新推论）**。
**待定项可部分推导（强推断）**：`D = State<UUID?>` = alignUp(17,8)+8 = **32**（`Optional<UUID>`=17/24，UUID 无富余位）；`C = State<Book?>` = `A+16`（若 Book 无富余位 ⇒ `Optional<Book>`=A+1）；`E = State<PendingTXTEdit?>` = `alignUp(size(PendingTXTEdit)+1,8)+8`。

#### (f) FOV 偏移（按 `swift_initStructMetadata` 对齐累加算出的部分闭合表）

令 `A=size(Book)`、`B=size(Environment<DismissAction>)`、`C=size(State<Book?>)`、`D=size(State<UUID?>)`、`E=size(State<PendingTXTEdit?>)`，**全部 align 8**：

| idx | 字段 | offset | idx | 字段 | offset |
|---|---|---|---|---|---|
| 0 | `book` | `0` | 13 | `_workingBook` | `A+288+B+72` |
| 1 | `textBlocks` | `A` | 14 | `_workingTextBlocks` | `A+288+B+72+C` |
| 2 | `settings` | `A+8` | 15 | `_isSearching` | `A+288+B+88+C` |
| 3 | `currentReadingOffset` | `A+208` | 16 | `_editMessage` | `A+288+B+104+C` |
| 4 | `initialQuery` | `A+224` | 17 | `_searchTask` | `A+288+B+128+C` |
| 5 | `initialQueryID` | `A+240` | 18 | `_appliedInitialQueryID` | `A+288+B+144+C` |
| 6 | `onSelectResult` | `A+256` | 19 | `_searchedQuery` | `A+288+B+144+C+D` |
| 7 | `onEditResult` | `A+272` | 20 | `_userSubmittedSearch` | `A+288+B+160+C+D` |
| 8 | `_dismiss` | `A+288` | 21 | `_pendingEdit` | `A+288+B+184+C+D` |
| 9 | `_searchFocused` | `A+288+B` | 22 | `_editPreviewTask` | `A+288+B+184+C+D+E` |
| 10 | `_inputDraft` | `A+288+B+24` | 23 | `_isApplyingEdit` | `A+288+B+200+C+D+E` |
| 11 | `_queryIsEmpty` | `A+288+B+40` | 24 | `_searchViewIsVisible` | `A+288+B+216+C+D+E` |
| 12 | `_results` | `A+288+B+56` | — | **size 合计** | **`A+B+C+D+E+520`** |

（已用占位 A/B/C/D/E = 1000/2000/3000/4000/5000 数值化校验，offsets = [0, A, A+8, A+208, A+224, A+240, A+256, A+272, A+288, A+288+B, A+312+B, A+328+B, A+344+B, A+360+B, A+360+B+C, A+376+B+C, A+392+B+C, A+416+B+C, A+432+B+C, A+432+B+C+D, A+448+B+C+D, A+472+B+C+D, A+472+B+C+D+E, A+488+B+C+D+E, A+504+B+C+D+E]，合计 A+B+C+D+E+520。`align8` 只在 idx 2→3、3→4、8→9、9→10、18→19、21→22 六处起作用。）

#### (g) `BookTextSearchView.body` 的 `ldrsw [md,#off]` → index→字段名（独立复核，闭合 5 条）

`md` 持有寄存器：`1002adaec mov x0,#0; 1002adaf0 bl 0x1002acb1c` → **`1002adaf4 mov x22,x0`**（x22 = 本类型 md）；`1002adf4c stp x22,x21,[x29,#-0xc0]`（md/self 打包落栈）⇒ `[x29,#-0xc0]` 也是 md。`FOV base = md+0x10` ⇒ **`index = (off − 0x10) / 4`**。

| 站点 | 指令 | md | off → idx | 字段 | 独立语义旁证 |
|---|---|---|---|---|---|
| `1002adef8` | `ldrsw x8,[x22,#0x6c]` | x22 | 0x6c → **23** | `_isApplyingEdit`（`State<Bool>`） | `1002adefc add x8,x20,x8` / `1002adf00 ldrb w9,[x8]` / `1002adf04 ldr x8,[x8,#0x8]` = 读 State 的 1 B 载荷 + location 字 ✔ |
| `1002adf54` | `ldrsw x8,[x22,#0x68]` | x22 | 0x68 → **22** | `_editPreviewTask`（`State<Task<Void,Never>?>`） | `1002adf58 ldr q0,[x21,x8]` = 一次 16 B 读（该字段 size=16 ✔） |
| `1002ae054/058` | `ldur x8,[x29,#-0xc0]` → `ldrsw x8,[x8,#0x18]` | 栈副本 | 0x18 → **2** | `settings`（`ReaderSettings`） | `1002ae05c add x8,x24,x8` → `1002ae060 ldrb w21,[x8,#0x4b]` = 读 `ReaderSettings+0x4b` = **`nightMode`**（任务书「`+0x4b = nightMode: Bool`」）✔✔ |
| `1002ae594/598` | `ldur x8,[x29,#-0xc0]` → `ldrsw x19,[x8,#0x64]` | 栈副本 | 0x64 → **21** | `_pendingEdit`（`State<PendingTXTEdit?>`） | `1002ae5b0 add x20,x25,x19` = 取 State 地址 ✔ |
| `1002ae748/74c` | `ldp x8,x23,[x29,#-0xc0]` → `ldrsw x28,[x8,#0x24]` | 栈副本 | 0x24 → **5** | `initialQueryID`（`UUID`） | `1002ae750 mov x0,x23`(self) + 后文 `add x0,x23,x28` = `&self.initialQueryID`，喂 `onChange(of:…)`（补证36 §2-3(b)）✔ |

**其余 11 处 `ldrsw`**（`1002adee8 [x0,#0x2c]`、`1002adfdc`、`1002ae000`、`1002ae02c`、`1002ae0d0`、`1002ae170`、`1002ae1d4`、`1002ae248`、`1002ae3a8`、`1002ae420`、`1002ae264 [x0,#0x1c]`）的 md **不是** `BookTextSearchView`：来自 `bl 0x100029998`（outlined initWithTake 的 mangled 查表）或 `bl 0x1000260c8(ctx,mangled)`，是别的结构（`State<…>` 特化、`Book`、`ReaderSettings` 等）；这些 `[md,#0x24]`/`[md,#0x1c]`/`[md,#0x2c]` 是**那些类型自己的 FOV 槽**，**不得**计入本表（⇒ 见 §三-6）。

## 三、更正

1. **【主 · 推翻补证36 §四-3 的候选】`0x1002c7a18 → 0x1002c7504` 不是「`@Binding` 投影取值」，是 `struct` 整体复制（VWT `initializeWithCopy` 族）**。
   - `0x1002c7504` = `BookSearchDraftField` 的 **VWT `+0x10`(`initializeWithCopy`)**（VWT `0x100b2b6f8`，`+0x10` 槽 `0x100b2b708` rebase→`0x1002c7504`；同簇 `+0x08`=`0x1002c74ac`(destroy)、`+0x18`=`0x1002c75b0`(assignWithCopy)）。
   - `0x1002c7a18` = **IRGen outlined copy 助手**（`Outlining.cpp` 的 `getOrCreateOutlinedCopyAddrHelperFunction` / `mangleOutlinedInitializeWithCopyFunction`），签名 `(src: x0, dest: x1) -> dest`，md 硬编码 `0x100b2b760`。
   - 判据（三条互证）：VWT 槽位 rebase / 函数体逐字段拷+retain 无 release / IRGen 源码 ABI 逐项对齐。

2. **【主】补证36 §四-3 的「返回后紧接 `bl 0x10002992c` / `bl 0x100029998` 做值拷贝」需更正为**：`BookSearchDraftField.body`（fn `0x1002ace64..0x1002ad40c`）内 **`0x100029998` 的调用次数 = 0**；实际相邻的 outlined 值操作是 `0x100029c5c` ×1（`1002acfbc`，在站点 1 **之前**）与 `0x10002992c` ×2（`1002acfc8` 站点 1 之前、`1002ad220` 站点 3 **之后**）。四个 `0x1002c7a18` 站点与其相邻助手的完整关系：

   | 站点 | 紧前 | 紧后 |
   |---|---|---|
   | `1002acfd4` | `1002acfbc bl 0x100029c5c`（`-0x70→-0xe0`，`Optional<FocusState<Bool>.Binding>`）、`1002acfc8 bl 0x10002992c`（`-0x80→-0xe0`，`String`=title） | `bl 0x100975050`（MainActor.shared）→ `swift_allocObject(0x100b2b7e0,0x78,7)` 闭包 ctx |
   | `1002ad040` | — | `bl 0x100975050` → `swift_allocObject(0x100b2b808,0x78,7)` → `1002ad0ac bl 0x100974204 Binding.init(get:set:)` |
   | `1002ad214` | `1002ad1f0 ldr q0,[x26]` / `1002ad1f4 stur q0,[x29,#-0x80]`（取 title） | `1002ad220 bl 0x10002992c`（`-0x80→-0xe0`）→ `swift_allocObject(0x100b2b790,…)` |
   | `1002ad28c` | — | `bl 0x100975050` → `swift_allocObject(0x100b2b7b8,…)` → `1002ad2f8 Binding.init` |

3. **补证36 §四-3 的实参读法要精确化**：统一形态不是「x0=self（被读的对象）」而是 **`x0 = src(self)`、`x1 = dest([x29,#-0xe0])`、`x2 = md(冗余，函数体用 0x100b2b760 覆盖)`**；返回值 `x0 = dest` 在 4 个站点**全部是死值**（下一指令即覆写）。⇒ 这 4 次调用是 SIL `copy_value %self` 的**所有权副产物**（为 4 个闭包上下文捕获 self 而取副本），闭包实际从 `x26` 直接取字段。

4. **补证36 §四-5 的「metadata accessor `0x1002acb1c` 是 `b 0x10002aad8` 的运行期 metadata request」→ 精确化**：`0x1002acb1c` 是**单例 metadata 访问器**：`x1 = Cache 槽 0x100b77e78`、`x2 = desc 0x1009da400`、尾调 `0x10002aad8`（其慢路径 `10002aafc bl 0x100976eec _swift_getSingletonMetadata`，快路径 `ldr x0,[x1]; cbz …; ret`）。也就是「不是泛泛的 request，而是 `swift_getSingletonMetadata` 的两参访问器」。

5. **补证36 §三-3 / §四-5 的「flags `0x10051` 而非 `0x51`（bit16 差异含义未深挖）」→ 含义已定**：`typeflags = 0x0001` ⇒ `TypeContextDescriptorFlags.MetadataInitialization`（位偏移 0、宽 2，`swift_MetadataValues.h:1927+`）= **1 = `SingletonMetadataInitialization`**。与 `BookSearchDraftField`（`0x51`, typeflags=0, NoMetadataInitialization, 静态 metadata `0x100b2b760`）正好对照。

6. **补证35 的 FOV 表读点需剔除 11 处**（本轮独立复核的结论）：`BookTextSearchView.body` 里 `ldrsw [md,#off]` 共 16 处，只有 **5 处**的 md 是 `BookTextSearchView` 自己的（`x22` / `[x29,#-0xc0]`）→ idx **2 / 5 / 21 / 22 / 23**（§2-2(g) 表）。另外 11 处（`1002adee8 [x0,#0x2c]`、`1002adfdc`、`1002ae000`、`1002ae02c`、`1002ae0d0`、`1002ae170`、`1002ae1d4`、`1002ae248`、`1002ae3a8`、`1002ae420`、`1002ae264 [x0,#0x1c]`）的 md 来自 `bl 0x100029998`（outlined `initializeWithTake` 的 mangled 查表）或 `bl 0x1000260c8` 的其它类型 ⇒ 它们的 `[md,#0x24]`/`[md,#0x1c]`/`[md,#0x2c]` 是**那些类型自己的**字段槽，**不得**当成 `BookTextSearchView` 的 idx 5/3/7。

7. **新推论（本轮）**：`_inputDraft: State<BookSearchInputDraft>` 的 TypeLayout = **16**（`static_TL@0x100986eb8`）⇒ 按 `State<T> = alignUp(sizeof T,8)+8` 得 **`sizeof(BookSearchInputDraft) ≤ 8`**。`BookSearchInputDraft` 的 desc 是 `0x1009da33c`（`r399a_ty2.py` 直连解出），其字段可作下一步核对（本轮不展开）。

8. **一条工具层更正（供后续复用）**：静态 24B `TypeLayout` 记录**被同构复用**（`0x100986eb8` 同时被 idx 4 `String`、idx 10 `State<BookSearchInputDraft>`、idx 12 `State<[BookTextSearchResult]>` 引用）⇒ **不能以「记录地址相同」判类型相同**，只可读 `(size, stride, flags, xis)` 做尺寸/对齐推断。

## 四、未证实

1. **`BookTextSearchView` 的 5 个字段 size 仍未定** ⇒ FOV 数值表留 5 个符号位：
   - `A = size(Book)`（idx 0）：`TypeLayout*` = `VWT+0x40(local 0x1001bf3b0 = Book.Ma)`；Book 自身也是 `SingletonMetadataInitialization`（desc `0x1009d8f2c`, flags `0x10051`, 27 字段, `CompletionFunction 0x1001bf3c4`）。本轮用同一符号执行跑 `0x1001bf3c4` 已拿到 27 个 `TypeLayout*` 中的 21 个静态记录，但余下 6 个是外部/本地未知（`UUID` / `Date` / `Bi32` / `Bi64` / `BoWV` / `local 0x1001bbd70`），未逐一定尺寸 ⇒ **未闭合**。补证36/35 给的候选 stride 为 `0x148`(主) / `0x138`(次)。
   - `B = size(Environment<DismissAction>)`（idx 8，SwiftUI 泛型，`Ma 0x100077fe4` 走 `swift_getGenericMetadata` 路线，静态无 metadata 可读）。
   - `C = size(State<Book?>)`（idx 13）、`D = size(State<UUID?>)`（idx 18）、`E = size(State<PendingTXTEdit?>)`（idx 21）三者的 `Ma` 都是 `0x10027bd04`（State.Ma 的**特化**访问器，运行时构造 `State<T>` metadata）。
   - **强推断（有规则可依）**：`D = alignUp(17,8)+8 = 32`（`Optional<UUID>` = 17/24，`UUID` 无富余位）；`C = A+16`（若 `Book` 无富余位 ⇒ `Optional<Book>` = `A+1`）；`E = alignUp(size(PendingTXTEdit)+1,8)+8`。
   - **判据**：① 离线把 Book 的 27 槽全部定尺寸（补 `Date`=8、`Bi64`=8、`Bi32`=4、`BoWV`=8、`local 0x1001bbd70` 三种类型）；② 或运行期 lldb：`(char*)md + *(uint32_t*)((char*)md + 0x10 + 4*i)`（FOV 槽距 4 B，base = md+0x10）。

2. **`x4` 的语义命名**（「`onChange` 的返回类型元数据」）：取值来源已复核成立（§2-1(h)：`0x1002ade90 bl 0x1000260c8(0x100b78748, 0x100987b98)` → metadata），但形参语义命名需 SwiftUI 接口。**未证实，判据同 SwiftUI 侧。**

3. **SwiftUI 侧两条**：补证36 §未证实-1（`onChange`/`onAppear` 官方 ABI 命名）、§未证实-4（进入 body 前 `[x29,#-0xe0]` 缓冲是否由调用方预填）——**SwiftUI 侧，本镜像不可证，不深挖**（按任务书要求）。

4. **outlined 助手的符号名不可得**：`Outlining.cpp` 生成的函数是 `PrivateLinkage`/`linkonce_odr`（`funcName` 由 `mangleOutlinedInitializeWithCopyFunction` 生成），镜像里已被 strip，`llvm-nm -C` 无命中；因此「`0x1002c7a18` 与其它编译单元的同名 outlined 函数是否被链接器合并」不可判（不影响语义结论）。

## 五、本轮新脚本清单（前缀 `r399a_`，均在 `/tmp/txtr/`）

| 脚本 / 产物 | 作用 | 关键输出 |
|---|---|---|
| **`r399a_vwt.py <vwt_hex>`**（新） | 打印 ValueWitnessTable 12 槽，逐槽用 `r171_fixups.pkl` 解 chained-fixup（rebase → 函数地址 / bind → 符号名） | `python3 r399a_vwt.py 100b2b6f8` → `+0x08→0x1002c74ac`、**`+0x10→0x1002c7504`**、`+0x18→0x1002c75b0`、size 88 / stride 88 / flags 0x02030007 |
| **`r399a_callers.py <tgt_hex> [N\|all] [--before K] [--after K]`**（新） | 列 `full.asm` 里所有 `bl <tgt>` 站点及前后 K 条指令（本轮用于 4 个调用点、以及统计 outlined 助手调用量 46/558/1850/140） | `# target 0x1002c7a18 call sites: 4` |
| **`r399a_symrun.py <lo_hex> <hi_hex>`**（新） | 纯正则的极简符号执行：跟踪 `adrp/add/ldr/ldur/mov/bl/stp/str`，把 `md[-8]+0x40`(=TypeLayout*) 与静态记录地址追到 `[sp,#off]` 槽上 | `python3 r399a_symrun.py 1002acb30 1002acd18` → 25 槽（sp+0x8…sp+0xc8）+ 每槽 `static_TL size/stride/flags` 或 `VWT+0x40(类型)` |
| **`r399a_fov.py <desc_hex>`**（新） | 总装：读 desc 头（flags/kind/typeflags/FOVOff/AccessFn/Fields/Cache/Incomplete/Completion）+ FD 25 条 FieldRecord + 调 symrun 取 fieldTypes | `python3 r399a_fov.py 1009da400` |
| **`r399a_ty.py <desc_hex>`**（新） | 逐字段打印 typeref 首字节分类（`0x02`→GOT bind 名、`0x01`→直连描述符名、ASCII→inline） | `4 initialQuery inline 'SS'`、`5 initialQueryID sym02 → GOT 0x100b19738 bind=_$s10Foundation4UUIDVMn` |
| **`r399a_ty2.py <desc_hex> [i0 i1]`**（新） | **逐字节走 mangled 流**（symref 5 B 解名、ASCII 段原样），产出可读类型串 | `13 _workingBook {G:7SwiftUI5State} y {R:Book} SgG` |
| `r399a_ctx.txt`（产物） | `0x1002c74ac..0x1002c7ab4` 全块 386 行 dump（含 `0x1002c74ac`/`0x1002c7504`/`0x1002c7a18` 与 get/set 闭包 thunk） | §2-1 |
| `r399a_body_raw.txt`（产物） | `BookSearchDraftField.body`（fn `0x1002ace64..0x1002ad40c`）全量 362 行原始 dump（r326_dump，无注释） | §2-1(g) |
| `r399a_body_btsv.txt`（产物） | `BookTextSearchView.body`（fn `0x1002ada84..0x1002ae908`）全量 928 行 dump | §2-2(g) |

**复用（本轮用到）**：`r326_dump.py`（区间反汇编）、`r396b_seq.py`（带 stub 名的线性 dump）、`r391b_slot.py`（`[x29,#imm]` 读写点）、`r368_stubmap.json`（stub 名）、`r171_fixups.pkl`（bind/rebase 三元组）、`r176_fstarts.json`（函数边界）、`full.asm`、`/tmp/irgen_dl/Outlining.h|.cpp`、`/tmp/r380/swift_MetadataValues.h`、`/tmp/r380/swift_Metadata.h`。

**本轮复现命令**：

```sh
cd /tmp/txtr
python3 r399a_vwt.py 100b2b6f8                         # BookSearchDraftField VWT: +0x10 = 0x1002c7504
python3 r396b_seq.py 1002c74ac 1002c7ab4 > r399a_ctx.txt   # 0x1002c74ac/destroy、0x1002c7504/initWithCopy、0x1002c75b0/assignWithCopy、0x1002c7a18/outlined
python3 r399a_callers.py 1002c7a18 0                    # 4 站点（全在 BookSearchDraftField.body）
python3 r326_dump.py 1002ace64 1002ad40c > r399a_body_raw.txt
python3 r396b_seq.py 1002ace64 1002ad40c | rg '0x1002c7a18|0x100029'   # 4×0x1002c7a18 + 1×0x100029c5c + 2×0x10002992c（0 个 0x100029998）
python3 r396b_seq.py 1000298f8 100029a20               # outlined copy/destroy 三族 + GOT bind _$sSSN
python3 r326_dump.py 1002ade70 1002adec0 ; python3 r326_dump.py 1002ae818 1002ae870   # x4 ← 0x100987b98 复核
python3 r399a_ty2.py 1009da400                         # 25 字段类型（mangled 流）
python3 r399a_fov.py 1009da400                         # desc 头 + FD + Completion(0x1002acb30) → swift_initStructMetadata(md,0x100,25,sp+8,md+0x10)
python3 r399a_symrun.py 1002acb30 1002acd18            # 25 个 TypeLayout* 槽
python3 r396b_seq.py 1002acb1c 1002acb30 ; python3 r396b_seq.py 10002aad8 10002ab08    # 访问器 = swift_getSingletonMetadata 包装
python3 r326_dump.py 1002ada84 1002ae908 > r399a_body_btsv.txt ; rg -n 'ldrsw' r399a_body_btsv.txt   # 16 处 ldrsw，5 处 md=x22
python3 r399a_symrun.py 1001bf3c4 1001bf4f0            # Book 27 槽（FOV 待定项 A 的来源）
rg -n 'MetadataInitialization' /tmp/r380/swift_MetadataValues.h   # line 1927+ TypeContextDescriptorFlags / line 2010+ MetadataInitializationKind
rg -n 'emitCallToOutlinedCopy' -A 30 /tmp/irgen_dl/Outlining.cpp   # src-first / dest-second 的 ABI 依据
```

---

**附：两条主攻的闭合状态一览**

| 点名项 | 状态 |
|---|---|
| 未证实-3（`0x1002c7a18 → 0x1002c7504` 语义） | **闭合**：`0x1002c7504` = `BookSearchDraftField` VWT `+0x10` `initializeWithCopy`；`0x1002c7a18` = IRGen outlined copy 助手 `(src,dest)->dest`；`0x10002992c`=`String` outlined initializeWithCopy（md=`_$sSSN`）、`0x100029c5c`=泛型 outlined initializeWithCopy（VWT+0x10）、`0x100029998`=泛型 outlined initializeWithTake（VWT+0x20，**本 body 0 调用**） |
| 未证实-3 附带的 §未证实-2 复核 | **取值来源闭合**：x4 = `swift_getTypeByMangledNameInContext2(0x100b78748, 0x100987b98)` 的 metadata（记录 len=760）；**语义命名未证实** |
| 未证实-5（`BookTextSearchView` FOV + flags `0x10051`） | **flags bit16 闭合** = `MetadataInitialization=1 = SingletonMetadataInitialization`；**FOV 机制闭合**（Completion `0x1002acb30` → `swift_initStructMetadata(md,0x100,25,sp+8,md+0x10)`）；**25 字段表闭合**（FD 名字+类型全解）；**FOV 数值 20/25 闭合 + 5 个 size 待定**；**body 读点 idx 2/5/21/22/23 闭合** |
