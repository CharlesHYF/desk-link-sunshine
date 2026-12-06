/**
 * 校验编译所用 FFmpeg 头文件与链接的静态库主版本一致
 * 创建日期：2026-12-07
 * 修改日期：2026-12-07
 */

// test includes
#include "../tests_common.h"

// lib includes
extern "C" {
#include <libavcodec/avcodec.h>
#include <libavutil/avutil.h>
}

TEST(FfmpegHeadersTest, AvcodecHeaderMatchesLinkedLibraryMajorVersion) {
  EXPECT_EQ(AV_VERSION_MAJOR(avcodec_version()), LIBAVCODEC_VERSION_MAJOR);
}

TEST(FfmpegHeadersTest, AvutilHeaderMatchesLinkedLibraryMajorVersion) {
  EXPECT_EQ(AV_VERSION_MAJOR(avutil_version()), LIBAVUTIL_VERSION_MAJOR);
}
