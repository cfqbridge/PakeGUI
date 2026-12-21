#!/usr/bin/env bash
set -euo pipefail

# 确保加载 homebrew 路径与标准路径
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

APP_NAME="PakeGUI"
BUNDLE_ID="fun.tw93.pakegui"
VERSION="1.3.23.1"
BUILD_CONFIGURATION="${1:-release}"

echo "==> [1/4] 构建 Swift 可执行文件 (配置: $BUILD_CONFIGURATION)..."
swift build -c "$BUILD_CONFIGURATION"

BIN_PATH="$PROJECT_DIR/.build/$BUILD_CONFIGURATION/$APP_NAME"
if [ ! -f "$BIN_PATH" ]; then
    echo "错误: 未找到编译产物: $BIN_PATH" >&2
    exit 1
fi

DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> [2/4] 构建 $APP_NAME.app 结构..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

# 复制二进制
cp "$BIN_PATH" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

# 生成 Info.plist
cat <<EOF > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIconName</key>
    <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSRequiresAquaSystemAppearance</key>
    <false/>
    <key>NSAppleEventsUsageDescription</key>
    <string>PakeGUI 需要控制 Finder 以配置定制 DMG 安装包的背景图片、窗口尺寸与 Retina 图标排版。</string>
</dict>
</plist>
EOF

# 生成 PkgInfo
printf 'APPL????' > "$CONTENTS_DIR/PkgInfo"

echo "==> [3/4] 资源与签名处理..."
# 检查是否有 AppIcon.icns，若有则复制
if [ -f "$PROJECT_DIR/Resources/AppIcon.icns" ]; then
    cp "$PROJECT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/"
fi

# 执行自签名以确保能够在 macOS arm64 正常双击运行
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> [4/4] 构建完成！"
echo "产物路径: $APP_BUNDLE"
