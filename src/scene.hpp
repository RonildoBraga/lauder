#pragma once
#include <filesystem>
#include <string>
#include <vector>

#include "simulation.hpp"
namespace lauder {
struct Visual {
  std::string id;
  std::filesystem::path mesh;
  std::filesystem::path texture;
  Vec3 position;
  bool cutaway = false;
};
struct SpriteFrame {
  std::string clip;
  int heading = 0;
  int sample = 0;
  std::filesystem::path mesh;
  std::filesystem::path texture;
};
struct Package {
  Scene scene;
  float pitch = 35;
  float yaw = 45;
  float verticalSize = 15;
  Aabb3 roomBounds;
  std::vector<Visual> visuals;
  std::vector<SpriteFrame> heroFrames;
  std::vector<SpriteFrame> enemyFrames;
};
Package loadPackage(const std::filesystem::path& root);
}  // namespace lauder
