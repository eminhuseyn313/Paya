#!/bin/bash
# Double-click me. Puts the Paya server (secrets, database, functions) online.
# Your own Paya Supabase project only. Secrets are never saved in the repo.
cd "$(dirname "$0")/.." || exit 1
REPO="$(pwd)"
REF="bpvvodmhgdrfjxvdjjqu"
TMPENV=""
RLS_FILE="20261211000100_rls_baseline.sql"
RLS_HELD=""
STEPS=()

green() { printf "\033[32m✅ %s\033[0m\n" "$1"; STEPS+=("OK|$1"); }
red()   { printf "\033[31m❌ %s\033[0m\n" "$1"; STEPS+=("BAD|$1"); }
say()   { printf "\n\033[1m%s\033[0m\n" "$1"; }

cleanup() {
  [ -n "$TMPENV" ] && rm -f "$TMPENV"
  if [ -n "$RLS_HELD" ] && [ -f "$RLS_HELD" ]; then
    mv "$RLS_HELD" "$REPO/supabase/migrations/$RLS_FILE"
  fi
}
trap cleanup EXIT

finish() {
  say "SUMMARY"
  for s in "${STEPS[@]}"; do
    if [ "${s%%|*}" = "OK" ]; then printf "\033[32m✅ %s\033[0m\n" "${s#*|}"; else printf "\033[31m❌ %s\033[0m\n" "${s#*|}"; fi
  done
  cat <<'LIST'

LAST STEP - a few clicks only you can do (Supabase website, project Paya):
  [ ] Authentication > Providers > Email: minimum password length = 8
  [ ] Authentication > Attack Protection: turn ON "Leaked password protection"
  [ ] Authentication > URL Configuration > Redirect URLs: add  paya://auth/callback
  [ ] Google AI Studio (aistudio.google.com): set a monthly SPEND CAP on your Gemini key
LIST
  echo ""
  read -n 1 -s -r -p "Press any key to close"
  exit 0
}

stop_now() { red "$1"; finish; }

say "Paya server setup. Nothing here touches any other project."

# 1. Supabase tool (downloaded straight from GitHub: no Homebrew, no Xcode tools needed)
PAYA_BIN="$HOME/.paya-tools/bin"
export PATH="$PAYA_BIN:$PATH"
if ! command -v supabase >/dev/null 2>&1; then
  say "Downloading the Supabase tool (about 50 MB). One minute."
  case "$(uname -m)" in
    arm64) ARCH="arm64" ;;
    *)     ARCH="amd64" ;;
  esac
  mkdir -p "$PAYA_BIN"
  TMPDL="$(mktemp -d)"
  if curl -fL --progress-bar -o "$TMPDL/sb.tar.gz" "https://github.com/supabase/cli/releases/latest/download/supabase_darwin_${ARCH}.tar.gz" \
     && tar -xzf "$TMPDL/sb.tar.gz" -C "$TMPDL" supabase \
     && mv "$TMPDL/supabase" "$PAYA_BIN/supabase" && chmod +x "$PAYA_BIN/supabase"; then
    xattr -d com.apple.quarantine "$PAYA_BIN/supabase" 2>/dev/null
    rm -rf "$TMPDL"
  else
    rm -rf "$TMPDL"
    stop_now "Could not download the Supabase tool. Check your internet and double-click me again."
  fi
  command -v supabase >/dev/null 2>&1 || stop_now "The Supabase tool did not start."
fi
green "Supabase tool is ready"

# 2. Login
if ! supabase projects list >/dev/null 2>&1; then
  say "Your browser will open. Log in to Supabase there."
  supabase login || stop_now "Login failed."
fi
supabase projects list >/dev/null 2>&1 || stop_now "Still not logged in."
green "Logged in to Supabase"

# 3. Link
say "Connecting to your Paya project. It may ask for your database password (from Supabase > Settings > Database)."
if ! supabase link --project-ref "$REF"; then
  say "That Supabase login cannot open the Paya project. It is probably a different Supabase account."
  echo "Projects this login CAN see:"
  supabase projects list 2>/dev/null
  echo ""
  echo "Your Paya project is the one with reference: $REF"
  echo "Test: open https://supabase.com/dashboard/project/$REF in your browser."
  echo "If that page opens, note which email you are signed in with there."
  read -r -p "Log out and sign in again with the right account now? (Y/n): " R
  if [ "$R" != "n" ] && [ "$R" != "N" ]; then
    supabase logout --yes >/dev/null 2>&1 || supabase logout </dev/null >/dev/null 2>&1
    echo "In the browser page that opens, use the SAME account/email that owns the Paya project."
    supabase login || stop_now "Login failed."
    supabase link --project-ref "$REF" || stop_now "Still cannot open the Paya project. The account that owns it must log in, or add you as a team member (Supabase > Organization > Team)."
  else
    stop_now "Could not connect to the Paya project."
  fi
fi
green "Connected to Paya project"

# 4. Secrets
say "SECRETS (typing is hidden; nothing is saved in the repo)"
TMPENV="$(mktemp)"; chmod 600 "$TMPENV"
NSEC=0

