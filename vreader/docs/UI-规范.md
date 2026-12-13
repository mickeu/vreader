# vreader UI 规范（2026-12-13 定）

> 全部 UI 单一来源。新增任何界面先读这一份。
> 玻璃 = 系统原生 Liquid Glass，不自己画替身。颜色 = 语义色，跟随系统明暗。

---

## 一、玻璃

| 元素 | 写法 |
|---|---|
| 大卡片、面板主体、底部栏 | `.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))` |
| 小按钮、圆钮、选中态色块 | `.glassEffect(.clear.interactive(), in: Circle())` |
| 弹卡片 | `.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))` |

**禁止**：
- 自己画 `Color.white.opacity(0.6)`
- `.background(.ultraThinMaterial)` 当玻璃
- `.preferredColorScheme(.light/.dark)` 锁定外观

**UIKit 桥接时**（GLOBAL.md 踩坑记录）：
- `UIVisualEffect` 是拷贝语义，改 `effect.tintColor` 无效 → 整块重设 `view.effect`
- 一个分区只挂一块玻璃，插最下层，行本身透明（每行各挂一块会有接缝）
- 整卡玻璃用 `layer.cornerRadius + cornerCurve = .continuous`，不要 `cornerConfiguration`

---

## 二、颜色（自适应深色）

| 用途 | 写法 |
|---|---|
| 主文字 | `Color.primary` / `UIColor.label` |
| 次要文字、说明 | `Color.secondary` / `UIColor.secondaryLabel` |
| 分割线、描边 | `Color.primary.opacity(0.15)` |
| 选择器底 | `Color.primary.opacity(0.08)` |
| 选中段底色 | `Color(uiColor: .tertiarySystemBackground)` |
| 阅读区背景 | `store.readerBackgroundColor(for: colorScheme)` |
| 阅读区文字 | `store.readerTextColor(for: colorScheme)` |

**禁止**写死白/黑。

---

## 三、设置页版式

### 主页面

```
字号    [A−]  30  [A+]        字体   系统  >
行距   [−]  默认  [+]        段间距 [−] 默认 [+]
边距   [●──────────] 9
```

- 字号、行距、段间距：左圆描边减号、中间数值、右圆描边加号
- 边距：滑块 + 两端圆描边加减号
- 「字体」「翻页」行：显示当前值，末尾 `>`
- **没有自动阅读**

### 圆描边按钮

```swift
Circle()
    .stroke(Color.primary.opacity(0.15), lineWidth: 1)
    .frame(width: 36, height: 36)
    .overlay { Text("−").font(.system(size: 18)) }
    .glassEffect(.clear.interactive(), in: Circle())
```

### 翻页方式卡片（弹出）
三项，不要「无效果」：
```
仿真    像翻书一样卷页
平移    左右滑动切换
滚动    上下连续阅读
```
选中项：浅色背景块 + 右侧 ✓

### 字体卡片（弹出，完整版）

```
字体                              ← 大标题居中
[系统] [衬线] [等宽]              ← 三段选择器，选中白底

中日韩字符间距           [开关]    ← 整行卡片
为中日韩字符增加额外字距，提升可读性。 ← .footnote + .secondary

[无] [简→繁] [繁→简]              ← 三段选择器
在简体与繁体之间转换中文文本。

本书的自定义设置          [开关]
所有书籍共用同一组设置。

预览
┌───────────────────────────┐
│ 敏捷的棕色狐狸跳过懒狗。      │     ← 跟随当前主题
│ 排版对舒适阅读很重要。        │
└───────────────────────────┘
```

---

## 四、底栏卡片

```
5% · 第 3 页 / 共 30 页              ← 百分比 + 页码
‹   第 26 章 肖师弟好久不见！   ›     ← 上/下章 + 章节标题
─────────────────────────
目录  笔记  设置  主题  AI          ← 工具条
```

- **没有 × 关闭键**，靠手势开关
- 玻璃：`.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))`

---

## 五、手势

| 动作 | 行为 |
|---|---|
| 单击中间（x∈[1/3,2/3], y∈[1/3,2/3]） | 开关底栏 |
| 单击左区（x<1/3） | 上一页 |
| 单击右区（x>2/3） | 下一页 |
| 任意位置拖动 | 翻页（>24pt 且横向占优） |
| 长按 | 选词 |

常量（来自目标 App 反汇编）：拖动取消点击阈值 **12pt**，翻页判定 **24pt**，横向判据 `|dy|*2/3 < |dx|`，同时识别**硬返回 false**。

---

## 六、翻页三种模式

**只做三种：仿真 / 平移 / 滚动。**

| 模式 | 实现 |
|---|---|
| 仿真 | `UIPageViewController(.pageCurl)` |
| 平移 | `UIPageViewController(.scroll)` |
| 滚动 | 连续滚动视图 |

**页面纸铺满整屏，文字用 inset 缩进到阅读区**（首行固定 120 点）。

---

## 七、阅读区几何

| 项 | 值 |
|---|---|
| 首行距屏幕顶 | **120 pt** |
| 左右边距 | 16 pt |
| 底部预留 | `ReaderBottomChrome.textBottomReserve` |
