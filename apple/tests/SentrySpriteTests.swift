#if DEBUG
  import Foundation
  import RealityKit
  import Testing
  import simd

  @testable import Lauder

  @MainActor
  struct SentrySpriteTests {
    private func manifest() throws -> [String: Any] {
      let url = try #require(Bundle.main.url(forResource: "sentry-atlas", withExtension: "json"))
      return try #require(
        JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    @Test func theGuardPayloadHasItsOwnEquipmentAndCannotLoadAsTheHero() throws {
      let sentry = try SpriteAtlas.load(appearance: .sentry)
      #expect(sentry.appearance == "mannequin-sentry-pilot" && sentry.frames.count == 736)
      #expect(
        Set(sentry.clips.keys)
          == Set([
            "idle", "walk", "run", "backward", "strafe_left", "strafe_right", "sweep", "thrust",
            "hit",
          ]))
      #expect(sentry.maximumRightGripGap >= 0 && sentry.maximumRightGripGap <= 0.002)
      let accent = try #require(sentry.assembly.palette["accent"])
      #expect(accent.count == 3)
      #expect(zip(accent, [Float(0.64), 0.36, 0.2]).allSatisfy { abs($0.0 - $0.1) < 0.000001 })
      for frame in sentry.frames {
        #expect(frame.boxes.count == 20 && !frame.boxes.contains { $0.name == "shield" })
        let blade = try #require(frame.boxes.first { $0.name == "blade" })
        #expect(abs(blade.size[2] - 1.7) < 0.000001)
      }
      #expect(throws: SpriteAtlas.Failure.self) { try sentry.validate(appearance: .hero) }
      let hero = try SpriteAtlas.load()
      #expect(hero.frames.count == 416)
      #expect(throws: SpriteAtlas.Failure.self) { try hero.validate(appearance: .sentry) }
    }

    @Test func ordinaryGuardTravelNeverFallsBackToIdleOrAnotherGait() throws {
      let atlas = try SpriteAtlas.load(appearance: .sentry)
      for clip in ["walk", "run", "backward", "strafe_left", "strafe_right"] {
        let duration = try #require(atlas.clips[clip]?.duration)
        for yaw in atlas.directionsDegrees {
          let fighter = DuelFighter(position: .zero, yaw: yaw * .pi / 180, health: 100)
          let before = fighter
          let half = atlas.select(fighter: fighter, clip: clip, time: duration / 2)
          let loop = atlas.select(fighter: fighter, clip: clip, time: duration)
          #expect(half.supported && half.frame.clip == clip && half.frame.sample == 6)
          #expect(loop.supported && loop.frame.clip == clip && loop.frame.sample == 0)
          #expect(half.frame.yawDegrees == yaw && fighter == before)
        }
      }
    }

    @Test(arguments: [DuelAction.Kind.sweep, .thrust])
    func acceptedAttacksOverridePriorTravelAndRespectBothPhaseBoundaries(kind: DuelAction.Kind)
      throws
    {
      let atlas = try SpriteAtlas.load(appearance: .sentry)
      var fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      var action = DuelAction(kind: kind, direction: [0, -1])
      let profile = action.profile
      for (time, phase, sample): (Float, String, Int) in [
        (0, "windup", 0), (profile.windup, "active", 4),
        (profile.windup + profile.active / 2, "active", 6),
        (profile.windup + profile.active, "recovery", 8), (action.duration, "recovery", 12),
      ] {
        action.elapsed = time
        fighter.action = action
        let before = fighter
        let picked = atlas.select(fighter: fighter, clip: "walk", time: 0)
        #expect(picked.supported && picked.frame.clip == String(describing: kind))
        #expect(picked.phase == phase && picked.frame.sample == sample)
        #expect(fighter == before, "Picture selection must not advance or edit combat")
      }
    }

    @Test func hitReactionsUseTheirAuthoredTimeInsteadOfFreezingAtTheFirstPicture() throws {
      let atlas = try SpriteAtlas.load(appearance: .sentry)
      let clip = try #require(atlas.clips["hit"])
      let start = try #require(clip.eventStart)
      #expect(abs(start - 0.08) < 0.000001 && abs(clip.duration - 0.6) < 0.000001)
      var fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      fighter.hitFlash = 0.1
      for (time, expected): (Float, Int) in [
        (start, 0), ((start + clip.duration) / 2, 2), (clip.duration, 4),
      ] {
        let picked = atlas.select(fighter: fighter, clip: "hit", time: time)
        #expect(picked.supported && picked.frame.clip == "hit" && picked.frame.sample == expected)
      }
    }

    @Test func twoGuardsShareImagesAndMeshesButKeepPoseHeadingAndFlashesIndependent() async throws {
      let shared = try await SpritePilot.shared(appearance: .sentry)
      let again = try await SpritePilot.shared(appearance: .sentry)
      let hero = try await SpritePilot.shared()
      #expect(shared === again && shared !== hero && shared.appearance == .sentry)
      #expect(hero.appearance == .hero && shared.meshes.count == 736)
      #expect(Set(shared.textures.map(ObjectIdentifier.init)).count == shared.atlas.pages.count)
      let first = SpritePilot(resources: shared, name: "first.guard")
      let second = SpritePilot(resources: again, name: "second.guard")
      let owner = Entity()
      owner.addChild(first.root)
      owner.addChild(second.root)
      var walking = DuelFighter(position: .zero, yaw: 0, health: 100)
      var attacking = DuelFighter(position: .zero, yaw: .pi / 2, health: 100)
      var thrust = DuelAction(kind: .thrust, direction: [-1, 0])
      thrust.elapsed = thrust.profile.windup + thrust.profile.active / 2
      attacking.action = thrust
      first.present(fighter: walking, clip: "walk", time: 0.4, reference: [:], relativeTo: owner)
      second.present(fighter: attacking, clip: "thrust", time: 0, reference: [:], relativeTo: owner)
      let secondFrame = try #require(second.presentation)
      #expect(first.presentation?.boundFrame == "walk.d3.s6")
      #expect(secondFrame.boundFrame == "thrust.d5.s6")
      #expect(first.card.model?.mesh === shared.meshes["walk.d3.s6"])
      #expect(second.card.model?.mesh === shared.meshes["thrust.d5.s6"])
      let colourEntity = first.card
      let secondEntity = second.card
      let secondRevision = second.revision
      walking.hitFlash = 0.1
      first.present(fighter: walking, clip: "hit", time: 0.08, reference: [:], relativeTo: owner)
      #expect(first.card !== colourEntity && first.presentation?.whiteSilhouette == true)
      #expect(second.card === secondEntity && second.presentation?.whiteSilhouette == false)
      #expect(second.presentation?.boundFrame == secondFrame.boundFrame)
      #expect(second.revision == secondRevision)
      let normal = try #require(second.card.model?.materials.first as? UnlitMaterial)
      #expect(normal.color.texture?.swizzle.red == .red)
      walking.hitFlash = 0
      first.present(fighter: walking, clip: "walk", time: 0.4, reference: [:], relativeTo: owner)
      #expect(first.card === colourEntity && first.presentation?.whiteSilhouette == false)
      first.reset()
      first.present(fighter: walking, clip: "idle", time: 0, reference: [:], relativeTo: owner)
      #expect(second.presentation?.boundFrame == secondFrame.boundFrame)
      #expect(second.revision == secondRevision)
      #expect(first.root.children.count == 2 && second.root.children.count == 2)
      #expect(first.resources === second.resources)
    }

    @Test func malformedProfilesAndMissingPicturesCannotReachPresentation() async throws {
      let original = try manifest()
      for mutation in ["profile", "schema", "page-name", "page-index", "missing-frame", "reaction"]
      {
        var data = original
        switch mutation {
        case "profile": data["appearance"] = "mannequin-hero-pilot"
        case "schema": data["version"] = 1
        case "page-name":
          var pages = try #require(data["pages"] as? [[String: Any]])
          pages[0]["file"] = "mannequin-atlas-0.png"
          data["pages"] = pages
        case "page-index", "missing-frame":
          var frames = try #require(data["frames"] as? [[String: Any]])
          if mutation == "missing-frame" {
            frames.removeLast()
          } else {
            frames[0]["page"] = (try #require(data["pages"] as? [[String: Any]])).count
          }
          data["frames"] = frames
        default:
          var clips = try #require(data["clips"] as? [String: [String: Any]])
          clips["hit"]?.removeValue(forKey: "eventStart")
          data["clips"] = clips
        }
        let decoded = try JSONDecoder().decode(
          SpriteAtlas.self, from: JSONSerialization.data(withJSONObject: data))
        #expect(throws: SpriteAtlas.Failure.self) { try decoded.validate(appearance: .sentry) }
      }
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
        "missing-sentry-\(UUID().uuidString).bundle")
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      defer { try? FileManager.default.removeItem(at: folder) }
      let info = [
        "CFBundleIdentifier": "lauder.tests.missing-sentry", "CFBundlePackageType": "BNDL",
      ]
      try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(
        to: folder.appendingPathComponent("Info.plist"))
      try JSONSerialization.data(withJSONObject: original).write(
        to: folder.appendingPathComponent("sentry-atlas.json"))
      let bundle = try #require(Bundle(url: folder))
      // A main-bundle cache must not conceal this other bundle's absent page payloads.
      _ = try await SpritePilot.shared(appearance: .sentry)
      do {
        _ = try await SpritePilot.shared(bundle: bundle, appearance: .sentry)
        Issue.record("A valid manifest without its images must not create a sentry presenter")
      } catch let error as SpriteAtlas.Failure {
        #expect(error.description.contains("missing page"))
      }
    }

    @Test func liveGuardValidationRejectsAStaleMeshAndStaleAuthoritativeInputs() async throws {
      let resources = try await SpritePilot.shared(appearance: .sentry)
      let pilot = SpritePilot(resources: resources)
      let owner = Entity()
      owner.addChild(pilot.root)
      var fighter = DuelFighter(position: .zero, yaw: 0, health: 100)
      pilot.present(fighter: fighter, clip: "walk", time: 0.4, reference: [:], relativeTo: owner)
      #expect(
        pilot.validatesPresentation(fighter: fighter, clip: "walk", time: 0.4, relativeTo: owner))
      let original = try #require(pilot.card.model)
      let idle = try #require(resources.meshes["idle.d3.s0"])
      pilot.card.model = ModelComponent(mesh: idle, materials: original.materials)
      #expect(pilot.presentation?.frame == pilot.presentation?.boundFrame)
      #expect(
        !pilot.validatesPresentation(fighter: fighter, clip: "walk", time: 0.4, relativeTo: owner))
      pilot.card.model = original
      #expect(
        pilot.validatesPresentation(fighter: fighter, clip: "walk", time: 0.4, relativeTo: owner))
      #expect(
        !pilot.validatesPresentation(fighter: fighter, clip: "walk", time: 0.6, relativeTo: owner))
      fighter.action = DuelAction(kind: .sweep, direction: [0, -1])
      #expect(
        !pilot.validatesPresentation(fighter: fighter, clip: "sweep", time: 0, relativeTo: owner))
      pilot.present(fighter: fighter, clip: "sweep", time: 0, reference: [:], relativeTo: owner)
      #expect(
        pilot.validatesPresentation(fighter: fighter, clip: "sweep", time: 0, relativeTo: owner))
    }
  }
#endif
