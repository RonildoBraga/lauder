#include "simulation.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <queue>
#include <stdexcept>
#include <utility>

namespace lauder {
namespace {

constexpr float epsilon = 0.00001f;
constexpr float heroSpeed = 2.6f;
constexpr float enemySpeed = 1.65f;
constexpr float dodgeSpeed = 6.8f;
constexpr float dodgeDuration = 0.22f;
constexpr float heroReach = 1.3f;
constexpr float enemyReach = 1.4f;

Vec2 add(Vec2 a, Vec2 b) { return {a.x + b.x, a.z + b.z}; }
Vec2 sub(Vec2 a, Vec2 b) { return {a.x - b.x, a.z - b.z}; }
Vec2 mul(Vec2 a, float scale) { return {a.x * scale, a.z * scale}; }
float dot(Vec2 a, Vec2 b) { return a.x * b.x + a.z * b.z; }
float lengthSquared(Vec2 a) { return dot(a, a); }
float length(Vec2 a) { return std::sqrt(lengthSquared(a)); }
bool finite(Vec2 a) { return std::isfinite(a.x) && std::isfinite(a.z); }
Vec2 normalized(Vec2 a) {
  const float magnitude = length(a);
  return magnitude > epsilon ? mul(a, 1.0f / magnitude) : Vec2{};
}

bool blocksBody(const Scene& scene, const Aabb3& box) {
  return box.max.y > scene.groundY + 0.05f && box.min.y < scene.groundY + Simulation::actorHeight;
}

bool segmentIntersects(Vec2 start, Vec2 end, const Aabb3& box) {
  float enter = 0;
  float leave = 1;
  const std::array<float, 2> origin{start.x, start.z};
  const std::array<float, 2> delta{end.x - start.x, end.z - start.z};
  const std::array<float, 2> minimum{box.min.x, box.min.z};
  const std::array<float, 2> maximum{box.max.x, box.max.z};
  for (int axis = 0; axis < 2; ++axis) {
    if (std::abs(delta[axis]) < epsilon) {
      if (origin[axis] < minimum[axis] || origin[axis] > maximum[axis]) return false;
      continue;
    }
    float near = (minimum[axis] - origin[axis]) / delta[axis];
    float far = (maximum[axis] - origin[axis]) / delta[axis];
    if (near > far) std::swap(near, far);
    enter = std::max(enter, near);
    leave = std::min(leave, far);
    if (enter > leave) return false;
  }
  return true;
}

bool circlePathClear(const Scene& scene, Vec2 start, Vec2 end, float radius) {
  if (!circleClear(scene, start, radius) || !circleClear(scene, end, radius)) return false;
  // Test against the complete swept circle, including rounded rectangle corners.
  // A segment can hit an edge's radius strip or one of the four corner disks.
  const Vec2 delta = sub(end, start);
  const float spanSquared = lengthSquared(delta);
  const float sweepRadius = std::max(0.0f, radius - epsilon);
  for (const auto& box : scene.colliders) {
    if (!blocksBody(scene, box)) continue;
    auto horizontal = box;
    horizontal.min.x -= sweepRadius;
    horizontal.max.x += sweepRadius;
    auto vertical = box;
    vertical.min.z -= sweepRadius;
    vertical.max.z += sweepRadius;
    if (segmentIntersects(start, end, horizontal) || segmentIntersects(start, end, vertical)) {
      return false;
    }
    for (float x : {box.min.x, box.max.x}) {
      for (float z : {box.min.z, box.max.z}) {
        const Vec2 corner{x, z};
        const float t = spanSquared > epsilon
                            ? std::clamp(dot(sub(corner, start), delta) / spanSquared, 0.0f, 1.0f)
                            : 0.0f;
        if (lengthSquared(sub(corner, add(start, mul(delta, t)))) < sweepRadius * sweepRadius)
          return false;
      }
    }
  }
  return true;
}

}  // namespace

float groundHeight(const Scene& scene, Vec2 position) {
  const auto& grid = scene.terrain;
  if (grid.heights.empty()) return scene.groundY;
  if (!finite(position) || !finite(grid.origin) || !std::isfinite(grid.step) || grid.step <= 0 ||
      grid.columns < 2 || grid.rows < 2 ||
      grid.heights.size() != static_cast<std::size_t>(grid.columns) * grid.rows)
    throw std::invalid_argument("Invalid terrain sample");

  // Use the final cell at the outer edge, including for markers beyond the grid.
  const float x =
      std::clamp((position.x - grid.origin.x) / grid.step, 0.f, float(grid.columns - 1));
  const float z = std::clamp((position.z - grid.origin.z) / grid.step, 0.f, float(grid.rows - 1));
  const int column = std::min(static_cast<int>(x), grid.columns - 2);
  const int row = std::min(static_cast<int>(z), grid.rows - 2);
  auto interpolateRow = [&](int r) {
    const auto index = static_cast<std::size_t>(r) * grid.columns + column;
    return std::lerp(grid.heights[index], grid.heights[index + 1], x - column);
  };
  return std::lerp(interpolateRow(row), interpolateRow(row + 1), z - row);
}

float actionDuration(Action action, bool hero) {
  switch (action) {
    case Action::AttackWindup:
      return hero ? 0.18f : 0.65f;
    case Action::AttackActive:
      return 0.12f;
    case Action::AttackRecovery:
      return hero ? 0.32f : 0.70f;
    case Action::Dodge:
      return dodgeDuration;
    case Action::Idle:
      return std::numeric_limits<float>::infinity();
  }
  return 0;
}

float attackProgress(const Actor& actor, bool hero) {
  float offset = 0;
  switch (actor.action) {
    case Action::AttackWindup:
      break;
    case Action::AttackActive:
      offset = actionDuration(Action::AttackWindup, hero);
      break;
    case Action::AttackRecovery:
      offset =
          actionDuration(Action::AttackWindup, hero) + actionDuration(Action::AttackActive, hero);
      break;
    default:
      return 0;
  }
  const float total = actionDuration(Action::AttackWindup, hero) +
                      actionDuration(Action::AttackActive, hero) +
                      actionDuration(Action::AttackRecovery, hero);
  return std::clamp((offset + actor.actionTime) / total, 0.0f, 1.0f);
}

namespace {

bool attackConnects(const Scene& scene, const Actor& source, const Actor& target, float reach) {
  const Vec2 offset = sub(target.position, source.position);
  return target.health > 0 && lengthSquared(offset) <= reach * reach &&
         dot(source.facing, normalized(offset)) >= 0.5f &&
         lineOfSight(scene, source.position, target.position);
}

}  // namespace

bool circleClear(const Scene& scene, Vec2 position, float radius) {
  if (!finite(position) || !std::isfinite(radius) || radius <= 0) return false;
  if (position.x < scene.bounds.min.x + radius || position.x > scene.bounds.max.x - radius ||
      position.z < scene.bounds.min.z + radius || position.z > scene.bounds.max.z - radius) {
    return false;
  }
  for (const auto& box : scene.colliders) {
    if (!blocksBody(scene, box)) continue;
    const Vec2 closest{std::clamp(position.x, box.min.x, box.max.x),
                       std::clamp(position.z, box.min.z, box.max.z)};
    if (lengthSquared(sub(position, closest)) < radius * radius - epsilon) return false;
  }
  return true;
}

Vec2 moveCircle(const Scene& scene, Vec2 start, Vec2 displacement, float radius) {
  if (!circleClear(scene, start, radius) || !finite(displacement)) return start;
  const float distance = length(displacement);
  if (!std::isfinite(distance) || distance <= epsilon) return start;
  // Bounded travel increments and an exact sweep prevent a fast dodge from
  // skipping a thin wall. Axis sweeps allow sliding without corner clipping.
  const float stepCount = std::ceil(distance / std::max(0.02f, radius * 0.35f));
  if (stepCount > 1000000) return start;
  const int steps = static_cast<int>(stepCount);
  const Vec2 increment = mul(displacement, 1.0f / static_cast<float>(steps));
  Vec2 position = start;
  for (int index = 0; index < steps; ++index) {
    const Vec2 candidate = add(position, increment);
    if (circlePathClear(scene, position, candidate, radius)) {
      position = candidate;
    } else {
      const Vec2 xOnly{position.x + increment.x, position.z};
      if (circlePathClear(scene, position, xOnly, radius)) position = xOnly;
      const Vec2 zOnly{position.x, position.z + increment.z};
      if (circlePathClear(scene, position, zOnly, radius)) position = zOnly;
    }
  }
  return position;
}

bool lineOfSight(const Scene& scene, Vec2 start, Vec2 end) {
  if (!finite(start) || !finite(end)) return false;
  for (const auto& box : scene.colliders) {
    if (blocksBody(scene, box) && segmentIntersects(start, end, box)) return false;
  }
  return true;
}

std::vector<Vec2> findPath(const Scene& scene, Vec2 start, Vec2 end, float radius) {
  if (!circleClear(scene, start, radius) || !circleClear(scene, end, radius)) return {};
  if (circlePathClear(scene, start, end, radius)) return {end};
  constexpr float cell = 0.25f;
  const float originX = scene.bounds.min.x + radius;
  const float originZ = scene.bounds.min.z + radius;
  const float columns = (scene.bounds.max.x - radius - originX) / cell;
  const float rows = (scene.bounds.max.z - radius - originZ) / cell;
  if (!std::isfinite(columns) || !std::isfinite(rows) || columns < 0 || rows < 0 ||
      columns >= 512 || rows >= 512)
    return {};
  const int width = static_cast<int>(columns) + 1;
  const int height = static_cast<int>(rows) + 1;
  const int count = width * height;
  auto point = [&](int id) {
    return Vec2{originX + (id % width) * cell, originZ + (id / width) * cell};
  };
  std::vector<bool> clear(count);
  for (int id = 0; id < count; ++id) clear[id] = circleClear(scene, point(id), radius);
  auto nearest = [&](Vec2 position) {
    int result = -1;
    float best = std::numeric_limits<float>::infinity();
    for (int id = 0; id < count; ++id) {
      if (!clear[id]) continue;
      const float distance = lengthSquared(sub(point(id), position));
      if (distance < best && circlePathClear(scene, position, point(id), radius)) {
        best = distance;
        result = id;
      }
    }
    return result;
  };
  const int first = nearest(start);
  const int last = nearest(end);
  if (first < 0 || last < 0) return {};
  struct Candidate {
    float score;
    int id;
    bool operator>(const Candidate& other) const {
      return score == other.score ? id > other.id : score > other.score;
    }
  };
  std::priority_queue<Candidate, std::vector<Candidate>, std::greater<>> open;
  std::vector<float> costs(count, std::numeric_limits<float>::infinity());
  std::vector<int> previous(count, -1);
  std::vector<bool> closed(count, false);
  costs[first] = 0;
  open.push({length(sub(point(first), end)), first});
  constexpr std::array<std::pair<int, int>, 8> offsets{
      {{-1, 0}, {1, 0}, {0, -1}, {0, 1}, {-1, -1}, {1, -1}, {-1, 1}, {1, 1}}};
  while (!open.empty()) {
    const int current = open.top().id;
    open.pop();
    if (closed[current]) continue;
    if (current == last) break;
    closed[current] = true;
    const int x = current % width;
    const int z = current / width;
    for (auto [dx, dz] : offsets) {
      const int nextX = x + dx;
      const int nextZ = z + dz;
      if (nextX < 0 || nextX >= width || nextZ < 0 || nextZ >= height) continue;
      const int next = nextZ * width + nextX;
      if (!clear[next] || closed[next]) continue;
      if (dx != 0 && dz != 0 && (!clear[z * width + nextX] || !clear[nextZ * width + x])) continue;
      if (!circlePathClear(scene, point(current), point(next), radius)) continue;
      const float cost = costs[current] + ((dx && dz) ? cell * 1.41421356f : cell);
      if (cost >= costs[next]) continue;
      costs[next] = cost;
      previous[next] = current;
      open.push({cost + length(sub(point(next), point(last))), next});
    }
  }
  if (first != last && previous[last] < 0) return {};
  std::vector<Vec2> reverse;
  for (int id = last; id >= 0; id = previous[id]) {
    reverse.push_back(point(id));
    if (id == first) break;
  }
  std::reverse(reverse.begin(), reverse.end());
  reverse.push_back(end);
  // Keep only waypoints necessary for a swept circle to clear the geometry.
  std::vector<Vec2> result;
  Vec2 cursor = start;
  for (std::size_t index = 0; index < reverse.size();) {
    std::size_t furthest = index;
    while (furthest + 1 < reverse.size() &&
           circlePathClear(scene, cursor, reverse[furthest + 1], radius)) {
      ++furthest;
    }
    cursor = reverse[furthest];
    result.push_back(cursor);
    index = furthest + 1;
  }
  return result;
}

Simulation::Simulation(Scene scene) : scene_(std::move(scene)) {
  auto validBox = [](const Aabb3& box) {
    return std::isfinite(box.min.x) && std::isfinite(box.min.y) && std::isfinite(box.min.z) &&
           std::isfinite(box.max.x) && std::isfinite(box.max.y) && std::isfinite(box.max.z) &&
           box.min.x <= box.max.x && box.min.y <= box.max.y && box.min.z <= box.max.z;
  };
  if (!validBox(scene_.bounds) || !std::isfinite(scene_.groundY) ||
      !std::all_of(scene_.colliders.begin(), scene_.colliders.end(), validBox) ||
      !circleClear(scene_, scene_.heroSpawn) ||
      (scene_.enemyEnabled && !circleClear(scene_, scene_.enemySpawn)) ||
      !finite(scene_.packagePosition) || !finite(scene_.exitPosition) ||
      !std::isfinite(scene_.packageRadius) || scene_.packageRadius <= 0 ||
      !std::isfinite(scene_.exitRadius) || scene_.exitRadius <= 0) {
    throw std::invalid_argument("Scene requires finite geometry and unobstructed actor spawns");
  }
  retry();
}

void Simulation::retry() {
  hero_ = Actor{};
  enemy_ = Actor{};
  hero_.position = scene_.heroSpawn;
  enemy_.position = scene_.enemySpawn;
  if (!scene_.enemyEnabled) enemy_.health = 0;
  enemy_.facing = mul(hero_.facing, -1);
  outcome_ = Outcome::Playing;
  carryingPackage_ = paused_ = heroHit_ = enemyHit_ = pendingAttack_ = pendingDodge_ = false;
  accumulated_ = 0;
  elapsed_ = pathTimer_ = 0;
  pathIndex_ = 0;
  enemyPath_.clear();
}

void Simulation::setPaused(bool paused) {
  paused_ = paused;
  accumulated_ = 0;
  pendingAttack_ = pendingDodge_ = false;
}

void Simulation::update(Input input, float seconds) {
  if (paused_ || outcome_ != Outcome::Playing || !std::isfinite(seconds) || seconds <= 0) return;
  if (!finite(input.movement)) input.movement = {};
  const float magnitude = length(input.movement);
  if (magnitude > 1) input.movement = mul(input.movement, 1.0f / magnitude);
  pendingAttack_ = pendingAttack_ || input.attackPressed;
  pendingDodge_ = pendingDodge_ || input.dodgePressed;
  // Avoid a long catch-up after a desktop stall; Pause itself advances nothing.
  accumulated_ += std::min(seconds, 0.25f);
  while (accumulated_ + 1e-9 >= fixedStep && outcome_ == Outcome::Playing) {
    input.attackPressed = std::exchange(pendingAttack_, false);
    input.dodgePressed = std::exchange(pendingDodge_, false);
    tick(input);
    accumulated_ -= fixedStep;
  }
}

void Simulation::startAttack(Actor& actor, bool hero) {
  actor.action = Action::AttackWindup;
  actor.actionTime = 0;
  actor.guarding = false;
  if (hero)
    heroHit_ = false;
  else
    enemyHit_ = false;
}

void Simulation::advanceAction(Actor& actor, bool hero) {
  if (actor.action == Action::Idle) return;
  actor.actionTime += fixedStep;
  while (actor.actionTime + epsilon >= actionDuration(actor.action, hero)) {
    actor.actionTime -= actionDuration(actor.action, hero);
    switch (actor.action) {
      case Action::AttackWindup:
        actor.action = Action::AttackActive;
        break;
      case Action::AttackActive:
        actor.action = Action::AttackRecovery;
        break;
      case Action::AttackRecovery:
      case Action::Dodge:
        actor.action = Action::Idle;
        actor.actionTime = 0;
        break;
      case Action::Idle:
        break;
    }
  }
}

void Simulation::moveActor(Actor& actor, Vec2 velocity, const Actor& other) {
  const Vec2 before = actor.position;
  const Vec2 candidate = moveCircle(scene_, before, mul(velocity, fixedStep));
  if (other.health <= 0 ||
      lengthSquared(sub(candidate, other.position)) >= 4 * actorRadius * actorRadius) {
    actor.position = candidate;
  }
  actor.speed = length(sub(actor.position, before)) / fixedStep;
}

void Simulation::pursue() {
  enemy_.speed = 0;
  if (enemy_.health <= 0 || enemy_.action != Action::Idle) return;
  const Vec2 offset = sub(hero_.position, enemy_.position);
  if (lengthSquared(offset) > epsilon) enemy_.facing = normalized(offset);
  if (lengthSquared(offset) <= 1.15f * 1.15f &&
      lineOfSight(scene_, enemy_.position, hero_.position)) {
    startAttack(enemy_, false);
    return;
  }
  Vec2 target = hero_.position;
  if (!circlePathClear(scene_, enemy_.position, target, actorRadius)) {
    pathTimer_ -= fixedStep;
    if (pathTimer_ <= 0 || pathIndex_ >= enemyPath_.size()) {
      enemyPath_ = findPath(scene_, enemy_.position, target);
      pathIndex_ = 0;
      pathTimer_ = 0.3f;
    }
    while (pathIndex_ < enemyPath_.size() &&
           lengthSquared(sub(enemyPath_[pathIndex_], enemy_.position)) < 0.09f * 0.09f) {
      ++pathIndex_;
    }
    if (pathIndex_ >= enemyPath_.size()) return;
    target = enemyPath_[pathIndex_];
  } else {
    enemyPath_.clear();
    pathIndex_ = 0;
    pathTimer_ = 0;
  }
  const Vec2 direction = normalized(sub(target, enemy_.position));
  enemy_.facing = direction;
  moveActor(enemy_, mul(direction, enemySpeed), hero_);
}

void Simulation::resolveHits() {
  if (hero_.action == Action::AttackActive && !heroHit_ &&
      attackConnects(scene_, hero_, enemy_, heroReach)) {
    heroHit_ = true;
    enemy_.health = std::max(0.0f, enemy_.health - 35.0f);
    if (enemy_.health == 0) {
      enemy_.action = Action::Idle;
      enemy_.actionTime = enemy_.speed = 0;
    }
  }
  if (enemy_.health > 0 && enemy_.action == Action::AttackActive && !enemyHit_ &&
      hero_.action != Action::Dodge && attackConnects(scene_, enemy_, hero_, enemyReach)) {
    enemyHit_ = true;
    const bool blocked =
        hero_.guarding &&
        dot(hero_.facing, normalized(sub(enemy_.position, hero_.position))) >= 0.2f;
    hero_.health = std::max(0.0f, hero_.health - (blocked ? 5.0f : 30.0f));
    if (hero_.health == 0) outcome_ = Outcome::Lost;
  }
}

void Simulation::tick(Input input) {
  elapsed_ += fixedStep;
  hero_.speed = 0;
  hero_.guarding = input.guardHeld && hero_.action == Action::Idle;
  if (hero_.action == Action::Idle) {
    if (input.dodgePressed) {
      hero_.action = Action::Dodge;
      hero_.actionTime = 0;
      hero_.guarding = false;
      if (lengthSquared(input.movement) > epsilon) hero_.facing = normalized(input.movement);
    } else if (input.attackPressed && !input.guardHeld) {
      if (lengthSquared(input.movement) > epsilon) hero_.facing = normalized(input.movement);
      startAttack(hero_, true);
    }
  }
  if (hero_.action == Action::Dodge) {
    moveActor(hero_, mul(hero_.facing, dodgeSpeed), enemy_);
  } else if (hero_.action == Action::Idle) {
    if (!hero_.guarding && lengthSquared(input.movement) > epsilon)
      hero_.facing = normalized(input.movement);
    moveActor(hero_, mul(input.movement, hero_.guarding ? heroSpeed * 0.35f : heroSpeed), enemy_);
  }
  pursue();
  advanceAction(hero_, true);
  advanceAction(enemy_, false);
  resolveHits();
  if (outcome_ != Outcome::Playing) return;
  if (lengthSquared(sub(hero_.position, scene_.packagePosition)) <=
          scene_.packageRadius * scene_.packageRadius &&
      lineOfSight(scene_, hero_.position, scene_.packagePosition)) {
    carryingPackage_ = true;
  }
  if (carryingPackage_ &&
      lengthSquared(sub(hero_.position, scene_.exitPosition)) <=
          scene_.exitRadius * scene_.exitRadius &&
      lineOfSight(scene_, hero_.position, scene_.exitPosition)) {
    outcome_ = Outcome::Won;
  }
}

}  // namespace lauder
