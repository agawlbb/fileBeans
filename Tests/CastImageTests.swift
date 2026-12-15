import XCTest
import UIKit
@testable import myFiles

final class CastImageTests: XCTestCase {
    func testZoomOutContainsTheWholePhotoInEachFixedTVFrame() {
        for size in [CGSize(width: 1000, height: 4000), CGSize(width: 6000, height: 1000)] {
            for aspect in [CastAspect.widescreen, .classic] {
                let minimum = CastFraming.minimumZoom(in: size, aspect: aspect)
                XCTAssertLessThan(minimum, 1)
                let contained = CastFraming(zoom: minimum, x: -20, y: 20).rect(in: size, aspect: aspect)
                XCTAssertEqual(contained.width / contained.height, aspect.ratio!, accuracy: 0.0001)
                XCTAssertLessThanOrEqual(contained.minX, 0.0001)
                XCTAssertLessThanOrEqual(contained.minY, 0.0001)
                XCTAssertGreaterThanOrEqual(contained.maxX, size.width - 0.0001)
                XCTAssertGreaterThanOrEqual(contained.maxY, size.height - 0.0001)
                XCTAssertEqual(contained.midX, size.width / 2, accuracy: 0.0001)
                XCTAssertEqual(contained.midY, size.height / 2, accuracy: 0.0001)
                XCTAssertEqual(min(contained.width / size.width, contained.height / size.height), 1, accuracy: 0.0001)
                XCTAssertEqual(CastFraming(zoom: 0).rect(in: size, aspect: aspect),
                               CastFraming(zoom: minimum).rect(in: size, aspect: aspect))
                XCTAssertEqual(CastFraming(zoom: 20).rect(in: size, aspect: aspect),
                               CastFraming(zoom: 8).rect(in: size, aspect: aspect))
            }
        }
    }
    func testCropRatioAndBoundsAtExtremePanAndZoom() {
        for size in [CGSize(width:4000,height:3000),CGSize(width:1000,height:4000)] {
            for aspect in [CastAspect.widescreen,.classic] {
                for zoom:CGFloat in [1,3,8] {
                    let rect = CastFraming(zoom:zoom,x:-20,y:20).rect(in:size,aspect:aspect)
                    XCTAssertEqual(rect.width/rect.height,aspect.ratio!,accuracy:0.0001)
                    XCTAssertGreaterThanOrEqual(rect.minX,0); XCTAssertGreaterThanOrEqual(rect.minY,0)
                    XCTAssertLessThanOrEqual(rect.maxX,size.width); XCTAssertLessThanOrEqual(rect.maxY,size.height)
                }
            }
        }
    }
    func testRenditionsRespectTVBoundsAndLeaveInputUntouched() {
        let input = UIGraphicsImageRenderer(size:CGSize(width:400,height:800)).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x:0,y:0,width:400,height:800))
        }
        let original = input.pngData()
        for aspect in CastAspect.allCases {
            for zoom in [CastFraming.minimumZoom(in: input.size, aspect: aspect), 1, 2, 8] {
                let output = CastImage.render(input,aspect:aspect,framing:CastFraming(zoom:zoom))
                XCTAssertLessThanOrEqual(output.size.width,1280); XCTAssertLessThanOrEqual(output.size.height,720)
                XCTAssertEqual(input.pngData(),original)
            }
        }
        XCTAssertEqual(CastFraming(zoom:8,x:0,y:0).rect(in:input.size,aspect:.fit),CGRect(origin:.zero,size:input.size))
    }

    func testContainedRenditionUsesBlackBarsForPortraitAndPanorama() throws {
        for size in [CGSize(width: 40, height: 80), CGSize(width: 160, height: 40)] {
            let input = UIGraphicsImageRenderer(size: size).image { context in
                UIColor.red.setFill(); context.fill(CGRect(origin: .zero, size: size))
            }
            for aspect in [CastAspect.widescreen, .classic] {
                let output = CastImage.render(input, aspect: aspect,
                    framing: CastFraming(zoom: CastFraming.minimumZoom(in: size, aspect: aspect)))
                let image = try XCTUnwrap(output.cgImage)
                let width = image.width, height = image.height
                var pixels = [UInt8](repeating: 0, count: width * height * 4)
                try pixels.withUnsafeMutableBytes { bytes in
                    let context = try XCTUnwrap(CGContext(data: bytes.baseAddress, width: width, height: height,
                        bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
                }
                let center = ((height / 2) * width + width / 2) * 4
                let bar = size.width < size.height ? (height / 2) * width * 4 : (width / 2) * 4
                XCTAssertGreaterThan(pixels[center], 240)
                XCTAssertEqual(Array(pixels[(bar)..<(bar + 3)]), [0, 0, 0])
            }
        }
    }
}
