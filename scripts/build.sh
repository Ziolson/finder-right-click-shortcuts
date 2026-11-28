#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

echo "==> 1/5 Generating default templates..."
python3 "${REPO_ROOT}/scripts/generate_templates.py"

echo "==> 2/5 Generating Xcode project with XcodeGen..."
xcodegen generate

echo "==> 3/5 Running FinderNewFileCore unit tests..."
swift test --package-path "${REPO_ROOT}/Packages/FinderNewFileCore"

echo "==> 4/5 Building FinderNewFile (Release)..."
XCODEBUILD_SIGN_ARGS=()
if [[ -n "${CODE_SIGN_IDENTITY:-}" ]]; then
  XCODEBUILD_SIGN_ARGS+=("CODE_SIGN_STYLE=Manual" "CODE_SIGN_IDENTITY=${CODE_SIGN_IDENTITY}")
  if [[ -n "${DEVELOPMENT_TEAM:-}" ]]; then
    XCODEBUILD_SIGN_ARGS+=("DEVELOPMENT_TEAM=${DEVELOPMENT_TEAM}")
  fi
elif [[ -n "${DEVELOPMENT_TEAM:-}" ]]; then
  XCODEBUILD_SIGN_ARGS+=("CODE_SIGN_STYLE=Manual" "CODE_SIGN_IDENTITY=Apple Development" "DEVELOPMENT_TEAM=${DEVELOPMENT_TEAM}")
elif security find-identity -v -p codesigning 2>/dev/null | grep -q "Apple Development"; then
  DETECTED_TEAM="$(
    security find-certificate -c "Apple Development" -p 2>/dev/null \
      | openssl x509 -noout -subject 2>/dev/null \
      | sed -n 's/.*OU=\([^,/]*\).*/\1/p' \
      | head -n 1
  )"
  echo "    Detected Apple Development certificate (Team OU: ${DETECTED_TEAM:-none})."
  XCODEBUILD_SIGN_ARGS+=("CODE_SIGN_STYLE=Manual" "CODE_SIGN_IDENTITY=Apple Development" "DEVELOPMENT_TEAM=${DETECTED_TEAM}")
else
  echo "    No Apple Development identity found; falling back to ad-hoc signing."
  XCODEBUILD_SIGN_ARGS+=("CODE_SIGN_STYLE=Manual" "CODE_SIGN_IDENTITY=-" "DEVELOPMENT_TEAM=")
fi

xcodebuild \
  -project "${REPO_ROOT}/FinderNewFile.xcodeproj" \
  -scheme FinderNewFile \
  -configuration Release \
  -derivedDataPath "${REPO_ROOT}/build" \
  ${XCODEBUILD_SIGN_ARGS[@]+"${XCODEBUILD_SIGN_ARGS[@]}"} \
  clean build

APP_PATH="${REPO_ROOT}/build/Build/Products/Release/FinderNewFile.app"

echo "==> 5/5 Verifying code signature..."
codesign --verify --deep --strict --verbose=2 "${APP_PATH}"

echo ""
echo "Build succeeded: ${APP_PATH}"
