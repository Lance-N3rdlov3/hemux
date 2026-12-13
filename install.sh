#!/usr/bin/env bash
# install.sh — Dedicated user-scoped installer for Hemux (hermes-tmux)
# Installs plugin and manpage without sudo; configures ~/.zshrc idempotently.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_SRC="${SCRIPT_DIR}/hermes-tmux/hermes-tmux.plugin.zsh"
MAN_SRC="${SCRIPT_DIR}/hermes-tmux/man/man1/hermes-tmux.1"

# Target directory resolution
if [[ -n "${ZSH_CUSTOM:-}" ]]; then
  ZSH_BASE_DIR="$ZSH_CUSTOM"
elif [[ -n "${ZDOTDIR:-}" ]]; then
  ZSH_BASE_DIR="$ZDOTDIR"
elif [[ -n "${XDG_CONFIG_HOME:-}" ]]; then
  ZSH_BASE_DIR="${XDG_CONFIG_HOME}/zsh"
else
  ZSH_BASE_DIR="${HOME}/.config/zsh"
fi

PLUGIN_DEST="${ZSH_BASE_DIR}/plugins/hermes-tmux"
MAN_USER_DIR="${XDG_DATA_HOME:-${HOME}/.local/share}/man/man1"
RC_FILE="${ZDOTDIR:-${HOME}}/.zshrc"

LOADER_MARKER="# >>> hermes-tmux loader >>>"
LOADER_END="# <<< hermes-tmux loader <<<"
ALIASES_MARKER="# >>> hermes-tmux aliases >>>"
ALIASES_END="# <<< hermes-tmux aliases <<<"

uninstall() {
  echo "Uninstalling Hemux (hermes-tmux)..."
  rm -rf "${PLUGIN_DEST}"
  rm -f "${MAN_USER_DIR}/hermes-tmux.1"
  if [[ -f "$RC_FILE" ]]; then
    sed -i "/${LOADER_MARKER}/,/${LOADER_END}/d" "$RC_FILE"
    sed -i "/${ALIASES_MARKER}/,/${ALIASES_END}/d" "$RC_FILE"
  fi
  echo "Uninstallation complete."
  exit 0
}

if [[ "${1:-}" == "--uninstall" ]]; then
  uninstall
fi

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  echo "Usage: ./install.sh [--uninstall|--help]"
  echo "Installs Hemux Zsh plugin and user manpage, configuring ~/.zshrc idempotently."
  exit 0
fi

if [[ ! -f "$PLUGIN_SRC" ]]; then
  echo "Error: plugin source not found at $PLUGIN_SRC" >&2
  exit 1
fi

echo "=================================================="
echo "Installing Hemux (hermes-tmux)"
echo "=================================================="
echo "  Plugin target:  ${PLUGIN_DEST}"
echo "  Manpage target: ${MAN_USER_DIR}/hermes-tmux.1"
echo "  Shell rc:       ${RC_FILE}"
echo ""

# 1. Install plugin and bundled manpage
if [[ -L "$PLUGIN_DEST" && "$(readlink -f "$PLUGIN_DEST")" == "$(readlink -f "${SCRIPT_DIR}/hermes-tmux")" ]]; then
  echo "✓ Plugin destination is symlinked to repository (${PLUGIN_DEST})"
else
  mkdir -p "${PLUGIN_DEST}/man/man1"
  if [[ "$(readlink -f "$PLUGIN_SRC")" != "$(readlink -f "${PLUGIN_DEST}/hermes-tmux.plugin.zsh" 2>/dev/null || true)" ]]; then
    cp -f "$PLUGIN_SRC" "${PLUGIN_DEST}/hermes-tmux.plugin.zsh"
  fi
  if [[ -f "$MAN_SRC" && "$(readlink -f "$MAN_SRC")" != "$(readlink -f "${PLUGIN_DEST}/man/man1/hermes-tmux.1" 2>/dev/null || true)" ]]; then
    cp -f "$MAN_SRC" "${PLUGIN_DEST}/man/man1/hermes-tmux.1"
  fi
  echo "✓ Plugin copied to ${PLUGIN_DEST}"
fi

# 2. Install user manpage
if [[ -f "$MAN_SRC" ]]; then
  mkdir -p "$MAN_USER_DIR"
  if [[ "$(readlink -f "$MAN_SRC")" != "$(readlink -f "${MAN_USER_DIR}/hermes-tmux.1" 2>/dev/null || true)" ]]; then
    cp -f "$MAN_SRC" "${MAN_USER_DIR}/hermes-tmux.1"
  fi
  echo "✓ Manpage installed to ${MAN_USER_DIR}/hermes-tmux.1"
fi

# 3. Configure ~/.zshrc idempotently
touch "$RC_FILE"

if ! grep -Fq "$LOADER_MARKER" "$RC_FILE"; then
  cat >> "$RC_FILE" <<EOF

${LOADER_MARKER}
_hermes_plugin="${PLUGIN_DEST}/hermes-tmux.plugin.zsh"
[[ -f "\$_hermes_plugin" ]] && source "\$_hermes_plugin"
unset _hermes_plugin
${LOADER_END}
EOF
  echo "✓ Added plugin loader block to ${RC_FILE}"
else
  echo "✓ Plugin loader block already present in ${RC_FILE} (idempotent skip)"
fi

if ! grep -Fq "$ALIASES_MARKER" "$RC_FILE"; then
  cat >> "$RC_FILE" <<EOF

${ALIASES_MARKER}
alias hw='hermes-watch'
alias hssh='hermes-ssh'
alias hd='hermes-detach'
alias hk='hermes-kill'
alias hsync='hermes-sync'
alias gs='git status -s'
alias gd='git diff'
alias tl='tmux ls'
${ALIASES_END}
EOF
  echo "✓ Added aliases block to ${RC_FILE}"
else
  echo "✓ Aliases block already present in ${RC_FILE} (idempotent skip)"
fi

# 4. Check dependencies & diff tool
echo ""
echo "Tool Status:"
for tool in zsh tmux nvim hermes git; do
  if command -v "$tool" >/dev/null 2>&1; then
    printf "  ✓ %-10s %s\n" "$tool" "$(command -v "$tool")"
  else
    printf "  ! %-10s missing from PATH\n" "$tool"
  fi
done

echo ""
echo "Diff Viewer Status:"
if command -v hunk >/dev/null 2>&1; then
  printf "  ✓ %-10s %s (primary active viewer)\n" "hunk" "$(command -v hunk)"
elif command -v delta >/dev/null 2>&1; then
  printf "  ✓ %-10s %s (active viewer)\n" "delta" "$(command -v delta)"
else
  printf "  ✓ %-10s (standard git-diff fallback)\n" "git-diff"
fi

# 5. Verify plugin syntax
if command -v zsh >/dev/null 2>&1; then
  zsh -n "${PLUGIN_DEST}/hermes-tmux.plugin.zsh"
  echo ""
  echo "✓ Plugin syntax check passed (zsh -n)"
fi

echo ""
echo "=================================================="
echo "Hemux installed successfully!"
echo "Reload your shell to activate: exec zsh"
echo "=================================================="
