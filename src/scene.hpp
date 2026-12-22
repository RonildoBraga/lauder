#pragma once
#include <filesystem>
#include <map>
#include <string>
#include <vector>

#include "simulation.hpp"
namespace lauder {
struct Visual {
  std::string id;
  std::filesystem::path mesh;
  Vec3 position;
};
struct PoseFrame {
  std::string clip;
  int sample = 0;
  std::filesystem::path mesh;
};
struct Lighting {
  std::filesystem::path environment;
  Vec3 sunDirection, sunColor;
  float rotation = 0, strength = 1, exposure = 0, sunEnergy = 1, ambientClamp = 4,
        shadowExtent = 32;
};
struct LocalLight {
  Vec3 position, axis, energy;
  float outer, inner;
};
struct Package {
  std::vector<LocalLight> lights;
  Vec3 cameraPosition, cameraTarget;
  std::map<std::string, Lighting> lighting;
  std::string defaultLighting;
  Scene scene;
  float verticalFov = 0;
  float aspect = 0;
  Aabb3 roomBounds;
  std::vector<Visual> visuals;
  std::vector<PoseFrame> heroFrames;
  std::vector<PoseFrame> enemyFrames;
};
Package loadPackage(const std::filesystem::path& root);
}  // namespace lauder
