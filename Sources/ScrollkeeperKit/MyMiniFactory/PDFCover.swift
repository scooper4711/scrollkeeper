import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Draws a PDF's first page as a cover: MyMiniFactory titles have no cover Scrollkeeper could fetch without asking
/// MyMiniFactory, but their PDF is on the device.
enum PDFCover {
    /// The longest side of the cover, in pixels.
    static let longestSide: CGFloat = 600

    /// A JPEG of the first page, or nil when the file isn't a PDF with a page.
    static func jpeg(of pdf: URL) -> Data? {
        guard let document = CGPDFDocument(pdf as CFURL), let page = document.page(at: 1) else { return nil }
        let box = page.getBoxRect(.cropBox)
        guard box.width > 0, box.height > 0 else { return nil }
        // A page stored turned (its Rotate entry) is drawn upright.
        let isTurned = abs(page.rotationAngle) % 180 == 90
        let upright = isTurned ? CGSize(width: box.height, height: box.width) : box.size
        let scale = longestSide / max(upright.width, upright.height)
        let size = CGSize(width: (upright.width * scale).rounded(), height: (upright.height * scale).rounded())
        guard let image = draw(page, upright: upright, size: size) else { return nil }
        return encode(image)
    }

    private static func draw(_ page: CGPDFPage, upright: CGSize, size: CGSize) -> CGImage? {
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.interpolationQuality = .high
        // The transform turns the page upright into a rect of its own size; it never scales up, so scale first.
        context.scaleBy(x: size.width / upright.width, y: size.height / upright.height)
        let rect = CGRect(origin: .zero, size: upright)
        context.concatenate(page.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(page)
        return context.makeImage()
    }

    private static func encode(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        let options = [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
