// The logo: a paper lunch bag with an apple peeking out. Draws the iPhone icon
// and writes the Android vector files from the same shapes. Run from the iOS
// folder: swift tools/icon.swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// (color, path) on a 108x108 canvas, drawn in order. Paths use only M, L, C, Z.
let shapes: [(String, String)] = [
    // apple, behind the bag
    ("#E5484D", "M66,27 C70,23 78,26 77,35 C77,42 72,48 66,46 C60,48 55,42 55,35 C54,26 62,23 66,27 Z"),
    ("#FFFFFF", "M70,30 C72,30 74,32 74,35 C72,34 70,33 70,30 Z"),
    ("#2FA24C", "M65,26 C65,20 70,17 76,18 C75,23 71,26 65,26 Z"),
    // bag
    ("#E8B77A", "M32,44 L76,44 L79,83 C79,86 77,88 74,88 L34,88 C31,88 29,86 29,83 Z"),
    ("#D9A263", "M67,44 L76,44 L79,83 C79,86 77,88 74,88 L71,88 Z"),
    // folded top
    ("#C98F52", "M31,36 L35,33 L39,36 L43,33 L47,36 L51,33 L55,36 L59,33 L63,36 L67,33 L71,36 L75,33 L77,36 L77,47 L31,47 Z"),
    ("#B37A40", "M31,47 L77,47 L77,50 L31,50 Z"),
    // heart
    ("#FFFFFF", "M53,77 C46,72 41,68 41,63 C41,59 44,57 47,57 C50,57 52,59 53,61 C54,59 56,57 59,57 C62,57 65,59 65,63 C65,68 60,72 53,77 Z"),
]
let background = "#0B66E4"

func color(_ hex: String) -> CGColor {
    let v = Int(hex.dropFirst(), radix: 16)!
    return CGColor(srgbRed: CGFloat(v >> 16) / 255, green: CGFloat((v >> 8) & 255) / 255,
                   blue: CGFloat(v & 255) / 255, alpha: 1)
}

func path(_ data: String) -> CGPath {
    let result = CGMutablePath()
    let tokens = data.replacingOccurrences(of: ",", with: " ").split(separator: " ").map(String.init)
    var i = 0
    func point() -> CGPoint {
        defer { i += 2 }
        let letters = CharacterSet.letters
        return CGPoint(x: Double(tokens[i].trimmingCharacters(in: letters))!,
                       y: Double(tokens[i + 1].trimmingCharacters(in: letters))!)
    }
    while i < tokens.count {
        switch tokens[i].first! {
        case "M": result.move(to: point())
        case "L": result.addLine(to: point())
        case "C":
            let a = point(), b = point(), end = point()
            result.addCurve(to: end, control1: a, control2: b)
        default: result.closeSubpath(); i += 1
        }
    }
    return result
}

/// `art` is how large the drawing is compared with the canvas.
func png(_ file: String, size: Int, art: CGFloat) {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(color(background))
    ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    // Measure from the top like Android, and grow the drawing about its own middle.
    let unit = CGFloat(size) / 108
    ctx.translateBy(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
    ctx.scaleBy(x: unit * art, y: -unit * art)
    ctx.translateBy(x: -54, y: -53)
    for (hex, data) in shapes {
        ctx.setFillColor(color(hex))
        ctx.addPath(path(data))
        ctx.fillPath()
    }
    let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: file) as CFURL,
                                              UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(out))
}

func vector(_ file: String, dp: Int, art: Double, withBackground: Bool) throws {
    var xml = """
    <!-- Made by tools/icon.swift in the iOS project. Do not edit by hand. -->
    <vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="\(dp)dp" android:height="\(dp)dp" android:viewportWidth="108" android:viewportHeight="108">

    """
    if withBackground {
        xml += "    <path android:fillColor=\"\(background)\" android:pathData=\"M0,0h108v108H0z\" />\n"
    }
    xml += "    <group android:pivotX=\"54\" android:pivotY=\"53\" android:translateY=\"1\" android:scaleX=\"\(art)\" android:scaleY=\"\(art)\">\n"
    for (hex, data) in shapes { xml += "        <path android:fillColor=\"\(hex)\" android:pathData=\"\(data)\" />\n" }
    xml += "    </group>\n</vector>\n"
    try xml.write(toFile: file, atomically: true, encoding: .utf8)
}

let assets = "LunchBuddy/Assets.xcassets"
png("\(assets)/AppIcon.appiconset/icon.png", size: 1024, art: 1.2)
png("\(assets)/Logo.imageset/logo.png", size: 384, art: 1.2)
let res = NSHomeDirectory() + "/AndroidStudioProjects/LunchBuddy/app/src/main/res"
// Android masks the icon to a circle or squircle, so the drawing sits smaller there.
try vector("\(res)/drawable/ic_launcher_foreground.xml", dp: 108, art: 0.82, withBackground: false)
try vector("\(res)/mipmap-anydpi/ic_launcher.xml", dp: 48, art: 1.1, withBackground: true)
