#!/bin/bash
# TodoGraph.app をビルドします。
#   ./build.sh           → ./build/TodoGraph.app を作成
#   ./build.sh install   → さらに /Applications にコピーして起動
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="TodoGraph"
APP_DIR="build/${APP_NAME}.app"

echo "==> swift build (release)"
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "==> ${APP_DIR} を作成"
rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources"
cp "${BIN_DIR}/${APP_NAME}" "${APP_DIR}/Contents/MacOS/${APP_NAME}"
cp Resources/Info.plist "${APP_DIR}/Contents/Info.plist"

# ローカル実行用のアドホック署名
codesign --force --deep --sign - "${APP_DIR}" >/dev/null 2>&1 || true

echo "==> 完了: ${APP_DIR}"

if [[ "${1:-}" == "install" ]]; then
  echo "==> /Applications にインストール"
  pkill -x "${APP_NAME}" 2>/dev/null || true
  rm -rf "/Applications/${APP_NAME}.app"
  cp -R "${APP_DIR}" /Applications/
  open "/Applications/${APP_NAME}.app"
  echo "==> 起動しました（メニューバーの ✓ アイコンから設定できます）"
fi
