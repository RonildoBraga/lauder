import CryptoKit
import Foundation
import Testing

/// Inspect the actual packaged images, independently of exporter and runtime validation.
struct SceneSpriteAssetTests {
  private struct Atlas: Decodable {
    struct Page: Decodable {
      let file: String
      let size: [Int]
      let sha256: String
    }
    let version: Int
    let pages: [Page]
    let rgba8BaseBytes: Int
  }

  @Test func allSceneSpriteFamiliesPreserveTheirPayloadsAndStayWithinTheDevelopmentBudget() throws {
    let families = [
      (name: "mannequin-atlas", version: 2, budget: 32 * 1024 * 1024),
      (name: "sentry-atlas", version: 2, budget: 64 * 1024 * 1024),
      (name: "house-sprites", version: 1, budget: 32 * 1024 * 1024),
    ]
    var basenames: [String] = []
    var combinedBytes = 0
    for family in families {
      let manifest = try #require(Bundle.main.url(forResource: family.name, withExtension: "json"))
      let atlas = try JSONDecoder().decode(Atlas.self, from: Data(contentsOf: manifest))
      #expect(atlas.version == family.version)
      try #require(!atlas.pages.isEmpty)
      basenames.append(family.name + ".json")
      var bytes = 0
      for (index, page) in atlas.pages.enumerated() {
        #expect(page.file == "\(family.name)-\(index).png")
        try #require(page.size.count == 2 && page.size.allSatisfy { 0 < $0 && $0 <= 2048 })
        basenames.append(page.file)
        let name = (page.file as NSString).deletingPathExtension
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "png"))
        let data = try Data(contentsOf: url)
        try #require(data.count >= 33)
        #expect(data.prefix(8) == Data([137, 80, 78, 71, 13, 10, 26, 10]))
        #expect(data[12..<16] == Data("IHDR".utf8))
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #expect(digest == page.sha256, "Xcode must preserve each generated PNG's encoded bytes")
        let header = Array(data[16..<24])
        let dimensions = stride(from: 0, to: 8, by: 4).map { start in
          header[start..<(start + 4)].reduce(0) { ($0 << 8) | Int($1) }
        }
        #expect(dimensions == page.size)
        bytes += page.size[0] * page.size[1] * 4
      }
      #expect(bytes == atlas.rgba8BaseBytes && bytes <= family.budget)
      combinedBytes += bytes
    }
    #expect(Set(basenames.map { $0.lowercased() }).count == basenames.count)
    #expect(combinedBytes <= 112 * 1024 * 1024)
  }
}
