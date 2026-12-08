import AppKit
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let width = Int(arguments[1])!
let height = Int(arguments[2])!
let output = URL(fileURLWithPath: arguments[3])
let header = width == 3840
let bounds = CGRect(x: 0, y: 0, width: width, height: height)
let colourSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmap = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
    space: colourSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!
NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)

func colour(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 255) / 255,
        green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255,
        alpha: alpha
    )
}

func drawGradient(_ stops: [(CGFloat, CGFloat)]) {
    let gradient = CGGradient(
        colorsSpace: colourSpace,
        colors: stops.map { colour(0x040a10, alpha: $0.1).cgColor } as CFArray,
        locations: stops.map { $0.0 }
    )!
    bitmap.drawLinearGradient(
        gradient, start: CGPoint(x: 0, y: height), end: .zero, options: []
    )
}

drawGradient(header
    ? [(0, 0.28), (0.24, 0.04), (0.36, 0.08), (0.45, 0.84), (0.56, 0.84), (0.68, 0.06), (0.88, 0.04), (1, 0.28)]
    : [(0, 0.28), (0.22, 0.04), (0.37, 0.08), (0.44, 0.84), (0.57, 0.84), (0.69, 0.06), (0.88, 0.04), (1, 0.28)]
)

func hook(size: CGFloat) -> NSAttributedString {
    let line = NSMutableAttributedString()
    let style: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: .black),
        .foregroundColor: colour(0xf2faff),
        .kern: -size * 0.023,
    ]
    line.append(NSAttributedString(string: "DJ the ", attributes: style))
    line.append(NSAttributedString(string: "Wave", attributes: style.merging([
        .foregroundColor: colour(0x79f7e0),
    ]) { _, accent in accent }))
    return line
}

let idealSize: CGFloat = header ? 305 : 226
let safeLineWidth: CGFloat = header ? 1510 : 1000
let naturalWidth = hook(size: idealSize).size().width
let line = hook(size: idealSize * min(1, safeLineWidth / naturalWidth))
let size = line.size()
line.draw(at: CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))

let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, bitmap.makeImage()!, nil)
precondition(CGImageDestinationFinalize(destination))
