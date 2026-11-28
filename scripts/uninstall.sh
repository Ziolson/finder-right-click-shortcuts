#!/usr/bin/env bash
set -euo pipefail

DEST_APP="/Applications/FinderNewFile.app"
EXT_PATH="${DEST_APP}/Contents/PlugIns/FinderNewFileExtension.appex"
EXT_ID="com.findernewfile.app.extension"
SUPPORT_DIR="${HOME}/Library/Application Support/FinderNewFile"

PURGE=false
for arg in "$@"; do
  case "${arg}" in
    --purge)
      PURGE=true
      ;;
    *)
      echo "Unknown option: ${arg}" >&2
      echo "Usage: $0 [--purge]" >&2
      exit 1
      ;;
  esac
done

echo "==> Disabling and unregistering Finder Sync Extension..."
pluginkit -e ignore -i "${EXT_ID}" >/dev/null 2>&1 || true
if [[ -d "${EXT_PATH}" ]]; then
  pluginkit -r "${EXT_PATH}" >/dev/null 2>&1 || true
fi

if [[ -d "${DEST_APP}" ]]; then
  echo "==> Removing ${DEST_APP}..."
  rm -rf "${DEST_APP}"
else
  echo "==> ${DEST_APP} not found (already removed)."
fi

if [[ "${PURGE}" == "true" ]]; then
  if [[ -d "${SUPPORT_DIR}" ]]; then
    echo "==> Purging user templates at ${SUPPORT_DIR}..."
    rm -rf "${SUPPORT_DIR}"
  fi
else
  echo "==> Preserved user templates at ${SUPPORT_DIR} (pass --purge to remove)."
fi

echo "==> Restarting Finder..."
killall Finder >/dev/null 2>&1 || true

echo ""
echo "FinderNewFile uninstalled."
