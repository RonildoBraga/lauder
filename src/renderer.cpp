#include "renderer.hpp"

#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <string>

#include "mesh_data.hpp"
namespace lauder {
namespace {
constexpr Color ink{23, 28, 34, 255};
constexpr Color paper{231, 222, 197, 255};
constexpr Color gold{231, 177, 84, 255};
constexpr Color blue{100, 192, 216, 255};
constexpr Color red{214, 106, 86, 255};
Vector3 v3(Vec3 v) { return {v.x, v.y, v.z}; }
void ring(Vec2 p, float radius, Color color) {
  DrawCircle3D({p.x, 0.035f, p.z}, radius, {1, 0, 0}, 90, color);
}
void panel(int x, int y, int w, int h) {
  DrawRectangleRounded({float(x), float(y), float(w), float(h)}, .12f, 6, {20, 25, 30, 235});
}
}  // namespace
Renderer::Renderer(const Package& package) : package_(package) {
  constexpr auto vertex = R"GLSL(#version 330
in vec3 vertexPosition;
in vec3 vertexNormal;
in vec4 vertexColor;
uniform mat4 mvp;
uniform mat4 matNormal;
out vec3 fragNormal;
out vec4 fragColor;
void main() {
  fragNormal = normalize(mat3(matNormal) * vertexNormal);
  fragColor = vertexColor;
  gl_Position = mvp * vec4(vertexPosition, 1.0);
})GLSL";
  constexpr auto fragment = R"GLSL(#version 330
in vec3 fragNormal;
in vec4 fragColor;
uniform vec4 colDiffuse;
out vec4 finalColor;
vec3 srgb(vec3 linear) {
  linear = clamp(linear, 0.0, 1.0);
  return mix(12.92 * linear, 1.055 * pow(linear, vec3(1.0 / 2.4)) - 0.055,
             step(vec3(0.0031308), linear));
}
void main() {
  vec3 lightDirection = normalize(vec3(-0.45, 0.82, 0.35));
  float diffuse = max(dot(normalize(fragNormal), lightDirection), 0.0);
  vec3 light = vec3(0.18, 0.22, 0.27) + diffuse * vec3(0.80, 0.73, 0.61);
  finalColor = vec4(srgb(fragColor.rgb * colDiffuse.rgb * light), 1.0);
})GLSL";
  shader_ = LoadShaderFromMemory(vertex, fragment);
  if (!shader_.id || GetShaderLocation(shader_, "matNormal") < 0)
    throw std::runtime_error("Cannot create full-3D lighting shader");
  for (const auto& visual : package_.visuals) model(visual.mesh);
  for (const auto* frames : {&package_.heroFrames, &package_.enemyFrames})
    for (const auto& frame : *frames) model(frame.mesh);
  camera_.up = {0, 1, 0};
  camera_.projection = CAMERA_ORTHOGRAPHIC;
}
Renderer::~Renderer() {
  for (auto& [name, value] : models_) UnloadModel(value);
  UnloadShader(shader_);
}
Model& Renderer::model(const std::filesystem::path& mesh) {
  auto key = mesh.string();
  if (auto it = models_.find(key); it != models_.end()) return it->second;
  auto data = readMesh(mesh);
  Mesh surface{};
  surface.vertexCount = static_cast<int>(data.vertices.size());
  surface.triangleCount = surface.vertexCount / 3;
  surface.vertices = static_cast<float*>(MemAlloc(surface.vertexCount * 3 * sizeof(float)));
  surface.normals = static_cast<float*>(MemAlloc(surface.vertexCount * 3 * sizeof(float)));
  surface.colors = static_cast<unsigned char*>(MemAlloc(surface.vertexCount * 4));
  for (int i = 0; i < surface.vertexCount; ++i) {
    auto vertex = data.vertices[i];
    surface.vertices[i * 3] = vertex.position.x;
    surface.vertices[i * 3 + 1] = vertex.position.y;
    surface.vertices[i * 3 + 2] = vertex.position.z;
    surface.normals[i * 3] = vertex.normal.x;
    surface.normals[i * 3 + 1] = vertex.normal.y;
    surface.normals[i * 3 + 2] = vertex.normal.z;
    surface.colors[i * 4] = static_cast<unsigned char>(std::round(vertex.color.x * 255));
    surface.colors[i * 4 + 1] = static_cast<unsigned char>(std::round(vertex.color.y * 255));
    surface.colors[i * 4 + 2] = static_cast<unsigned char>(std::round(vertex.color.z * 255));
    surface.colors[i * 4 + 3] = 255;
  }
  UploadMesh(&surface, false);
  Model value = LoadModelFromMesh(surface);
  if (value.meshCount <= 0 || value.materialCount <= 0)
    throw std::runtime_error("Cannot load 3D mesh: " + key);
  for (int i = 0; i < value.materialCount; ++i) {
    value.materials[i].shader = shader_;
  }
  return models_.emplace(key, value).first->second;
}
Vec2 Renderer::movement(float right, float forward) const {
  float yaw = package_.yaw * DEG2RAD;
  return {right * std::cos(yaw) - forward * std::sin(yaw),
          -right * std::sin(yaw) - forward * std::cos(yaw)};
}
void Renderer::actor(const Actor& value, bool hero, float elapsed) {
  if (value.health <= 0) return;
  auto& frames = hero ? package_.heroFrames : package_.enemyFrames;
  float angle = std::atan2(value.facing.x, value.facing.z) * RAD2DEG;
  std::string clip = "idle";
  float progress = 0;
  if (value.action == Action::AttackWindup || value.action == Action::AttackActive ||
      value.action == Action::AttackRecovery) {
    clip = "attack";
    progress = attackProgress(value, hero);
  } else if (value.guarding) {
    clip = "guard";
  } else if (value.speed > .1f || value.action == Action::Dodge) {
    clip = "walk";
    progress = std::fmod(elapsed * (value.action == Action::Dodge ? 4.0f : 2.0f), 1.0f);
  }
  int count = 0;
  for (auto& frame : frames)
    if (frame.clip == clip) count = std::max(count, frame.sample + 1);
  int sample = std::min(count - 1, int(progress * count));
  for (auto& frame : frames) {
    if (frame.clip != clip || frame.sample != sample) continue;
    DrawModelEx(model(frame.mesh), {value.position.x, 0, value.position.z}, {0, 1, 0}, angle,
                {1, 1, 1}, WHITE);
    break;
  }
  ring(value.position, .33f, hero ? blue : red);
  if (value.guarding) {
    Vector3 start{value.position.x + value.facing.x * .5f, .05f,
                  value.position.z + value.facing.z * .5f};
    DrawLine3D({start.x + value.facing.z * .3f, start.y, start.z - value.facing.x * .3f},
               {start.x - value.facing.z * .3f, start.y, start.z + value.facing.x * .3f}, blue);
  }
}
void Renderer::label(Vector3 point, const char* text, Color color) {
  Vector2 p = GetWorldToScreen(point, camera_);
  int width = MeasureText(text, 17);
  DrawText(text, int(p.x) - width / 2 + 1, int(p.y) + 1, 17, ink);
  DrawText(text, int(p.x) - width / 2, int(p.y), 17, color);
}
void Renderer::draw(const Simulation& simulation, bool debug, bool muted) {
  float yaw = package_.yaw * DEG2RAD, pitch = package_.pitch * DEG2RAD;
  camera_.target = {0, .15f, 1};
  camera_.position = {camera_.target.x + 30 * std::cos(pitch) * std::sin(yaw),
                      camera_.target.y + 30 * std::sin(pitch),
                      camera_.target.z + 30 * std::cos(pitch) * std::cos(yaw)};
  camera_.fovy =
      package_.verticalSize * std::max(1.0f, 1.6f * GetScreenHeight() / GetScreenWidth());
  auto hero = simulation.hero();
  auto enemy = simulation.enemy();
  auto room = package_.roomBounds;
  bool inside = hero.position.x > room.min.x && hero.position.x < room.max.x &&
                hero.position.z > room.min.z && hero.position.z < room.max.z;
  BeginDrawing();
  ClearBackground({41, 49, 53, 255});
  BeginMode3D(camera_);
  for (auto& visual : package_.visuals) {
    if (visual.cutaway && inside) continue;
    if ((visual.id == "package" || visual.id == "package_band") && simulation.carryingPackage())
      continue;
    DrawModel(model(visual.mesh), v3(visual.position), 1, WHITE);
  }
  ring(simulation.scene().exitPosition, .7f,
       simulation.carryingPackage() ? gold : Color{109, 126, 117, 255});
  if (!simulation.carryingPackage()) ring(simulation.scene().packagePosition, .5f, gold);
  if (enemy.health > 0 && enemy.action == Action::AttackWindup) {
    float t = enemy.actionTime / actionDuration(enemy.action, false);
    ring(enemy.position, .5f + .65f * t, gold);
    DrawLine3D(
        {enemy.position.x, .05f, enemy.position.z},
        {enemy.position.x + enemy.facing.x * 1.3f, .05f, enemy.position.z + enemy.facing.z * 1.3f},
        gold);
  }
  actor(enemy, false, simulation.elapsed());
  actor(hero, true, simulation.elapsed());
  if (debug) {
    for (auto& box : simulation.scene().colliders) {
      DrawBoundingBox({v3(box.min), v3(box.max)}, {98, 236, 170, 255});
    }
    auto path = findPath(simulation.scene(), enemy.position, hero.position);
    Vec2 last = enemy.position;
    for (auto p : path) {
      DrawLine3D({last.x, .1f, last.z}, {p.x, .1f, p.z}, YELLOW);
      last = p;
    }
  }
  EndMode3D();
  if (!simulation.carryingPackage())
    label({simulation.scene().packagePosition.x, .8f, simulation.scene().packagePosition.z},
          "PACKAGE", gold);
  if (simulation.carryingPackage())
    label({simulation.scene().exitPosition.x, .2f, simulation.scene().exitPosition.z},
          "RETURN HERE", gold);
  panel(22, 20, 306, 94);
  DrawText("LAUDER", 38, 31, 24, paper);
  DrawText("THE DOORWAY", 155, 39, 13, gold);
  DrawRectangle(38, 68, 272, 10, {66, 70, 70, 255});
  DrawRectangle(38, 68, int(272 * hero.health / 100), 10, blue);
  DrawText(TextFormat("HEALTH %d", int(hero.health)), 38, 88, 13, paper);
  DrawText(enemy.health <= 0 ? "PURSUER DEFEATED" : "PURSUER ACTIVE", 151, 88, 13,
           enemy.health <= 0 ? gold : red);
  std::string objective = simulation.carryingPackage() ? "Return to the yard with the package"
                                                       : "Recover the package inside the room";
  int width = MeasureText(objective.c_str(), 19);
  panel(GetScreenWidth() - width - 52, 20, width + 30, 46);
  DrawText(objective.c_str(), GetScreenWidth() - width - 37, 35, 19, paper);
  panel(22, GetScreenHeight() - 67, GetScreenWidth() - 44, 45);
  DrawText(
      "WASD / arrows  Move     F  Attack     Q  Guard     Space  Dodge     Esc  Pause     R  Retry",
      38, GetScreenHeight() - 51, 15, paper);
  DrawText(debug ? "F1  Hide geometry" : "F1  Geometry", GetScreenWidth() - 164,
           GetScreenHeight() - 51, 14, gold);
  if (debug)
    DrawText(TextFormat("%d FPS | %d meshes | M %s", GetFPS(), int(models_.size()),
                        muted ? "unmute" : "mute"),
             24, 124, 15, paper);
  if (simulation.paused() || simulation.outcome() != Outcome::Playing) {
    DrawRectangle(0, 0, GetScreenWidth(), GetScreenHeight(), {13, 19, 25, 185});
    const char* title = simulation.paused()                    ? "PAUSED"
                        : simulation.outcome() == Outcome::Won ? "PACKAGE RECOVERED"
                                                               : "YOU FELL";
    const char* detail = simulation.paused()
                             ? "Esc / Start to resume   |   R to restart   |   X to quit"
                             : "R / gamepad A to try again   |   X to quit";
    DrawText(title, (GetScreenWidth() - MeasureText(title, 36)) / 2, GetScreenHeight() / 2 - 42, 36,
             gold);
    DrawText(detail, (GetScreenWidth() - MeasureText(detail, 18)) / 2, GetScreenHeight() / 2 + 15,
             18, paper);
  }
  EndDrawing();
}
}  // namespace lauder
