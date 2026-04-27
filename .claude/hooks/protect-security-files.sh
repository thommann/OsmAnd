#!/usr/bin/env bash
set -euo pipefail

input=$(cat)
[ -z "$input" ] && exit 0

file_path=$(printf '%s' "$input" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    print(d.get('tool_input', {}).get('file_path', ''))
except Exception:
    print('')
" 2>/dev/null || echo "")

[ -z "$file_path" ] && exit 0

protected_patterns=(
  '.*\.keystore$'
  'inapp/util/Security\.java$'
  'inapp/CipherUtil\.java$'
  'inapp/util/Base64\.java$'
  'inapp/InAppPurchaseHelper\.java$'
  'InAppPurchaseHelperImpl\.java$'
  'osmedit/oauth/'
  'osm/oauth/OsmOAuthAuthorizationClient\.java$'
  'backup/commands/Register.*Command\.java$'
  'backup/BackupHelper\.java$'
  'aidlapi/.*\.aidl$'
  'StorageMigration.*\.java$'
  'MergeAssetFilesVersionAlgorithm\.java$'
  'ColorsMigrationAlgorithm.*\.java$'
  '\.github/workflows/.*\.yml$'
  'gradle/wrapper/gradle-wrapper\.jar$'
  'agconnect-services\.json$'
  'OsmAndHms\.jks$'
  'local\.properties$'
)

for pattern in "${protected_patterns[@]}"; do
  if echo "$file_path" | grep -qE "$pattern"; then
    echo "" >&2
    echo "BLOCKED: '$file_path' is a security-critical or sensitive file." >&2
    echo "" >&2
    echo "This file affects: billing, authentication, data integrity, or supply-chain security." >&2
    echo "See CLAUDE.md 'Security-Critical Areas' for risk details." >&2
    echo "" >&2
    echo "If this edit is intentional, confirm with the user before proceeding." >&2
    echo "For AIDL files: only append methods at the end — never insert or delete." >&2
    exit 2
  fi
done

exit 0

