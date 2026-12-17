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

（以下各节随分析结论追加）
