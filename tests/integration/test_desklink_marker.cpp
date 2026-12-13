/**
 * 校验构建产出的 DeskLink 交付标记 desklink-sunshine.json 与源码 git HEAD 一致
 * 创建日期：2026-12-11
 * 修改日期：2026-12-13
 */

// test includes
#include "../tests_common.h"

// standard includes
#include <array>
#include <cstdio>
#include <filesystem>
#include <format>
#include <fstream>
#include <sstream>
#include <string>

// lib includes
#include <nlohmann/json.hpp>

#ifdef _WIN32
  #define DESKLINK_POPEN _popen
  #define DESKLINK_PCLOSE _pclose
#else
  #define DESKLINK_POPEN popen
  #define DESKLINK_PCLOSE pclose
#endif

namespace {
  /**
   * 获取构建树里交付标记的路径，macOS .app 构建位于 Sunshine.app/Contents/Resources，其他平台位于 sunshine 可执行文件同级目录
   * @return 交付标记文件路径
   */
  std::filesystem::path get_marker_path() {
    const std::filesystem::path build_dir = std::filesystem::path {SUNSHINE_TEST_BIN_DIR}.parent_path();

#ifdef __APPLE__
    return build_dir / "Sunshine.app" / "Contents" / "Resources" / "desklink-sunshine.json";
#else
    return build_dir / "desklink-sunshine.json";
#endif
  }

  /**
   * 读取源码目录的 git HEAD 完整提交哈希，读取失败时返回空串
   * @return 40 位提交哈希
   */
  std::string get_git_head() {
    const auto command = std::format("git -C \"{}\" rev-parse HEAD", SUNSHINE_SOURCE_DIR);
    FILE *pipe = DESKLINK_POPEN(command.c_str(), "r");

    if (pipe == nullptr) {
      return {};
    }

    std::string output;
    std::array<char, 128> buffer {};

    while (std::fgets(buffer.data(), static_cast<int>(buffer.size()), pipe) != nullptr) {
      output += buffer.data();
    }

    DESKLINK_PCLOSE(pipe);

    while (!output.empty() && (output.back() == '\n' || output.back() == '\r')) {
      output.pop_back();
    }

    return output;
  }

  /**
   * 读取交付标记文件内容，文件不存在时返回空串
   * @param marker_path 交付标记文件路径
   * @return 文件内容
   */
  std::string read_marker(const std::filesystem::path &marker_path) {
    std::ifstream marker_file(marker_path);
    std::stringstream content;
    content << marker_file.rdbuf();
    return content.str();
  }
}  // namespace

TEST(DeskLinkMarkerTest, MarkerMatchesGitHead) {
  const auto marker_path = get_marker_path();
  ASSERT_TRUE(std::filesystem::exists(marker_path)) << "缺少交付标记: " << marker_path.string();

  const auto marker = nlohmann::json::parse(read_marker(marker_path));
  const auto git_head = get_git_head();
  ASSERT_EQ(git_head.size(), 40U) << "读取 git HEAD 失败: " << git_head;

  EXPECT_EQ(marker.at("source").get<std::string>(), "desk-link-sunshine");
  EXPECT_EQ(marker.at("commit").get<std::string>(), git_head);
}

TEST(DeskLinkMarkerTest, MarkerListsAsyncPinApproval) {
  const auto marker = nlohmann::json::parse(read_marker(get_marker_path()));
  const auto &features = marker.at("features");
  ASSERT_TRUE(features.is_array());

  bool has_async_pin_approval = false;

  for (const auto &feature : features) {

    if (feature.get<std::string>() == "async-pin-approval") {
      has_async_pin_approval = true;
    }
  }

  EXPECT_TRUE(has_async_pin_approval) << "features 缺少 async-pin-approval: " << features.dump();
}

TEST(DeskLinkMarkerTest, MarkerListsMergedFeatures) {
  const auto marker = nlohmann::json::parse(read_marker(get_marker_path()));
  const auto &features = marker.at("features");
  ASSERT_TRUE(features.is_array());

  bool has_pairing_unique_id = false;
  bool has_privacy_mode = false;

  for (const auto &feature : features) {
    const auto name = feature.get<std::string>();

    if (name == "pairing-unique-id") {
      has_pairing_unique_id = true;
    }

    if (name == "privacy-mode") {
      has_privacy_mode = true;
    }
  }

  EXPECT_TRUE(has_pairing_unique_id) << "features 缺少 pairing-unique-id: " << features.dump();
  EXPECT_TRUE(has_privacy_mode) << "features 缺少 privacy-mode: " << features.dump();
}
