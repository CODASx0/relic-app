#!/bin/bash
set -euo pipefail

#──────────────────────────────────────────────
# iOS 6 armv7 Build Script (Xcode 26 toolchain)
#──────────────────────────────────────────────
# 原理: 现代 clang 仍保留 armv7 后端，但 SDK 的 .tbd 文件
# 只声明了 arm64e。我们把 .tbd 中的架构声明改成 armv7，
# 让链接器认为这些 framework 支持 armv7。
# 运行时，设备上的真实 dylib 提供实际实现。
#──────────────────────────────────────────────

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_DIR="$PROJECT_DIR/old-objc"
BUILD_DIR="$PROJECT_DIR/build"
STUBS_DIR="$BUILD_DIR/armv7-stubs"
APP_DIR="$BUILD_DIR/RelicClaw.app"

SDK_PATH="$(xcrun --show-sdk-path -sdk iphoneos)"
DEPLOYMENT_TARGET="6.0"
ARCH="armv7"

BUNDLE_ID="codas.relicclaw"
# 如果要真机部署到非越狱设备，需要改成你的签名身份
# 越狱设备使用 "-" (ad-hoc) 即可
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

echo "=== iOS $DEPLOYMENT_TARGET $ARCH Build ==="
echo "SDK: $SDK_PATH"
echo ""

#── 1. 生成 armv7 TBD Stubs ──────────────────
echo "[1/5] Generating armv7 TBD stubs..."
rm -rf "$STUBS_DIR"
mkdir -p "$STUBS_DIR/usr/lib"

# /usr/lib 下的所有 .tbd
for tbd in "$SDK_PATH"/usr/lib/*.tbd; do
    [ -f "$tbd" ] || continue
    dest="$STUBS_DIR/${tbd#$SDK_PATH/}"
    mkdir -p "$(dirname "$dest")"
    sed 's/arm64e-ios/armv7-ios/g' "$tbd" > "$dest"
done

# 所有 Frameworks 的 .tbd
while IFS= read -r tbd; do
    dest="$STUBS_DIR/${tbd#$SDK_PATH/}"
    mkdir -p "$(dirname "$dest")"
    sed 's/arm64e-ios/armv7-ios/g' "$tbd" > "$dest"
done < <(find "$SDK_PATH/System/Library/Frameworks" -name "*.tbd" 2>/dev/null)

# PrivateFrameworks (部分 public framework 依赖)
while IFS= read -r tbd; do
    dest="$STUBS_DIR/${tbd#$SDK_PATH/}"
    mkdir -p "$(dirname "$dest")"
    sed 's/arm64e-ios/armv7-ios/g' "$tbd" > "$dest"
done < <(find "$SDK_PATH/System/Library/PrivateFrameworks" -name "*.tbd" 2>/dev/null)

# 注入 armv7 独有的 ObjC runtime 符号 (_objc_msgSend_stret 等)
LIBOBJC_TBD="$STUBS_DIR/usr/lib/libobjc.tbd"
if [ -f "$LIBOBJC_TBD" ]; then
    sed -i '' 's/_objc_msgSendSuper2, _objc_msgSendSuper2_debug,/_objc_msgSendSuper2, _objc_msgSendSuper2_debug, _objc_msgSendSuper2_stret, _objc_msgSendSuper_stret,/' "$LIBOBJC_TBD"
    sed -i '' 's/_objc_msgSend_noarg,/_objc_msgSend_fpret, _objc_msgSend_noarg, _objc_msgSend_stret,/' "$LIBOBJC_TBD"
fi

STUB_COUNT=$(find "$STUBS_DIR" -name "*.tbd" | wc -l | tr -d ' ')
echo "   Created $STUB_COUNT stub files"

#── 2. 编译 ───────────────────────────────────
echo "[2/5] Compiling Objective-C sources..."
OBJ_DIR="$BUILD_DIR/obj"
rm -rf "$OBJ_DIR"
mkdir -p "$OBJ_DIR"

SRCS=("$SRC_DIR"/main.m "$SRC_DIR"/AppDelegate.m "$SRC_DIR"/ConversationStore.m "$SRC_DIR"/ConversationListViewController.m "$SRC_DIR"/ViewController.m "$SRC_DIR"/BubbleView.m "$SRC_DIR"/AquaSendButton.m "$SRC_DIR"/ChatService.m)
OBJS=()

for src in "${SRCS[@]}"; do
    obj="$OBJ_DIR/$(basename "${src%.m}.o")"
    xcrun clang -arch "$ARCH" \
        -isysroot "$SDK_PATH" \
        -miphoneos-version-min="$DEPLOYMENT_TARGET" \
        -fobjc-arc \
        -c "$src" -o "$obj"
    OBJS+=("$obj")
    echo "   Compiled $(basename "$src")"
done

#── 3. 链接 ───────────────────────────────────
echo "[3/5] Linking..."
BINARY="$BUILD_DIR/RelicClaw"

xcrun ld -arch "$ARCH" \
    -syslibroot "$STUBS_DIR" \
    -platform_version ios "$DEPLOYMENT_TARGET" "$DEPLOYMENT_TARGET" \
    -lSystem -lobjc \
    -framework Foundation \
    -framework UIKit \
    -framework CoreGraphics \
    -framework QuartzCore \
    -o "$BINARY" \
    "${OBJS[@]}"

echo "   Binary: $(file "$BINARY")"

#── 4. 打包 .app Bundle ──────────────────────
echo "[4/5] Creating .app bundle..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR"

cp "$BINARY" "$APP_DIR/RelicClaw"
cp "$SRC_DIR/Info.plist" "$APP_DIR/Info.plist"
echo -n "APPL????" > "$APP_DIR/PkgInfo"

#── 5. 签名 ───────────────────────────────────
echo "[5/5] Code signing..."
codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$APP_DIR"
echo "   Signed with: $SIGN_IDENTITY"

echo ""
echo "=== Build Complete ==="
echo "App: $APP_DIR"
echo ""
echo "Verification:"
otool -l "$APP_DIR/RelicClaw" | grep -A 3 "LC_VERSION_MIN"
echo ""
echo "Deploy options:"
echo "  1. Jailbroken device: scp -r $APP_DIR root@<device-ip>:/Applications/ && ssh root@<device-ip> uicache"
echo "  2. ideviceinstaller:  ideviceinstaller -i $APP_DIR"
echo "  3. ios-deploy:        ios-deploy --bundle $APP_DIR"
echo "  4. Xcode Devices:     Drag $APP_DIR into Xcode → Window → Devices"
