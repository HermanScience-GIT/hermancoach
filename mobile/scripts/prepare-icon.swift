import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let original = root.appendingPathComponent("Design/Conversation-to-Action/Herman-Coach-256.png")
let output = root.appendingPathComponent("HermanCoach/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
guard let input = CGImageSourceCreateWithURL(original as CFURL, nil),
      let source = CGImageSourceCreateImageAtIndex(input, 0, nil) else { fatalError("Approved icon is missing") }
// Resample the approved complete bitmap. The face and composition are never
// redrawn. The 1024 output is an upscale of the supplied 256-pixel master.
let variants: [(String, Int, String, String)] = [
    ("iphone", 40, "20x20", "2x"), ("iphone", 60, "20x20", "3x"),
    ("iphone", 58, "29x29", "2x"), ("iphone", 87, "29x29", "3x"),
    ("iphone", 80, "40x40", "2x"), ("iphone", 120, "40x40", "3x"),
    ("iphone", 120, "60x60", "2x"), ("iphone", 180, "60x60", "3x"),
    ("ios-marketing", 1024, "1024x1024", "1x")
]
var images: [[String: String]] = []
for (idiom, pixels, points, scale) in variants {
    let filename = "Herman-Coach-\(pixels).png"
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
        bytesPerRow: pixels * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    let rectangle = CGRect(x: 0, y: 0, width: pixels, height: pixels)
    context.fill(rectangle)
    context.interpolationQuality = .high
    context.draw(source, in: rectangle)
    let destination = CGImageDestinationCreateWithURL(output.appendingPathComponent(filename) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Icon PNG encoding failed") }
    images.append(["idiom": idiom, "filename": filename, "size": points, "scale": scale])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: output.appendingPathComponent("Contents.json"))
print("Prepared approved icon variants, including an opaque 1024-pixel upscale.")
