# PDF 与 Markdown 补证 19：`0x10002d448` 的 56 字节捕获块字段解码 + `EbookPreviewView` 实例创建链（第 185 轮）

> 轮次：185。素材：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64 Mach-O，基址 0x100000000，vaddr = 0x100000000 + fileoff）、`/tmp/txtr/full.asm`、`/tmp/txtr/r176_fstarts.json`（函数边界唯一可信来源）、`/tmp/txtr/fieldmd.txt`、`/tmp/txtr/r171_fixups.pkl` + `r175_macho.py`。
> 上游：`PDF与Markdown-补证18.md`（重点：2.2 `_ContiguousArrayStorage<BookNoteGroup>`、2.4 `0x10002d448` 的身份、4.x EbookPreviewView 引用全景、6 节「未证实 A/B」）。
> 本轮两件主攻：(1) `0x10002d448` 的 56 字节捕获块逐字段含义（走 `__swift5_fieldmd` FieldRecord 解字段名/类型/偏移）；(2) `EbookPreviewView` 实例创建链（0x10005c9b4 → 0x1000601f4 → 0x1000b7a60 及兄弟）。

（流式落盘：先写骨架，逐节补结论。）

## 0. 结论速览

1. **【更正 · 关键】FieldDescriptor 的实测布局不是「头 0x18 + 记录 12 B = [名][类型][flags]」，而是「头 0x14 + 记录 12 B = [+0] mangled 类型 rel / [+4] 字段名 rel / [+8] flags」**。依据：EbookReaderView 的 FieldDescriptor `0x100aa3018`（NumFields=70）按此布局解出 70/70 个可读标识符字段名（`book`、`_settings`、`onProgressChange`、`onOpened`、…、`_themeRevision`），类型字全部落在 `__TEXT,__swift5_typeref` 的符号化记录上（`yyc`、`ySbc`、`[02]…`）。同一布局在 PageCurlReaderView（`0x100aaa474`）上复现：记录 0 的名字字在 `0x100aaa48c`，rel 指向 `0x100a99107` = 原文 `pageMode`（与 `EPUB-完整实现-补证20.md` §2.7 记的「第 1 条名字落在 0x100a99107」**同一地址**，即该轮实际读到的是每条的**第 2 个字**，把 flags 当成了类型）。这一条同时解释了补证 20 §2.8 的 5 处「类型串与跨度矛盾」——那是**错位一格的假矛盾**（详见 §2.5）。
2. **`0x10002d448` 的 `ldrsw x8,[x0,#0xcc]`（x0=EbookReaderView 元数据）对应字段向量下标 47**：（`(0xcc − 0x10)/4 = 0xbc/4 = 47`）⇒ **EbookReaderView 第 47 号字段 = `_searchReturnWindow`**（`@State var searchReturnWindow` 的存储属性，类型 = `State<X>`，`X` 为 56 B 结构体）。70 个字段名已全解（§2.3）。
3. **元数据侧证实「偏移向量静态为 0」**：EbookReaderView 的类型上下文描述符 = `0x1009d7d74`（name `0x10097ba50` = "EbookReaderView"，accessor `0x1000a1a40`，Fields rel `0x000cb294` → `0x100aa3018`，NumFields `0x46`=70，FieldOffsetVectorOffset `2`）；其元数据模板在 `0x100b6e810`（kind `0x200` = Struct，+0x08 rebase → 描述符），**+0x10 起 70 个 u32 全为 0**。⇒ 该结构体的字段字节偏移不是静态常量，而是运行时由 `swift_getSingletonMetadata`（stubmap 实证：`0x100976eec = swift_getSingletonMetadata`，被共享访问器 thunk `0x10002aad8` 尾调）完成布局后写入。**所以「第 47 号字段的字节偏移」不能从静态镜像直接读出，必须按 70 个字段类型逐个算布局**（§2.6 给出已算出的结果与两种交叉验证）。

## 1. 方法

（待填）

## 2. `0x10002d448` 的 56 字节捕获块：字段解码

（待填）

## 3. `EbookPreviewView` 实例创建链

（待填）

## 4. 未证实

（待填）
