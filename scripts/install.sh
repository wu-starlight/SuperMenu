#!/bin/bash
#
# 构建 Release、用本机可用的签名身份签名，并安装到 /Applications。
# 用法：scripts/install.sh
#
# 说明：
# - 会在 /Applications 里覆盖同名 SuperMenu.app。
# - 如果本机没有代码签名身份，则回退为 ad-hoc 签名（开机自启可能不可用）。
# - 用 `scripts/install.sh --no-launch` 只安装、不自动启动。

set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="SuperMenu"
BUILD_APP="build/Release/${APP_NAME}.app"
DEST_APP="/Applications/${APP_NAME}.app"

echo "==> 构建 Release"
xcodebuild -project "${APP_NAME}.xcodeproj" -target "${APP_NAME}" -configuration Release build

echo "==> 选择签名身份"
IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
  | awk -F'"' '/"Apple Development|"Developer ID Application|"Mac Developer/ {print $2; exit}')"

if [ -n "${IDENTITY}" ]; then
  echo "    使用: ${IDENTITY}"
  codesign --force --deep --sign "${IDENTITY}" "${BUILD_APP}"
else
  echo "    未找到签名身份，回退 ad-hoc"
  codesign --force --deep --sign - "${BUILD_APP}"
fi

codesign --verify --deep --strict "${BUILD_APP}"

echo "==> 安装到 ${DEST_APP}"
ditto "${BUILD_APP}" "${DEST_APP}"

if [ "${1:-}" != "--no-launch" ]; then
  echo "==> 启动"
  open "${DEST_APP}"
fi

echo "完成。开机自启需在应用设置中勾选「开机时自动启动」。"
