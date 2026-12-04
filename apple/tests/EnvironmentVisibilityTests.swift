import RealityKit
import Testing
import simd

@testable import Lauder

@MainActor
struct EnvironmentVisibilityTests {
  @Test func stableBodyEnvelopeDetectsPartialOcclusionBetweenSparseRays() {
    let view = CameraProjection(
      eye: [0, 1, 10], target: [0, 1, 0], fieldOfView: 24, aspect: 1,
      orthographicHeight: 10)
    let body = SectionCutaway.Body(at: .zero)
    let low = SIMD3<Float>(0.2, 0.6, 2)
    let high = SIMD3<Float>(0.25, 0.8, 2.2)
    #expect(
      !raysObstruct(
        minimum: low, maximum: high, points: [[0, 0.15, 0], [0, 0.95, 0], [0, 1.7, 0]],
        projection: view))
    #expect(SectionCutaway.obstructs(minimum: low, maximum: high, body: body, projection: view))
    #expect(
      !SectionCutaway.obstructs(
        minimum: low - [0, 0, 5], maximum: high - [0, 0, 5], body: body, projection: view))
  }

  @Test func transitionsFreezeOnPauseAndWaitBeforeRestoring() {
    var fade = EnvironmentPresentation.Appearance()
    fade.update(hidden: true, deltaTime: 0, immediate: true, delayRestore: true)
    #expect(fade.opacity == 0)
    for _ in 0..<30 {
      fade.update(hidden: false, deltaTime: 0, immediate: false, delayRestore: true)
    }
    #expect(fade.opacity == 0 && fade.clearTime == 0)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    #expect(fade.opacity == 0)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    #expect(fade.opacity > 0 && fade.opacity < 1)
    fade.update(hidden: true, deltaTime: 0.1, immediate: false, delayRestore: true)
    #expect(fade.opacity == 0 && fade.clearTime == 0)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    fade.update(hidden: false, deltaTime: 0.1, immediate: false, delayRestore: true)
    #expect(fade.opacity == 1)
  }

  @Test func groundFloorRemainsVisibleWhileMembershipOwnsRoofVisibility() {
    var state = EnvironmentVisibility()
    for inside in [false, true, false] {
      state.update(level: .ground, insideBuilding: inside)
      #expect(state.hidesRoof == inside)
      #expect(!state.hidesStorey(.ground))
    }
    #expect(DungeonLayout.levels.map(\.id) == [.ground])
    #expect(DungeonLayout.stairs.isEmpty)
  }

  @Test func doorwayEligibilityComesFromGameplayAndDoesNotFlickerDuringStickNudges() throws {
    var run = DungeonRun()
    let environment = EnvironmentPresentation()
    let camera = WorldCamera()
    for target: SIMD2<Float> in [[3, 3], [3, 0.75], [2.34, 0.75]] {
      for _ in 0..<900 {
        let offset = target - run.hero.position
        if simd_length(offset) < 0.02 { break }
        run.step(
          .init(movement: simd_normalize(offset) * min(1, simd_length(offset) * 8)),
          deltaTime: 1 / 60)
      }
      try #require(simd_distance(run.hero.position, target) < 0.04)
    }
    try #require(run.heroInsideBuilding)
    var low = run.hero.position.x
    var high = low
    for frame in 0..<360 {
      let direction: Float = frame % 24 < 12 ? 0.45 : -0.45
      run.step(.init(movement: [direction, 0]), deltaTime: 1 / 60)
      low = min(low, run.hero.position.x)
      high = max(high, run.hero.position.x)
      camera.reset(hero: run.hero.position, enemy: run.hero.position, isFocused: false)
      environment.present(run, projection: camera.projection(aspect: 2), deltaTime: 1 / 60)
      #expect(run.heroInsideBuilding && environment.interiorVisible)
      #expect(!environment.roofVisible)
    }
    #expect(low < 2.38 && high > 2.38, "Real movement crosses the body's entry threshold")
    // Fully clearing the doorway restores outside membership for both owners.
    for _ in 0..<30 { run.step(.init(movement: [1, 0]), deltaTime: 1 / 60) }
    camera.reset(hero: run.hero.position, enemy: run.hero.position, isFocused: false)
    environment.present(run, projection: camera.projection(aspect: 2), deltaTime: 1 / 60)
    #expect(!run.heroInsideBuilding && !environment.interiorVisible)
  }

  @Test func sharedProjectionDetectsOffAxisBlockersAndRejectsGeometryBehindTheActor() throws {
    for height: Float? in [WorldCamera.orthographicHeight(forPitch: 35), nil] {
      let rig = CameraRig(
        offset: WorldCamera.offset, fieldOfView: WorldCamera.fieldOfView, over: .zero,
        orthographicHeight: height)
      let view = rig.projection(aspect: 2)
      let point = SIMD3<Float>(5, 1, -3)
      let screen = try #require(view.screen(ofWorld: point))
      let ray = try #require(view.ray(atScreen: screen))
      let unit = simd_normalize(ray.direction)
      let blocker = point - unit * 3
      #expect(
        SectionCutaway.obstructs(
          minimum: blocker - SIMD3(repeating: 0.1), maximum: blocker + SIMD3(repeating: 0.1),
          body: .init(minimum: point, maximum: point), projection: view))
      let behind = point + unit * 3
      #expect(
        !SectionCutaway.obstructs(
          minimum: behind - SIMD3(repeating: 0.1), maximum: behind + SIMD3(repeating: 0.1),
          body: .init(minimum: point, maximum: point), projection: view))
      let wrong = point + [5, 3, 5]
      #expect(
        !SectionCutaway.obstructs(
          minimum: wrong - SIMD3(repeating: 0.1), maximum: wrong + SIMD3(repeating: 0.1),
          body: .init(minimum: point, maximum: point), projection: view))
    }
  }

  private func raysObstruct(
    minimum: SIMD3<Float>, maximum: SIMD3<Float>, points: [SIMD3<Float>],
    projection: CameraProjection
  ) -> Bool {
    points.contains { point in
      guard let screen = projection.screen(ofWorld: point),
        let ray = projection.ray(atScreen: screen),
        let entry = projection.entry(along: ray, minimum: minimum, maximum: maximum)
      else { return false }
      let end = simd_dot(point - ray.origin, ray.direction) / simd_length_squared(ray.direction)
      return entry < end - 0.05
    }
  }
}
