// Purpose: 卷曲背页组件 —— 把「正页快照 + 镜像背页」做成控制器，供宿主在
// 卷起时使用。
//
// 证据（字段名逐字取自 __TEXT 0x1009b3040 起的字符串区）：
//   EPUBPageController   : curlSnapshot / frontPreview / onSnapshotReady /
//                          snapshotPending / appearancePending / isOnScreen /
//                          renderGeneration / curlPresentationActive
//   EPUBBackPageController: front / mirror
//   页宿主协调器          : usesCustomBackside / nativeCornerPreviewCancelled
//
// 本文件不臆造快照时机：`snapshotPending` 只在真正发出一次快照请求时置位，
// 同一时刻只允许一个请求在飞；`onSnapshotReady` 是完成回调，背页在它到达
// 之前保持整页纸色而不是空白。
//
// @coordinates-with: JingyeBackPageController.swift, JingyePagedHost.swift

#if canImport(UIKit)
import UIKit

/// The three snapshot flags the reference keeps on an EPUB page, packaged so
/// a page can answer "am I ready to be curled?" without the host knowing how
/// the raster is produced.
@MainActor
final class JingyePageSnapshot {

    /// The last raster produced for this page. The reference's `curlSnapshot`.
    private(set) var curlSnapshot: UIImage?
    /// The leaf-sized stand-in that covers a page while it renders. `frontPreview`.
    private(set) var frontPreview: UIImage?
    /// Completion of the in-flight request. `onSnapshotReady`.
    var onSnapshotReady: ((UIImage?) -> Void)?
    /// A request is in flight; a second one is refused rather than stacked.
    private(set) var snapshotPending = false
    /// The page has been asked to appear and has not finished laying out.
    private(set) var appearancePending = false
    /// Bumped on every render so a late snapshot from an older render is
    /// recognised as stale instead of painted over a newer page.
    private(set) var renderGeneration: Int = 0

    /// Whether this page can be curled with a real back face right now.
    var isCurlReady: Bool { !snapshotPending && !appearancePending && curlSnapshot != nil }

    func beginAppearance() {
        appearancePending = true
    }

    func endAppearance() {
        appearancePending = false
    }

    /// Clears the raster and invalidates anything in flight. Called whenever
    /// the page's content changes; the reference has one such entry per render.
    func invalidate() {
        renderGeneration += 1
        curlSnapshot = nil
        frontPreview = nil
        snapshotPending = false
    }

    /// Requests one rasterisation of `view`. Refused while a request is in
    /// flight — the caller retries from `onSnapshotReady`, which is how the
    /// reference avoids stacking renders on a page that is still painting.
    func requestSnapshot(of view: UIView, scale: CGFloat = 0, completion: ((UIImage?) -> Void)? = nil) {
        guard !snapshotPending else { return }
        snapshotPending = true
        let generation = renderGeneration
        let bounds = view.bounds
        guard bounds.width >= 1, bounds.height >= 1 else {
            snapshotPending = false
            completion?(nil)
            onSnapshotReady?(nil)
            return
        }
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true
        if scale > 0 { format.scale = scale }
        let image = UIGraphicsImageRenderer(bounds: bounds, format: format).image { context in
            view.layer.render(in: context.cgContext)
        }
        // Rendering is synchronous here: `layer.render(in:)` finishes before it
        // returns, so the pending flag is cleared in the same turn rather than
        // left to a callback that could be dropped.
        snapshotPending = false
        guard generation == renderGeneration else {
            completion?(nil)
            onSnapshotReady?(nil)
            return
        }
        curlSnapshot = image
        completion?(image)
        onSnapshotReady?(image)
    }

    /// The leaf that stands in for a page whose raster is not ready yet, so a
    /// curl never shows a hole. Follows `frontPreview` in the reference.
    func makeFrontPreview(background: UIColor, size: CGSize) -> UIImage {
        if let frontPreview, frontPreview.size == size { return frontPreview }
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            background.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        frontPreview = image
        return image
    }
}

/// Owns the back face while a page is curled. One per in-flight transition;
/// the reference's `usesCustomBackside` / `nativeCornerPreviewCancelled` pair
/// is the same idea — a custom back side is either used or explicitly given up.
@MainActor
final class JingyeCurlBacksideCoordinator {

    private(set) var back: JingyeBackPageController?
    private(set) var usesCustomBackside = false
    private(set) var nativeCornerPreviewCancelled = false

    /// Prepares the back face for `front`. The snapshot comes from the front
    /// page's own `JingyePageSnapshot`; a page without one still curls, but
    /// with a paper-coloured back rather than the mirrored text.
    func prepare(
        front: UIViewController,
        snapshot: JingyePageSnapshot?,
        dimming: CGFloat
    ) -> JingyeBackPageController {
        let controller = JingyeBackPageController(front: front)
        controller.loadViewIfNeeded()
        if let image = snapshot?.curlSnapshot {
            controller.apply(snapshot: image)
            usesCustomBackside = true
        } else if let preview = snapshot?.frontPreview {
            // 快照还没到时用页面大小的 `frontPreview` 替身盖上背页，卷起不露洞。
            // 依据：A 栏〈卷曲状态机·补证51〉见证表（EPUBPageController 的
            // curlSnapshot / frontPreview / onSnapshotReady 三字段协同）。
            controller.apply(snapshot: preview)
            usesCustomBackside = false
        } else {
            usesCustomBackside = false
        }
        controller.setDimming(dimming)
        back = controller
        nativeCornerPreviewCancelled = false
        return controller
    }

    /// 快照晚到：把图补进当前背页并转为正式自定义背页（`usesCustomBackside`）。
    /// 依据：A 栏〈卷曲状态机·补证51〉见证表 /〈卷曲状态机·补证5〉
    /// `onSnapshotReady` 到达 → `curlSnapshot = 新图`。
    func attach(snapshot: UIImage?) {
        guard let image = snapshot, let back else { return }
        back.apply(snapshot: image)
        usesCustomBackside = true
    }

    /// The reference abandons the custom back side when the gesture is
    /// cancelled and lets UIKit draw its own corner preview instead.
    func cancelCustomBackside() {
        nativeCornerPreviewCancelled = true
        usesCustomBackside = false
        back = nil
    }

    func release() {
        back = nil
        usesCustomBackside = false
        nativeCornerPreviewCancelled = false
    }
}

#endif
