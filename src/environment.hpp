#pragma once
#include <raylib.h>

#include <array>

#include "scene.hpp"
namespace lauder {
struct Environment {
  std::array<Vector3, 9> irradiance{};
  Texture2D reflections{};
};
Environment loadEnvironment(const Lighting& lighting);
}  // namespace lauder
