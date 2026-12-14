#!/bin/bash
# Symlink the dotfiles into $HOME with GNU Stow and write the machine-specific Ghostty config.
# Safe to re-run.
set -euo pipefail

# run from the repository, wherever the script is called from
cd "$(dirname "$0")"

PACKAGES=(fish ghostty nvim rex starship)
GHOSTTY_DEV_CONFIG="ghostty/.config/ghostty/config.dev"

case "$(uname)" in
  Darwin) echo "Running on macOS" ;;
  Linux) echo "Running on Linux" ;;
  *)
    echo "Unsupported OS: $(uname)" >&2
    exit 1
    ;;
esac

for program in stow fish; do
  if ! command -v "$program" >/dev/null; then
    echo "$program is not installed" >&2
    exit 1
  fi
done

# Ghostty starts fish from the path found on this machine (config.dev is git-ignored and
# loaded by ghostty/.config/ghostty/config)
echo "Writing Ghostty config to $GHOSTTY_DEV_CONFIG"
echo "command = $(command -v fish) --login --interactive" >"$GHOSTTY_DEV_CONFIG"

# --restow so re-running updates the links instead of failing on existing ones
echo "Linking ${PACKAGES[*]} into $HOME"
stow --restow --target="$HOME" "${PACKAGES[@]}"

echo "Installation complete."
