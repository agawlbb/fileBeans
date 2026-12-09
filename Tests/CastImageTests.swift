import XCTest
import UIKit
@testable import myFiles

final class CastImageTests: XCTestCase {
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
            let output = CastImage.render(input,aspect:aspect,framing:CastFraming(zoom:2))
            XCTAssertLessThanOrEqual(output.size.width,1280); XCTAssertLessThanOrEqual(output.size.height,720)
            XCTAssertEqual(input.pngData(),original)
        }
        XCTAssertEqual(CastFraming(zoom:8,x:0,y:0).rect(in:input.size,aspect:.fit),CGRect(origin:.zero,size:input.size))
    }
}
