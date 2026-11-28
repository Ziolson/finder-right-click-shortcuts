#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
BUILT_APP="${REPO_ROOT}/build/Build/Products/Release/FinderNewFile.app"
DEST_APP="/Applications/FinderNewFile.app"
EXT_PATH="${DEST_APP}/Contents/PlugIns/FinderNewFileExtension.appex"
EXT_ID="com.findernewfile.app.extension"

FORCE_BUILD=false
for arg in "$@"; do
  case "${arg}" in
    --build)
      FORCE_BUILD=true
      ;;
    *)
      echo "Unknown option: ${arg}" >&2
      echo "Usage: $0 [--build]" >&2
      exit 1
      ;;
  esac
done

if [[ "${FORCE_BUILD}" == "true" || ! -d "${BUILT_APP}" ]]; then
  "${SCRIPT_DIR}/build.sh"
fi

echo "==> Installing to ${DEST_APP}..."
if [[ -d "${DEST_APP}" ]]; then
  pluginkit -e ignore -i "${EXT_ID}" >/dev/null 2>&1 || true
  pluginkit -r "${EXT_PATH}" >/dev/null 2>&1 || true
  rm -rf "${DEST_APP}"
fi

ditto "${BUILT_APP}" "${DEST_APP}"

echo "==> Seeding default templates..."
"${DEST_APP}/Contents/MacOS/FinderNewFile" --seed-only

echo "==> Registering and enabling Finder Sync Extension..."
pluginkit -r "${BUILT_APP}/Contents/PlugIns/FinderNewFileExtension.appex" >/dev/null 2>&1 || true
pluginkit -a "${EXT_PATH}"
pluginkit -e use -i "${EXT_ID}"

echo "==> Verifying Finder Sync Extension registration..."
if ! pluginkit -m -v -p com.apple.FinderSync 2>/dev/null | grep -q "${EXT_ID}"; then
  echo "ERROR: ${EXT_ID} was not registered by PlugInKit (pkd may have rejected the plugin)." >&2
  echo "Inspect system logs with:" >&2
  echo "  log show --predicate 'process == \"pkd\"' --last 2m" >&2
  exit 1
fi

echo "==> Restarting Finder..."
killall Finder >/dev/null 2>&1 || true

echo ""
echo "FinderNewFile installed and enabled."
echo "Right-click inside any Finder folder and choose 'New File'."
echo "Templates folder: ${HOME}/Library/Application Support/FinderNewFile/Templates"
