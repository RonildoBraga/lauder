#pragma once
#include <raylib.h>

#include <algorithm>
#include <cmath>

#include "scene.hpp"

namespace lauder {
// A constant heading keeps the controls stable as the camera moves up the path.
inline Vec2 cameraMovement(const Package& package, float right, float forward) {
  float x = package.cameraTarget.x - package.cameraPosition.x;
  float z = package.cameraTarget.z - package.cameraPosition.z;
  float span = std::hypot(x, z);
  return {(forward * x - right * z) / span, (forward * z + right * x) / span};
}

struct GateView {
  Camera3D camera;
  int width, height;
};

inline GateView gateView(const Package& package, Vec2 hero, int width, int height) {
  auto eye = package.cameraPosition;
  auto aim = package.cameraTarget;
  auto start = package.scene.heroSpawn;
  // Ease along a short camera track from the Blender opening to the vault.
  // Position alone determines the framing, including on pause, return and retry.
  float path = start.z - package.scene.packagePosition.z;
  float t = std::clamp((start.z - hero.z) / path, 0.f, 1.f);
  float approach = t * t * (3 - 2 * t);
  float lateral = .4f * (hero.x - start.x);
  float retreat = std::max(0.f, hero.z - start.z);
  float advance = .27f * approach;
  eye.x += (aim.x - eye.x) * advance + lateral;
  eye.z += (aim.z - eye.z) * advance + retreat;
  aim.x += lateral;
  aim.z += retreat;
  aim.y = std::lerp(aim.y, groundHeight(package.scene, package.scene.packagePosition), approach);

  // Preserve the vertical lens through normal resizes. On extreme window shapes
  // mask the unmodelled space beyond the cliff without stretching the image.
  // At the authored 16:9 aspect, the surveyed safe crop spans 4:3 through 2:1.
  int w = int(std::min<float>(width, height * package.aspect * 1.125f));
  int h = int(std::min<float>(height, width / (package.aspect * .75f)));
  float fov = package.verticalFov;
  if (h < height)
    fov = 2 * RAD2DEG * std::atan(std::tan(fov * DEG2RAD / 2) * height / std::max(1, h));
  return {{{eye.x, eye.y, eye.z}, {aim.x, aim.y, aim.z}, {0, 1, 0}, fov, CAMERA_PERSPECTIVE}, w, h};
}
}  // namespace lauder
