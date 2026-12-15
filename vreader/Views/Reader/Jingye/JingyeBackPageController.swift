// Purpose: 卷曲翻到背面时读者看到的那张纸。
//
// 证据：EPUBBackPageController 的字段区只有两个名字 —— `front` 与 `mirror`。
// 也就是说系统把正页卷起来时，背面不是重新渲染一遍正文，而是把正页的
// 快照镜像过来（文字左右翻转，像透过纸背看到），front 指向正页控制器，
// mirror 是镜像层。字段名逐字取自 __TEXT 0x1009b3040 起的字符串区。
//
// 正页侧对应字段：curlSnapshot / frontPreview / onSnapshotReady（EPUBPageController）
// 与 usesCustomBackside / nativeCornerPreviewCancelled（页宿主协调器）。
//
// @coordinates-with: JingyePagedHost.swift, EPUBPagingEngine.swift

#if canImport(UIKit)
import UIKit

/// The sheet a reader sees while a page is mid-curl.
///
/// `front` stays weak: the pager owns the page controller, and a back page
/// that kept it alive would pin a leaf the pager is about to recycle.
@MainActor
final class JingyeBackPageController: UIViewController {

    private(set) weak var front: UIViewController?
    /// The mirrored copy of the front page's rasterisation.
    private let mirror = UIImageView()

    init(front: UIViewController) {
        self.front = front
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = front?.view.backgroundColor ?? .clear
        view.isOpaque = true
        mirror.contentMode = .scaleAspectFill
        mirror.frame = view.bounds
        mirror.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        // Mirroring is what makes the leaf read as paper: the type shows
        // through from the back, not the right way round.
        mirror.transform = CGAffineTransform(scaleX: -1, y: 1)
        view.addSubview(mirror)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        mirror.frame = view.bounds
    }

    /// Hands over the front page's snapshot. Called from the page controller's
    /// `onSnapshotReady`, which is where the reference publishes it.
    func apply(snapshot: UIImage?) {
        mirror.image = snapshot
    }

    /// Slight darkening of the back face, so a curl does not read as a bright
    /// card sliding over the text. Tied to NO light value: the reference keeps
    /// a separate `nightCurlDimmingAlpha` for the dark theme, so the day value
    /// is applied here and the night one is left to the caller.
    func setDimming(_ alpha: CGFloat) {
        mirror.alpha = 1 - max(0, min(alpha, 1))
    }
}

#endif
