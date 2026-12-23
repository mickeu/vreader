#if canImport(UIKit)
import UIKit

/// The three actionable regions shared by every reader surface.
/// `Equatable` so the resolution can be asserted directly in unit tests.
enum ReaderTapRegion: Equatable {
    case previous
    case toggleChrome
    case next
}

/// Resolves a tap into the reader's three columns: the left third turns back,
/// the right third turns forward, and the whole centre column toggles the
/// chrome. The column runs the full height on purpose — capping it vertically
/// left a dead band in the middle of the page, and any control that wants that
/// touch should claim it in its own view rather than have the reader swallow
/// it silently.
func readerTapRegion(at point: CGPoint, in bounds: CGRect) -> ReaderTapRegion? {
    guard bounds.width > 0, bounds.height > 0 else { return nil }

    // 静页阅读的手势口径：单击只开关底栏/设置卡片（不分区域，两侧不再有
    // 单击翻页）。翻页只由左右滑动（平移 / 仿真）与长按选字承担。
    return .toggleChrome
}

/// 平移分页（UIPageViewController 样式）的左右三分区：左/右三分之一翻页，
/// 中间开关底栏。原项目 paged 口径；卷曲/静页仍走 `readerTapRegion`。
func slideTapRegion(at point: CGPoint, in bounds: CGRect) -> ReaderTapRegion? {
    guard bounds.width > 0, bounds.height > 0 else { return nil }
    let third = bounds.width / 3
    if point.x < third { return .previous }
    if point.x > bounds.width - third { return .next }
    return .toggleChrome
}

/// Dispatches a resolved reader command through the existing notification API.
///
/// `isPaged` keeps the legacy scroll-mode contract: a scrolling surface has no
/// page-turn columns at all, so a side tap is inert there and only the centre
/// column toggles the chrome. Paged surfaces get the left/right turn columns.
func postReaderTapRegion(at point: CGPoint, in bounds: CGRect, isPaged: Bool = true) {
    switch readerTapRegion(at: point, in: bounds) {
    case .previous:
        if isPaged {
            NotificationCenter.default.post(name: .readerPreviousPage, object: nil)
        }
    case .toggleChrome:
        // Historical notification name retained for compatibility: this is now
        // emitted by a single tap in the center region, never by a double tap.
        NotificationCenter.default.post(name: .readerContentDoubleTapped, object: nil)
    case .next:
        if isPaged {
            NotificationCenter.default.post(name: .readerNextPage, object: nil)
        }
    case nil:
        break
    }
}

/// A tap recognizer that yields all drags to the reader's native paging and
/// scroll recognizers: any movement past 12 pt fails it, so a drag never ends
/// up reported as a tap.
final class ReaderPagingTapGestureRecognizer: UIGestureRecognizer {
    private static let tapCancellationDistance: CGFloat = 12

    private var startPoint: CGPoint?
    private var isDragging = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard state == .possible, let touch = touches.first, startPoint == nil else { return }
        startPoint = touch.location(in: view)
        isDragging = false
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let startPoint else { return }
        let point = touch.location(in: view)
        let moved = max(abs(point.x - startPoint.x), abs(point.y - startPoint.y))

        if moved > Self.tapCancellationDistance {
            isDragging = true
            state = .failed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard !touches.isEmpty else {
            state = .failed
            resetTracking()
            return
        }
        state = isDragging ? .failed : .ended
        resetTracking()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .cancelled
        resetTracking()
    }

    override func reset() {
        super.reset()
        resetTracking()
    }

    private func resetTracking() {
        startPoint = nil
        isDragging = false
    }
}

/// 章界横滑判定：照抄静页阅读 0x100438da8（手势 ended 后按整笔位移、速度与
/// 几何量分类），且只在停在章首页右滑 / 章末页左滑时返回换章方向
/// （+1 下一章、-1 上一章），其余返回 nil。
enum ReaderChapterSwipe {
    static func boundaryDirection(
        translation: CGPoint,
        velocity: CGPoint,
        geometry: CGFloat,
        index: Int,
        pageCount: Int
    ) -> Int? {
        guard pageCount > 0, abs(translation.x) > abs(translation.y) else { return nil }
        let length = hypot(translation.x, translation.y)
        let threshold: CGFloat = abs(translation.y) < 180
            ? max(geometry * 0.05, 22)
            : max(geometry * 0.04, 18)
        guard length >= threshold else { return nil }
        guard abs(velocity.x) * 0.8 <= abs(translation.x) else { return nil }
        guard !(abs(translation.y) < 80 && translation.x * velocity.x < 0) else { return nil }
        let delta = translation.x > 0 ? -1 : 1
        if delta > 0, index == pageCount - 1 { return 1 }
        if delta < 0, index == 0 { return -1 }
        return nil
    }
}

/// Preserves paging exclusivity while letting a deliberate selection press win.
final class SimultaneousGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        // 单击（开关底栏卡片）必须和分页 pan / WKWebView 内部手势共存：此前
        // tap+pan 返回 false，卷曲 pager 的 pan 先识别时会把点击取消，底栏卡片
        // 永远点不出来。滑动时 tap 自身在 12pt 移动后就会 failed，不会误触。
        return true
    }
}
#endif
