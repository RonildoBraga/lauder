#include "scene.hpp"

#include <cmath>
#include <fstream>
#include <map>
#include <nlohmann/json.hpp>
#include <set>
#include <stdexcept>

#include "glb_data.hpp"
#include "mesh_data.hpp"
namespace lauder {
namespace {
using Json = nlohmann::json;
float number(const Json& value) {
  float result = value.get<float>();
  if (!std::isfinite(result) || std::abs(result) > 10000)
    throw std::runtime_error("Non-finite or out-of-range scene number");
  return result;
}
Vec3 vector3(const Json& value) {
  if (!value.is_array() || value.size() != 3) throw std::runtime_error("Expected a 3D vector");
  return {number(value[0]), number(value[1]), number(value[2])};
}
Vec2 point(const Json& value) {
  Vec3 p = vector3(value);
  return {p.x, p.z};
}
Aabb3 bounds(const Json& value) {
  auto read = [](const Json& v, float y) {
    if (v.size() == 2) return Vec3{number(v[0]), y, number(v[1])};
    return vector3(v);
  };
  Aabb3 box{read(value.at("min"), 0), read(value.at("max"), 3)};
  if (box.min.x >= box.max.x || box.min.z >= box.max.z || box.min.y > box.max.y)
    throw std::runtime_error("Invalid scene bounds");
  return box;
}
std::filesystem::path asset(const std::filesystem::path& root, const Json& value) {
  std::filesystem::path path = value.get<std::string>();
  if (path.empty() || path.is_absolute()) throw std::runtime_error("Asset path must be relative");
  for (auto& component : path)
    if (component == "..") throw std::runtime_error("Asset path escapes package");
  auto full = root / path;
  if (!std::filesystem::is_regular_file(full))
    throw std::runtime_error("Missing exported asset: " + path.string());
  std::ifstream stream(full, std::ios::binary);
  char prefix[7]{};
  stream.read(prefix, 7);
  if (std::string(prefix, 7) == "version")
    throw std::runtime_error("Git LFS pointer in package: " + path.string());
  return full;
}
std::vector<PoseFrame> frames(const std::filesystem::path& root, const Json& values) {
  std::vector<PoseFrame> result;
  std::set<std::pair<std::string, int>> unique;
  const std::map<std::string, int> samples{{"idle", 1}, {"walk", 4}, {"attack", 3}, {"guard", 1}};
  for (auto& frame : values.at("frames")) {
    if (frame.contains("heading") || frame.contains("texture") || frame.contains("capture"))
      throw std::runtime_error("Pose meshes must not contain sprite capture metadata");
    PoseFrame f{frame.at("clip"), frame.at("sample"), asset(root, frame.at("mesh"))};
    auto clip = samples.find(f.clip);
    if (clip == samples.end() || f.sample < 0 || f.sample >= clip->second ||
        !unique.emplace(f.clip, f.sample).second)
      throw std::runtime_error("Invalid or duplicate actor pose");
    result.push_back(f);
  }
  for (const auto& [clip, count] : samples)
    for (int sample = 0; sample < count; ++sample)
      if (!unique.contains({clip, sample})) throw std::runtime_error("Missing actor clip/sample");
  return result;
}
}  // namespace
Package loadPackage(const std::filesystem::path& root) {
  std::ifstream stream(root / "level.json");
  if (!stream) throw std::runtime_error("Cannot open exported assets/prototype/level.json");
  Json data = Json::parse(stream);
  bool textured = data.at("version") == 3 && data.at("generator") == "lauder-blender-material-v3";
  if (!textured &&
      (data.at("version") != 2 || data.at("generator") != "lauder-blender-prototype-v2"))
    throw std::runtime_error("Expected a version 2 or 3 full-3D Blender package");
  if (data.contains("geometry_only"))
    throw std::runtime_error("Diagnostic sprite exports are not full-3D packages");
  Package package;
  package.pitch = number(data.at("camera").at("pitch"));
  package.yaw = number(data.at("camera").at("yaw"));
  package.verticalSize = number(data.at("camera").at("vertical_size"));
  if (package.pitch <= 0 || package.pitch >= 90 || package.verticalSize <= 0)
    throw std::runtime_error("Invalid orthographic camera");
  if (textured) {
    package.cameraTarget = vector3(data.at("camera").at("target"));
    package.defaultLighting = data.at("default_lighting");
    if (!data.at("lighting").is_object() || data.at("lighting").size() > 8)
      throw std::runtime_error("Invalid lighting presets");
    for (const auto& [name, value] : data.at("lighting").items()) {
      Lighting light;
      light.environment = asset(root, value.at("environment"));
      validateEnvironment(light.environment);
      light.sunDirection = vector3(value.at("sun_direction"));
      light.sunColor = vector3(value.at("sun_color"));
      light.rotation = number(value.at("rotation_degrees"));
      light.strength = number(value.at("strength"));
      light.exposure = number(value.at("exposure"));
      light.sunEnergy = number(value.at("sun_energy"));
      light.ambientClamp = number(value.at("ambient_clamp"));
      light.shadowExtent = number(value.at("shadow_extent"));
      auto d = light.sunDirection;
      float length = std::sqrt(d.x * d.x + d.y * d.y + d.z * d.z);
      if (length < .9f || length > 1.1f || d.y <= .05f || light.strength < 0 ||
          light.strength > 8 || light.exposure < -8 || light.exposure > 8 || light.sunEnergy < 0 ||
          light.sunEnergy > 20 || light.ambientClamp <= 0 || light.ambientClamp > 32 ||
          light.shadowExtent < 8 || light.shadowExtent > 100 || light.sunColor.x < 0 ||
          light.sunColor.y < 0 || light.sunColor.z < 0 || light.sunColor.x > 1 ||
          light.sunColor.y > 1 || light.sunColor.z > 1)
        throw std::runtime_error("Invalid lighting value");
      package.lighting.emplace(name, light);
    }
    if (!package.lighting.contains(package.defaultLighting))
      throw std::runtime_error("Missing default lighting preset");
  }
  package.scene.bounds = bounds(data.at("bounds"));
  package.roomBounds = bounds(data.at("room_bounds"));
  package.scene.heroSpawn = point(data.at("spawns").at("hero"));
  package.scene.enemySpawn = point(data.at("spawns").at("enemy"));
  package.scene.packagePosition = point(data.at("goal").at("position"));
  package.scene.exitPosition = point(data.at("exit").at("position"));
  package.scene.packageRadius = number(data.at("goal").at("radius"));
  package.scene.exitRadius = number(data.at("exit").at("radius"));
  for (auto& box : data.at("colliders")) package.scene.colliders.push_back(bounds(box));
  std::set<std::string> ids;
  for (auto& entry : data.at("visuals")) {
    if (entry.contains("texture") || entry.contains("capture"))
      throw std::runtime_error("Visual meshes must not contain sprite capture metadata");
    Visual visual{entry.at("id"), asset(root, entry.at("mesh")), vector3(entry.at("position")),
                  entry.value("cutaway", false)};
    if (!ids.emplace(visual.id).second) throw std::runtime_error("Duplicate visual identity");
    package.visuals.push_back(visual);
  }
  if (package.visuals.empty()) throw std::runtime_error("Exported room has no visuals");
  package.heroFrames = frames(root, data.at("actors").at("hero"));
  package.enemyFrames = frames(root, data.at("actors").at("enemy"));
  std::set<std::filesystem::path> meshes;
  for (const auto& visual : package.visuals) meshes.insert(visual.mesh);
  for (const auto* actor : {&package.heroFrames, &package.enemyFrames})
    for (const auto& frame : *actor) meshes.insert(frame.mesh);
  for (const auto& path : meshes) {
    if (textured && path.extension() == ".glb")
      (void)readGlb(path);
    else
      (void)readMesh(path);
  }
  for (auto p : {package.scene.heroSpawn, package.scene.enemySpawn, package.scene.packagePosition,
                 package.scene.exitPosition})
    if (!circleClear(package.scene, p))
      throw std::runtime_error("Scene marker is inside collision");
  if (findPath(package.scene, package.scene.heroSpawn, package.scene.packagePosition).empty())
    throw std::runtime_error("Package is unreachable from hero spawn");
  return package;
}
}  // namespace lauder
