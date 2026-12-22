#include "simulation.hpp"

#include <cmath>
#include <cstdlib>
#include <iostream>
#include <stdexcept>
#include <string>

using namespace lauder;

namespace {

void expect(bool condition, const std::string& message) {
  if (!condition) throw std::runtime_error(message);
}

float distance(Vec2 a, Vec2 b) { return std::hypot(a.x - b.x, a.z - b.z); }

Scene emptyScene() {
  Scene scene;
  scene.bounds = {{-6, -1, -5}, {6, 3, 7}};
  scene.heroSpawn = {0, 0};
  scene.enemySpawn = {0, -1};
  scene.packagePosition = {-4, -3};
  scene.exitPosition = {0, 5.7f};
  return scene;
}

Scene doorwayFixture() {
  Scene scene = emptyScene();
  scene.heroSpawn = {0, 5.5f};
  scene.enemySpawn = {2, -2};
  // A split wall and a post force navigation through an opening and around a corner.
  scene.colliders = {
      {{-6, 0, 3.5f}, {-1, 2, 3.7f}},
      {{1, 0, 3.5f}, {6, 2, 3.7f}},
      {{-.5f, 0, -.6f}, {.5f, .8f, .6f}},
  };
  return scene;
}

void run(Simulation& simulation, float seconds, Input input = {}) {
  const int ticks = static_cast<int>(std::round(seconds / Simulation::fixedStep));
  for (int i = 0; i < ticks; ++i) {
    simulation.update(input, Simulation::fixedStep);
    input.attackPressed = input.dodgePressed = false;
  }
}

void walkTo(Simulation& simulation, Vec2 destination) {
  const auto path = findPath(simulation.scene(), simulation.hero().position, destination);
  expect(!path.empty(), "test destination must have a real navigation route");
  for (const auto waypoint : path) {
    for (int tick = 0; tick < 1500 && distance(simulation.hero().position, waypoint) > 0.015f;
         ++tick) {
      if (simulation.outcome() != Outcome::Playing) return;
      const Vec2 before = simulation.hero().position;
      const float span = distance(before, waypoint);
      const float scale = std::min(1.0f, span / (2.6f * Simulation::fixedStep));
      simulation.update(
          {{(waypoint.x - before.x) / span * scale, (waypoint.z - before.z) / span * scale}},
          Simulation::fixedStep);
    }
    expect(distance(simulation.hero().position, waypoint) <= 0.015f,
           "shared movement must actually follow the generated path");
  }
}

void doorwayNavigationAndCornerClearance() {
  const auto scene = doorwayFixture();
  const Vec2 start{2.5f, 5.5f};
  const Vec2 end{2.5f, -1};
  expect(!lineOfSight(scene, start, end), "solid front wall must occlude the direct route");
  const auto path = findPath(scene, start, end);
  expect(path.size() >= 2, "A* must route through the doorway, not through the wall");
  Vec2 current = start;
  bool crossedDoor = false;
  for (Vec2 waypoint : path) {
    for (int sample = 0; sample < 500 && distance(current, waypoint) > 0.01f; ++sample) {
      const float span = distance(current, waypoint);
      const float step = std::min(0.04f, span);
      const Vec2 next = moveCircle(
          scene, current,
          {(waypoint.x - current.x) / span * step, (waypoint.z - current.z) / span * step});
      expect(distance(current, next) > 0.005f, "path must not strand the circle against a corner");
      expect(circleClear(scene, next), "every traversed sample must clear collision geometry");
      if (next.z < 3.7f && next.z > 3.5f) {
        expect(std::abs(next.x) <= 0.73f, "doorway must preserve full body-radius clearance");
        crossedDoor = true;
      }
      current = next;
    }
    expect(distance(current, waypoint) < 0.011f, "waypoint must be physically reachable");
  }
  expect(crossedDoor && distance(current, end) < 0.02f,
         "route must enter through the real opening");

  auto narrow = emptyScene();
  narrow.bounds = {{-2, -1, -2}, {2, 3, 2}};
  narrow.colliders = {{{-2, 0, -0.1f}, {-0.2f, 2, 0.1f}}, {{0.2f, 0, -0.1f}, {2, 2, 0.1f}}};
  expect(findPath(narrow, {0, 1}, {0, -1}).empty(),
         "an opening narrower than the body must not admit a diagonal corner-cut path");
}

void highSpeedMovementAndHeightFiltering() {
  auto scene = emptyScene();
  scene.colliders = {{{-0.005f, 0, -5}, {0.005f, 2, 7}},
                     {{-6, -0.3f, -5}, {6, 0, 7}},
                     {{-6, 2, -5}, {6, 2.2f, 7}}};
  const Vec2 stopped = moveCircle(scene, {-4, 0}, {12, 2});
  expect(stopped.x <= -0.28f, "a large displacement must not tunnel through a 1 cm wall");
  expect(stopped.z > 1.9f, "collision must still allow sliding along the wall");
  expect(circleClear(scene, stopped), "resolved movement cannot penetrate geometry");
  expect(circleClear(scene, {-2, 0}), "floor and overhead lintel cannot obstruct ground travel");
  const Vec2 tangent = moveCircle(scene, {-0.285f, 0}, {0, 1});
  expect(tangent.z > 0.99f, "an actor exactly touching a wall must still slide parallel to it");
  const Vec2 bounded = moveCircle(scene, {-2, 0}, {-100, 0});
  expect(bounded.x >= scene.bounds.min.x + Simulation::actorRadius,
         "a large displacement must also respect world bounds");
}

void terrainContact() {
  auto scene = emptyScene();
  scene.groundY = 1.25f;
  expect(groundHeight(scene, {0, 0}) == scene.groundY, "a flat fixture uses the ground plane");
  scene.terrain = {{-1, 2}, .5f, 3, 2, {0, 2, 4, 4, 10, 16}};
  expect(groundHeight(scene, {-.5f, 2}) == 2 && groundHeight(scene, {-1, 2.5f}) == 4,
         "height samples must advance along X first and then Z");
  expect(groundHeight(scene, {-.75f, 2.125f}) == 2.5f,
         "a point between samples must blend all four surrounding heights");
  expect(groundHeight(scene, {0, 2.5f}) == 16 && groundHeight(scene, {1, 2.25f}) == 10 &&
             groundHeight(scene, {-2, 0}) == 0,
         "the last grid cell and outlying markers must clamp to the boundary");
  auto passed = moveCircle(scene, {-1, 2}, {1, 0});
  expect(distance(passed, {0, 2}) < .001f, "rendered slopes must not add horizontal obstacles");
}

void committedAttackAndRecovery() {
  Simulation simulation(emptyScene());
  run(simulation, 0.15f, {.attackPressed = true});
  expect(simulation.hero().action == Action::AttackWindup && simulation.enemy().health == 100,
         "windup must be visible before damage");
  const float progress = attackProgress(simulation.hero(), true);
  run(simulation, 0.07f);
  expect(simulation.enemy().health == 65, "active contact should land exactly one hit");
  expect(attackProgress(simulation.hero(), true) > progress,
         "visual phase must follow the rule clock");
  run(simulation, 0.16f, {.attackPressed = true});
  expect(simulation.hero().action == Action::AttackRecovery && simulation.enemy().health == 65,
         "an extra press cannot cancel commitment or multiply damage");
  run(simulation, 0.30f);
  expect(simulation.hero().action == Action::Idle, "recovery must return to a controllable idle");

  auto wall = emptyScene();
  wall.heroSpawn = {0, 0.4f};
  wall.enemySpawn = {0, -0.4f};
  wall.colliders = {{{-6, 0, -0.05f}, {6, 2, 0.05f}}};
  Simulation separated(wall);
  run(separated, 1.5f, {.attackPressed = true});
  expect(separated.hero().health == 100 && separated.enemy().health == 100,
         "melee and enemy windup must not attack through a wall");
}

void guardDodgePauseAndRetry() {
  Simulation exposed(emptyScene());
  run(exposed, 0.90f);
  expect(exposed.hero().health == 70, "one unguarded enemy strike should deal 30 damage");
  Simulation guarded(emptyScene());
  run(guarded, 0.90f, {.guardHeld = true});
  expect(guarded.hero().health == 95,
         "facing guard should reduce the same strike to 5 chip damage");
  Simulation wrongFacing(emptyScene());
  wrongFacing.update({{1, 0}}, Simulation::fixedStep);
  run(wrongFacing, 0.90f, {.guardHeld = true});
  expect(wrongFacing.hero().health == 70,
         "guard must not protect an attack outside its facing arc");

  Simulation dodged(emptyScene());
  run(dodged, 0.58f);
  expect(dodged.enemy().action == Action::AttackWindup,
         "dodge test must react to a real telegraph");
  run(dodged, 0.24f, {{0, -1}, false, false, true});
  expect(dodged.hero().health == 100, "a dodge covering the active strike must avoid its damage");
  expect(distance(dodged.hero().position, dodged.enemy().position) >=
             Simulation::actorRadius * 2 - 0.001f,
         "dodging into an opponent cannot overlap actor bodies");

  Simulation paused(emptyScene());
  run(paused, 0.20f);
  const auto enemy = paused.enemy();
  const float elapsed = paused.elapsed();
  paused.setPaused(true);
  run(paused, 1, {{1, 0}, true, false, true});
  expect(paused.elapsed() == elapsed && paused.enemy().actionTime == enemy.actionTime &&
             distance(paused.enemy().position, enemy.position) == 0,
         "Pause freezes movement, telegraphs, damage and the rule clock");
  paused.setPaused(false);
  run(paused, 0.01f);
  expect(paused.hero().action == Action::Idle,
         "paused attack/dodge presses must not replay on resume");

  exposed.setPaused(true);
  exposed.retry();
  expect(exposed.hero().health == 100 && exposed.enemy().health == 100 && exposed.elapsed() == 0 &&
             exposed.outcome() == Outcome::Playing && !exposed.paused() &&
             !exposed.carryingPackage(),
         "retry resets health, clocks, outcome, pickup state and pause together");
}

void missionAndPursuitUseTheSameGeometry() {
  auto scene = doorwayFixture();
  scene.enemyEnabled = false;
  Simulation mission(scene);
  run(mission, 0.10f);
  expect(mission.outcome() == Outcome::Playing, "exit cannot win without the package");
  walkTo(mission, scene.packagePosition);
  expect(mission.carryingPackage() && mission.outcome() == Outcome::Playing,
         "recovering the package still requires the return trip");
  walkTo(mission, scene.exitPosition);
  expect(mission.outcome() == Outcome::Won,
         "the real doorway route must permit a complete mission");
  mission.retry();
  expect(!mission.carryingPackage() && mission.outcome() == Outcome::Playing,
         "retry restores the mission pickup");

  scene.enemyEnabled = true;
  Simulation chase(scene);
  run(chase, 8.0f, {.guardHeld = true});
  expect(chase.enemy().position.z > 4.0f,
         "enemy navigation must leave the room through the doorway");
  expect(chase.hero().health < 100, "pursuit should reach a real melee engagement outside");
}

void fixedStepIsIndependentOfRenderCadence() {
  auto scene = emptyScene();
  scene.enemyEnabled = false;
  Simulation slow(scene);
  Simulation fast(scene);
  for (int frame = 0; frame < 30; ++frame) slow.update({{1, 0}}, 1.0f / 30);
  for (int frame = 0; frame < 120; ++frame) fast.update({{1, 0}}, 1.0f / 120);
  expect(distance(slow.hero().position, fast.hero().position) < 0.00001f &&
             slow.elapsed() == fast.elapsed(),
         "30 Hz and 120 Hz render updates must produce the same fixed-step rule state");
  Simulation edge(scene);
  edge.update({.attackPressed = true}, Simulation::fixedStep / 4);
  expect(edge.hero().action == Action::Idle, "substep frame should not advance the rules early");
  edge.update({}, Simulation::fixedStep * 3 / 4);
  expect(edge.hero().action == Action::AttackWindup,
         "a press between fixed ticks must be retained once");
}

}  // namespace

int main() {
  try {
    doorwayNavigationAndCornerClearance();
    highSpeedMovementAndHeightFiltering();
    terrainContact();
    committedAttackAndRecovery();
    guardDodgePauseAndRetry();
    missionAndPursuitUseTheSameGeometry();
    fixedStepIsIndependentOfRenderCadence();
    std::cout << "Simulation: 7 behavioral groups passed\n";
    return EXIT_SUCCESS;
  } catch (const std::exception& error) {
    std::cerr << "Simulation test failed: " << error.what() << '\n';
    return EXIT_FAILURE;
  }
}
