#include "mesh_data.hpp"

#include <array>
#include <charconv>
#include <cmath>
#include <fstream>
#include <sstream>
#include <stdexcept>
#include <string>
#include <string_view>

namespace lauder {
namespace {

constexpr std::uintmax_t maximumFileBytes = 8 * 1024 * 1024;
constexpr std::size_t maximumRecords = 65536;
constexpr std::size_t maximumLineBytes = 4096;

[[noreturn]] void invalid(std::size_t line, const char* message) {
  throw std::runtime_error("Invalid capture mesh at line " + std::to_string(line) + ": " + message);
}

float number(const std::string& token, std::size_t line) {
  float result = 0;
  const auto parsed = std::from_chars(token.data(), token.data() + token.size(), result);
  if (parsed.ec != std::errc{} || parsed.ptr != token.data() + token.size() ||
      !std::isfinite(result) || std::abs(result) > 10000) {
    invalid(line, "expected a finite, bounded number");
  }
  return result;
}

std::size_t index(std::string_view token, std::size_t count, std::size_t line) {
  std::size_t result = 0;
  const auto parsed = std::from_chars(token.data(), token.data() + token.size(), result);
  if (token.empty() || parsed.ec != std::errc{} || parsed.ptr != token.data() + token.size() ||
      result == 0 || result > count) {
    invalid(line, "face index must reference an existing position, UV and normal");
  }
  return result - 1;
}

template <std::size_t count>
std::array<std::string, count> arguments(std::istringstream& stream, std::size_t line) {
  std::array<std::string, count> result;
  for (auto& token : result) {
    if (!(stream >> token)) invalid(line, "incomplete record");
  }
  std::string extra;
  if (stream >> extra) invalid(line, "unexpected extra fields");
  return result;
}

}  // namespace

MeshData readCaptureMesh(const std::filesystem::path& path) {
  const auto bytes = std::filesystem::file_size(path);
  if (bytes == 0 || bytes > maximumFileBytes) {
    throw std::runtime_error("Capture mesh must contain between 1 byte and 8 MiB");
  }
  std::ifstream file(path, std::ios::binary);
  std::string text(static_cast<std::size_t>(bytes), '\0');
  if (!file.read(text.data(), static_cast<std::streamsize>(text.size())) ||
      file.peek() != std::char_traits<char>::eof()) {
    throw std::runtime_error("Cannot read a complete capture mesh");
  }
  std::vector<Vec3> positions;
  std::vector<Vec2> textureCoordinates;
  std::vector<Vec3> normals;
  MeshData result;
  std::istringstream source(text);
  std::string line;
  std::size_t lineNumber = 0;
  std::size_t faces = 0;
  while (std::getline(source, line)) {
    ++lineNumber;
    if (line.size() > maximumLineBytes) invalid(lineNumber, "record exceeds 4096 bytes");
    if (const auto comment = line.find('#'); comment != std::string::npos) line.resize(comment);
    std::istringstream record(line);
    std::string directive;
    if (!(record >> directive)) continue;
    if (directive == "v" || directive == "vn") {
      const auto values = arguments<3>(record, lineNumber);
      const Vec3 value{number(values[0], lineNumber), number(values[1], lineNumber),
                       number(values[2], lineNumber)};
      auto& destination = directive == "v" ? positions : normals;
      if (destination.size() >= maximumRecords) invalid(lineNumber, "too many vector records");
      if (directive == "vn") {
        const float norm = value.x * value.x + value.y * value.y + value.z * value.z;
        if (std::abs(norm - 1.0f) > 0.001f) invalid(lineNumber, "normal must have unit length");
      }
      destination.push_back(value);
    } else if (directive == "vt") {
      const auto values = arguments<2>(record, lineNumber);
      const Vec2 value{number(values[0], lineNumber), number(values[1], lineNumber)};
      if (value.x < -0.00001f || value.x > 1.00001f || value.z < -0.00001f || value.z > 1.00001f) {
        invalid(lineNumber, "UV must lie within the capture texture");
      }
      if (textureCoordinates.size() >= maximumRecords) invalid(lineNumber, "too many UV records");
      textureCoordinates.push_back(value);
    } else if (directive == "f") {
      const auto values = arguments<3>(record, lineNumber);
      if (++faces > maximumRecords) invalid(lineNumber, "too many triangles");
      for (const std::string& token : values) {
        const auto first = token.find('/');
        const auto second = first == std::string::npos ? first : token.find('/', first + 1);
        if (first == std::string::npos || second == std::string::npos ||
            token.find('/', second + 1) != std::string::npos) {
          invalid(lineNumber, "faces require position/UV/normal indices");
        }
        const std::string_view reference(token);
        const auto position = index(reference.substr(0, first), positions.size(), lineNumber);
        const auto uv = index(reference.substr(first + 1, second - first - 1),
                              textureCoordinates.size(), lineNumber);
        const auto normal = index(reference.substr(second + 1), normals.size(), lineNumber);
        result.vertices.push_back({positions[position], textureCoordinates[uv].x,
                                   textureCoordinates[uv].z, normals[normal]});
      }
    } else {
      invalid(lineNumber, "unsupported directive; expected v, vt, vn or a triangular f");
    }
  }
  if (result.vertices.empty()) throw std::runtime_error("Capture mesh has no complete triangles");
  return result;
}

}  // namespace lauder
