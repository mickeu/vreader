# 静页阅读反汇编取证 · TXT 阅读宿主结构 补证23

分析对象：`/tmp/txtr/Payload/txt-reader.app/txt-reader`（iOS arm64，vaddr = `0x100000000 + fileoff`）。全量反汇编 `/tmp/txtr/full.asm`（漏终 `ret 0xd65f03c0`）。函数边界唯一来源 `/tmp/txtr/r176_fstarts.json`。承接：`TXT-阅读宿主结构-补证22.md` §四 未证实 1–7。

> 状态（草稿，逐条写入中）：第 428 轮 A 支
> 落盘路径 `/var/minis/shared/vreader-re/TXT-阅读宿主结构-补证23.md`
> 本轮脚本前缀 `r428a_`，全部放 `/tmp/txtr/`。

## 一、结论汇总

（草稿占位：四条点名条目结论表，逐条完成后填入）

## 二、逐条证据

### 2.1 条目 1：`LibraryTXTFilter` / `ReaderBackgroundCropGeometry` 描述符的被请求面 —— 换口径重扫

（草稿占位）

### 2.2 条目 2：`AnonymousContextDescriptorFlags`（hasMangledName）的读者

（草稿占位）

### 2.3 条目 3：628 vs 629 的 1 条差异复现

（草稿占位）

### 2.4 条目 4：89 个 private 类型属性的强推断规则复核

（草稿占位）

## 三、更正

（草稿占位）

## 四、未证实

（草稿占位）

## 五、本轮新脚本清单

（草稿占位）

（报告草稿 · 第 428 轮 A 支 · 补证23）
