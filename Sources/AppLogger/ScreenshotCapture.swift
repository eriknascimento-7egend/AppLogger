import Foundation
#if canImport(UIKit)
import UIKit

enum ScreenshotCapture {
    /// Snapshot of the key window, downscaled + JPEG-compressed to keep uploads small.
    @MainActor
    static func jpeg(maxDimension: CGFloat = 1200, quality: CGFloat = 0.5) -> Data? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
            ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }
                .first

        guard let window, window.bounds.width > 0 else { return nil }

        let bounds = window.bounds
        let scale = min(1, maxDimension / max(bounds.width, bounds.height))
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { _ in
            window.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: false)
        }
        return image.jpegData(compressionQuality: quality)
    }
}
#endif
