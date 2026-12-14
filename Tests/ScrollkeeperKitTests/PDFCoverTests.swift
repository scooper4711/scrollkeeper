import Foundation
import ImageIO
@testable import ScrollkeeperKit
import Testing

@Suite struct PDFCoverTests {
    private let folder = TemporaryDirectory()

    /// A one-page PDF written by hand, so that its page can carry a Rotate entry, which Core Graphics can't write.
    private func pdf(rotate: Int) throws -> URL {
        let objects = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 400] /Rotate \(rotate) /Contents 4 0 R >>",
            "<< /Length 0 >>\nstream\n\nendstream"
        ]
        var text = "%PDF-1.4\n"
        var offsets: [Int] = []
        for (index, object) in objects.enumerated() {
            offsets.append(text.utf8.count)
            text += "\(index + 1) 0 obj\n\(object)\nendobj\n"
        }
        let table = text.utf8.count
        text += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
        text += offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
        text += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(table)\n%%EOF\n"
        let url = folder.url.appending(path: "page-\(rotate).pdf")
        try Data(text.utf8).write(to: url)
        return url
    }

    private func size(of jpeg: Data) throws -> (width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        return (width, height)
    }

    @Test func anUprightPageGivesAnUprightCoverOfTheLongestSide() throws {
        let jpeg = try #require(PDFCover.jpeg(of: try pdf(rotate: 0)))
        let cover = try size(of: jpeg)
        #expect(cover.width == 450 && cover.height == 600)
    }

    @Test func aTurnedPageIsDrawnUpright() throws {
        let jpeg = try #require(PDFCover.jpeg(of: try pdf(rotate: 90)))
        let cover = try size(of: jpeg)
        #expect(cover.width == 600 && cover.height == 450)
    }
}
