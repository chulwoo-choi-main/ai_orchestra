// 앱 아이콘을 그린다. 사용법: swift icon.swift 출력.png
import AppKit
let size = 1024
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func color(_ r: Double, _ g: Double, _ b: Double) -> CGColor { CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1) }
func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ c: CGColor) {
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil))
    ctx.setFillColor(c)
    ctx.fillPath()
}
box(100, 100, 824, 824, 186, color(24, 92, 78))
// 상세페이지
box(470, 230, 270, 520, 28, color(214, 232, 222))
for (y, w) in [(440.0, 150.0), (390, 190), (340, 120)] { box(530, y, w, 22, 11, color(120, 163, 146)) }
// 세로 영상
box(285, 285, 300, 520, 40, color(255, 255, 255))
ctx.move(to: CGPoint(x: 392, y: 455)); ctx.addLine(to: CGPoint(x: 392, y: 635)); ctx.addLine(to: CGPoint(x: 520, y: 545)); ctx.closePath()
ctx.setFillColor(color(240, 122, 60)); ctx.fillPath()
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
