# EPUB 完整实现 · 补证 29：292 未证实 9 条逐条攻（脚本前缀 r302_）

- 轮次：第 302 轮（EPUB 补证 29）
- 主二进制：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（arm64，13,414,976 B，vaddr = 0x100000000 + fileoff）
- 函数边界：只用 `/tmp/txtr/r176_fstarts.json`
- 前序：`EPUB-完整实现-补证28.md`（292，未证实 1–6）、`补证27.md`（283）

（草稿占位，本轮结论随做随追加。）

## 进行中

- 主攻 1：126 调用点 vs 125 Incomplete 差值
- 主攻 2：0x1001ce9bc / 0x1001ccb88 / 0x100029a38
- 主攻 3：TextAnnotation 用哪个 JSONEncoder；[String:String] 用途
- 主攻 4：usesTXTSpacing 默认值
- 主攻 5：需 dyld shared cache 的项（写清理由，标不可证）
