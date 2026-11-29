import CoreGraphics
import Foundation
import ImageIO

/// Lossless screenshot decoding/cropping. Coordinates and RGBA rows use a top-left origin.
@main
private struct ProbePixels {
  struct Failure: Error { let message: String }

  static func main() {
    do { try run() } catch {
      FileHandle.standardError.write(Data("ProbePixels: \(error)\n".utf8))
      exit(1)
    }
  }

  static func run() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    guard args.count == 3 || args.count == 6 else {
      throw Failure(
        message: "input.png output-prefix --info | input.png output-prefix x y width height")
    }
    let input = URL(fileURLWithPath: args[0])
    let prefix = URL(fileURLWithPath: args[1])
    let jsonURL = URL(fileURLWithPath: prefix.path + ".json")
    let rgbaURL = URL(fileURLWithPath: prefix.path + ".rgba")
    guard !FileManager.default.fileExists(atPath: jsonURL.path),
      !FileManager.default.fileExists(atPath: rgbaURL.path),
      let source = CGImageSourceCreateWithURL(input as CFURL, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int,
      width > 0, height > 0, width <= 16_384, height <= 16_384
    else { throw Failure(message: "invalid input or output already exists") }
    var record: [String: Any] = [
      "version": 1, "imageSize": [width, height],
      "origin": "top-left", "format": "RGBA8", "colourSpace": "sRGB",
    ]
    if args.count == 3 {
      guard args[2] == "--info" else { throw Failure(message: "expected --info") }
    } else {
      let values = args.dropFirst(2).compactMap(Int.init)
      guard values.count == 4 else { throw Failure(message: "integer crop required") }
      let x = values[0]
      let y = values[1]
      let w = values[2]
      let h = values[3]
      guard x >= 0, y >= 0, w > 0, h > 0, w <= width, h <= height,
        x <= width - w, y <= height - h, w * h <= 32_000_000,
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
        let crop = image.cropping(to: CGRect(x: x, y: y, width: w, height: h)),
        let colourSpace = CGColorSpace(name: CGColorSpace.sRGB)
      else { throw Failure(message: "crop outside image or undecodable pixels") }
      var bytes = [UInt8](repeating: 0, count: w * h * 4)
      try bytes.withUnsafeMutableBytes { buffer in
        guard
          let context = CGContext(
            data: buffer.baseAddress, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4, space: colourSpace,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue
              | CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Failure(message: "RGBA context unavailable") }
        context.interpolationQuality = .none
        context.setBlendMode(.copy)
        context.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))
      }
      try Data(bytes).write(to: rgbaURL, options: .atomic)
      record["crop"] = values
      record["rowBytes"] = w * 4
      record["bytes"] = bytes.count
      record["rgbaFile"] = rgbaURL.lastPathComponent
    }
    try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
      .write(to: jsonURL, options: .atomic)
  }
}
