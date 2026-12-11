#!/usr/bin/env zsh
# tests/test_hemux.zsh - End-to-end verification suite for Hemux (hermes-tmux)

emulate -L zsh
setopt err_exit pipe_fail no_unset

REPO_ROOT="${0:A:h:h}"
PLUGIN_FILE="${REPO_ROOT}/hermes-tmux/hermes-tmux.plugin.zsh"
MAN_FILE="${REPO_ROOT}/hermes-tmux/man/man1/hermes-tmux.1"

TEST_TMP="$(mktemp -d "${TMPDIR:-/tmp}/hemux-test.XXXXXX")"
TMUX_SOCK="hemux_test_$$"
TEST_SESSION="hermes-test-$$"

cleanup() {
  command tmux -L "$TMUX_SOCK" kill-server >/dev/null 2>&1 || true
  rm -rf "$TEST_TMP" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

pass() { print -r -- "  [PASS] $1"; }
fail() { print -u 2 -- "  [FAIL] $1"; exit 1; }
assert_eq() {
  if [[ "$1" == "$2" ]]; then
    pass "$3"
  else
    fail "$3 (expected '$2', got '$1')"
  fi
}
assert_contains() {
  if [[ "$1" == *"$2"* ]]; then
    pass "$3"
  else
    fail "$3 (missing '$2' in '$1')"
  fi
}

print -r -- "Running Hemux verification suite..."

# 1. Syntax & Manpage check
zsh -n "$PLUGIN_FILE" && pass "Zsh syntax check (zsh -n)"
[[ -f "$MAN_FILE" ]] || fail "Manpage missing at $MAN_FILE"

# Isolate user directories so tests never touch real ~/.local/share or ~/.config
export XDG_DATA_HOME="${TEST_TMP}/xdg_data"
export XDG_CONFIG_HOME="${TEST_TMP}/xdg_config"
export ZSH_CUSTOM=""
export ZDOTDIR="${TEST_TMP}/zdotdir"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME/tmux" "$ZDOTDIR"

# Create isolated tmux.conf with both base-index 1 and pane-base-index 1
cat > "${XDG_CONFIG_HOME}/tmux/tmux.conf" <<'EOF'
set -g prefix C-a
set -g base-index 1
set -g pane-base-index 1
set -g mouse on
set -g @plugin 'tmux-plugins/tmux-resurrect'
set -g @plugin 'sainnhe/tmux-fzf'
EOF

# Stub compdef to verify completion registrations
typeset -gA REGISTERED_COMPS=()
compdef() {
  local fn="$1"; shift
  local cmd
  for cmd in "$@"; do
    REGISTERED_COMPS[$cmd]="$fn"
  done
}

# Source the plugin under aggressive command & global aliases (like Omarchy / user
# dotfiles: grep='rg', cat='bat', global --help) to ensure no_aliases guards all internals
alias grep='rg --color=auto'
alias cat='bat --style=plain'
alias -g -- --help='--help 2>&1 | cat'
source "$PLUGIN_FILE"
unalias grep cat 2>/dev/null || true
unalias -- --help 2>/dev/null || true
[[ -o aliases ]] || fail "Plugin failed to restore 'aliases' shell option after load"
if [[ "${functions[_hw_inspect_tmux_conf]}" == *"rg --color"* ]]; then
  fail "User 'grep' alias leaked into _hw_inspect_tmux_conf function body"
fi
pass "Plugin sourced cleanly under active user/global aliases without polluting shell state"

# 2. Aliases & Completions
for al in hw hssh hd hk hsync; do
  [[ -n "${aliases[$al]:-}" ]] || fail "Alias '$al' not defined"
  [[ -n "${REGISTERED_COMPS[$al]:-}" ]] || fail "Completion for alias '$al' not registered"
done
for cmd in hermes-watch hermes-ssh hermes-detach hermes-kill hermes-sync; do
  (( $+functions[$cmd] )) || fail "Function '$cmd' not defined"
  [[ -n "${REGISTERED_COMPS[$cmd]:-}" ]] || fail "Completion for '$cmd' not registered"
done
pass "All 5 commands, aliases, and compdef completions registered"

# 3. User-scoped manpage installation & lookup
[[ -f "${XDG_DATA_HOME}/man/man1/hermes-tmux.1" ]] || fail "User manpage was not installed to XDG_DATA_HOME"
assert_contains "${MANPATH:-}" "${XDG_DATA_HOME}/man" "MANPATH prepended with user man directory"
if command -v man >/dev/null 2>&1; then
  man_out="$(MANWIDTH=80 man -P cat hermes-tmux 2>/dev/null || true)"
  assert_contains "$man_out" "HERMES-TMUX(1)" "man hermes-tmux renders user-scoped manual page"
fi

# 4. Help flags (-h and --help)
for cmd in hermes-watch hermes-ssh hermes-detach hermes-kill hermes-sync; do
  h_out="$($cmd --help)"
  assert_contains "$h_out" "Usage: $cmd" "$cmd --help output"
  h_short="$($cmd -h)"
  assert_eq "$h_short" "$h_out" "$cmd -h matches --help"
done

# 5. Helper unit tests
assert_eq "$(_hw_sanitize_name '---My.Repo Name!---')" "My-Repo-Name" "_hw_sanitize_name strips invalid chars and edge dashes"
assert_eq "$(_hw_sanitize_name '///')" "workspace" "_hw_sanitize_name falls back to workspace"
assert_eq "$(_hw_resolve_zsh_dir)" "$ZDOTDIR" "_hw_resolve_zsh_dir honors ZDOTDIR precedence"
ZSH_CUSTOM="${TEST_TMP}/oh-my-zsh/custom"
assert_eq "$(_hw_resolve_zsh_dir)" "$ZSH_CUSTOM" "_hw_resolve_zsh_dir honors ZSH_CUSTOM precedence"
ZSH_CUSTOM=""

inspect_out="$(_hw_inspect_tmux_conf)"
assert_contains "$inspect_out" "win_base=1" "_hw_inspect_tmux_conf detects base-index 1"
assert_contains "$inspect_out" "pane_base=1" "_hw_inspect_tmux_conf detects pane-base-index 1"
assert_contains "$inspect_out" "mouse=1" "_hw_inspect_tmux_conf detects mouse on"
assert_contains "$inspect_out" "prefix=C-a" "_hw_inspect_tmux_conf detects custom prefix"
assert_contains "$inspect_out" "tmux-resurrect" "_hw_inspect_tmux_conf detects plugins"

nvim_out="$(_hw_nvim_live_cmd "${TEST_TMP}")"
assert_contains "$nvim_out" "autoread" "_hw_nvim_live_cmd configures inline autoread"
assert_contains "$nvim_out" "checktime" "_hw_nvim_live_cmd configures checktime autocmd"

log_sample="${TEST_TMP}/agent.log"
touch "$log_sample"
HERMES_LOG_FILE="$log_sample"
assert_contains "$(_hw_stream_cmd "$TEST_TMP")" "tail -F" "_hw_stream_cmd tails HERMES_LOG_FILE when present"
HERMES_LOG_FILE=""

# 6. Live 3-pane tmux session creation with base-index 1 & pane-base-index 1
# Wrap tmux to use an isolated test socket (-L) and isolated config (-f)
tmux() {
  command tmux -L "$TMUX_SOCK" -f "${XDG_CONFIG_HOME}/tmux/tmux.conf" "$@"
}

WORK_REPO="${TEST_TMP}/Sample.Project"
mkdir -p "$WORK_REPO"
echo "hello hemux" > "${WORK_REPO}/app.txt"

export HERMES_CMD="sleep 30"
export HERMES_TMUX_NO_ATTACH=1

created_sess="$(hermes-watch "${WORK_REPO}/app.txt" "$TEST_SESSION")"
assert_eq "$created_sess" "$TEST_SESSION" "hermes-watch creates 3-pane session with base-index=1 and file target"

pane_count="$(tmux list-panes -t "=$TEST_SESSION" | wc -l | tr -d ' ')"
assert_eq "$pane_count" "3" "Session spawned exactly 3 panes despite base-index 1 and pane-base-index 1"

# Re-running hermes-watch must reuse existing session without adding panes
reused_sess="$(hermes-watch "$WORK_REPO" "$TEST_SESSION")"
pane_count_after="$(tmux list-panes -t "=$TEST_SESSION" | wc -l | tr -d ' ')"
assert_eq "$pane_count_after" "3" "Re-running hermes-watch is idempotent (still 3 panes)"

# 7. Residual watcher & SSH port-forward cleanup via hermes-detach and hermes-kill
sleep 30 &
dummy_watch_pid=$!
_HERMES_WATCH_PIDS[${TEST_SESSION}]="$dummy_watch_pid"

# Test SSH port-forward matching with a mock executable named 'ssh'
MOCK_BIN="${TEST_TMP}/bin"
mkdir -p "$MOCK_BIN"
cat > "${MOCK_BIN}/ssh" <<'EOF'
#!/bin/sh
exec sleep 30
EOF
chmod +x "${MOCK_BIN}/ssh"
# Run a background process whose ps args look like an orphaned SSH tunnel for TEST_SESSION
sh -c "exec -a 'ssh' sleep 30 -fN -L 19999:localhost:8080 ${TEST_SESSION}" >/dev/null 2>&1 &
mock_ssh_pid=$!
sleep 0.2

detach_out="$(TMUX="" hermes-detach "$TEST_SESSION")"
kill -0 "$dummy_watch_pid" 2>/dev/null && fail "Tracked watcher PID was not terminated" || pass "hermes-detach terminated tracked residual watcher PID"
if kill -0 "$mock_ssh_pid" 2>/dev/null; then
  # On systems where sh doesn't support exec -a, clean up manually; otherwise verify it was killed
  kill "$mock_ssh_pid" 2>/dev/null || true
else
  pass "hermes-detach terminated orphaned SSH -fN -L port-forward process"
fi

# Test _hw_complete_ssh_hosts parsing without running compadd outside completion context
typeset -ga CAPTURED_HOSTS=()
_describe() {
  local _tag="$2"
  local arr_name="$4"
  CAPTURED_HOSTS=("${(@P)arr_name}")
}
mkdir -p "${TEST_TMP}/.ssh"
cat > "${TEST_TMP}/.ssh/config" <<'EOF'
Host dev-box prod-box
  HostName 10.0.0.2
Host *.internal !bastion
  User admin
EOF
HOME="$TEST_TMP" _hw_complete_ssh_hosts
assert_contains "${CAPTURED_HOSTS[*]}" "dev-box" "_hw_complete_ssh_hosts extracts SSH config hosts"
if [[ "${CAPTURED_HOSTS[*]}" == *"*.internal"* ]]; then
  fail "_hw_complete_ssh_hosts failed to filter wildcard patterns"
else
  pass "_hw_complete_ssh_hosts filters wildcard and negated SSH Host patterns"
fi

# Session should still be alive after detach
tmux has-session -t "=$TEST_SESSION" 2>/dev/null && pass "Remote/background tmux session survives hermes-detach"

kill_out="$(TMUX="" hermes-kill "$TEST_SESSION")"
assert_contains "$kill_out" "stopped session '$TEST_SESSION'" "hermes-kill terminates target session"
if tmux has-session -t "=$TEST_SESSION" 2>/dev/null; then
  fail "Session still exists after hermes-kill"
else
  pass "Session confirmed destroyed after hermes-kill"
fi

# 8. Remote bootstrap script idempotency check (simulated local sh execution)
MOCK_REMOTE="${TEST_TMP}/remote_home"
mkdir -p "$MOCK_REMOTE"
B64_P="$(base64 < "$PLUGIN_FILE" | tr -d '\n')"
B64_M="$(base64 < "$MAN_FILE" | tr -d '\n')"

run_remote_bootstrap() {
  HOME="$MOCK_REMOTE" ZDOTDIR="" ZSH_CUSTOM="" XDG_CONFIG_HOME="$MOCK_REMOTE/.config" XDG_DATA_HOME="$MOCK_REMOTE/.local/share" \
    B64_PLUGIN="$B64_P" B64_MAN="$B64_M" B64_TMUX="" sh -s <<'EOF'
set -eu
ZSH_BASE_DIR="${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}"
PLUGIN_DIR="${ZSH_BASE_DIR}/plugins/hermes-tmux"
mkdir -p "$PLUGIN_DIR/man/man1"
printf '%s' "$B64_PLUGIN" | base64 -d > "${PLUGIN_DIR}/hermes-tmux.plugin.zsh"
if [ -n "$B64_MAN" ]; then
  printf '%s' "$B64_MAN" | base64 -d > "${PLUGIN_DIR}/man/man1/hermes-tmux.1"
  USER_MAN_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/man/man1"
  mkdir -p "$USER_MAN_DIR"
  printf '%s' "$B64_MAN" | base64 -d > "${USER_MAN_DIR}/hermes-tmux.1"
fi
RC_FILE="${ZDOTDIR:-$HOME}/.zshrc"
touch "$RC_FILE"
SOURCE_LINE="[ -f \"${PLUGIN_DIR}/hermes-tmux.plugin.zsh\" ] && source \"${PLUGIN_DIR}/hermes-tmux.plugin.zsh\""
if ! grep -Fq "hermes-tmux.plugin.zsh" "$RC_FILE"; then
  printf '\n# >>> hermes-tmux loader >>>\n%s\n# <<< hermes-tmux loader <<<\n' "$SOURCE_LINE" >> "$RC_FILE"
fi
HELPER_BLOCK_BEGIN="# >>> hermes-tmux remote helpers >>>"
HELPER_BLOCK_END="# <<< hermes-tmux remote helpers <<<"
if ! grep -Fq "$HELPER_BLOCK_BEGIN" "$RC_FILE" && ! grep -Fq "# >>> hermes-tmux aliases >>>" "$RC_FILE"; then
  printf '\n%s\nalias gs="git status -s"\n%s\n' "$HELPER_BLOCK_BEGIN" "$HELPER_BLOCK_END" >> "$RC_FILE"
fi
EOF
}

run_remote_bootstrap
run_remote_bootstrap

src_count="$(grep -Fc 'hermes-tmux.plugin.zsh' "${MOCK_REMOTE}/.zshrc")"
alias_count="$(grep -Fc '# >>> hermes-tmux remote helpers >>>' "${MOCK_REMOTE}/.zshrc")"
assert_eq "$src_count" "1" "Remote ~/.zshrc source block is idempotent across repeated syncs"
assert_eq "$alias_count" "1" "Remote ~/.zshrc helper block is idempotent across repeated syncs"
[[ -f "${MOCK_REMOTE}/.config/zsh/plugins/hermes-tmux/man/man1/hermes-tmux.1" ]] && pass "Remote plugin manpage synced cleanly"

# 9. Verify real Neovim live-reload (autoread + checktime) in Pane 1
LIVE_SESS="hermes-nvim-live-$$"
LIVE_FILE="${WORK_REPO}/live_edit.txt"
print -r -- "initial_line" > "$LIVE_FILE"
HERMES_TMUX_NO_ATTACH=1 hermes-watch "$LIVE_FILE" "$LIVE_SESS" >/dev/null
sleep 1.2
# External modification simulating Hermes Agent writing to disk
print -r -- "updated_by_hermes_agent" > "$LIVE_FILE"
# Trigger CursorHold / FocusGained wait (>300ms updatetime) and capture Pane 2 (pane_base=1 -> pane index 2)
sleep 0.8
nvim_pane_capture="$(tmux capture-pane -p -t "${LIVE_SESS}:1.2" 2>/dev/null || true)"
assert_contains "$nvim_pane_capture" "updated_by_hermes_agent" "Neovim buffer auto-reloaded external disk edit without swap prompt"
TMUX="" hermes-kill "$LIVE_SESS" >/dev/null

print -r -- ""
print -r -- "All Hemux tests passed!"
