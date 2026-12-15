#!/bin/bash
# SubagentStop hook — build gate for the implementing subagents.
# When swiftui-developer / ios-data-engineer / ios-test-engineer tries to finish, build the app
# AND its test targets (build-for-testing), so broken test code is caught by whoever broke it.
# If there are compile errors in that agent's OWN folders, exit 2: the agent keeps working and
# gets the errors. Errors elsewhere don't block it (another agent may be mid-change in parallel).
# Settings: .claude/ios-team.conf
set -uo pipefail

ROOT="${CLAUDE_PROJECT_DIR:-$(pwd)}"
cd "$ROOT" || exit 0
REAL_ROOT=$(pwd -P)

IOS_SCHEME=""; IOS_SIMULATOR="iPhone 17 Pro"; GATE_MODE="on"; GATE_MAX_BLOCKS=3
OWN_swiftui_developer="App/"; OWN_ios_data_engineer="Core/"; OWN_ios_test_engineer="Tests/ UITests/"; OWN_ios_extensions_developer="Extensions/"
[ -f "$ROOT/.claude/ios-team.conf" ] && source "$ROOT/.claude/ios-team.conf"
[ "$GATE_MODE" = "off" ] && exit 0

INPUT=$(cat)
field() { printf '%s' "$INPUT" | plutil -extract "$1" raw -o - - 2>/dev/null; }
AGENT=$(field agent_type); AGENT_ID=$(field agent_id)
[ -z "$AGENT" ] && exit 0
OWN_VAR="OWN_${AGENT//-/_}"; OWNED="${!OWN_VAR:-}"
[ -z "$OWNED" ] && exit 0                       # not a gated role
ACTION="build-for-testing"
LATEST="$ROOT/.claude/logs/gate-latest.txt"   # one-line result the main session reads
latest() { mkdir -p "$ROOT/.claude/logs"; printf '%s %s %s %s\n' "$(date '+%Y-%m-%d %H:%M')" "$AGENT" "$1" "$2" > "$LATEST"; }

