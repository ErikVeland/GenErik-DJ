import AppKit
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let width = Int(arguments[1])!
let height = Int(arguments[2])!
let output = URL(fileURLWithPath: arguments[3])
let markURL = URL(fileURLWithPath: arguments[4])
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

let playheadX = bounds.midX.rounded()
bitmap.setFillColor(colour(0x00d8bb, alpha: 0.44).cgColor)
bitmap.fill(CGRect(x: playheadX - 1, y: 0, width: 2, height: bounds.height))

let markSource = CGImageSourceCreateWithURL(markURL as CFURL, nil)!
let mark = CGImageSourceCreateImageAtIndex(markSource, 0, nil)!
let markSize: CGFloat = header ? 722 : 544
let markCentre: CGFloat = header ? 2281 : 1197
let markBounds = CGRect(
    x: markCentre - markSize / 2, y: bounds.midY - markSize / 2,
    width: markSize, height: markSize
)
bitmap.saveGState()
bitmap.clip(to: markBounds, mask: mark)
bitmap.setFillColor(colour(0x8ae5df, alpha: 0.37).cgColor)
bitmap.fill(markBounds)
bitmap.restoreGState()

func drawHookLine(_ text: String, size: CGFloat, ink: UInt32, centre: CGFloat) {
    let line = NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: .black),
        .foregroundColor: colour(ink),
        .kern: -size * 0.03,
    ])
    let size = line.size()
    let textCentre = bounds.midX - (header ? 102 : 70)
    line.draw(at: CGPoint(x: textCentre - size.width / 2, y: centre - size.height / 2))
}

let spacing: CGFloat = header ? 143 : 111
drawHookLine("DJ the", size: header ? 365 : 275, ink: 0xf2faff, centre: bounds.midY + spacing)
drawHookLine("Wave", size: header ? 412 : 316, ink: 0x79f7e0, centre: bounds.midY - spacing)

let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, bitmap.makeImage()!, nil)
precondition(CGImageDestinationFinalize(destination))
