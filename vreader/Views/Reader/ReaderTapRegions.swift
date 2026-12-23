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

/// 只观察「页面上有没有手指」的被动识别器。
///
/// UIPageViewController 常在手指按下、系统 pan 还没进入 `.began` 的那一拍
/// 向数据源要邻居页；那一刻按识别器状态判不出读者手势，章边滑动会被当成
/// UIKit 的空闲查询。它只记录手指此刻是否在页上以及这次触摸何时按下，
/// 从不改变自己或别的手势的识别结果（始终保持 `.possible`）。
final class ReaderTouchProbeRecognizer: UIGestureRecognizer {
    private struct Track {
        let beganAt: CFAbsoluteTime
        let start: CGPoint
        var current: CGPoint
    }

    /// 每根活动手指各自的按下时刻与位移。必须按根计：多指时抬起一根不能
    /// 让其余手指被当成「已抬手」。
    private var tracks: [ObjectIdentifier: Track] = [:]
    private var lastBeganAt: CFAbsoluteTime = 0
    /// 最近一次拖动结束时最后一根手指的横向位移：只给抬手后 0.15s 内到达的
    /// 邻居查询用，更早的旧值不许再当方向（否则上一笔滑动会把下一笔翻页判反）。
    private var lastDragX: CGFloat = 0
    private var lastDragEndAt: CFAbsoluteTime = 0
    /// 保持 delegate 强引用：系统分页 pan 识别时会取消别的手势，没有同时
    /// 识别 delegate 探针会被 touchesCancelled、位移清空。
    private var observerDelegate: SimultaneousGestureDelegate?

    var isTouching: Bool { !tracks.isEmpty }
    var trackCount: Int { tracks.count }
    /// 最晚按下那根手指的起止点（诊断日志用）。
    var newestTrackStartX: CGFloat {
        var newest: Track?
        for track in tracks.values where newest == nil || track.beganAt >= newest!.beganAt { newest = track }
        return newest?.start.x ?? -1
    }
    var newestTrackCurrentX: CGFloat {
        var newest: Track?
        for track in tracks.values where newest == nil || track.beganAt >= newest!.beganAt { newest = track }
        return newest?.current.x ?? -1
    }

    /// 活动手指里最晚按下的时刻；落座之前按下的触摸不算新一轮章界手势。
    var lastTouchBeganAt: CFAbsoluteTime {
        if !tracks.isEmpty { return tracks.values.map(\.beganAt).max() ?? lastBeganAt }
        return lastBeganAt
    }

    /// 手指相对按下点的横向位移：绝对值最大的一根活动手指；抬手后返回最后
    /// 一次拖动的最终位移。章界换章只看它（朝外为负/正），不读任何系统 pan。
    /// 只取「最晚按下的那根手指」的位移：另一根搭在屏幕上/旧手指的位移
    /// 不能用来判方向（多指时取最大位移会把停留手指的漂移当本笔方向）。
    var dragTranslationX: CGFloat {
        guard !tracks.isEmpty else {
            return CFAbsoluteTimeGetCurrent() - lastDragEndAt <= 0.15 ? lastDragX : 0
        }
        var newest: Track?
        for track in tracks.values {
            if newest == nil || track.beganAt >= newest!.beganAt { newest = track }
        }
        guard let track = newest else { return 0 }
        return track.current.x - track.start.x
    }

    static func passive() -> ReaderTouchProbeRecognizer {
        let probe = ReaderTouchProbeRecognizer(target: nil, action: nil)
        probe.cancelsTouchesInView = false
        probe.delaysTouchesBegan = false
        probe.delaysTouchesEnded = false
        let observer = SimultaneousGestureDelegate()
        probe.observerDelegate = observer
        probe.delegate = observer
        return probe
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        let now = CFAbsoluteTimeGetCurrent()
        lastBeganAt = now
        lastDragX = 0
        lastDragEndAt = 0
        for touch in touches {
            let point = touch.location(in: view)
            tracks[ObjectIdentifier(touch)] = Track(beganAt: now, start: point, current: point)
            DiagLog.write("DIAG probeBegan x=\(Int(point.x)) y=\(Int(point.y)) n=\(tracks.count)")
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            guard var track = tracks[id] else { continue }
            track.current = touch.location(in: view)
            tracks[id] = track
        }
        lastDragX = dragTranslationX
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            let id = ObjectIdentifier(touch)
            if var track = tracks[id] {
                track.current = touch.location(in: view)
                let dx = track.current.x - track.start.x
                if abs(dx) > abs(lastDragX) { lastDragX = dx }
                tracks.removeValue(forKey: id)
            }
        }
        lastDragEndAt = CFAbsoluteTimeGetCurrent()
        for touch in touches {
            DiagLog.write("DIAG probeEnd x=\(Int(touch.location(in: view).x)) dx=\(Int(lastDragX)) left=\(tracks.count)")
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in touches {
            tracks.removeValue(forKey: ObjectIdentifier(touch))
        }
        lastDragX = 0
        lastDragEndAt = 0
    }

    override func reset() {
        super.reset()
        tracks.removeAll()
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
