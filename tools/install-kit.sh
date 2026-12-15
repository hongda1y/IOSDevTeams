#!/bin/bash
# install-kit.sh — copy the iOS agent team kit into an app's project folder.
#
#   tools/install-kit.sh <app folder>              install: add missing kit files, never overwrite
#   tools/install-kit.sh <app folder> --update     also refresh agents, skills, hook and tools
#   tools/install-kit.sh <app folder> --dry-run    show what would happen, change nothing
#
# Run it from the master kit (this repo). The app gets its own copy, because the onboarder
# rewrites CLAUDE.md, agent Scope paths and .claude/ios-team.conf for each app.
#
# --update overwrites only kit-owned files (.claude/agents, .claude/skills, .claude/hooks,
# tools/) and backs up each one first to .claude/kit-backup/<time>/. It never touches the
# app's own files: CLAUDE.md, .claude/ios-team.conf, .claude/settings.json, .mcp.json,
# Design/ and Docs/. Those are listed when they differ, for you to merge by hand.
set -euo pipefail

KIT="$(cd "$(dirname "$0")/.." && pwd -P)"
MODE="install"; DRY=0; TARGET=""

usage() { sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }
for arg in "$@"; do
  case "$arg" in
    --update)  MODE="update" ;;
    --dry-run) DRY=1 ;;
    -h|--help) usage 0 ;;
    -*)        echo "Unknown option: $arg" >&2; usage 1 ;;
    *)         [ -n "$TARGET" ] && { echo "Give one app folder only." >&2; exit 1; }; TARGET="$arg" ;;
  esac
done
[ -z "$TARGET" ] && usage 1

# --- Check the target -----------------------------------------------------------------
if [ ! -d "$TARGET" ]; then
  echo "Folder not found: $TARGET" >&2
  echo "Create the Xcode project first (Xcode → File → New → Project), then run this again." >&2
  exit 1
fi
APP="$(cd "$TARGET" && pwd -P)"
case "$APP/" in
  "$KIT/"*) echo "That's the master kit (or a folder inside it). Install into an app folder instead." >&2; exit 1 ;;
esac
case "$KIT/" in
  "$APP/"*) echo "The kit is inside $APP. Install into the app's own folder, not a parent of the kit." >&2; exit 1 ;;
esac

PROJECT=$(find "$APP" -maxdepth 2 \( -name '*.xcworkspace' -o -name '*.xcodeproj' \) -not -path '*.xcodeproj/*' 2>/dev/null | head -1)
TUIST=0
{ [ -f "$APP/Tuist.swift" ] || [ -f "$APP/Project.swift" ] || [ -d "$APP/Tuist" ]; } && TUIST=1
if [ -f "$APP/pubspec.yaml" ] || { [ -f "$APP/package.json" ] && [ -d "$APP/ios" ]; }; then
  echo "This looks like a Flutter or React Native app. The kit is for native Swift apps." >&2; exit 1
fi

