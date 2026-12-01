#if DEBUG || LAUDER_HOUSE_LIGHTING_PREVIEW
  import CryptoKit
  import Foundation
  import Metal
  import RealityKit

  /// Shared bounded linear-HDR upload for the two authored lighting previews.
  enum BakedIndirectTexture {
    struct Definition: Decodable, Sendable {
      let file: String
      let size: [Int]
      let format: String
      let origin: String
      let colourSpace: String
      let uvOrigin: String
      let radianceBakedColorIncluded: Bool
      let bytes: Int
      let sha256: String

      func validate(file expected: String) throws {
        guard ["room-comparison-indirect.rgba16f", "house-indirect.rgba16f"].contains(expected),
          file == expected && size == [512, 512] && format == "rgba16Float"
            && origin == "top-left" && colourSpace == "scene-linear" && uvOrigin == "bottom-left"
            && radianceBakedColorIncluded && bytes == 2_097_152
            && sha256.count == 64 && sha256.allSatisfy(\.isHexDigit)
        else { throw SpriteAtlas.Failure.invalid("bounded indirect-radiance map") }
      }
    }

    static func validate(_ data: Data, definition: Definition) throws {
      try definition.validate(file: definition.file)
      guard data.count == definition.bytes else {
        throw SpriteAtlas.Failure.invalid("indirect texture byte count")
      }
      let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
      guard hash == definition.sha256 else {
        throw SpriteAtlas.Failure.invalid("indirect texture hash")
      }
      let valid = data.withUnsafeBytes { raw in
        stride(from: 0, to: raw.count, by: 2).allSatisfy { offset in
          let bits = UInt16(
            littleEndian: raw.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
          let value = Float16(bitPattern: bits)
          return value.isFinite && value >= 0
        }
      }
      guard valid else {
        throw SpriteAtlas.Failure.invalid("indirect texture nonfinite/negative value")
      }
    }

    @MainActor
    static func load(_ definition: Definition, bundle: Bundle, expectedFile: String) async throws
      -> TextureResource
    {
      try definition.validate(file: expectedFile)
      let file = definition.file as NSString
      guard
        let url = bundle.url(
          forResource: file.deletingPathExtension, withExtension: file.pathExtension),
        let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue()
      else { throw SpriteAtlas.Failure.invalid("missing indirect texture or Metal device") }
      let data = try Data(contentsOf: url)
      try validate(data, definition: definition)
      let low = try LowLevelTexture(
        descriptor: .init(
          pixelFormat: .rgba16Float, width: 512, height: 512, textureUsage: [.shaderRead]))
      guard let command = queue.makeCommandBuffer(),
        let upload = data.withUnsafeBytes({
          device.makeBuffer(bytes: $0.baseAddress!, length: $0.count)
        }),
        let blit = command.makeBlitCommandEncoder()
      else { throw SpriteAtlas.Failure.invalid("indirect texture upload allocation") }
      blit.copy(
        from: upload, sourceOffset: 0, sourceBytesPerRow: 512 * 8, sourceBytesPerImage: data.count,
        sourceSize: .init(width: 512, height: 512, depth: 1), to: low.replace(using: command),
        destinationSlice: 0, destinationLevel: 0, destinationOrigin: .init(x: 0, y: 0, z: 0))
      blit.endEncoding()
      await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        command.addCompletedHandler { _ in continuation.resume() }
        command.commit()
      }
      guard command.status == .completed else {
        throw SpriteAtlas.Failure.invalid("indirect texture GPU upload failed")
      }
      let result = try await TextureResource(from: low)
      guard result.width == 512 && result.height == 512 && result.mipmapLevelCount == 1,
        result.textureType == .type2D
      else { throw SpriteAtlas.Failure.invalid("indirect texture allocation") }
      return result
    }
  }
#endif
