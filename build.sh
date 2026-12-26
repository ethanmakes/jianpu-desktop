#!/usr/bin/env bash
set -euo pipefail

# Single source of truth for release version (do NOT manually edit Info.plist)
VERSION="1.0.3"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

RELEASE_TAG="${RELEASE_TAG:-}"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --tag)
            if [[ $# -lt 2 ]]; then
                echo "Error: --tag requires a value (e.g. --tag v${VERSION})" >&2
                exit 1
            fi
            RELEASE_TAG="$2"
            shift 2
            ;;
        *)
            echo "Usage: $0 [--tag vX.Y.Z]" >&2
            exit 1
            ;;
    esac
done

# Pre-build version / git tag consistency checks
EXPECTED_TAG="v${VERSION}"

if [[ -n "$RELEASE_TAG" ]]; then
    if [[ "$RELEASE_TAG" != "$EXPECTED_TAG" ]]; then
        echo "Error: VERSION (${VERSION}) does not match target git tag (${RELEASE_TAG})." >&2
        echo "       Update VERSION at the top of build.sh so it matches ${RELEASE_TAG}." >&2
        exit 1
    fi
fi

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    HEAD_COMMIT="$(git rev-parse HEAD 2>/dev/null || true)"

    # 1. Any v* tag pointing at HEAD must match VERSION
    HEAD_V_TAGS="$(git tag --points-at HEAD --list 'v*' 2>/dev/null || true)"
    if [[ -n "$HEAD_V_TAGS" ]]; then
        while IFS= read -r tag; do
            [[ -z "$tag" ]] && continue
            if [[ "$tag" != "$EXPECTED_TAG" ]]; then
                echo "Error: VERSION (${VERSION}) does not match git tag on HEAD (${tag})." >&2
                echo "       Update VERSION in build.sh to ${tag#v} or fix the git tag before building." >&2
                exit 1
            fi
        done <<< "$HEAD_V_TAGS"
    fi

    # 2. If v${VERSION} tag already exists, it MUST point to HEAD (prevent mismatched tag/source vs package)
    EXISTING_TAG_COMMIT="$(git rev-parse -q --verify "refs/tags/${EXPECTED_TAG}^{commit}" 2>/dev/null || true)"
    if [[ -n "$EXISTING_TAG_COMMIT" && -n "$HEAD_COMMIT" && "$EXISTING_TAG_COMMIT" != "$HEAD_COMMIT" ]]; then
        echo "Error: git tag ${EXPECTED_TAG} points to ${EXISTING_TAG_COMMIT:0:7}, not HEAD (${HEAD_COMMIT:0:7})." >&2
        echo "       Bump VERSION at the top of build.sh for a new release, or checkout ${EXPECTED_TAG}." >&2
        exit 1
    fi
fi

BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"

BIN_NAME="Jianpu"
APP_DISPLAY_NAME="键谱"
APP_BUNDLE="${ROOT_DIR}/${APP_DISPLAY_NAME}.app"
ZIP_PATH="${ROOT_DIR}/${APP_DISPLAY_NAME}-v${VERSION}.zip"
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

echo "==> Building ${BIN_NAME} v${VERSION} (build ${BUILD_NUMBER}, release)..."
# shellcheck disable=SC2086
swift build ${SWIFT_BUILD_FLAGS:-} -c release -Xswiftc -Osize

# shellcheck disable=SC2086
BIN_DIR="$(swift build ${SWIFT_BUILD_FLAGS:-} -c release --show-bin-path)"
BINARY_PATH="${BIN_DIR}/${BIN_NAME}"

if [[ ! -f "$BINARY_PATH" ]]; then
    echo "Error: built binary not found at ${BINARY_PATH}" >&2
    exit 1
fi

echo "==> Assembling ${APP_DISPLAY_NAME}.app (v${VERSION}, build ${BUILD_NUMBER})..."
rm -rf "$APP_BUNDLE" "${ROOT_DIR}/${BIN_NAME}.app"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BINARY_PATH" "${MACOS_DIR}/${BIN_NAME}"
cp "${ROOT_DIR}/Info.plist" "${CONTENTS_DIR}/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "${CONTENTS_DIR}/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "${CONTENTS_DIR}/Info.plist"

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

echo "==> Packaging ${APP_DISPLAY_NAME}-v${VERSION}.zip..."
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_PATH"

APP_SIZE_KB="$(du -sk "$APP_BUNDLE" | awk '{print $1}')"
APP_SIZE_HUMAN="$(du -sh "$APP_BUNDLE" | awk '{print $1}')"
ZIP_SIZE_HUMAN="$(du -sh "$ZIP_PATH" | awk '{print $1}')"
echo "==> Done: ${APP_BUNDLE} (${APP_SIZE_HUMAN}, ${APP_SIZE_KB} KB) & ${ZIP_PATH} (${ZIP_SIZE_HUMAN})"

if (( APP_SIZE_KB > 2048 )); then
    echo "Warning: ${APP_DISPLAY_NAME}.app exceeds 2MB target (${APP_SIZE_KB} KB)" >&2
    exit 1
fi
