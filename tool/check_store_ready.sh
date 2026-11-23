#!/usr/bin/env bash
# Store-readiness gate (Module 16, T4). Exit 1 on any FAIL; {{placeholders}} only WARN
# until launch, so the owner sees what's left without blocking CI.
set -u
cd "$(dirname "$0")/.."
fails=0
ok()   { echo "ok    $1"; }
fail() { echo "FAIL  $1"; fails=$((fails + 1)); }
warn() { echo "warn  $1"; }

PRIV=ios/Runner/PrivacyInfo.xcprivacy
PBX=ios/Runner.xcodeproj/project.pbxproj

# 1. The privacy manifest is valid XML plist (plutil is macOS-only).
if [ ! -f "$PRIV" ]; then fail "$PRIV is missing"
elif ! command -v plutil >/dev/null; then warn "plutil not found, manifest not linted"
elif plutil -lint "$PRIV" >/dev/null; then ok "privacy manifest lints"
else fail "$PRIV does not lint"; fi

# 2. It is inside the Resources build phase. A file on disk alone is silently ignored.
if awk '/Begin PBXResourcesBuildPhase section/{on=1} /End PBXResourcesBuildPhase section/{on=0} on' "$PBX" \
    | grep -q 'PrivacyInfo.xcprivacy in Resources'; then
  ok "PrivacyInfo.xcprivacy is in a Resources build phase"
else
  fail "PrivacyInfo.xcprivacy is not in a Resources build phase of $PBX"
fi

# 3. No template bundle IDs left on the shipped platforms.
hits=$(grep -rIn 'com\.example' ios android \
  --exclude-dir=Pods --exclude-dir=build --exclude-dir=.gradle --exclude-dir=.dart_tool \
  --exclude-dir=ephemeral --exclude-dir=.idea 2>/dev/null | grep -v 'local.properties' || true)
if [ -z "$hits" ]; then ok "no com.example in ios/ or android/"
else fail "com.example still present:"; echo "$hits" | sed 's/^/        /'; fi

# 4. The legal pages exist in all three languages.
before=$fails
for lang in ar he en; do
  for page in privacy terms support delete-account; do
    [ -f "site/$lang/$page.html" ] || fail "site/$lang/$page.html is missing"
  done
done
[ -f site/index.html ] || fail "site/index.html is missing"
[ "$fails" -eq "$before" ] && ok "site pages exist in ar, he, en"

# 5. Placeholders the owner or the lawyer must fill. Warn only.
left=$(grep -rho '{{[^}:]*' site 2>/dev/null | sed 's/{{//' | sort | uniq -c | sort -rn || true)
if [ -z "$left" ]; then ok "no {{placeholders}} left in site/"
else
  total=$(echo "$left" | awk '{s+=$1} END{print s}')
  warn "$total {{placeholders}} left in site/ (fill before launch):"
  echo "$left" | sed 's/^ */        /'
fi

# 6. The in-app support email (the app shows the support page until it is set).
if grep -q "contactEmail = ''" lib/core/config/legal_links.dart; then
  warn "LegalLinks.contactEmail is empty (lib/core/config/legal_links.dart)"
else
  ok "LegalLinks.contactEmail is set"
fi

echo
if [ "$fails" -eq 0 ]; then echo "store-ready: no failures"; else echo "store-ready: $fails failure(s)"; exit 1; fi
