#!/bin/bash
# SnipSpot2 构建脚本（fork macshot）：一条命令出 app + dmg
#   用法：./tools/build.sh [版本号]        例：./tools/build.sh 0.1.1
#   不加版本号就用工程里现有的 MARKETING_VERSION
set -e
cd "$(dirname "$0")/.."
APP_NAME=SnipSpot2
# 安装后显示的中文名（app 包名 + 访达里看到的名称）
DISPLAY_NAME=一截
BUNDLE_ID=io.github.mufude.snipspot2
SIGN_ID="IceLite Local Signing"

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

APP_RAW="build/Build/Products/Release/$APP_NAME.app"
[ -d "$APP_RAW" ] || { echo "没找到 $APP_RAW"; exit 1; }
# 把包改名成中文名：访达、程序坞、安装后看到的都是这个
APP="$(dirname "$APP_RAW")/$DISPLAY_NAME.app"
rm -rf "$APP"
mv "$APP_RAW" "$APP"

echo "==> 签名: $SIGN_ID"
codesign --force --deep --sign "$SIGN_ID" --entitlements macshot/macshot.entitlements "$APP" 2>&1 | grep -v "replacing existing signature" || true
codesign -dv "$APP" 2>&1 | grep -E "Identifier|Authority" | head -3

echo "==> 打包 dmg"
OUT="$PWD/../$APP_NAME-$VER-universal.dmg"
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$OUT"
hdiutil create -volname "$DISPLAY_NAME" -srcfolder "$STAGE" -ov -format UDZO "$OUT" > /dev/null
rm -rf "$STAGE"
echo "==> 完成: $OUT ($(du -h "$OUT" | cut -f1))"
echo "    安装: pkill -x $APP_NAME; rm -rf /Applications/$DISPLAY_NAME.app && cp -R \"$APP\" /Applications/"
