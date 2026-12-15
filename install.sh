#!/bin/bash
# One-time setup on a Mac: downloads the iOS agent team kit and adds the `ios-kit` command.
#
#   curl -fsSL https://raw.githubusercontent.com/hongda1y/IOSDevTeams/main/install.sh | bash
#
# Run it again any time to update the kit. Then, in an app folder:  ios-kit install
# Overrides: IOS_KIT_REPO (git URL), IOS_KIT_HOME (kit folder, default ~/.ios-kit),
#            IOS_KIT_BIN (folder for the command, default ~/.local/bin).
set -euo pipefail

REPO="${IOS_KIT_REPO:-https://github.com/hongda1y/IOSDevTeams.git}"
KIT_HOME="${IOS_KIT_HOME:-$HOME/.ios-kit}"

fail() { echo "ios-kit setup: $*" >&2; exit 1; }
command -v git >/dev/null || fail "git is required (xcode-select --install)."

# --- Get or update the kit ---------------------------------------------------------------
if [ -d "$KIT_HOME/.git" ]; then
  echo "Updating the kit in $KIT_HOME"
  git -C "$KIT_HOME" pull --ff-only -q || fail "couldn't update $KIT_HOME (local changes there?). Fix it or delete the folder and run this again."
elif [ -e "$KIT_HOME" ]; then
  fail "$KIT_HOME exists but isn't a git clone of the kit. Move it away, or set IOS_KIT_HOME."
else
  echo "Downloading the kit to $KIT_HOME"
  git clone -q "$REPO" "$KIT_HOME" || fail "couldn't clone $REPO."
fi
chmod +x "$KIT_HOME/tools/ios-kit" "$KIT_HOME/tools/install-kit.sh"

# --- Put `ios-kit` on the PATH -------------------------------------------------------------
on_path() { case ":$PATH:" in *":$1:"*) return 0 ;; esac; return 1; }
BIN="${IOS_KIT_BIN:-}"
if [ -z "$BIN" ]; then
  if on_path "$HOME/.local/bin"; then BIN="$HOME/.local/bin"
  elif [ -w /usr/local/bin ] && on_path /usr/local/bin; then BIN=/usr/local/bin
  else BIN="$HOME/.local/bin"
  fi
fi
mkdir -p "$BIN"
ln -sf "$KIT_HOME/tools/ios-kit" "$BIN/ios-kit"

echo ""
echo "Installed: $BIN/ios-kit → $KIT_HOME ($(git -C "$KIT_HOME" log -1 --format='%h, %cd' --date=short))"
if ! on_path "$BIN"; then
  echo ""
  echo "$BIN isn't on your PATH yet. Add it once, then open a new terminal:"
  echo "  echo 'export PATH=\"$BIN:\$PATH\"' >> ~/.zshrc"
fi
echo ""
echo "Next, in your app folder:"
echo "  cd ~/Code/MyApp"
echo "  ios-kit install --dry-run   # see what it would do"
echo "  ios-kit install"