echo ""
echo "Paste your GEMINI key (the AI coach needs it). Press Enter to skip if already set."
read -r -s -p "GEMINI_API_KEY: " V; echo ""
if [ -n "$V" ]; then printf 'GEMINI_API_KEY="%s"\n' "$V" >> "$TMPENV"; NSEC=$((NSEC+1)); fi
echo "Food search key (free, from fdc.nal.usda.gov/api-key-signup). Press Enter to skip."
read -r -s -p "USDA_API_KEY: " V; echo ""
if [ -n "$V" ]; then printf 'USDA_API_KEY="%s"\n' "$V" >> "$TMPENV"; NSEC=$((NSEC+1)); fi

DEFAULT_BUNDLE="$(grep -o 'PRODUCT_BUNDLE_IDENTIFIER = [A-Za-z0-9.]*;' Paya.xcodeproj/project.pbxproj | sed 's/.*= //; s/;//' | grep -v -i 'watch\|widget\|complication' | head -1)"
[ -z "$DEFAULT_BUNDLE" ] && DEFAULT_BUNDLE="Paya.Paya"

echo ""
read -r -p "Set up Sign in with Apple secrets now? (y/N): " A
if [[ "$A" =~ ^[Yy] ]]; then
  read -r -p "APPLE_TEAM_ID (10 letters/numbers, from developer.apple.com > Membership): " V
  [ -n "$V" ] && { printf 'APPLE_TEAM_ID="%s"\n' "$V" >> "$TMPENV"; NSEC=$((NSEC+1)); }
  read -r -p "APPLE_KEY_ID (from your Sign in with Apple key): " V
  [ -n "$V" ] && { printf 'APPLE_KEY_ID="%s"\n' "$V" >> "$TMPENV"; NSEC=$((NSEC+1)); }
  read -r -p "APPLE_CLIENT_ID [press Enter for $DEFAULT_BUNDLE]: " V
  [ -z "$V" ] && V="$DEFAULT_BUNDLE"
  printf 'APPLE_CLIENT_ID="%s"\n' "$V" >> "$TMPENV"; NSEC=$((NSEC+1))
  echo ""
  echo "Now drag your .p8 key file into this window, then press Enter. (Enter alone = skip)"
  read -r P8
  P8="${P8%\"}"; P8="${P8#\"}"; P8="${P8%\'}"; P8="${P8#\'}"
  P8="$(printf '%s' "$P8" | sed 's/\\ / /g; s/[[:space:]]*$//')"
  if [ -n "$P8" ]; then
    if [ -f "$P8" ]; then
      KEY="$(awk '{printf "%s\\n",$0}' "$P8")"
      printf 'APPLE_PRIVATE_KEY="%s"\n' "$KEY" >> "$TMPENV"; NSEC=$((NSEC+1))
    else
      red "Could not find that .p8 file. Apple key skipped."
    fi
  fi
fi

if [ "$NSEC" -gt 0 ]; then
  if supabase secrets set --env-file "$TMPENV" --project-ref "$REF"; then
    green "Secrets saved ($NSEC)"
  else
    red "Saving secrets failed"
  fi
else
  green "No new secrets entered (kept what is already there)"
fi
rm -f "$TMPENV"; TMPENV=""

# 5. Migrations
say "DATABASE CHANGES (migrations)"
shopt -s nullglob
FILES=("$REPO"/supabase/migrations/*.sql)
if [ ${#FILES[@]} -eq 0 ]; then
  green "No migration files found"
else
  for f in "${FILES[@]}"; do
    echo ""
    echo "---- $(basename "$f") ----"
    head -20 "$f"
    echo "----"
  done
  if [ -f "$REPO/supabase/migrations/$RLS_FILE" ]; then
    echo ""
    printf "\033[33mSTOP. %s locks down who can read your data.\n" "$RLS_FILE"
    echo "It MUST be reviewed first. A wrong rule can lock users out or leak data."
    echo "Recommended now: SKIP it (press Enter). Nobody has checked it against your real tables yet."
    printf "To apply it anyway, type exactly: APPLY-RLS\033[0m\n"
    read -r -p "> " ANS
    if [ "$ANS" != "APPLY-RLS" ]; then
      RLS_HELD="$(mktemp)"
      mv "$REPO/supabase/migrations/$RLS_FILE" "$RLS_HELD"
      echo "Skipping the RLS file. (It stays in the repo.)"
    fi
  fi
  if supabase db push --remote --include-all || supabase db push --linked --include-all; then
    if [ -n "$RLS_HELD" ]; then green "Database updated (RLS file SKIPPED on purpose)"; else green "Database updated"; fi
  else
    red "Database update failed. Read the message above."
  fi
  if [ -n "$RLS_HELD" ]; then mv "$RLS_HELD" "$REPO/supabase/migrations/$RLS_FILE"; RLS_HELD=""; fi
fi

# 6. Functions (JWT check stays ON: no --no-verify-jwt)
say "FUNCTIONS"
FOUND=0
for d in "$REPO"/supabase/functions/*/; do
  name="$(basename "$d")"
  case "$name" in _*) continue;; esac
  [ -f "$d/index.ts" ] || continue
  FOUND=1
  echo "Deploying $name ..."
  if supabase functions deploy "$name" --project-ref "$REF"; then green "Function online: $name"; else red "Function failed: $name"; fi
done
[ "$FOUND" -eq 0 ] && red "No functions found"

finish
