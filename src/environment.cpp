#include "environment.hpp"

#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wmissing-field-initializers"
#include <raymath.h>
#pragma GCC diagnostic pop

#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <vector>

namespace lauder {
namespace {
std::array<float, 9> basis(Vector3 d) {
  return {.282095f,
          .488603f * d.y,
          .488603f * d.z,
          .488603f * d.x,
          1.092548f * d.x * d.y,
          1.092548f * d.y * d.z,
          .315392f * (3 * d.z * d.z - 1),
          1.092548f * d.x * d.z,
          .546274f * (d.x * d.x - d.y * d.y)};
}
Vector3 direction(float u, float v) {
  float theta = PI * v, phi = 2 * PI * (u - .5f);
  return {std::sin(theta) * std::cos(phi), std::cos(theta), std::sin(theta) * std::sin(phi)};
}
float radicalInverse(unsigned bits) {
  bits = (bits << 16) | (bits >> 16);
  bits = ((bits & 0x55555555u) << 1) | ((bits & 0xAAAAAAAAu) >> 1);
  bits = ((bits & 0x33333333u) << 2) | ((bits & 0xCCCCCCCCu) >> 2);
  bits = ((bits & 0x0F0F0F0Fu) << 4) | ((bits & 0xF0F0F0F0u) >> 4);
  bits = ((bits & 0x00FF00FFu) << 8) | ((bits & 0xFF00FF00u) >> 8);
  return bits * 2.3283064365386963e-10f;
}
}  // namespace
Environment loadEnvironment(const Lighting& lighting) {
  Image image = LoadImage(lighting.environment.c_str());
  if (!image.data) throw std::runtime_error("Cannot decode HDR environment");
  ImageFormat(&image, PIXELFORMAT_UNCOMPRESSED_R32G32B32);
  auto* pixels = static_cast<float*>(image.data);
  for (int i = 0; i < image.width * image.height; ++i) {
    float r = pixels[3 * i], g = pixels[3 * i + 1], b = pixels[3 * i + 2];
    if (!std::isfinite(r) || !std::isfinite(g) || !std::isfinite(b) || r < 0 || g < 0 || b < 0) {
      UnloadImage(image);
      throw std::runtime_error("Invalid linear HDR pixels");
    }
    float luminance = .2126f * r + .7152f * g + .0722f * b;
    float scale = std::min(1.0f, lighting.ambientClamp / std::max(.00001f, luminance));
    for (int c = 0; c < 3; ++c) pixels[3 * i + c] *= scale;
  }
  auto pixel = [&](int x, int y) {
    x = (x % image.width + image.width) % image.width;
    y = std::clamp(y, 0, image.height - 1);
    int index = 3 * (y * image.width + x);
    return Vector3{pixels[index], pixels[index + 1], pixels[index + 2]};
  };
  auto sample = [&](Vector3 d) {
    float u = (std::atan2(d.z, d.x) / (2 * PI) + .5f) * image.width - .5f;
    float v = std::acos(std::clamp(d.y, -1.0f, 1.0f)) / PI * image.height - .5f;
    int x = int(std::floor(u)), y = int(std::floor(v));
    return Vector3Lerp(Vector3Lerp(pixel(x, y), pixel(x + 1, y), u - x),
                       Vector3Lerp(pixel(x, y + 1), pixel(x + 1, y + 1), u - x), v - y);
  };
  Environment result;
  // Integrate radiance against SH basis with solid-angle weights. Cosine convolution
  // has band factors pi, 2*pi/3, pi/4; divide by pi for Lambert diffuse reflectance.
  constexpr int width = 256, height = 128;
  for (int y = 0; y < height; ++y)
    for (int x = 0; x < width; ++x) {
      Vector3 d = direction((x + .5f) / width, (y + .5f) / height);
      auto sh = basis(d);
      float weight = 2 * PI * PI / (width * height) * std::sin(PI * (y + .5f) / height);
      Vector3 radiance = sample(d);
      for (int k = 0; k < 9; ++k) {
        float band = k == 0 ? 1.0f : k < 4 ? 2.0f / 3 : .25f;
        result.irradiance[k] =
            Vector3Add(result.irradiance[k], Vector3Scale(radiance, sh[k] * weight * band));
      }
    }
  // Seven GGX importance-filtered equirectangular reflection levels. This bounded
  // low-resolution atlas is a deliberate first-scene approximation, not full Cycles GI.
  constexpr int w = 128, h = 64, levels = 7, samples = 64;
  std::vector<Vector3> filtered(w * h * levels);
  for (int level = 0; level < levels; ++level) {
    float roughness = float(level) / (levels - 1), a = roughness * roughness;
    for (int y = 0; y < h; ++y)
      for (int x = 0; x < w; ++x) {
        Vector3 n = direction((x + .5f) / w, (y + .5f) / h), sum{};
        float weight = 0;
        Vector3 up = std::abs(n.y) < .99f ? Vector3{0, 1, 0} : Vector3{1, 0, 0};
        Vector3 t = Vector3Normalize(Vector3CrossProduct(up, n)), b = Vector3CrossProduct(n, t);
        for (int i = 0; i < (level ? samples : 1); ++i) {
          float phi = 2 * PI * i / samples, xi = radicalInverse(i);
          float cosTheta = std::sqrt((1 - xi) / (1 + (a * a - 1) * xi));
          float sinTheta = std::sqrt(std::max(0.0f, 1 - cosTheta * cosTheta));
          Vector3 half = Vector3Add(Vector3Scale(n, cosTheta),
                                    Vector3Add(Vector3Scale(t, sinTheta * std::cos(phi)),
                                               Vector3Scale(b, sinTheta * std::sin(phi))));
          Vector3 l = Vector3Subtract(Vector3Scale(half, 2 * Vector3DotProduct(n, half)), n);
          float nl = std::max(0.0f, Vector3DotProduct(n, l));
          sum = Vector3Add(sum, Vector3Scale(sample(l), nl));
          weight += nl;
        }
        filtered[(level * h + y) * w + x] = Vector3Scale(sum, 1 / std::max(.0001f, weight));
      }
  }
  Image atlas{filtered.data(), w, h * levels, 1, PIXELFORMAT_UNCOMPRESSED_R32G32B32};
  result.reflections = LoadTextureFromImage(atlas);
  SetTextureFilter(result.reflections, TEXTURE_FILTER_BILINEAR);
  UnloadImage(image);
  if (!result.reflections.id) throw std::runtime_error("Cannot upload HDR reflections");
  return result;
}
}  // namespace lauder
