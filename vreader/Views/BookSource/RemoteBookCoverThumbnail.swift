import SwiftUI

/// Fixed-size thumbnail for remote shelf rows. The clipped frame limits the
/// rendered work even when the source URL does not support resize parameters.
struct RemoteBookCoverThumbnail: View {
    let coverURL: String?
    let title: String

    var body: some View {
        Group {
            if let coverURL, let url = URL(string: coverURL) {
                AsyncImage(url: url, transaction: Transaction(animation: nil)) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .empty:
                        ProgressView()
                    case .failure:
                        fallback
                    @unknown default:
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: 44, height: 64)
        .background(Color.secondary.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityHidden(true)
    }

    private var fallback: some View {
        ZStack {
            Color.accentColor.opacity(0.18)
            Text(String(title.prefix(1)))
                .font(.headline)
                .foregroundStyle(Color.accentColor)
        }
    }
}
