#!/usr/bin/env bash
set -euo pipefail

# Check if any strings.xml or phrases.xml has changes in this session
if git diff --name-only HEAD 2>/dev/null | grep -qE '(strings|phrases)\.xml'; then
  echo ""
  echo "============================================================"
  echo "REMINDER: Translation files were modified this session."
  echo "============================================================"
  echo ""
  echo "Run BEFORE pushing:"
  echo "  ./gradlew validateTranslations"
  echo ""
  echo "This validates printf-placeholder consistency (%%s, %%d, %%1$$d)"
  echo "across ALL locale strings.xml files. Hard failure on mismatch."
  echo ""
  modified_strings=$(git diff --name-only HEAD 2>/dev/null | grep -E '(strings|phrases)\.xml' || true)
  echo "Modified files:"
  echo "$modified_strings" | sed 's/^/  /'
  echo ""
elif git diff --cached --name-only 2>/dev/null | grep -qE '(strings|phrases)\.xml'; then
  echo ""
  echo "============================================================"
  echo "REMINDER: Translation files are staged for commit."
  echo "============================================================"
  echo "  Run: ./gradlew validateTranslations"
  echo ""
fi

exit 0

