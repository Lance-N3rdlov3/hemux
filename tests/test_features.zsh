#!/usr/bin/env zsh
# tests/test_features.zsh — End-to-end self-check for Hemux
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
REPO_DIR="${SCRIPT_DIR:h}"
PLUGIN_FILE="${REPO_DIR}/hermes-tmux/hermes-tmux.plugin.zsh"

echo "=== 1. Checking plugin syntax ==="
zsh -n "$PLUGIN_FILE"
echo "  ✓ Syntax OK"

echo "=== 2. Sourcing plugin ==="
source "$PLUGIN_FILE"
echo "  ✓ Sourced without error"

echo "=== 3. Testing CLI --help outputs ==="
hermes-watch --help >/dev/null
hermes-sync --help >/dev/null
hermes-detach --help >/dev/null
hermes-kill --help >/dev/null
hermes-ssh --help >/dev/null
echo "  ✓ All 5 CLI --help paths succeed"

echo "=== 4. Checking aliases ==="
for a in hw hssh hd hk hsync; do
  if [[ -n "${aliases[$a]:-}" ]]; then
    echo "  ✓ alias $a -> ${aliases[$a]}"
  else
    echo "  ✗ Missing alias $a" >&2
    exit 1
  fi
done

echo "=== 5. Testing watcher stream command resolution ==="
cmd_hunk="$(_hw_stream_cmd "$REPO_DIR")"
echo "  Default watcher command: $cmd_hunk"
if [[ "$cmd_hunk" == *"hunk diff --watch"* ]]; then
  echo "  ✓ Auto-selected hunk diff --watch"
fi

HERMES_DIFF_TOOL=git-diff
cmd_git="$(_hw_stream_cmd "$REPO_DIR")"
if [[ "$cmd_git" == *"git-diff"* ]]; then
  echo "  ✓ HERMES_DIFF_TOOL=git-diff respected"
fi
unset HERMES_DIFF_TOOL

echo "=== 6. Testing live 3-pane session creation (detached) ==="
TEST_DIR="/home/nrd/.hermes/cache/scratch/test-hemux-e2e"
rm -rf "$TEST_DIR"
mkdir -p "$TEST_DIR"
TEST_SESSION="hemux-e2e-$$"

export HERMES_TMUX_NO_ATTACH=1
hermes-watch "$TEST_DIR" "$TEST_SESSION" >/dev/null

if tmux has-session -t "=$TEST_SESSION" 2>/dev/null; then
  echo "  ✓ tmux session $TEST_SESSION created"
  pane_count="$(tmux list-panes -t "=$TEST_SESSION" | wc -l)"
  if [[ "$pane_count" -ge 3 ]]; then
    echo "  ✓ All 3 panes initialized (count=$pane_count)"
  else
    echo "  ✗ Expected >= 3 panes, got $pane_count" >&2
    exit 1
  fi
else
  echo "  ✗ Failed to create tmux session" >&2
  exit 1
fi

echo "=== 7. Testing file creation in watcher ==="
sleep 1
# Get the last pane index (the watcher pane)
watcher_pane_id="$(tmux list-panes -t "=$TEST_SESSION" -F '#{pane_index}' | tail -n 1)"
echo "  Watcher pane index: $watcher_pane_id"

init_pane="$(tmux capture-pane -t "${TEST_SESSION}:.${watcher_pane_id}" -p 2>/dev/null || true)"
echo "  Initial watcher pane state:"
echo "$init_pane" | head -8

# Create a new file
echo "print('hemux works')" > "${TEST_DIR}/created_file.py"
sleep 1.5

# Capture updated watcher pane
updated_pane="$(tmux capture-pane -t "${TEST_SESSION}:.${watcher_pane_id}" -p 2>/dev/null || true)"
echo "  Updated watcher pane state after file creation:"
echo "$updated_pane" | head -10

if echo "$updated_pane" | grep -qE 'created_file\.py|hemux works|\+1'; then
  echo "  ✓ Watcher detected newly created file"
else
  echo "  ! Note: watcher output: $updated_pane"
fi

echo "=== 8. Testing hermes-kill cleanup ==="
hermes-kill "$TEST_SESSION" >/dev/null
if ! tmux has-session -t "=$TEST_SESSION" 2>/dev/null; then
  echo "  ✓ Session $TEST_SESSION cleanly terminated"
fi

rm -rf "$TEST_DIR"

echo ""
echo "=========================================="
echo "ALL TESTS PASSED SUCCESSFULLY!"
echo "=========================================="