# --- What gets copied -----------------------------------------------------------------
# Kit-only files stay in the master: its README, the Team Flow page, this script, logs.
is_excluded() {
  case "$1" in
    README.md|Docs/TeamFlow.html|tools/install-kit.sh|tools/ios-kit|tools/kit-feedback.py) return 0 ;;
    .claude/skills/kit-triage/*) return 0 ;;
    .claude/logs/*|.claude/.gate/*|.claude/settings.local.json|.claude/kit-backup/*) return 0 ;;
    Design/_harness/*|Design/_previous/*|Screenshots/*|patch/*) return 0 ;;
    */.DS_Store|.DS_Store|*/__pycache__/*|*.pyc) return 0 ;;
  esac
  return 1
}
# Files --update may overwrite. Everything else belongs to the app once installed.
is_kit_owned() {
  case "$1" in
    .claude/agents/*|.claude/skills/*|.claude/hooks/*|.claude/team/*|tools/*) return 0 ;;
  esac
  return 1
}

ADDED=(); UPDATED=(); SAME=0; KEPT=(); STALE=()
STAMP=$(date '+%Y%m%d-%H%M%S')
BACKUP="$APP/.claude/kit-backup/$STAMP"

copy_file() {  # copy_file <relative path>
  [ "$DRY" = 1 ] && return 0
  mkdir -p "$APP/$(dirname "$1")"
  cp -p "$KIT/$1" "$APP/$1"
}

while IFS= read -r -d '' abs; do
  rel="${abs#"$KIT"/}"
  is_excluded "$rel" && continue
  dest="$APP/$rel"
  if [ ! -e "$dest" ]; then
    copy_file "$rel"; ADDED+=("$rel")
  elif cmp -s "$abs" "$dest"; then
    SAME=$((SAME + 1))
  elif [ "$MODE" = "update" ] && is_kit_owned "$rel"; then
    if [ "$DRY" = 0 ]; then
      mkdir -p "$BACKUP/$(dirname "$rel")"
      cp -p "$dest" "$BACKUP/$rel"
    fi
    copy_file "$rel"; UPDATED+=("$rel")
  elif is_kit_owned "$rel"; then
    STALE+=("$rel")
  else
    KEPT+=("$rel")
  fi
done < <(find "$KIT/.claude" "$KIT/.mcp.json" "$KIT/tools" "$KIT/CLAUDE.md" "$KIT/Design" "$KIT/Docs" -type f -print0)

# --- .gitignore / .gitattributes: append the kit's lines the app doesn't have yet -------
GI_ADD=(); GA_ADD=(); ADD=()
merge_lines() {  # merge_lines <file name> — reads the kit's lines on stdin, sets ADD
  local file="$1" line; ADD=()
  while IFS= read -r line; do
    case "$line" in ""|\#*) continue ;; esac
    if [ ! -f "$APP/$file" ] || ! grep -qxF -- "$line" "$APP/$file"; then ADD+=("$line"); fi
  done
  if [ "${#ADD[@]}" -gt 0 ] && [ "$DRY" = 0 ]; then
    { [ -s "$APP/$file" ] && [ -n "$(tail -c1 "$APP/$file")" ] && echo
      echo ""
      echo "# iOS agent team kit (added by install-kit.sh)"
      printf '%s\n' "${ADD[@]}"; } >> "$APP/$file"
  fi
}
merge_lines .gitignore < <(cat "$KIT/.gitignore"; echo ".claude/kit-backup/")
GI_ADD=(${ADD[@]+"${ADD[@]}"})
merge_lines .gitattributes < "$KIT/.gitattributes"
GA_ADD=(${ADD[@]+"${ADD[@]}"})

# --- Report ---------------------------------------------------------------------------
list() { local title="$1"; shift; [ "$#" -eq 0 ] && return; echo "$title ($#):"; printf '  %s\n' "$@"; }
echo ""
[ "$DRY" = 1 ] && echo "DRY RUN — nothing was changed."
echo "Kit:  $KIT"
echo "App:  $APP"
echo "Mode: $MODE"
echo ""
list "Added" ${ADDED[@]+"${ADDED[@]}"}
list "Updated (old copies in .claude/kit-backup/$STAMP/)" ${UPDATED[@]+"${UPDATED[@]}"}
list "Newer in the kit — run with --update to refresh" ${STALE[@]+"${STALE[@]}"}
list "Kept the app's own version (differs from the kit — merge by hand if needed)" ${KEPT[@]+"${KEPT[@]}"}
list ".gitignore lines added" ${GI_ADD[@]+"${GI_ADD[@]}"}
list ".gitattributes lines added" ${GA_ADD[@]+"${GA_ADD[@]}"}
echo "Unchanged: $SAME file(s) already match the kit."
echo ""

if [ "$TUIST" = 1 ]; then
  echo "Tuist project: set \"Project generator: Tuist\" in CLAUDE.md (the onboarder does this) and"
  echo "      run 'tuist install && tuist generate --no-open' before the first build."
  echo ""
elif [ -z "$PROJECT" ]; then
  echo "Note: no .xcodeproj or .xcworkspace found in $APP."
  echo "      Create the Xcode project here before the first /ios-feature."
  echo ""
fi

if [ "$MODE" = "install" ] && [ "$DRY" = 0 ]; then
  cat <<EOF
Next steps
  1. Open the app folder in Claude Code:   cd "$APP" && claude
     Trust the folder and approve the "playwright" MCP server.
  2. Fill in CLAUDE.md. For an existing app, or Xcode's default folder names, ask:
       Use ios-project-onboarder to set up the kit for this existing app.
  3. Set scheme, simulator and OWN_* folders in .claude/ios-team.conf (agents can't edit it).
  4. Build and test once, set up git, then: /ios-feature design-src/app.jsx <Feature>
  Full guide: $KIT/Docs/TeamFlow.html (Set up the team)
  Kit improved later? Run 'ios-kit update' in the app folder.
EOF
fi
if [ "$MODE" = "update" ] && [ "${#UPDATED[@]}" -gt 0 ] && [ "$DRY" = 0 ]; then
  echo "Agent files were replaced. If ios-project-onboarder changed their Scope paths for this app,"
  echo "run it again, or copy the Scope sections back from .claude/kit-backup/$STAMP/.claude/agents/."
fi
