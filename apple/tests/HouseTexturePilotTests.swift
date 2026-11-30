#if DEBUG
  import Foundation
  import RealityKit
  import Testing
  import UIKit
  import simd

  @testable import Lauder

  @MainActor
  struct HouseTexturePilotTests {
    @Test func actualPresentationMatchesTheCheckedBakeAndRecordsTheFinalStairTransform() throws {
      let environment = EnvironmentPresentation()
      let actual = environment.houseTextureSnapshot
      let url = try #require(
        Bundle.main.url(forResource: "house-pilot-geometry", withExtension: "json"),
        "The pilot needs its checked native geometry snapshot before validation")
      let checked = try JSONDecoder().decode(
        HouseTexturePilot.Snapshot.self, from: Data(contentsOf: url))
      #expect(actual.version == 1 && checked.version == actual.version)
      #expect(!actual.boxes.isEmpty && actual.boxes == checked.boxes)
      #expect(Set(actual.boxes.map(\.id)).count == actual.boxes.count)
      #expect(actual.boxes.map(\.id) == actual.boxes.map(\.id).sorted())
      #expect(Set(actual.boxes.map(\.kind)) == ["floor", "base", "wall", "mark", "stair", "tread"])

      let ramp = try #require(actual.boxes.first { $0.kind == "stair" })
      #expect(ramp.id.hasPrefix("environment.stairs.0."))
      let source = try #require(DungeonLayout.stairs.first { $0.id == 0 })
      let rise =
        DungeonLayout.level(source.to).elevation - DungeonLayout.level(source.from).elevation
      let horizontal = source.end - source.start
      let q = simd_quatf(
        vector: SIMD4(ramp.rotation[0], ramp.rotation[1], ramp.rotation[2], ramp.rotation[3]))
      let direction = q.act([0, 0, ramp.size[2]])
      #expect(simd_distance(direction, SIMD3(horizontal.x, rise, horizontal.y)) < 0.00001)
      #expect(abs(ramp.position[0] - (source.start.x + source.end.x) / 2) < 0.00001)
      #expect(abs(ramp.position[2] - (source.start.y + source.end.y) / 2) < 0.00001)
      #expect(actual.boxes.filter { $0.kind == "tread" }.count == 13)
      #expect(
        !actual.boxes.contains {
          $0.id.hasPrefix("environment.stairs.1.") || $0.id.hasPrefix("environment.tread.1.")
        })
    }

    @Test func subdivisionKeepsAllOriginalExteriorAreaAndAddsNoInternalFaces() throws {
      let size = SIMD3<Float>(40, 0.18, 40)
      let entity = ModelEntity(mesh: .generateBox(size: size), materials: [])
      entity.name = "environment.ground.1.inside"
      entity.position = [-2, -0.1, -2]
      let tracked = HouseTexturePilot.Tracked(entity: entity, size: size, colour: [0.4, 0.3, 0.2])
      let pieces = HouseTexturePilot.pieces([tracked])
      #expect(pieces.contains(where: \.painted) && pieces.contains { !$0.painted })
      var area: Double = 0
      var minimum = SIMD3<Float>(repeating: .infinity)
      var maximum = SIMD3<Float>(repeating: -.infinity)
      for piece in pieces {
        let data = try buffers(HouseTexturePilot.descriptor(piece, faces: nil, page: nil))
        for p in data.positions {
          minimum = simd_min(minimum, p)
          maximum = simd_max(maximum, p)
          #expect((0..<3).allSatisfy { abs(p[$0]) <= size[$0] / 2 + 0.00001 })
        }
        for t in stride(from: 0, to: data.indices.count, by: 3) {
          let a = data.positions[Int(data.indices[t])]
          let b = data.positions[Int(data.indices[t + 1])]
          let c = data.positions[Int(data.indices[t + 2])]
          let cross = simd_cross(b - a, c - a)
          #expect(simd_length(cross) > 0)
          area += Double(simd_length(cross)) / 2
          // Every triangle must lie on one of the source box's six outer planes.
          // An interior partition plane cannot satisfy this independent test.
          let plane = (0..<3).first { axis in
            abs(abs(a[axis]) - size[axis] / 2) < 0.00001
              && abs(b[axis] - a[axis]) < 0.00001
              && abs(c[axis] - a[axis]) < 0.00001
          }
          let axis = try #require(plane, "A subdivision introduced an internal face")
          #expect(cross[axis] * a[axis] > 0, "All surviving faces retain outward winding")
        }
      }
      #expect(simd_distance(minimum, -size / 2) < 0.00001)
      #expect(simd_distance(maximum, size / 2) < 0.00001)
      let x = Double(size.x)
      let y = Double(size.y)
      let z = Double(size.z)
      let expectedArea = 2 * (x * y + x * z + y * z)
      #expect(abs(area - expectedArea) < 0.002)
    }

    @Test func continuousShellKeepsExteriorAndCapsLiveWithDisjointRoomFacingTextures() throws {
      let building = DungeonLayout.buildingBounds
      let size = SIMD3<Float>(building.maximum.x - building.minimum.x, 2.52, 0.3)
      let cases: [(String, Float, SIMD3<Float>)] = [
        ("north", building.minimum.y - size.z / 2, [0, 0, 1]),
        ("south", building.maximum.y + size.z / 2, [0, 0, -1]),
      ]
      let page = HouseTexturePilot.Page(file: "synthetic.png", width: 128, height: 128, sha256: "")
      let faces = (0..<6).map { HouseTexturePilot.Face(rect: [8 + $0 * 12, 12 + $0 * 8, 9, 7]) }
      func triangles(_ data: SpriteMeshBuffers) -> [(
        points: Set<SIMD3<Float>>, normal: SIMD3<Float>
      )] {
        stride(from: 0, to: data.indices.count, by: 3).map { t in
          let a = data.positions[Int(data.indices[t])]
          let b = data.positions[Int(data.indices[t + 1])]
          let c = data.positions[Int(data.indices[t + 2])]
          return (Set([a, b, c]), simd_normalize(simd_cross(b - a, c - a)))
        }
      }
      for (name, z, inward) in cases {
        let entity = ModelEntity(mesh: .generateBox(size: size), materials: [])
        entity.name = "environment.wall-top.ground.synthetic-\(name)"
        entity.position = [(building.minimum.x + building.maximum.x) / 2, 1.54, z]
        let tracked = HouseTexturePilot.Tracked(
          entity: entity, size: size, colour: [0.58, 0.55, 0.46])
        let pieces = HouseTexturePilot.pieces([tracked])
        try #require(pieces.contains(where: \.painted) && pieces.contains { !$0.painted })
        for piece in pieces {
          let expected = triangles(
            try buffers(HouseTexturePilot.descriptor(piece, faces: nil, page: nil)))
          let selected = HouseTexturePilot.paintedFaces(piece)
          var painted: [(points: Set<SIMD3<Float>>, normal: SIMD3<Float>)] = []
          if !selected.isEmpty {
            let mesh = try buffers(
              HouseTexturePilot.descriptor(piece, faces: faces, page: page, include: selected))
            painted = triangles(mesh)
            #expect(mesh.uvs.allSatisfy { $0.x > 0 && $0.y > 0 })
          }
          let liveMesh = try buffers(
            HouseTexturePilot.descriptor(
              piece, faces: nil, page: nil, include: Set(0..<6).subtracting(selected)))
          let live = triangles(liveMesh)
          #expect(liveMesh.uvs.allSatisfy { $0 == .zero })
          if piece.painted {
            #expect(selected == (name == "north" ? Set([4]) : Set([5])))
            #expect(
              painted.count == 2 && painted.allSatisfy { simd_dot($0.normal, inward) > 0.999 })
            #expect(live.allSatisfy { simd_dot($0.normal, inward) < 0.999 })
            for normal: SIMD3<Float> in [[0, 1, 0], [0, -1, 0], [1, 0, 0], -inward] {
              #expect(
                live.contains { simd_dot($0.normal, normal) > 0.999 },
                "Caps and exterior stay live-lit")
            }
          } else {
            #expect(selected.isEmpty && painted.isEmpty, "The neighbouring room stays live-lit")
          }
          // Compare the two actual face-subset buffers with the piece's full outer
          // triangulation: exactly one owner per triangle, with no lost geometry.
          let combined = (painted + live).map(\.points)
          #expect(combined.count == expected.count)
          #expect(Set(combined).count == combined.count)
          #expect(Set(combined) == Set(expected.map(\.points)))
        }
      }
    }

    @Test func actualMeshUVsMapEachPhysicalFaceToItsTopDownAtlasRectangle() throws {
      let size = SIMD3<Float>(2, 4, 6)
      let entity = ModelEntity(mesh: .generateBox(size: size), materials: [])
      entity.name = "environment.ground.1.inside"
      entity.position = [-2, 0, -1.5]
      let tracked = HouseTexturePilot.Tracked(entity: entity, size: size, colour: [0.4, 0.3, 0.2])
      let pieces = HouseTexturePilot.pieces([tracked])
      try #require(pieces.count == 1 && pieces[0].painted)
      let rects = (0..<6).map { [7 + $0 * 12, 19 + $0 * 8, 9, 11] }
      let faces = rects.map { HouseTexturePilot.Face(rect: $0) }
      let page = HouseTexturePilot.Page(file: "synthetic.png", width: 128, height: 128, sha256: "")
      let data = try buffers(HouseTexturePilot.descriptor(pieces[0], faces: faces, page: page))
      // Atlas face order is +X, -X, +Y, -Y, +Z, -Z. Corners are stated in
      // physical source-box coordinates, independently of the descriptor's axes table.
      let corners: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] = [
        ([1, 0, 0], [1, 2, 3], [1, -2, -3]),
        ([-1, 0, 0], [-1, 2, -3], [-1, -2, 3]),
        ([0, 1, 0], [-1, 2, -3], [1, 2, 3]),
        ([0, -1, 0], [-1, -2, 3], [1, -2, -3]),
        ([0, 0, 1], [-1, 2, 3], [1, -2, 3]),
        ([0, 0, -1], [1, 2, -3], [-1, -2, -3]),
      ]
      for (face, value) in corners.enumerated() {
        let (normal, topLeft, bottomRight) = value
        let indices = faceIndices(data, normal: normal)
        let top = try #require(
          indices.first { simd_distance(data.positions[$0], topLeft) < 0.00001 })
        let bottom = try #require(
          indices.first { simd_distance(data.positions[$0], bottomRight) < 0.00001 })
        let r = rects[face]
        #expect(
          simd_distance(data.uvs[top], [Float(r[0]) / 128, 1 - Float(r[1]) / 128]) < 0.000001)
        #expect(
          simd_distance(data.uvs[bottom], [Float(r[0] + r[2]) / 128, 1 - Float(r[1] + r[3]) / 128])
            < 0.000001)
      }
    }

    @Test func concurrentAndRepeatedEnablingPreservesBoundsGroupsCollisionAndCutaways() async throws
    {
      let control = EnvironmentPresentation()
      let candidate = EnvironmentPresentation()
      #expect(!control.houseTexturesEnabled && !candidate.houseTexturesEnabled)
      let controlNodes = descendants(control.root)
      let originals = descendants(candidate.root)
      try #require(controlNodes.map(\.name) == originals.map(\.name))
      let snapshot = candidate.houseTextureSnapshot
      let saved = originals.map { node in
        (
          node.name, node.parent, node.position, node.orientation.vector, node.scale,
          node.visualBounds(relativeTo: candidate.root)
        )
      }
      let originalModels = originals.compactMap {
        node -> (ModelEntity, MeshResource, [any Material])? in
        guard let model = node as? ModelEntity, let value = model.model else { return nil }
        return (model, value.mesh, value.materials)
      }
      let paintedNames = Set(
        snapshot.boxes.map { $0.id.split(separator: ".").dropLast(2).joined(separator: ".") })
      #expect(!originalModels.isEmpty)
      #expect(
        !originalModels.contains { $0.2.contains { ($0 as? UnlitMaterial)?.color.texture != nil } })
      async let first: Void = candidate.enableHouseTextures()
      async let second: Void = candidate.enableHouseTextures()
      _ = try await (first, second)
      #expect(candidate.houseTexturesEnabled && !control.houseTexturesEnabled)
      let once = descendants(candidate.root)
      try await candidate.enableHouseTextures()
      #expect(
        descendants(candidate.root).map(ObjectIdentifier.init) == once.map(ObjectIdentifier.init))
      #expect(candidate.houseTextureSnapshot.boxes == snapshot.boxes)
      for (node, old) in zip(originals, saved) {
        #expect(node.name == old.0 && node.parent === old.1)
        #expect(node.position == old.2 && node.orientation.vector == old.3 && node.scale == old.4)
        let bounds = node.visualBounds(relativeTo: candidate.root)
        #expect(simd_distance(bounds.min, old.5.min) < 0.0001)
        #expect(simd_distance(bounds.max, old.5.max) < 0.0001)
      }
      for (model, mesh, materials) in originalModels {
        if paintedNames.contains(model.name) {
          #expect(model.model == nil && !model.children.isEmpty)
        } else {
          #expect(model.model?.mesh === mesh, "Unselected environment geometry remains untouched")
          #expect(model.model?.materials.count == materials.count)
          for (actual, before) in zip(model.model?.materials ?? [], materials) {
            if let before = before as? SimpleMaterial {
              let actual = try #require(actual as? SimpleMaterial)
              #expect(actual.color.tint == before.color.tint)
            }
          }
        }
      }
      var resources: [TextureResource] = []
      for node in once {
        #expect(node.components[CollisionComponent.self] == nil)
        #expect(node.components[PhysicsBodyComponent.self] == nil)
        if let model = node as? ModelEntity, let value = model.model {
          for material in value.materials {
            if let texture = (material as? UnlitMaterial)?.color.texture?.resource {
              resources.append(texture)
            }
          }
        }
      }
      let shared = try #require(resources.first)
      // Material readback may bridge a new Swift wrapper for the same native resource.
      #expect(resources.allSatisfy { $0 == shared }, "Painted surfaces share one loaded page")
      let camera = WorldCamera()
      for level in DungeonLayout.Level.allCases {
        let position: SIMD2<Float> = level == .cellar ? [-12.5, -4] : [-2, -1.5]
        let elevation = DungeonLayout.level(level).elevation
        let fighter = DuelFighter(
          position: position, location: .init(level: level), yaw: 0, health: 100)
        camera.reset(hero: position, enemy: position, isFocused: false, heroElevation: elevation)
        let points = [Float(0.15), 0.95, 1.7].map { SIMD3(position.x, elevation + $0, position.y) }
        let projection = camera.projection(aspect: 2)
        control.presentCalibration(fighter: fighter, projection: projection, points: points)
        candidate.presentCalibration(fighter: fighter, projection: projection, points: points)
        compareVisibility(controlNodes, originals)
      }
      // Leaving restores an opaque exterior immediately, without exposing rooms during a fade.
      let outside = DungeonRun()
      let p = outside.hero.position
      camera.reset(hero: p, enemy: p, isFocused: false, heroElevation: outside.heroElevation)
      let exterior = originals.filter {
        $0.name == "environment.roof" || $0.name == "environment.floor.upper"
          || $0.name == "environment.walls.upper"
          || $0.name.hasPrefix("environment.wall-top.ground.")
      }
      for _ in 0..<30 {
        let projection = camera.projection(aspect: 2)
        control.present(outside, projection: projection, deltaTime: 0.025)
        candidate.present(outside, projection: projection, deltaTime: 0.025)
        compareVisibility(controlNodes, originals)
        #expect(exterior.allSatisfy { $0.isEnabledInHierarchy })
        #expect(exterior.allSatisfy { $0.components[OpacityComponent.self] == nil })
      }
      #expect(control.roofVisible == candidate.roofVisible)
      #expect(control.cutWallCount == candidate.cutWallCount)
    }

    private func buffers(_ descriptor: MeshDescriptor) throws -> SpriteMeshBuffers {
      SpriteMeshBuffers(try MeshResource.generate(from: [descriptor]))
    }

    private func faceIndices(_ data: SpriteMeshBuffers, normal: SIMD3<Float>) -> Set<Int> {
      var result: Set<Int> = []
      for t in stride(from: 0, to: data.indices.count, by: 3) {
        let a = Int(data.indices[t])
        let b = Int(data.indices[t + 1])
        let c = Int(data.indices[t + 2])
        let cross = simd_cross(
          data.positions[b] - data.positions[a], data.positions[c] - data.positions[a])
        if simd_dot(simd_normalize(cross), normal) > 0.999 { result.formUnion([a, b, c]) }
      }
      return result
    }

    private func descendants(_ node: Entity) -> [Entity] {
      [node] + node.children.flatMap(descendants)
    }

    private func compareVisibility(_ control: [Entity], _ candidate: [Entity]) {
      for (a, b) in zip(control, candidate) {
        #expect(a.isEnabled == b.isEnabled && a.isEnabledInHierarchy == b.isEnabledInHierarchy)
        #expect(
          a.components[OpacityComponent.self]?.opacity
            == b.components[OpacityComponent.self]?.opacity)
      }
    }
  }
#endif
