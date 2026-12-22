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
  if (!value.is_number()) throw std::runtime_error("Expected a scene number");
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
  Aabb3 box{vector3(value.at("min")), vector3(value.at("max"))};
  if (box.min.x >= box.max.x || box.min.z >= box.max.z || box.min.y > box.max.y)
    throw std::runtime_error("Invalid scene bounds");
  return box;
}
Terrain terrain(const Json& value, const Aabb3& area) {
  auto dimension = [](const Json& size) {
    if (!size.is_number_integer() || size < 2 || size > 1024)
      throw std::runtime_error("Invalid terrain dimensions");
    return size.get<int>();
  };
  const auto& origin = value.at("origin");
  if (!origin.is_array() || origin.size() != 2)
    throw std::runtime_error("Expected an XZ terrain origin");
  Terrain grid;
  grid.origin = {number(origin[0]), number(origin[1])};
  grid.step = number(value.at("step"));
  grid.columns = dimension(value.at("columns"));
  grid.rows = dimension(value.at("rows"));
  constexpr float tolerance = .0001f;
  if (grid.step <= 0 || grid.origin.x > area.min.x + tolerance ||
      grid.origin.z > area.min.z + tolerance ||
      grid.origin.x + grid.step * (grid.columns - 1) < area.max.x - tolerance ||
      grid.origin.z + grid.step * (grid.rows - 1) < area.max.z - tolerance)
    throw std::runtime_error("Terrain must cover the playable bounds");
  const auto& samples = value.at("heights");
  if (!samples.is_array() || samples.size() != static_cast<std::size_t>(grid.columns * grid.rows))
    throw std::runtime_error("Terrain sample count does not match its dimensions");
  grid.heights.reserve(samples.size());
  for (const auto& sample : samples) grid.heights.push_back(number(sample));
  return grid;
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
    auto clip = samples.find(frame.at("clip").get<std::string>());
    const auto& sample = frame.at("sample");
    if (clip == samples.end() || !sample.is_number_integer() || sample < 0 ||
        sample >= clip->second)
      throw std::runtime_error("Invalid actor sample index");
    PoseFrame f{clip->first, sample, asset(root, frame.at("mesh"))};
    if (f.mesh.extension() != ".obj" || !unique.emplace(f.clip, f.sample).second)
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
  if (!stream) throw std::runtime_error("Cannot open exported level.json");
  Json data = Json::parse(stream);
  if (!data.at("version").is_number_integer() || data.at("version") != 5 ||
      data.at("generator") != "lauder-buried-gate-v5")
    throw std::runtime_error("Expected The Buried Gate version 5 Blender package");
  if (data.contains("geometry_only"))
    throw std::runtime_error("Diagnostic sprite exports are not full-3D packages");
  Package package;
  const auto& camera = data.at("camera");
  package.cameraPosition = vector3(camera.at("position"));
  package.cameraTarget = vector3(camera.at("target"));
  package.verticalFov = number(camera.at("vertical_fov"));
  package.aspect = number(camera.at("aspect"));
  if (camera.at("projection") != "perspective" ||
      package.cameraPosition.z <= package.cameraTarget.z ||
      package.cameraPosition.y <= package.cameraTarget.y || package.verticalFov <= 0 ||
      package.verticalFov >= 180 || package.aspect <= 0)
    throw std::runtime_error("Invalid gate perspective camera");
  const auto& lights = data.at("lights");
  if (!lights.is_array() || lights.size() > 12)
    throw std::runtime_error("Expected at most 12 gate lights");
  for (const auto& entry : lights) {
    LocalLight light{vector3(entry.at("position")), vector3(entry.at("axis")),
                     vector3(entry.at("energy")), number(entry.at("outer")),
                     number(entry.at("inner"))};
    if (light.energy.x < 0 || light.energy.y < 0 || light.energy.z < 0 || light.outer < -1 ||
        light.inner > 1 || light.inner < light.outer ||
        (light.outer != -1 && light.inner == light.outer))
      throw std::runtime_error("Invalid gate light");
    package.lights.push_back(light);
  }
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
    if (length < .9f || length > 1.1f || d.y <= .05f || light.strength < 0 || light.strength > 8 ||
        light.exposure < -8 || light.exposure > 8 || light.sunEnergy < 0 || light.sunEnergy > 20 ||
        light.ambientClamp <= 0 || light.ambientClamp > 32 || light.shadowExtent < 8 ||
        light.shadowExtent > 100 || light.sunColor.x < 0 || light.sunColor.y < 0 ||
        light.sunColor.z < 0 || light.sunColor.x > 1 || light.sunColor.y > 1 ||
        light.sunColor.z > 1)
      throw std::runtime_error("Invalid lighting value");
    package.lighting.emplace(name, light);
  }
  if (!package.lighting.contains(package.defaultLighting))
    throw std::runtime_error("Missing default lighting preset");
  package.scene.bounds = bounds(data.at("bounds"));
  package.scene.terrain = terrain(data.at("terrain"), package.scene.bounds);
  package.roomBounds = bounds(data.at("room_bounds"));
  package.scene.heroSpawn = point(data.at("spawns").at("hero"));
  package.scene.enemySpawn = point(data.at("spawns").at("enemy"));
  package.scene.packagePosition = point(data.at("goal").at("position"));
  if (package.scene.heroSpawn.z <= package.scene.packagePosition.z)
    throw std::runtime_error("The camera track needs the package ahead of the traveller");
  package.scene.exitPosition = point(data.at("exit").at("position"));
  package.scene.packageRadius = number(data.at("goal").at("radius"));
  package.scene.exitRadius = number(data.at("exit").at("radius"));
  if (package.scene.packageRadius <= 0 || package.scene.exitRadius <= 0)
    throw std::runtime_error("Invalid objective radius");
  for (auto& box : data.at("colliders")) package.scene.colliders.push_back(bounds(box));
  std::set<std::string> ids;
  for (auto& entry : data.at("visuals")) {
    if (entry.contains("texture") || entry.contains("capture"))
      throw std::runtime_error("Visual meshes must not contain sprite capture metadata");
    Visual visual{entry.at("id"), asset(root, entry.at("mesh")), vector3(entry.at("position"))};
    if (visual.mesh.extension() != ".glb") throw std::runtime_error("Expected a GLB visual");
    if (!ids.emplace(visual.id).second) throw std::runtime_error("Duplicate visual identity");
    package.visuals.push_back(visual);
  }
  if (package.visuals.empty()) throw std::runtime_error("Exported room has no visuals");
  package.heroFrames = frames(root, data.at("actors").at("hero"));
  package.enemyFrames = frames(root, data.at("actors").at("enemy"));
  for (auto p : {package.scene.heroSpawn, package.scene.enemySpawn, package.scene.packagePosition,
                 package.scene.exitPosition})
    if (!circleClear(package.scene, p))
      throw std::runtime_error("Scene marker is inside collision");
  if (findPath(package.scene, package.scene.heroSpawn, package.scene.packagePosition).empty())
    throw std::runtime_error("Package is unreachable from hero spawn");
  if (findPath(package.scene, package.scene.packagePosition, package.scene.exitPosition).empty())
    throw std::runtime_error("Exit is unreachable from the package");
  if (findPath(package.scene, package.scene.enemySpawn, package.scene.heroSpawn).empty())
    throw std::runtime_error("Enemy cannot reach the hero");
  std::set<std::filesystem::path> meshes;
  for (const auto* actor : {&package.heroFrames, &package.enemyFrames})
    for (const auto& frame : *actor)
      if (meshes.insert(frame.mesh).second) (void)readMesh(frame.mesh);
  for (const auto& visual : package.visuals)
    if (meshes.insert(visual.mesh).second) (void)readGlb(visual.mesh);
  return package;
}
}  // namespace lauder
