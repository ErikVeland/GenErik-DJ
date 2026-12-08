import AppKit
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
let source = URL(fileURLWithPath: arguments[1])
let output = URL(fileURLWithPath: arguments[2])
let height = Int(arguments[3])!
let bands = try JSONDecoder().decode([[Double]].self, from: Data(contentsOf: source))
let period = bands[0].count
let width = period * 2
let colourSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmap = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
    space: colourSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
)!

func colour(_ hex: UInt32) -> CGColor {
    CGColor(
        red: CGFloat((hex >> 16) & 255) / 255,
        green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255,
        alpha: 1
    )
}

let bounds = CGRect(x: 0, y: 0, width: width, height: height)
let background = CGGradient(
    colorsSpace: colourSpace,
    colors: [colour(0x06171a), colour(0x04090d), colour(0x090e15)] as CFArray,
    locations: [0, 0.5, 1]
)!
bitmap.drawLinearGradient(background, start: .zero, end: CGPoint(x: 0, y: height), options: [])

func drawBand(_ band: [Double], centre: CGFloat, scale: CGFloat, ink: UInt32) {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0, y: centre + band[0] * scale))
    for x in 1...width {
        path.addLine(to: CGPoint(x: CGFloat(x), y: centre + band[x % period] * scale))
    }
    for x in stride(from: width, through: 0, by: -1) {
        path.addLine(to: CGPoint(x: CGFloat(x), y: centre - band[x % period] * scale))
    }
    path.closeSubpath()
    bitmap.addPath(path)
    bitmap.setFillColor(colour(ink))
    bitmap.fillPath()
}

let header = height == 1646
let upper = CGFloat(height) * (header ? 0.647 : 0.682)
let lower = CGFloat(height) * (header ? 0.346 : 0.306)
drawBand(bands[0], centre: upper, scale: CGFloat(height) * 0.267, ink: 0x3b5668)
drawBand(bands[0], centre: upper, scale: CGFloat(height) * 0.222, ink: 0x8ba6b9)
drawBand(bands[0], centre: upper, scale: CGFloat(height) * 0.119, ink: 0xb9cbd8)
drawBand(bands[1], centre: lower, scale: CGFloat(height) * 0.240, ink: 0x24565d)
drawBand(bands[1], centre: lower, scale: CGFloat(height) * 0.190, ink: 0x5db0ad)
drawBand(bands[1], centre: lower, scale: CGFloat(height) * 0.098, ink: 0x8ee2d6)

let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, bitmap.makeImage()!, nil)
precondition(CGImageDestinationFinalize(destination))
