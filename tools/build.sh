#!/bin/bash
# SnipSpot2 构建脚本（fork macshot）：一条命令出 app + dmg
#   用法：./tools/build.sh [版本号]        例：./tools/build.sh 0.1.1
#   不加版本号就用工程里现有的 MARKETING_VERSION
set -e
cd "$(dirname "$0")/.."
APP_NAME=SnipSpot2
BUNDLE_ID=io.github.mufude.snipspot2
SIGN_ID="SnipSpot Local Signing"

VER="$1"
if [ -n "$VER" ]; then
  sed -i '' "s/MARKETING_VERSION = [^;]*;/MARKETING_VERSION = $VER;/g" macshot.xcodeproj/project.pbxproj
fi
VER=$(grep -m1 "MARKETING_VERSION" macshot.xcodeproj/project.pbxproj | sed 's/.*= //; s/;//')

echo "==> 编译 $APP_NAME $VER"
xcodebuild -project macshot.xcodeproj -scheme macshot -configuration Release \
  -derivedDataPath build \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  > build.log 2>&1 || { echo "编译失败，看 build.log："; grep -m5 ": error:" build.log; exit 1; }

APP="build/Build/Products/Release/$APP_NAME.app"
[ -d "$APP" ] || { echo "没找到 $APP"; exit 1; }

echo "==> 签名: $SIGN_ID"
codesign --force --deep --sign "$SIGN_ID" --entitlements macshot/macshot.entitlements "$APP" 2>&1 | grep -v "replacing existing signature" || true
codesign -dv "$APP" 2>&1 | grep -E "Identifier|Authority" | head -3

echo "==> 打包 dmg"
OUT="$PWD/../$APP_NAME-$VER-universal.dmg"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$OUT"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$OUT" > /dev/null
rm -rf "$STAGE"
echo "==> 完成: $OUT ($(du -h "$OUT" | cut -f1))"
echo "    安装: rm -rf /Applications/$APP_NAME.app && cp -R \"$APP\" /Applications/"
