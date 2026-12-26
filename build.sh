#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

BIN_NAME="Jianpu"
APP_DISPLAY_NAME="键谱"
APP_BUNDLE="${ROOT_DIR}/${APP_DISPLAY_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

# Since the macOS 27 SDK, SwiftUI's @State is a macro whose compiler plugin ships
# only with Xcode, so Command Line Tools alone cannot build against that SDK.
# Prefer Xcode when it is installed, unless the caller chose a toolchain or SDK.
XCODE_DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
if [[ -z "${DEVELOPER_DIR:-}" && -z "${SDKROOT:-}" \
    && "$(xcode-select -p 2>/dev/null || true)" == *"/CommandLineTools"* \
    && -d "$XCODE_DEVELOPER_DIR" ]]; then
    export DEVELOPER_DIR="$XCODE_DEVELOPER_DIR"
    echo "==> Command Line Tools selected; using Xcode at ${DEVELOPER_DIR}"
fi

echo "==> Building ${BIN_NAME} (release)..."
# shellcheck disable=SC2086
swift build ${SWIFT_BUILD_FLAGS:-} -c release -Xswiftc -Osize

# shellcheck disable=SC2086
BIN_DIR="$(swift build ${SWIFT_BUILD_FLAGS:-} -c release --show-bin-path)"
BINARY_PATH="${BIN_DIR}/${BIN_NAME}"

if [[ ! -f "$BINARY_PATH" ]]; then
    echo "Error: built binary not found at ${BINARY_PATH}" >&2
    exit 1
fi

echo "==> Assembling ${APP_DISPLAY_NAME}.app..."
rm -rf "$APP_BUNDLE" "${ROOT_DIR}/${BIN_NAME}.app"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BINARY_PATH" "${MACOS_DIR}/${BIN_NAME}"
cp "${ROOT_DIR}/Info.plist" "${CONTENTS_DIR}/Info.plist"
cp -R "${ROOT_DIR}/Sources/JianpuCore/Resources/Data" "${RESOURCES_DIR}/Data"

for LPROJ in zh-Hans.lproj zh_CN.lproj en.lproj; do
    mkdir -p "${RESOURCES_DIR}/${LPROJ}"
    cat > "${RESOURCES_DIR}/${LPROJ}/InfoPlist.strings" <<'EOF'
"CFBundleDisplayName" = "键谱";
"CFBundleName" = "键谱";
EOF
done

echo "==> Generating AppIcon.icns..."
swift "${ROOT_DIR}/scripts/generate-icon.swift" "${RESOURCES_DIR}/AppIcon.icns"

echo "==> Stripping binary..."
strip -x "${MACOS_DIR}/${BIN_NAME}"

echo "==> Ad-hoc codesigning ${APP_DISPLAY_NAME}.app..."
codesign --force --deep --sign - "$APP_BUNDLE"
touch "$APP_BUNDLE"

APP_SIZE_KB="$(du -sk "$APP_BUNDLE" | awk '{print $1}')"
APP_SIZE_HUMAN="$(du -sh "$APP_BUNDLE" | awk '{print $1}')"
echo "==> Done: ${APP_BUNDLE} (${APP_SIZE_HUMAN}, ${APP_SIZE_KB} KB)"

if (( APP_SIZE_KB > 2048 )); then
    echo "Warning: ${APP_DISPLAY_NAME}.app exceeds 2MB target (${APP_SIZE_KB} KB)" >&2
    exit 1
fi
