// Draws the app icon (original art in the app's colours): swift scripts/make-app-icon.swift <output.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

func color(_ hex: Int) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255,
                                            CGFloat(hex & 255) / 255, 1])!
}

context.setFillColor(color(0x202023))
context.fill(CGRect(x: 0, y: 0, width: side, height: side))

// Three rising bars.
context.setFillColor(color(0x4B8CFF))
for (index, height) in [230, 340, 470].enumerated() {
    let bar = CGRect(x: 212 + index * 220, y: 200, width: 160, height: height)
    context.addPath(CGPath(roundedRect: bar, cornerWidth: 36, cornerHeight: 36, transform: nil))
    context.fillPath()
}

// The trend above them.
context.setStrokeColor(color(0xF2CA63))
context.setFillColor(color(0xF2CA63))
context.setLineWidth(48)
context.setLineCap(.round)
context.setLineJoin(.round)
let points = [CGPoint(x: 232, y: 560), CGPoint(x: 452, y: 690), CGPoint(x: 582, y: 645), CGPoint(x: 792, y: 824)]
context.addLines(between: points)
context.strokePath()
context.fillEllipse(in: CGRect(x: 792 - 52, y: 824 - 52, width: 104, height: 104))

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(url.path)") }
