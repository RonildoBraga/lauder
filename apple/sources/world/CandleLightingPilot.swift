#if DEBUG
  import CryptoKit
  import Foundation
  import Metal
  import RealityKit
  import UIKit
  import simd

  /// Bounded content for the isolated lighting proof; it does not own room or combat rules.
  struct CandlePilotDefinition: Decodable, Sendable {
    struct Bounds: Decodable, Sendable {
      let minimum: [Float]
      let maximum: [Float]
      var low: SIMD3<Float> { SIMD3(minimum[0], minimum[1], minimum[2]) }
      var high: SIMD3<Float> { SIMD3(maximum[0], maximum[1], maximum[2]) }
      func contains(_ point: SIMD3<Float>) -> Bool {
        point.x >= low.x && point.x <= high.x && point.z >= low.z && point.z <= high.z
          && point.y >= low.y && point.y <= high.y
      }
    }
    struct Room: Decodable, Sendable {
      let id: String
      let level: Int
      let bounds: Bounds
    }
    struct Candle: Decodable, Sendable {
      let id: String
      let position: [Float]
      let colour: [Float]
      let energy: Float
      let radius: Float
      var point: SIMD3<Float> { SIMD3(position[0], position[1], position[2]) }
    }
    let version: Int
    let id: String
    let room: Room
    let doorway: String
    let candles: [Candle]

    static func load(bundle: Bundle = .main) throws -> Self {
      guard let url = bundle.url(forResource: "candle-pilot", withExtension: "json") else {
        throw SpriteAtlas.Failure.invalid("missing candle pilot definition")
      }
      let result = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
      try result.validate(world: WorldDefinition.shared)
      return result
    }

    func validate(world: WorldDefinition) throws {
      func vector(_ value: [Float]) -> Bool { value.count == 3 && value.allSatisfy(\.isFinite) }
      try require(version == 1 && id == "candle-house-pilot", "definition identity")
      try require(room.id == "workshop" && room.level == 0, "one ground-floor workshop")
      try require(vector(room.bounds.minimum) && vector(room.bounds.maximum), "finite room bounds")
      try require((0..<3).allSatisfy { room.bounds.low[$0] < room.bounds.high[$0] }, "room extent")
      try require(
        world.layout.levels.first(where: { $0.id == 0 })?.elevation == room.bounds.low.y,
        "room starts at the authored ground elevation")
      let building = world.layout.buildingBounds
      try require(
        room.bounds.low.x >= building[0] && room.bounds.low.z >= building[1]
          && room.bounds.high.x <= building[2] && room.bounds.high.z <= building[3],
        "room within current house")
      guard
        doorway == "house-entrance",
        let door = world.layout.doorways.first(where: {
          $0.name == doorway && Set($0.spaces) == ["outdoors", "workshop"]
        })
      else {
        throw SpriteAtlas.Failure.invalid("candle pilot: source doorway link")
      }
      let coordinate = door.alongX ? door.centre[1] : door.centre[0]
      let lowEdge = door.alongX ? room.bounds.low.z : room.bounds.low.x
      let highEdge = door.alongX ? room.bounds.high.z : room.bounds.high.x
      try require(
        min(abs(coordinate - lowEdge), abs(coordinate - highEdge)) < 0.01, "door on room edge")
      try require(
        candles.count == 2 && Set(candles.map(\.id)) == ["lighting.candle.0", "lighting.candle.1"],
        "two authored candles")
      for candle in candles {
        try require(vector(candle.position) && vector(candle.colour), "finite candle")
        try require(
          (0..<3).allSatisfy {
            candle.point[$0] > room.bounds.low[$0] && candle.point[$0] < room.bounds.high[$0]
          }, "candle strictly inside room")
        try require(candle.colour.allSatisfy { (0...1).contains($0) }, "candle colour")
        try require(
          candle.energy.isFinite && candle.energy > 0 && candle.energy <= 200
            && candle.radius.isFinite && candle.radius >= 0.1 && candle.radius <= 10,
          "candle energy/radius")
      }
    }

    private func require(_ condition: Bool, _ reason: String) throws {
      if !condition { throw SpriteAtlas.Failure.invalid("candle pilot: " + reason) }
    }
  }

  struct CandlePilotAtlas: Decodable, Sendable {
    let version: Int
    let mode: String
    let camera: SpriteAtlas.Camera
    let pixelsPerMetre: Float
    let pages: [SpriteAtlas.Page]
    let actors: [String: [SpriteAtlas.Frame]]
    let rgba8BaseBytes: Int

    func validate(bundle: Bundle = .main) throws {
      try require(version == 1 && mode == "neutral-albedo-idle-pilot", "atlas identity")
      try require(camera.pitchDegrees == 35 && camera.yawDegrees == 45, "fixed camera")
      try require(pixelsPerMetre.isFinite && pixelsPerMetre > 0, "sprite scale")
      try require(pages.count == 1 && Set(actors.keys) == ["hero", "sentry"], "bounded families")
      let page = pages[0]
      try require(
        page.file == "candle-pilot-atlas-0.png" && page.sha256.count == 64
          && page.sha256.allSatisfy(\.isHexDigit) && page.size.count == 2
          && page.size.allSatisfy { $0 > 0 && $0 <= 2048 }, "page metadata")
      try require(
        rgba8BaseBytes == page.size[0] * page.size[1] * 4 && rgba8BaseBytes <= 4 * 1_048_576,
        "four MiB proof budget")
      for (name, appearance) in [("hero", SpriteAtlas.Appearance.hero), ("sentry", .sentry)] {
        let source = try SpriteAtlas.load(bundle: bundle, appearance: appearance)
        let frames = actors[name]!
        try require(pixelsPerMetre == source.pixelsPerMetre, "source sprite scale")
        try require(
          frames.count == 8 && Set(frames.map(\.direction)) == Set(0..<8), "eight idle headings")
        for frame in frames {
          let original = source.frame(clip: "idle", direction: frame.direction, sample: 0)
          try require(
            frame.id == original.id && frame.clip == "idle" && frame.sample == 0
              && frame.poseTime == original.poseTime && frame.yawDegrees == original.yawDegrees
              && frame.boxes.count == original.boxes.count, "original idle pose")
          for (actual, expected) in zip(frame.boxes, original.boxes) {
            try require(
              actual.name == expected.name && actual.position == expected.position
                && actual.rotation == expected.rotation && actual.size == expected.size
                && actual.colour == expected.colour, "source depth geometry")
          }
          try require(
            frame.page == 0 && frame.rect.count == 4 && frame.rect[0] >= 0 && frame.rect[1] >= 0
              && frame.rect[2] > 0 && frame.rect[3] > 0
              && frame.rect[2] <= page.size[0] && frame.rect[3] <= page.size[1]
              && frame.rect[0] <= page.size[0] - frame.rect[2]
              && frame.rect[1] <= page.size[1] - frame.rect[3]
              && frame.pivot.count == 2 && frame.pivot.allSatisfy(\.isFinite), "capture rectangle")
          let canvas = source.clips["idle"]!.canvases[frame.direction]
          let crop = frame.crop
          try require(
            crop.count == 4 && crop[0] >= 0 && crop[1] >= 0
              && crop[2] == frame.rect[2] && crop[3] == frame.rect[3]
              && crop[2] <= canvas.size[0] && crop[3] <= canvas.size[1]
              && crop[0] <= canvas.size[0] - crop[2]
              && crop[1] <= canvas.size[1] - crop[3], "source canvas crop")
          try require(
            abs(frame.pivot[0] - (canvas.pivot[0] - Float(crop[0]))) < 0.0001
              && abs(frame.pivot[1] - (canvas.pivot[1] - Float(crop[1]))) < 0.0001,
            "source ground pivot")
        }
      }
    }

    private func require(_ condition: Bool, _ reason: String) throws {
      if !condition { throw SpriteAtlas.Failure.invalid("candle pilot: " + reason) }
    }
  }

  /// A fixed-pose, source-derived lighting comparison, never an alternative gameplay simulation.
  @MainActor
  final class CandleLightingPilot {
    static let outside = RenderLayer("lauder.candle-pilot.outside")
    static let inside = RenderLayer("lauder.candle-pilot.workshop")
    static let upper = RenderLayer("lauder.candle-pilot.upper-control")
    static let views: Set<String> = [
      "outside", "outside-no-candles", "inside", "inside-no-sun", "inside-no-candles",
      "opposite", "near-candle", "door", "cutaway", "roof-covered", "lights-off", "flash",
      "guard-upper", "guard-upper-no-candles",
      "outside-near-no-sun", "outside-near-no-sun-no-candles",
      "outside-near-no-sun-leaking-control", "guard-upper-leaking-control",
    ]
    let root = Entity()
    let filteringSupported: Bool
    var unsupportedReasons: [String] {
      filteringSupported ? [] : ["Light filtering unsupported on this GPU — diagnostic only"]
    }
    var label: String {
      (["Lighting proof · neutral idle sprites · native 3D room"]
        + (view.hasSuffix("-leaking-control")
          ? ["Unfiltered candles · positive response control"] : [])
        + unsupportedReasons)
        .joined(separator: "\n")
    }
    private let definition: CandlePilotDefinition
    private let atlas: CandlePilotAtlas
    private let texture: TextureResource
    private let initialClock: Float
    private let view: String
    private let baseView: String
    private let token: String
    private var actors:
      [(
        name: String, entity: Entity, colour: ModelEntity, flash: ModelEntity,
        frame: SpriteAtlas.Frame, geometry: SpriteDepthMesh
      )] = []
    private var suns: [DirectionalLight] = []
    private var candles: [PointLight] = []
    private var roomFill: DirectionalLight?
    private var surfaces: [ModelEntity] = []
    private var roofFaces: [ModelEntity] = []
    private var frames = 0

    init(
      view: String, token: String, stage: DuelStage, camera: WorldCamera, owner: Entity,
      ruleClock: Float, bundle: Bundle = .main
    ) async throws {
      guard Self.views.contains(view) else { throw SpriteAtlas.Failure.invalid("candle view") }
      guard WorldCamera.pitchDegrees == 35 && WorldCamera.projectionKind == "orthographic" else {
        throw SpriteAtlas.Failure.invalid("candle pilot requires the fixed capture camera")
      }
      self.view = view
      baseView = view.replacingOccurrences(of: "-no-sun", with: "")
        .replacingOccurrences(of: "-no-candles", with: "")
        .replacingOccurrences(of: "-leaking-control", with: "")
      self.token = token
      initialClock = ruleClock
      filteringSupported = MTLCreateSystemDefaultDevice()?.supportsFamily(.apple6) ?? false
      definition = try CandlePilotDefinition.load(bundle: bundle)
      guard let manifest = bundle.url(forResource: "candle-pilot-atlas", withExtension: "json")
      else {
        throw SpriteAtlas.Failure.invalid("missing neutral candle atlas")
      }
      atlas = try JSONDecoder().decode(CandlePilotAtlas.self, from: Data(contentsOf: manifest))
      try atlas.validate(bundle: bundle)
      guard let image = bundle.url(forResource: "candle-pilot-atlas-0", withExtension: "png") else {
        throw SpriteAtlas.Failure.invalid("missing neutral candle page")
      }
      let hash = SHA256.hash(data: try Data(contentsOf: image)).map { String(format: "%02x", $0) }
        .joined()
      guard hash == atlas.pages[0].sha256 else {
        throw SpriteAtlas.Failure.invalid("neutral page hash")
      }
      texture = try await TextureResource(
        contentsOf: image,
        options: .init(semantic: .color, compression: .none, mipmapsMode: .none))
      guard texture.width == atlas.pages[0].size[0], texture.height == atlas.pages[0].size[1],
        texture.mipmapLevelCount == 1, texture.textureType == .type2D
      else { throw SpriteAtlas.Failure.invalid("neutral page allocation") }
      root.name = "candle-lighting-pilot"
      // Isolate authored sources from RealityView's implicit environment illumination.
      root.components.set(EnvironmentLightingConfigurationComponent(environmentLightingWeight: 0))
      try buildRoom(snapshot: stage.houseSpriteSnapshot)
      buildLights()
      try buildActors()
      let hero = actors[0].entity.position
      camera.reset(hero: [hero.x, hero.z], enemy: [hero.x, hero.z], isFocused: false)
      // All fallible preparation is complete before hiding the ordinary scene.
      stage.root.isEnabled = false
      owner.addChild(root)
    }

    private static func colour(_ value: [Float]) -> UIColor {
      UIColor(red: CGFloat(value[0]), green: CGFloat(value[1]), blue: CGFloat(value[2]), alpha: 1)
    }

    private func buildLights() {
      let noSun = view.contains("-no-sun") || view == "lights-off"
      let noCandles = view.hasSuffix("no-candles") || view == "lights-off"
      let lighting = WorldDefinition.shared.lighting
      for (role, value) in [("key", lighting.key), ("fill", lighting.fill)] {
        let light = DirectionalLight()
        light.name = "candle-pilot.sun." + role
        light.light.color = Self.colour(value.colour)
        light.light.intensity = value.energy * 1_000
        light.light.layers = [Self.outside]
        light.look(
          at: [value.direction[0], value.direction[1], value.direction[2]], from: .zero,
          relativeTo: nil)
        light.isEnabled = !noSun
        root.addChild(light)
        suns.append(light)
      }
      let fill = DirectionalLight()
      fill.name = "candle-pilot.readability-fill"
      fill.light.color = UIColor(red: 0.6, green: 0.68, blue: 0.8, alpha: 1)
      fill.light.intensity = 8
      fill.light.layers = [Self.inside, Self.upper]
      fill.look(at: [0, -1, 0], from: .zero, relativeTo: nil)
      fill.isEnabled = view != "lights-off"
      root.addChild(fill)
      roomFill = fill
      for value in definition.candles {
        let light = PointLight()
        light.name = value.id
        light.position = value.point
        light.light.color = Self.colour(value.colour)
        // Deliberate renderer calibration, not a physical watts-to-lumens conversion.
        light.light.intensity = value.energy * 100
        light.light.attenuationRadius = value.radius
        // An explicitly labelled counterfactual proves that negative pairs can respond at this range.
        light.light.layers =
          view.hasSuffix("-leaking-control")
          ? [Self.inside, Self.outside, Self.upper] : [Self.inside]
        light.isEnabled = !noCandles
        root.addChild(light)
        candles.append(light)
        let marker = ModelEntity(
          mesh: .generateSphere(radius: 0.045),
          materials: [
            UnlitMaterial(color: Self.colour(value.colour), applyPostProcessToneMap: false)
          ])
        marker.name = value.id + ".source-marker"
        marker.position = value.point
        // Counterfactual captures change illumination only, never overlapping marker geometry.
        root.addChild(marker)
      }
    }

    private func buildActors() throws {
      let door = WorldDefinition.shared.layout.doorways.first { $0.name == definition.doorway }!
      let portal = SIMD3<Float>(door.centre[0], definition.room.bounds.low.y, door.centre[1])
      let low = definition.room.bounds.low
      let high = definition.room.bounds.high
      let outward: SIMD3<Float> =
        door.alongX
        ? [0, 0, abs(portal.z - high.z) < abs(portal.z - low.z) ? 1 : -1]
        : [abs(portal.x - high.x) < abs(portal.x - low.x) ? 1 : -1, 0, 0]
      let interior = portal - outward * 2.6
      let exterior = portal + outward * 2
      var hero = interior
      var guardPosition = interior + [0, 0, -2.5]
      if baseView == "outside" {
        hero = exterior
        guardPosition = exterior + [0, 0, -2.5]
      }
      if baseView == "outside-near" {
        hero = portal + outward * 0.4
        guardPosition = exterior + [0, 0, -2.5]
      }
      if baseView == "opposite" { guardPosition = exterior }
      if baseView == "door" {
        hero = portal - outward * 0.05
        guardPosition = exterior
      }
      if baseView == "near-candle" {
        let point = definition.candles[0].point
        hero = [point.x + 0.65, definition.room.bounds.low.y, point.z + 0.35]
      }
      if baseView == "guard-upper" { guardPosition.y = DungeonLayout.level(.upper).elevation }
      for (name, position) in [("hero", hero), ("sentry", guardPosition)] {
        let frame = atlas.actors[name]!.first { $0.direction == 4 }!
        let geometry = SpriteDepthMesh(
          boxes: frame.boxes, camera: atlas.camera, pixelsPerMetre: atlas.pixelsPerMetre,
          pivot: frame.pivot, size: [frame.rect[2], frame.rect[3]])
        let mesh = try geometry.resource(name: "candle-pilot." + name + ".depth")
        let r = frame.rect
        let page = atlas.pages[0].size
        let transform = PhysicallyBasedMaterial.TextureCoordinateTransform(
          offset: [Float(r[0]) / Float(page[0]), Float(r[1]) / Float(page[1])],
          scale: [Float(r[2]) / Float(page[0]), Float(r[3]) / Float(page[1])])
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(texture: .init(texture))
        material.roughness = .init(floatLiteral: 1)
        material.metallic = .init(floatLiteral: 0)
        material.opacityThreshold = 0.5
        material.blending = .opaque
        material.faceCulling = .back
        material.readsDepth = true
        material.writesDepth = true
        material.textureCoordinateTransform = transform
        let normal = ModelEntity(mesh: mesh, materials: [material])
        normal.name = "candle-pilot." + name + ".colour"
        var white = UnlitMaterial(applyPostProcessToneMap: false)
        var sample = UnlitMaterial.Texture(texture)
        sample.swizzle = .init(red: .one, green: .one, blue: .one, alpha: .alpha)
        white.color = .init(texture: sample)
        white.opacityThreshold = 0.5
        white.blending = .opaque
        white.faceCulling = .back
        white.readsDepth = true
        white.writesDepth = true
        white.textureCoordinateTransform = transform
        let flash = ModelEntity(mesh: mesh, materials: [white])
        flash.name = "candle-pilot." + name + ".white-flash"
        let layer = layer(at: position)
        normal.components.set(RenderLayerComponent(layer: layer))
        flash.components.set(RenderLayerComponent(layer: layer))
        normal.isEnabled = view != "flash"
        flash.isEnabled = view == "flash"
        let holder = Entity()
        holder.name = "candle-pilot." + name
        holder.position = position
        holder.addChild(normal)
        holder.addChild(flash)
        root.addChild(holder)
        actors.append((name, holder, normal, flash, frame, geometry))
      }
    }

    private func layer(at position: SIMD3<Float>) -> RenderLayer {
      if position.y > definition.room.bounds.high.y { return Self.upper }
      return definition.room.bounds.contains(position) ? Self.inside : Self.outside
    }

    private func buildRoom(snapshot: EnvironmentSprites.Snapshot) throws {
      let low = definition.room.bounds.low
      let high = definition.room.bounds.high
      let contextLow = SIMD3<Float>(low.x - 0.35, low.y - 0.3, low.z - 0.35)
      let contextHigh = SIMD3<Float>(high.x + 4, high.y + 0.5, high.z + 0.35)
      let normals: [SIMD3<Float>] = [
        [1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1],
      ]
      let across: [SIMD3<Float>] = [
        [0, 0, -1], [0, 0, 1], [1, 0, 0], [1, 0, 0], [1, 0, 0], [-1, 0, 0],
      ]
      let vertical: [SIMD3<Float>] = [
        [0, 1, 0], [0, 1, 0], [0, 0, -1], [0, 0, 1], [0, 1, 0], [0, 1, 0],
      ]
      for box in snapshot.boxes {
        let floor = box.id.hasPrefix("environment.ground.")
        let wall =
          box.id.hasPrefix("environment.wall-base.ground.")
          || box.id.hasPrefix("environment.wall-top.ground.")
        let ceiling = box.id.hasPrefix("environment.floor.upper.")
        guard floor || wall || ceiling else { continue }
        let q = simd_quatf(
          vector: SIMD4(box.rotation[0], box.rotation[1], box.rotation[2], box.rotation[3]))
        let centre = SIMD3<Float>(box.position[0], box.position[1], box.position[2])
        let size = SIMD3<Float>(box.size[0], box.size[1], box.size[2])
        for face in 0..<6 {
          let normal = q.act(normals[face])
          let signs: [SIMD2<Float>] = [[-1, -1], [1, -1], [1, 1], [-1, 1]]
          let vertices = signs.map { sign in
            centre
              + q.act((normals[face] + sign.x * across[face] + sign.y * vertical[face]) * size / 2)
          }
          let clipped = Self.clip(vertices, low: contextLow, high: contextHigh)
          guard clipped.count >= 3 else { continue }
          var emitted: Set<[SIMD3<Float>]> = []
          let xs = [contextLow.x, low.x, high.x, contextHigh.x]
          let zs = [contextLow.z, low.z, high.z, contextHigh.z]
          for x in 0..<3 {
            for z in 0..<3 {
              let polygon = Self.clip(
                clipped,
                low: [xs[x], contextLow.y, zs[z]], high: [xs[x + 1], contextHigh.y, zs[z + 1]])
              guard polygon.count >= 3, Self.area(polygon) > 0.00001,
                emitted.insert(polygon.sorted(by: Self.ordered)).inserted
              else { continue }
              let midpoint = polygon.reduce(.zero, +) / Float(polygon.count)
              let sample = midpoint + normal * 0.04
              let indoor =
                sample.x > low.x && sample.x < high.x && sample.z > low.z && sample.z < high.z
                && (sample.y >= low.y - 0.02 && sample.y <= high.y + 0.35)
              let surface = try Self.surface(polygon, normal: normal, colour: box.colour)
              surface.name = box.id + ".face\(face).\(x).\(z)"
              surface.components.set(
                RenderLayerComponent(layer: indoor ? Self.inside : Self.outside))
              // Fixture-only visibility reduction; original authored/render/collision owners are untouched.
              let frontWall = wall && (centre.x >= high.x || centre.z >= high.z)
              if ceiling {
                surface.isEnabled = view == "roof-covered" || view.hasPrefix("outside")
                roofFaces.append(surface)
              } else if frontWall && box.id.contains("wall-top") && !view.hasPrefix("outside") {
                surface.isEnabled = false
              }
              root.addChild(surface)
              surfaces.append(surface)
            }
          }
        }
      }
    }

    static func clip(_ vertices: [SIMD3<Float>], low: SIMD3<Float>, high: SIMD3<Float>) -> [SIMD3<
      Float
    >] {
      var result = vertices
      for axis in 0..<3 {
        for side in 0..<2 {
          guard !result.isEmpty else { return [] }
          let edge = side == 0 ? low[axis] : high[axis]
          let inside: (SIMD3<Float>) -> Bool = { side == 0 ? $0[axis] >= edge : $0[axis] <= edge }
          var next: [SIMD3<Float>] = []
          var previous = result.last!
          for current in result {
            if inside(current) != inside(previous) {
              let t = (edge - previous[axis]) / (current[axis] - previous[axis])
              next.append(previous + (current - previous) * t)
            }
            if inside(current) { next.append(current) }
            previous = current
          }
          result = next
        }
      }
      return result
    }

    private static func ordered(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Bool {
      a.x != b.x ? a.x < b.x : a.y != b.y ? a.y < b.y : a.z < b.z
    }
    private static func area(_ polygon: [SIMD3<Float>]) -> Float {
      (1..<(polygon.count - 1)).reduce(0) { sum, index in
        sum + simd_length(simd_cross(polygon[index] - polygon[0], polygon[index + 1] - polygon[0]))
          / 2
      }
    }
    private static func surface(_ points: [SIMD3<Float>], normal: SIMD3<Float>, colour: [Float])
      throws -> ModelEntity
    {
      var mesh = MeshDescriptor(name: "candle-pilot.source-face")
      mesh.positions = .init(points)
      mesh.normals = .init(Array(repeating: normal, count: points.count))
      mesh.primitives = .triangles(
        (1..<(points.count - 1)).flatMap { [0, UInt32($0), UInt32($0 + 1)] })
      let resource = try MeshResource.generate(from: [mesh])
      let material = SimpleMaterial(color: Self.colour(colour), roughness: 1, isMetallic: false)
      return ModelEntity(mesh: resource, materials: [material])
    }

    func tick(camera: WorldCamera, ruleClock: Float, viewport: [Float], displayScale: Float) {
      precondition(ruleClock == initialClock, "Lighting fixtures cannot advance gameplay")
      guard viewport.count == 4, viewport[2] > 0, viewport[3] > 0, displayScale > 0 else { return }
      frames += 1
      guard frames == 20 else { return }
      let projection = camera.projection(aspect: viewport[2] / viewport[3])
      var actorRecords: [String: Any] = [:]
      var screenBounds: [String: [Float]] = [:]
      for actor in actors {
        let point = actor.entity.position(relativeTo: root)
        let pixels = actor.geometry.positions.compactMap { projection.screen(ofWorld: point + $0) }
        if !pixels.isEmpty {
          screenBounds[actor.name] = [
            pixels.map(\.x).min()!, pixels.map(\.y).min()!, pixels.map(\.x).max()!,
            pixels.map(\.y).max()!,
          ]
        }
        let active = actor.flash.isEnabled ? actor.flash : actor.colour
        let model = active.model!
        let lit = model.materials[0] as? PhysicallyBasedMaterial
        let unlit = model.materials[0] as? UnlitMaterial
        let sampled = lit?.baseColor.texture ?? unlit?.color.texture
        actorRecords[actor.name] = [
          "position": [point.x, point.y, point.z],
          "frame": actor.frame.id, "pose": "fixed-idle-lighting-proof",
          "layers": active.components[RenderLayerComponent.self]!.layers.map(\.description)
            .sorted(),
          "colourVisible": actor.colour.isEnabledInHierarchy,
          "whiteFlashVisible": actor.flash.isEnabledInHierarchy,
          "activeEntity": active.name,
          "material": lit != nil ? "PhysicallyBasedMaterial" : "UnlitMaterial",
          "alphaThreshold": lit?.opacityThreshold ?? unlit?.opacityThreshold ?? 0,
          "depthReads": lit?.readsDepth ?? unlit?.readsDepth ?? false,
          "depthWrites": lit?.writesDepth ?? unlit?.writesDepth ?? false,
          "pageBound": sampled?.resource === texture,
          "textureSwizzle": sampled.map {
            [$0.swizzle.red, $0.swizzle.green, $0.swizzle.blue, $0.swizzle.alpha].map {
              UInt($0.rawValue)
            }
          } ?? [],
          "vertices": actor.geometry.positions.count,
        ]
      }
      let device = MTLCreateSystemDefaultDevice()
      var sceneLights: [[String: Any]] = []
      func lightFacts(_ entity: Entity) {
        if let light = entity.components[DirectionalLightComponent.self] {
          sceneLights.append([
            "name": entity.name, "kind": "directional", "intensity": light.intensity,
            "enabledInHierarchy": entity.isEnabledInHierarchy,
            "layers": light.layers.map(\.description).sorted(),
          ])
        } else if let light = entity.components[PointLightComponent.self] {
          let point = entity.position(relativeTo: root)
          sceneLights.append([
            "name": entity.name, "kind": "point", "intensity": light.intensity,
            "enabledInHierarchy": entity.isEnabledInHierarchy,
            "position": [point.x, point.y, point.z],
            "layers": light.layers.map(\.description).sorted(),
          ])
        }
        for child in entity.children { lightFacts(child) }
      }
      lightFacts(root.parent ?? root)
      #if targetEnvironment(simulator)
        let runtime = "iOS Simulator"
      #elseif targetEnvironment(macCatalyst)
        let runtime = "Mac Catalyst diagnostic"
      #else
        let runtime = "physical Apple device"
      #endif
      let record: [String: Any] = [
        "version": 2, "token": token, "view": view, "state": "ready", "label": label,
        "filteringSupported": filteringSupported, "unsupportedReasons": unsupportedReasons,
        "frames": frames, "initialRuleClock": initialClock, "ruleClock": ruleClock,
        "actorScreenBounds": screenBounds, "actors": actorRecords,
        "viewportRectPoints": viewport, "displayScale": displayScale,
        "neutralPageSHA256": atlas.pages[0].sha256, "neutralRGBA8Bytes": atlas.rgba8BaseBytes,
        "sunEnabled": suns.map(\.isEnabled),
        "sunLayers": suns.map { $0.light.layers.map(\.description).sorted() },
        "candles": candles.map { light in
          [
            "id": light.name, "enabled": light.isEnabled, "intensity": light.light.intensity,
            "radius": light.light.attenuationRadius,
            "layers": light.light.layers.map(\.description).sorted(),
          ] as [String: Any]
        },
        "readabilityFill": roomFill?.light.intensity ?? 0,
        "roomFaces": surfaces.filter {
          $0.components[RenderLayerComponent.self]!.layers.contains(Self.inside)
        }.count,
        "outsideFaces": surfaces.filter {
          $0.components[RenderLayerComponent.self]!.layers.contains(Self.outside)
        }.count,
        "roofVisibleFaces": roofFaces.filter(\.isEnabledInHierarchy).count,
        "cameraPitch": WorldCamera.pitchDegrees, "projection": WorldCamera.projectionKind,
        "staticFixture": true, "roomRenderer": "source-derived-native-3D-control",
        "environmentWeight": root.components[EnvironmentLightingConfigurationComponent.self]?
          .environmentLightingWeight ?? -1,
        "metal": [
          "available": device != nil, "name": device?.name ?? "unavailable",
          "runtime": runtime,
          "supportsApple6": device?.supportsFamily(.apple6) ?? false,
          "supportsApple7": device?.supportsFamily(.apple7) ?? false,
        ],
        "sceneLights": sceneLights,
      ]
      let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("candle-pilot-comparison.json")
      do {
        try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]).write(
          to: url, options: .atomic)
      } catch { assertionFailure("Cannot record candle comparison: \(error)") }
    }
  }
#endif
