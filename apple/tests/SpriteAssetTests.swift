import CryptoKit
import Foundation
import Testing

struct SpriteAssetTests {
  private struct Atlas: Decodable {
    struct Page: Decodable {
      let file: String
      let size: [Int]
      let sha256: String
    }
    let version: Int
    let pages: [Page]
  }

  @Test func bundledSpritePagesPreserveTheValidatedPNGBytesAndDimensions() throws {
    let manifest = try #require(
      Bundle.main.url(forResource: "mannequin-atlas", withExtension: "json"))
    let atlas = try JSONDecoder().decode(Atlas.self, from: Data(contentsOf: manifest))
    #expect(atlas.version == 2 && !atlas.pages.isEmpty)
    for (index, page) in atlas.pages.enumerated() {
      #expect(page.file == "mannequin-atlas-\(index).png")
      let name = (page.file as NSString).deletingPathExtension
      let url = try #require(Bundle.main.url(forResource: name, withExtension: "png"))
      let data = try Data(contentsOf: url)
      #expect(data.prefix(8) == Data([137, 80, 78, 71, 13, 10, 26, 10]))
      let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
      #expect(digest == page.sha256, "build-time image conversion must preserve the atlas payload")
      try #require(data.count >= 33)
      #expect(data[12..<16] == Data("IHDR".utf8))
      let header = Array(data[16..<24])
      let dimensions = stride(from: 0, to: 8, by: 4).map { start in
        header[start..<(start + 4)].reduce(0) { ($0 << 8) | Int($1) }
      }
      #expect(dimensions == page.size)
      #expect(dimensions.allSatisfy { 0 < $0 && $0 <= 2048 })
    }
  }
}
