#if canImport(UIKit)
import UIKit

/// The persisted texture vocabulary. Keeping it independent from the picker
/// lets every reader surface share one deterministic renderer.
enum ReaderPaperTexture: String, CaseIterable, Identifiable {
    case solid, paper, linen, parchment, bookPaper, kraftPaper, cottonPaper, mist, sand, wood, silk, image

    var id: String { rawValue }
}

/// Rasterizes procedural paper once per color/appearance key. A pattern UIImage
/// is cheap for UIKit and Core Text to repeat while pages scroll or turn.
enum ReaderPaperTextureRenderer {
    // `NSCache` is thread-safe but not `Sendable`, and a static needs to be
    // one under Swift 6. Wrapping the reference keeps the type check quiet
    // without adding any locking the cache already does itself.
    private struct CacheBox: @unchecked Sendable {
        let cache = NSCache<NSString, UIImage>()
    }
    private static let cacheBox = CacheBox()
    private static var cache: NSCache<NSString, UIImage> { cacheBox.cache }
    private static let lock = NSLock()

    static func background(base: UIColor, texture: ReaderPaperTexture, brightness: Double, isDark: Bool) -> UIColor {
        guard texture != .solid, texture != .image else {
            return base.withAlphaComponent(CGFloat(brightness))
        }
        return UIColor(patternImage: image(base: base, texture: texture, brightness: brightness, isDark: isDark))
    }

    static func image(base: UIColor, texture: ReaderPaperTexture, brightness: Double, isDark: Bool) -> UIImage {
        let key = cacheKey(base: base, texture: texture, brightness: brightness, isDark: isDark)
        lock.lock()
        defer { lock.unlock() }
        if let image = cache.object(forKey: key as NSString) { return image }
        let image = render(base: base, texture: texture, brightness: brightness, isDark: isDark)
        cache.setObject(image, forKey: key as NSString)
        return image
    }

    private static func cacheKey(base: UIColor, texture: ReaderPaperTexture, brightness: Double, isDark: Bool) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        base.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return "\(texture.rawValue)-\(Int(red * 255))-\(Int(green * 255))-\(Int(blue * 255))-\(Int(brightness * 1000))-\(isDark)"
    }

    private static func render(base: UIColor, texture: ReaderPaperTexture, brightness: Double, isDark: Bool) -> UIImage {
        let size = CGSize(width: 256, height: 256)
        return UIGraphicsImageRenderer(size: size).image { renderer in
            let context = renderer.cgContext
            let rect = CGRect(origin: .zero, size: size)
            base.withAlphaComponent(CGFloat(brightness)).setFill()
            context.fill(rect)
            let pigment = isDark ? UIColor.white : UIColor.black
            let warmPigment = isDark ? UIColor.white : UIColor.brown

            func dot(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ alpha: CGFloat, _ color: UIColor = pigment) {
                color.withAlphaComponent(alpha).setFill()
                context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
            func lineGrid(step: CGFloat, alpha: CGFloat) {
                pigment.withAlphaComponent(alpha).setStroke()
                context.setLineWidth(0.35)
                for value in stride(from: CGFloat(0), through: 256, by: step) {
                    context.move(to: CGPoint(x: value, y: 0)); context.addLine(to: CGPoint(x: value, y: 256))
                    context.move(to: CGPoint(x: 0, y: value)); context.addLine(to: CGPoint(x: 256, y: value))
                }
                context.strokePath()
            }
            func lcgNoise(count: Int, alpha: CGFloat, color: UIColor) {
                var state: UInt32 = 0x00011DC7
                for _ in 0..<count {
                    state = 0x0019660D &* state &+ 0x3C6EF35F
                    let x = CGFloat(state & 0xff)
                    state = 0x0019660D &* state &+ 0x3C6EF35F
                    let y = CGFloat(state & 0xff)
                    dot(x, y, 0.45, alpha, color)
                }
            }
            func sharedScatter(style: ReaderPaperTexture) {
                var xState = 13
                var yState = 29
                let factor: CGFloat = style == .mist ? 0.85 : 0.42
                let alpha: CGFloat = isDark ? 0.020 : 0.035
                for _ in 0..<18 {
                    let x = CGFloat(xState) / 113 * 256
                    let y = CGFloat(yState) / 127 * 256
                    switch style {
                    case .mist:
                        UIColor.white.withAlphaComponent(alpha * factor).setFill()
                        context.fillEllipse(in: CGRect(x: x - 31, y: y - 20, width: 62, height: 40))
                    case .sand:
                        dot(x, y, 2.5, alpha * factor, warmPigment)
                        dot(x + 5, y + 3, 0.8, alpha * factor * 1.7, warmPigment)
                    case .wood:
                        warmPigment.withAlphaComponent(alpha * factor * 2).setStroke()
                        context.setLineWidth(0.8)
                        context.move(to: CGPoint(x: 0, y: y))
                        context.addCurve(to: CGPoint(x: 256, y: y), control1: CGPoint(x: 85, y: y - 9), control2: CGPoint(x: 170, y: y + 9))
                        context.strokePath()
                    case .silk:
                        UIColor.white.withAlphaComponent(alpha * factor * 2).setStroke()
                        context.setLineWidth(0.65)
                        context.move(to: CGPoint(x: x - 40, y: 0))
                        context.addLine(to: CGPoint(x: x + 120, y: 256))
                        context.strokePath()
                    default: break
                    }
                    xState = (xState + 71) % 113
                    yState = (yState + 47) % 127
                }
            }

            switch texture {
            case .solid, .image:
                break
            case .paper:
                for x in stride(from: CGFloat(12), through: 256, by: 24) {
                    for y in stride(from: CGFloat(12), through: 256, by: 24) { dot(x, y, 0.55, isDark ? 0.020 : 0.035) }
                }
            case .linen:
                lineGrid(step: 3, alpha: isDark ? 0.025 : 0.045)
                lcgNoise(count: 720, alpha: isDark ? 0.018 : 0.028, color: pigment)
            case .parchment:
                lineGrid(step: 4, alpha: isDark ? 0.014 : 0.025)
            case .bookPaper:
                lcgNoise(count: 1000, alpha: isDark ? 0.018 : 0.030, color: warmPigment)
                warmPigment.withAlphaComponent(isDark ? 0.012 : 0.022).setStroke()
                context.setLineWidth(0.35)
                for y in stride(from: CGFloat(3), through: 256, by: 5) { context.move(to: CGPoint(x: 0, y: y)); context.addLine(to: CGPoint(x: 256, y: y)) }
                context.strokePath()
            case .kraftPaper:
                lcgNoise(count: 1500, alpha: isDark ? 0.020 : 0.045, color: warmPigment)
            case .cottonPaper:
                lcgNoise(count: 850, alpha: isDark ? 0.016 : 0.026, color: pigment)
                for x in stride(from: CGFloat(8), through: 256, by: 17) { dot(x, CGFloat((Int(x) * 37) % 256), 1.1, isDark ? 0.012 : 0.020, warmPigment) }
            case .mist, .sand, .wood, .silk:
                sharedScatter(style: texture)
            }
        }
    }
}
#endif
