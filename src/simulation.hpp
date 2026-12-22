#pragma once

#include <vector>

namespace lauder {

struct Vec2 {
  float x = 0;
  float z = 0;
};

struct Vec3 {
  float x = 0;
  float y = 0;
  float z = 0;
};

struct Aabb3 {
  Vec3 min;
  Vec3 max;
};

struct Terrain {
  Vec2 origin;
  float step = 0;
  int columns = 0;
  int rows = 0;
  std::vector<float> heights;  // Each row runs along +X. Rows advance along +Z.
};

struct Scene {
  Aabb3 bounds;
  std::vector<Aabb3> colliders;
  Vec2 heroSpawn;
  Vec2 enemySpawn;
  Vec2 packagePosition;
  Vec2 exitPosition;
  float groundY = 0;
  bool enemyEnabled = true;
  float packageRadius = 0.6f;
  float exitRadius = 0.75f;
  Terrain terrain;
};

enum class Action { Idle, AttackWindup, AttackActive, AttackRecovery, Dodge };
enum class Outcome { Playing, Won, Lost };

struct Actor {
  Vec2 position;
  Vec2 facing{0, -1};
  float health = 100;
  float speed = 0;
  Action action = Action::Idle;
  float actionTime = 0;  // Elapsed seconds within the current action phase.
  bool guarding = false;
};

struct Input {
  Vec2 movement{};
  bool attackPressed = false;
  bool guardHeld = false;
  bool dodgePressed = false;
};

// Visual ground contact uses the sampled terrain. Gameplay stays in the XZ plane.
float groundHeight(const Scene& scene, Vec2 position);

// Shared by movement and navigation. Floors and geometry above body height do
// not obstruct a ground actor; render geometry has no collision authority.
bool circleClear(const Scene& scene, Vec2 position, float radius = 0.28f);
Vec2 moveCircle(const Scene& scene, Vec2 start, Vec2 displacement, float radius = 0.28f);
bool lineOfSight(const Scene& scene, Vec2 start, Vec2 end);
std::vector<Vec2> findPath(const Scene& scene, Vec2 start, Vec2 end, float radius = 0.28f);
float actionDuration(Action action, bool hero);
float attackProgress(const Actor& actor, bool hero);  // Complete attack, normalized to [0, 1].

class Simulation {
 public:
  static constexpr float fixedStep = 1.0f / 120.0f;
  static constexpr float actorRadius = 0.28f;
  static constexpr float actorHeight = 1.65f;

  explicit Simulation(Scene scene);
  void update(Input input, float seconds);
  void retry();
  void setPaused(bool paused);

  [[nodiscard]] bool paused() const { return paused_; }
  [[nodiscard]] const Actor& hero() const { return hero_; }
  [[nodiscard]] const Actor& enemy() const { return enemy_; }
  [[nodiscard]] const Scene& scene() const { return scene_; }
  [[nodiscard]] bool carryingPackage() const { return carryingPackage_; }
  [[nodiscard]] Outcome outcome() const { return outcome_; }
  [[nodiscard]] float elapsed() const { return elapsed_; }

 private:
  void tick(Input input);
  void advanceAction(Actor& actor, bool hero);
  void startAttack(Actor& actor, bool hero);
  void moveActor(Actor& actor, Vec2 velocity, const Actor& other);
  void pursue();
  void resolveHits();

  Scene scene_;
  Actor hero_;
  Actor enemy_;
  Outcome outcome_ = Outcome::Playing;
  bool carryingPackage_ = false;
  bool paused_ = false;
  bool heroHit_ = false;
  bool enemyHit_ = false;
  bool pendingAttack_ = false;
  bool pendingDodge_ = false;
  double accumulated_ = 0;
  float elapsed_ = 0;
  float pathTimer_ = 0;
  std::vector<Vec2> enemyPath_;
  unsigned pathIndex_ = 0;
};

}  // namespace lauder
