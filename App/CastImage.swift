import UIKit

enum CastAspect: String, CaseIterable {
    case fit = "Fit", widescreen = "16:9", classic = "4:3"
    var ratio: CGFloat? { self == .fit ? nil : (self == .widescreen ? 16 / 9 : 4 / 3) }
}

struct CastFraming: Equatable {
    var zoom: CGFloat = 1
    var x: CGFloat = 0.5
    var y: CGFloat = 0.5

    func rect(in size: CGSize, aspect: CastAspect) -> CGRect {
        guard let ratio = aspect.ratio else { return CGRect(origin: .zero, size: size) }
        let scale = max(1, min(zoom, 8))
        var width = size.width, height = size.width / ratio
        if height > size.height { height = size.height; width = height * ratio }
        width /= scale; height /= scale
        return CGRect(x: min(max(0, x * size.width - width / 2), size.width - width),
                      y: min(max(0, y * size.height - height / 2), size.height - height),
                      width: width, height: height)
    }
}

enum CastImage {
    // UIKit drawing normalizes EXIF orientation without modifying the source.
    static func render(_ image: UIImage, aspect: CastAspect, framing: CastFraming) -> UIImage {
        let rect = framing.rect(in: image.size, aspect: aspect)
        let scale = min(1, min(1280 / rect.width, 720 / rect.height))
        let output = CGSize(width: max(1, floor(rect.width * scale)), height: max(1, floor(rect.height * scale)))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: output, format: format).image { context in
            UIColor.black.setFill(); context.fill(CGRect(origin: .zero, size: output))
            image.draw(in: CGRect(x: -rect.minX * scale, y: -rect.minY * scale,
                                  width: image.size.width * scale, height: image.size.height * scale))
        }
    }
}

struct CastSource {
    let connection: Connection
    let source: String
    let path: String
    let revision: String?
}
