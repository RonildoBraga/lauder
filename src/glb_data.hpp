#pragma once
#include <filesystem>
#include <vector>

#include "simulation.hpp"
namespace lauder {
struct PbrMaterial {
  Vec3 baseColor{1, 1, 1};
  float roughness = 1, metallic = 1, normalScale = 1, occlusionStrength = 1;
  bool albedoMap = false, normalMap = false, ormMap = false, occlusionMap = false;
};
// Validates the deliberately small, embedded static glTF subset before GPU loading.
std::vector<PbrMaterial> readGlb(const std::filesystem::path& path);
void validateEnvironment(const std::filesystem::path& path);
}  // namespace lauder
