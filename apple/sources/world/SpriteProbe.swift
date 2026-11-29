#if DEBUG
  import Foundation
  import RealityKit
  import UIKit
  import simd

  /// Finite selected-frame calibration. It never advances or edits a game simulation.
  @MainActor
  final class SpriteProbe {
    enum Cover: String, Codable { case none, front, behind }
    struct Fixture: Codable, Sendable {
      let ordinal: Int
      let id: String
      let clip: String
      let direction: Int
      let level: Int
      let frameID: String
      let fault: SpritePilot.Fault
      let negativeExpected: Bool
      let cover: Cover
    }
    private struct Ack: Decodable { let epoch: Int }
    enum Pass: String, CaseIterable { case fiducials, alpha, referenceDepth, depth, context }
    let directory: URL
    let fixtures: [Fixture]
    private(set) var finished = false
    private(set) var failure: String?
    private(set) var epoch = 0
    private var fixtureIndex = 0
    private var passIndex = 0
    private var settling = 3
    private var ready = false
    private var captures = 0
    private var waitingSince = ProcessInfo.processInfo.systemUptime
    private let initialClock: Float
    private let stage: DuelStage
    private let camera: WorldCamera
    private let owner: Entity
    private let fiducials = Entity()
    private let cover = ModelEntity(
      mesh: .generateBox(size: [1.4, 1.2, 0.18]),
      materials: [UnlitMaterial(color: .darkGray, applyPostProcessToneMap: false)])
    private var markers: [String: ModelEntity] = [:]
    private var viewport: [Float] = [0, 0, 0, 0]
    private var displayScale: Float = 1

    static func fixtureList(atlas: SpriteAtlas) -> [Fixture] {
      var result: [Fixture] = []
      for level in DungeonLayout.Level.allCases {
        for clip in ["idle", "run", "slash", "walk", "guard", "dodge"] {
          for direction in 0..<8 {
            let frame = atlas.frame(
              clip: clip, direction: direction, sample: ["idle", "guard"].contains(clip) ? 0 : 6)
            result.append(
              Fixture(
                ordinal: result.count,
                id: "\(clip)-d\(direction)-l\(level.rawValue)", clip: clip, direction: direction,
                level: level.rawValue, frameID: frame.id, fault: .none, negativeExpected: false,
                cover: .none))
          }
        }
      }
      for fault in [SpritePilot.Fault.missing, .flipped, .stale] {
        result.append(
          Fixture(
            ordinal: result.count, id: "negative-\(fault.rawValue)",
            clip: "slash", direction: 2, level: 0, frameID: "slash.d2.s6", fault: fault,
            negativeExpected: true, cover: .none))
      }
      result.append(
        Fixture(
          ordinal: result.count, id: "negative-flat", clip: "run", direction: 3,
          level: 0, frameID: "run.d3.s6", fault: .flat, negativeExpected: true,
          cover: .none))
      for occluder in [Cover.front, .behind] {
        result.append(
          Fixture(
            ordinal: result.count, id: "cover-\(occluder.rawValue)", clip: "run", direction: 3,
            level: 0, frameID: "run.d3.s6", fault: .none, negativeExpected: false,
            cover: occluder))
      }
      return result
    }

    init(
      name: String, documents: URL, stage: DuelStage, camera: WorldCamera,
      owner: Entity, ruleClock: Float
    ) throws {
      guard !name.isEmpty, name.count <= 80,
        name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }),
        let pilot = stage.spritePilot
      else { throw SpriteAtlas.Failure.invalid("probe identity/resources") }
      directory = documents.appendingPathComponent("sprite-probe", isDirectory: true)
        .appendingPathComponent(name, isDirectory: true)
      guard !FileManager.default.fileExists(atPath: directory.path) else {
        throw SpriteAtlas.Failure.invalid("probe directory already exists")
      }
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      self.stage = stage
      self.camera = camera
      self.owner = owner
      initialClock = ruleClock
      fixtures = Self.fixtureList(atlas: pilot.resources.atlas)
      fiducials.name = "sprite-probe.reference-fiducials"
      owner.addChild(fiducials)
      cover.name = "sprite-probe.occlusion-control"
      cover.orientation = simd_quatf(angle: .pi / 4, axis: [0, 1, 0])
      cover.isEnabled = false
      owner.addChild(cover)
      for (name, color) in [("ground", UIColor.red), ("right", .green), ("up", .blue)] {
        var material = UnlitMaterial(color: color, applyPostProcessToneMap: false)
        material.readsDepth = false
        material.writesDepth = false
        let marker = ModelEntity(
          mesh: .generatePlane(
            width: 0.06,
            height: 0.06 / cos(Float(35) * .pi / 180)), materials: [material])
        marker.name = "sprite-probe.\(name)"
        marker.orientation = simd_quatf(angle: .pi / 4, axis: [0, 1, 0])
        fiducials.addChild(marker)
        markers[name] = marker
      }
      apply()
    }

    func tick(ruleClock: Float, viewport: [Float], displayScale: Float) {
      guard !finished else { return }
      self.viewport = viewport
      self.displayScale = displayScale
      guard ruleClock == initialClock else {
        fail("calibration advanced the rule clock", clock: ruleClock)
        return
      }
      guard viewport.count == 4, viewport.allSatisfy(\.isFinite), viewport[2] > 0, viewport[3] > 0,
        displayScale.isFinite, displayScale > 0
      else { return }
      if settling > 0 {
        settling -= 1
        return
      }
      do {
        if !ready {
          try writeReady(ruleClock: ruleClock)
          ready = true
          waitingSince = ProcessInfo.processInfo.systemUptime
        }
        let url = directory.appendingPathComponent("ack.json")
        if let data = try? Data(contentsOf: url),
          let ack = try? JSONDecoder().decode(Ack.self, from: data), ack.epoch == epoch
        {
          try FileManager.default.removeItem(at: url)
          captures += 1
          passIndex += 1
          if passIndex == Pass.allCases.count {
            passIndex = 0
            fixtureIndex += 1
          }
          if fixtureIndex == fixtures.count {
            finished = true
            try writeSummary(clock: ruleClock)
            return
          }
          epoch += 1
          ready = false
          settling = 3
          apply()
        } else if ProcessInfo.processInfo.systemUptime - waitingSince > 120 {
          fail("capture acknowledgement timed out", clock: ruleClock)
        }
      } catch { fail("\(error)", clock: ruleClock) }
    }

    func cancel(reason: String, ruleClock: Float) { fail(reason, clock: ruleClock) }

    private func apply() {
      let fixture = fixtures[fixtureIndex]
      let pilot = stage.spritePilot!
      let frame = pilot.resources.atlas.frames.first { $0.id == fixture.frameID }!
      let level = DungeonLayout.Level(rawValue: fixture.level)!
      let position: SIMD2<Float> = level == .cellar ? [-12.5, -4] : [-3, -1.5]
      let location = DuelLocation(level: level)
      precondition(
        DuelSpace.house(shortcutOpen: false).collision(at: location)
          .canTraverse(from: position, to: position))
      let fighter = DuelFighter(
        position: position, location: location,
        yaw: frame.yawDegrees * .pi / 180, health: 100)
      let pass = Pass.allCases[passIndex]
      stage.setSpriteFixtureReferenceWhite(false)
      pilot.fault = fixture.fault
      pilot.maskOnly = pass == .alpha || pass == .depth
      let context = pass == .referenceDepth || pass == .depth || pass == .context
      stage.setSpriteFixtureVisibility(
        environmentVisible: context,
        cardVisible: pass != .fiducials && pass != .referenceDepth)
      stage.presentSpriteFixture(fighter, frame: frame)
      stage.showSpriteFixtureReference(pass == .fiducials || pass == .referenceDepth)
      stage.setSpriteFixtureReferenceWhite(pass == .referenceDepth)
      let ground = stage.spriteReferenceLandmarks()["ground"]!
      let right = SIMD3<Float>(sqrt(0.5), 0, -sqrt(0.5))
      markers["ground"]!.position = ground
      markers["right"]!.position = ground + right * 0.5
      markers["up"]!.position = ground + [0, 0.5, 0]
      fiducials.isEnabled = pass == .fiducials
      camera.reset(
        hero: position, enemy: position, isFocused: false,
        heroElevation: location.elevation(at: position))
      if context {
        stage.presentSpriteFixtureContext(
          fighter,
          projection: camera.projection(aspect: viewport[3] > 0 ? viewport[2] / viewport[3] : 1))
      }
      cover.isEnabled = context && fixture.cover != .none
      let distance: Float = fixture.cover == .front ? 0.8 : -1.5
      cover.position = ground + [sqrt(0.5) * distance, 0.7, sqrt(0.5) * distance]
    }

    private func writeReady(ruleClock: Float) throws {
      let fixture = fixtures[fixtureIndex]
      let pilot = stage.spritePilot!
      let frame = pilot.resources.atlas.frames.first { $0.id == fixture.frameID }!
      let page = pilot.resources.atlas.pages[frame.page]
      let projection = camera.projection(aspect: viewport[2] / viewport[3])
      let encodedFixture = try JSONSerialization.jsonObject(with: JSONEncoder().encode(fixture))
      let encodedSprite = try JSONSerialization.jsonObject(
        with: JSONEncoder().encode(pilot.presentation))
      let reference = markers.mapValues { SpritePilot.array($0.position(relativeTo: owner)) }
      let payload: [String: Any] = [
        "version": 2, "state": "ready", "epoch": epoch, "fixture": encodedFixture,
        "pass": Pass.allCases[passIndex].rawValue,
        "frame": [
          "id": frame.id, "clip": frame.clip, "direction": frame.direction,
          "sample": frame.sample, "page": frame.page, "rect": frame.rect, "pivot": frame.pivot,
          "alphaBounds": frame.alphaBounds, "projectedLandmarks": frame.projectedLandmarks,
          "crop": frame.crop,
          "boxes": try JSONSerialization.jsonObject(with: JSONEncoder().encode(frame.boxes)),
        ],
        "page": ["file": page.file, "sha256": page.sha256, "size": page.size],
        "pixelsPerMetre": pilot.resources.atlas.pixelsPerMetre,
        "camera": [
          "eye": SpritePilot.array(projection.eye), "target": SpritePilot.array(projection.target),
          "orthographicHeight": projection.orthographicHeight!,
          "fieldOfView": projection.fieldOfView,
          "viewportRectPoints": viewport, "displayScale": displayScale,
          "viewportAspect": projection.aspect,
        ],
        "reference": reference, "sprite": encodedSprite,
        "mesh": try JSONSerialization.jsonObject(
          with: JSONEncoder().encode(pilot.meshReport(relativeTo: owner))),
        "initialRuleClock": initialClock, "ruleClock": ruleClock,
      ]
      try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        .write(to: directory.appendingPathComponent("ready.json"), options: .atomic)
    }

    private func writeSummary(clock: Float) throws {
      let result: [String: Any] = [
        "version": 2, "state": failure == nil ? "complete" : "failed",
        "fixtures": fixtures.count,
        "positiveFixtures": fixtures.filter { !$0.negativeExpected }.count,
        "captures": captures, "initialRuleClock": initialClock, "finalRuleClock": clock,
        "failures": failure.map { [$0] } ?? [],
      ]
      try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        .write(to: directory.appendingPathComponent("summary.json"), options: .atomic)
    }

    private func fail(_ reason: String, clock: Float) {
      guard !finished else { return }
      failure = reason
      finished = true
      try? writeSummary(clock: clock)
    }
  }
#endif