warn() {  # allow the agent to finish, but show the user a warning
  local msg=${1//\"/\'}
  latest WARN "$1"
  printf '{"systemMessage": "ios-build-gate (%s): %s"}\n' "$AGENT" "$msg"
  exit 0
}

# --- Tuist: the project is generated from manifests ---------------------------
TUIST=0
{ [ -f Tuist.swift ] || [ -f Project.swift ] || [ -d Tuist ]; } && TUIST=1

# --- Find what to build ------------------------------------------------------
CONTAINER=()
WS=$(find . -maxdepth 2 -name '*.xcworkspace' -not -path '*.xcodeproj/*' -not -path './.build/*' 2>/dev/null | head -1)
PROJ=$(find . -maxdepth 2 -name '*.xcodeproj' -not -path './.build/*' 2>/dev/null | head -1)
if   [ -n "$WS" ];   then CONTAINER=(-workspace "$WS")
elif [ -n "$PROJ" ]; then CONTAINER=(-project "$PROJ")
elif [ "$TUIST" = 1 ]; then :                   # not generated yet: generated below, then found again
elif [ ! -f Package.swift ]; then exit 0        # no app yet (design/plan phase)
fi

# --- Skip if nothing changed since the last clean build of this kind ---------
STATE="$ROOT/.claude/.gate"; mkdir -p "$STATE" "$ROOT/.claude/logs"
find "$STATE" -name 'blocks-*' -mmin +720 -delete 2>/dev/null   # retry counters of old agent runs
STAMP="$STATE/green-$ACTION"
if [ -f "$STAMP" ]; then
  # Folders count too: adding or deleting a file changes its folder's timestamp.
  CHANGED=$(find . \( -path ./.build -o -path ./DerivedData -o -path ./node_modules -o -path ./.git -o -path ./.claude \
      -o -path ./Screenshots -o -path ./Design -o -path ./Docs -o -path ./design-src -o -path ./tools \) -prune -o \
    \( -name '*.swift' -o -name '*.pbxproj' -o -name '*.xcstrings' -o -name '*.plist' -o -name 'Package.swift' -o -name 'Project.swift' -o -name 'Workspace.swift' -o -name 'Tuist.swift' -o -name '*.xctestplan' \
       -o \( -type d ! -path . \) \) \
    -newer "$STAMP" -print -quit 2>/dev/null)
  [ -z "$CHANGED" ] && { latest PASS "no source changes since the last clean $ACTION"; exit 0; }
fi

# --- One build at a time (parallel subagents finish together) ----------------
LOCK="$STATE/lock"
[ -d "$LOCK" ] && [ -n "$(find "$LOCK" -maxdepth 0 -mmin +20 2>/dev/null)" ] && rm -rf "$LOCK"
for _ in $(seq 1 60); do mkdir "$LOCK" 2>/dev/null && break; sleep 5; done
[ -d "$LOCK" ] || warn "another build held the lock for 5 minutes; finished without a check."
trap 'rm -rf "$LOCK" "$STATE"/run-start.$$' EXIT

# Tuist: regenerate so new and deleted files are in the project (generated files are git-ignored).
if [ "$TUIST" = 1 ]; then
  command -v tuist >/dev/null || warn "Tuist project, but 'tuist' isn't installed. Install it, then run 'tuist generate --no-open'."
  tuist generate --no-open >"$ROOT/.claude/logs/gate-tuist.log" 2>&1 \
    || warn "tuist generate failed (main session: check the manifests). Log: .claude/logs/gate-tuist.log"
  WS=$(find . -maxdepth 2 -name '*.xcworkspace' -not -path '*.xcodeproj/*' -not -path './.build/*' 2>/dev/null | head -1)
  [ -n "$WS" ] && CONTAINER=(-workspace "$WS")
  [ ${#CONTAINER[@]} -eq 0 ] && warn "tuist generate made no workspace. Log: .claude/logs/gate-tuist.log"
fi
RUN_START="$STATE/run-start.$$"; touch "$RUN_START"   # after generating, so generated files don't count as changes

# --- Scheme --------------------------------------------------------------------
if [ -z "$IOS_SCHEME" ]; then
  LIST=$(xcodebuild ${CONTAINER[@]+"${CONTAINER[@]}"} -list -json 2>/dev/null)
  IOS_SCHEME=$(printf '%s' "$LIST" | plutil -extract project.schemes.0 raw -o - - 2>/dev/null \
            || printf '%s' "$LIST" | plutil -extract workspace.schemes.0 raw -o - - 2>/dev/null)
  [ -z "$IOS_SCHEME" ] && warn "no scheme found. Set IOS_SCHEME in .claude/ios-team.conf."
fi

# --- Build -----------------------------------------------------------------------
LOG="$ROOT/.claude/logs/gate-$(date +%Y%m%d-%H%M%S)-$AGENT.log"
run() { xcodebuild ${CONTAINER[@]+"${CONTAINER[@]}"} -scheme "$IOS_SCHEME" \
  -destination "platform=iOS Simulator,name=$IOS_SIMULATOR" "$1" >"$LOG" 2>&1; }
run "$ACTION"; STATUS=$?
# Scheme without a test action → fall back to a plain app build.
if [ $STATUS -ne 0 ] && grep -qE "not currently configured for the test action|is not configured for testing" "$LOG"; then
  ACTION="build"; STAMP="$STATE/green-build"; run build; STATUS=$?
fi
REL_LOG="${LOG#$ROOT/}"
ATTEMPTS="$STATE/blocks-${AGENT_ID:-$AGENT}"

if [ $STATUS -eq 0 ]; then
  mv -f "$RUN_START" "$STAMP"   # keeps the run's start time, so edits made during the run are re-checked
  rm -f "$ATTEMPTS"
  latest PASS "$ACTION ok"
  exit 0
fi

if grep -qE "Unable to find a destination|does not contain a scheme|is not a valid scheme" "$LOG"; then
  warn "config problem (scheme '$IOS_SCHEME' / simulator '$IOS_SIMULATOR'). Fix .claude/ios-team.conf. Log: $REL_LOG"
fi

# Errors as project-relative paths (cut at the project folder's name, which works even when
# xcodebuild reports a different spelling of the root, e.g. /tmp vs /private/tmp),
# then keep only the ones in this agent's folders.
BASE_RE=$(basename "$REAL_ROOT" | sed 's/[][\.*^$()+?{}|#]/\\&/g')
ERRORS=$(grep -E "error:" "$LOG" | sed -E "s#^.*/$BASE_RE/##" | awk '!seen[$0]++')
MINE=""
for prefix in $OWNED; do
  MINE+=$(printf '%s\n' "$ERRORS" | grep -F -- "$prefix" | awk -v p="$prefix" 'index($0, p) == 1')$'\n'
done
MINE=$(printf '%s' "$MINE" | sed '/^$/d' | awk '!seen[$0]++' | head -40)

if [ -z "$MINE" ]; then
  warn "build fails, but not in its folders ($OWNED). Check the other roles. Log: $REL_LOG"
fi

N=$(cat "$ATTEMPTS" 2>/dev/null || echo 0)
if [ "$N" -ge "$GATE_MAX_BLOCKS" ]; then
  rm -f "$ATTEMPTS"
  warn "still has compile errors in its folders after $N fix rounds; let it finish. Log: $REL_LOG"
fi
echo $((N + 1)) > "$ATTEMPTS"
latest FAIL "$(printf '%s' "$MINE" | head -3 | tr '\n' ' ') (log: $REL_LOG)"

{
  echo "Build check failed ($ACTION, round $((N + 1)) of $GATE_MAX_BLOCKS). Fix these compile errors in your folders, then finish again:"
  echo
  printf '%s\n' "$MINE"
  echo
  echo "Only fix files you own. If the real cause is in another role's folder, keep your side"
  echo "correct and explain it under Handoffs. Full log: $REL_LOG"
} >&2
exit 2
