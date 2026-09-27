#!/bin/zsh
# 编译并打包 Coc.app
#   ./scripts/build.sh            → 生成 dist/Coc.app
#   ./scripts/build.sh --install  → 同时安装到 /Applications 并启动
set -e
cd "$(dirname "$0")/.."

CLT=/Library/Developer/CommandLineTools
# 仅安装命令行工具时，macOS 27 SDK 缺少 SwiftUI 宏插件（@State 无法展开），改用 26.x SDK 编译
if [[ -z "$SDKROOT" && ! -e "$CLT/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib" && "$(xcode-select -p)" == "$CLT" ]]; then
  SDK26=$(ls -d $CLT/SDKs/MacOSX26.*.sdk 2>/dev/null | sort -V | tail -1)
  [[ -n "$SDK26" ]] && export SDKROOT="$SDK26"
fi
echo "▸ SDK: ${SDKROOT:-default}"

swift build -c release 2>&1 | grep -E "error|Compiling|Build complete" | grep -v "^$" | tail -5
BIN=.build/release/Coc
[[ -x $BIN ]] || { echo "编译失败"; exit 1; }

APP=dist/Coc.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp $BIN $APP/Contents/MacOS/Coc
cp Resources/Info.plist $APP/Contents/Info.plist
[[ -f Resources/AppIcon.icns ]] || swift scripts/make-icon.swift Resources/AppIcon.icns
cp Resources/AppIcon.icns $APP/Contents/Resources/AppIcon.icns
# 固定证书签名：重新编译后系统权限不失效（首次运行自动创建证书）
KEYCHAIN="$HOME/Library/Keychains/coc-signing.keychain-db"
./scripts/setup-signing.sh
security unlock-keychain -p "coc-local-signing" "$KEYCHAIN"
codesign --force --keychain "$KEYCHAIN" --sign "Coc Local Code Signing" --identifier local.sdf2014.coc $APP
codesign -dr - $APP 2>&1 | grep -q "certificate leaf" && echo "▸ 已使用固定证书签名"
echo "▸ 已生成 $APP"

if [[ "$1" == "--install" ]]; then
  pkill -x Coc 2>/dev/null || true
  sleep 0.5
  rm -rf /Applications/Coc.app
  cp -R $APP /Applications/Coc.app
  open /Applications/Coc.app
  echo "▸ 已安装到 /Applications/Coc.app 并启动"
fi
