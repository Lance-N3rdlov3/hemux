# hermes-tmux.plugin.zsh - Zsh plugin for watching Hermes Agent across 3 tmux panes

0="${${ZERO:-${0:#$ZSH_ARGZERO}}:-${(%):-%N}}"
0="${${(M)0:#/*}:-$PWD/$0}"
typeset -g HERMES_TMUX_PLUGIN_DIR="${0:A:h}"

typeset -g HERMES_TMUX_MAIN_WIDTH="${HERMES_TMUX_MAIN_WIDTH:-55%}"
typeset -g HERMES_CMD="${HERMES_CMD:-}"
typeset -g HERMES_LOG_FILE="${HERMES_LOG_FILE:-}"
typeset -gA _HERMES_SSH_PIDS=()
typeset -gA _HERMES_WATCH_PIDS=()

_hw_resolve_zsh_dir() {
  if [[ -n "${ZSH_CUSTOM:-}" ]]; then
    print -r -- "$ZSH_CUSTOM"
  elif [[ -n "${ZDOTDIR:-}" ]]; then
    print -r -- "$ZDOTDIR"
  else
    print -r -- "${XDG_CONFIG_HOME:-$HOME/.config}/zsh"
  fi
}

_hw_resolve_user_man_dir() {
  local data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
  print -r -- "${data_home}/man"
}

_hw_install_user_manpage() {
  local src_man="${HERMES_TMUX_PLUGIN_DIR}/man/man1/hermes-tmux.1"
  local user_man_root
  user_man_root="$(_hw_resolve_user_man_dir)"
  local dest_man="${user_man_root}/man1/hermes-tmux.1"

  if [[ -f "$src_man" ]]; then
    mkdir -p "${user_man_root}/man1" 2>/dev/null || true
    if [[ ! -f "$dest_man" || "$src_man" -nt "$dest_man" ]]; then
      cp -f "$src_man" "$dest_man" 2>/dev/null || true
    fi
  fi

  if [[ -d "$user_man_root" ]]; then
    if [[ -z "${MANPATH:-}" ]]; then
      local sys_manpath
      sys_manpath="$(manpath 2>/dev/null || print -r -- "/usr/local/share/man:/usr/share/man")"
      export MANPATH="${user_man_root}:${sys_manpath}"
    elif [[ ":${MANPATH}:" != *":${user_man_root}:"* ]]; then
      export MANPATH="${user_man_root}:${MANPATH}"
    fi
  fi
}

_hw_resolve_plugin_file() {
  local base_dir
  base_dir="$(_hw_resolve_zsh_dir)"
  if [[ -f "${base_dir}/plugins/hermes-tmux/hermes-tmux.plugin.zsh" ]]; then
    print -r -- "${base_dir}/plugins/hermes-tmux/hermes-tmux.plugin.zsh"
  elif [[ -f "${HERMES_TMUX_PLUGIN_DIR}/hermes-tmux.plugin.zsh" ]]; then
    print -r -- "${HERMES_TMUX_PLUGIN_DIR}/hermes-tmux.plugin.zsh"
  else
    print -r -- "${base_dir}/hermes-tmux.zsh"
  fi
}

_hw_find_tmux_conf() {
  local candidates=(
    "${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf"
    "$HOME/.config/tmux/tmux.conf"
    "$HOME/.tmux.conf"
  )
  local c
  for c in "${candidates[@]}"; do
    if [[ -f "$c" ]]; then
      print -r -- "$c"
      return 0
    fi
  done
  return 1
}

_hw_inspect_tmux_conf() {
  local conf
  conf="$(_hw_find_tmux_conf 2>/dev/null || true)"
  local pane_base=0
  local has_mouse=0
  local plugins=()

  if [[ -n "$conf" && -f "$conf" ]]; then
    grep -Eq 'set(-option)? -g pane-base-index 1' "$conf" && pane_base=1
    grep -Eq 'set(-option)? -g mouse on' "$conf" && has_mouse=1
    local p
    for p in tmux-resurrect tmux-continuum tmux-yank tmux-fzf extrakto; do
      if grep -q "$p" "$conf"; then
        plugins+=("$p")
      fi
    done
  fi

  print -r -- "conf=${conf:-none} pane_base=${pane_base} mouse=${has_mouse} plugins=${(j:,:)plugins:-none}"
}

_hw_sanitize_name() {
  local raw="$1"
  local clean="${raw//[^a-zA-Z0-9_-]/-}"
  clean="${clean##-}"
  clean="${clean%%-}"
  print -r -- "${clean:-workspace}"
}

_hw_hermes_cmd() {
  if [[ -n "${HERMES_CMD:-}" ]]; then
    print -r -- "$HERMES_CMD"
    return 0
  fi
  if command -v hermes >/dev/null 2>&1; then
    if hermes --help 2>&1 | grep -q -- '--tui'; then
      print -r -- "hermes --tui"
    else
      print -r -- "hermes chat"
    fi
    return 0
  fi
  return 1
}

_hw_nvim_live_cmd() {
  local target="${1:-.}"
  local q_target="${(q)target}"
  local lua_reload='lua vim.o.autoread=true; vim.o.updatetime=300; vim.api.nvim_create_autocmd({"FocusGained","BufEnter","CursorHold","CursorHoldI"},{callback=function() if vim.fn.mode()~="c" then vim.cmd("checktime") end end})'
  print -r -- "nvim --cmd 'set autoread updatetime=300' -c ${(q)lua_reload} ${q_target}"
}

_hw_stream_cmd() {
  local dir="$1"
  local q_dir="${(q)dir}"
  if [[ -n "${HERMES_LOG_FILE:-}" && -e "${HERMES_LOG_FILE}" ]]; then
    print -r -- "tail -F ${(q)HERMES_LOG_FILE}"
  elif command -v watchexec >/dev/null 2>&1; then
    print -r -- "cd ${q_dir} && watchexec -n -- git status -s && git diff --stat"
  elif command -v watch >/dev/null 2>&1; then
    print -r -- "cd ${q_dir} && watch -n 0.5 -c 'git status -s 2>/dev/null || ls -la; echo ---; git diff --stat 2>/dev/null || true'"
  else
    print -r -- "cd ${q_dir} && while true; do clear; git status -s 2>/dev/null || ls -la; echo '---'; git diff --stat 2>/dev/null || true; sleep 1; done"
  fi
}

_hw_help_watch() {
  cat <<'EOF'
Usage: hermes-watch [-h|--help] [target_dir] [session_name]  (alias: hw)

Creates or attaches/switches to a 3-pane tmux session for watching Hermes Agent:
  Pane 0 (left):         Hermes Agent TUI/CLI ($HERMES_CMD or hermes --tui)
  Pane 1 (top-right):    Neovim with live external-file reload (autoread + checktime)
  Pane 2 (bottom-right): Live log ($HERMES_LOG_FILE) or git status/diff stream

Arguments:
  target_dir    Project or working directory (default: current directory)
  session_name  tmux session name (default: hermes-<sanitized-dirname>)
EOF
}

_hw_help_ssh() {
  cat <<'EOF'
Usage: hermes-ssh [-h|--help] <host> [remote_dir] [session_name]  (alias: hssh)

Idempotently syncs hermes-tmux to <host> and launches hermes-watch over SSH.

Arguments:
  host          SSH host alias, hostname, or Tailscale target
  remote_dir    Starting directory on the remote host (default: ~)
  session_name  Optional tmux session name on the remote host
EOF
}

_hw_help_detach() {
  cat <<'EOF'
Usage: hermes-detach [-h|--help] [session_name]  (alias: hd)

Detaches from the active or named tmux session and cleans up orphaned local
SSH port-forwarding processes (-L, -R, -D, -fN) and tracked background watchers.

Arguments:
  session_name  Optional session/host filter for cleanup
EOF
}

_hw_help_kill() {
  cat <<'EOF'
Usage: hermes-kill [-h|--help] [session_name]  (alias: hk)

Terminates the target or current tmux session and cleans up local port forwards
or background watcher processes associated with the session.

Arguments:
  session_name  Optional tmux session name (default: current session if inside tmux)
EOF
}

_hw_help_sync() {
  cat <<'EOF'
Usage: hermes-sync [-h|--help] <host>  (alias: hsync)

Idempotently installs the hermes-tmux Zsh plugin, aliases, tmux.conf, and
user-scoped manpage on <host> without requiring root privilege escalation.

Arguments:
  host          SSH host alias, hostname, or Tailscale target
EOF
}

hermes-watch() {
  emulate -L zsh
  setopt pipe_fail no_unset

  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    _hw_help_watch
    return 0
  fi

  if ! command -v tmux >/dev/null 2>&1; then
    print -u 2 -- "hermes-watch: 'tmux' is required but not installed."
    return 1
  fi
  if ! command -v nvim >/dev/null 2>&1; then
    print -u 2 -- "hermes-watch: 'nvim' is required but not installed."
    return 1
  fi

  local hermes_bin_cmd
  if ! hermes_bin_cmd="$(_hw_hermes_cmd)"; then
    print -u 2 -- "hermes-watch: 'hermes' CLI not found in PATH and \$HERMES_CMD is unset."
    return 1
  fi

  local raw_dir="${1:-$PWD}"
  local target_dir="${raw_dir:A}"
  if [[ ! -d "$target_dir" ]]; then
    print -u 2 -- "hermes-watch: directory does not exist: $target_dir"
    return 1
  fi

  local base_name="$(_hw_sanitize_name "${target_dir:t}")"
  local session="${2:-hermes-${base_name}}"

  local info_line
  info_line="$(_hw_inspect_tmux_conf)"
  local pane_base=0
  [[ "$info_line" == *"pane_base=1"* ]] && pane_base=1

  if ! tmux has-session -t "$session" 2>/dev/null; then
    local q_dir="${(q)target_dir}"
    local launch_hermes="cd ${q_dir} && ${hermes_bin_cmd}"
    local nvim_cmd="$(_hw_nvim_live_cmd "$target_dir")"
    local stream_cmd="$(_hw_stream_cmd "$target_dir")"

    tmux new-session -d -s "$session" -c "$target_dir" "$launch_hermes"
    tmux set-option -t "$session" mouse on >/dev/null 2>&1 || true

    local p0=$pane_base
    local p1=$((pane_base + 1))
    local p2=$((pane_base + 2))

    tmux split-window -h -t "${session}:0.${p0}" -c "$target_dir" "$nvim_cmd"
    tmux split-window -v -t "${session}:0.${p1}" -c "$target_dir" "$stream_cmd"
    tmux select-layout -t "${session}:0" main-vertical >/dev/null 2>&1 || true
    tmux set-window-option -t "${session}:0" main-pane-width "$HERMES_TMUX_MAIN_WIDTH" >/dev/null 2>&1 || true
    tmux select-pane -t "${session}:0.${p0}" >/dev/null 2>&1 || true
  fi

  if [[ -n "${TMUX:-}" ]]; then
    tmux switch-client -t "$session"
  else
    tmux attach-session -t "$session"
  fi
}

hermes-sync() {
  emulate -L zsh
  setopt pipe_fail no_unset

  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    _hw_help_sync
    return 0
  fi

  local host="${1:-}"
  if [[ -z "$host" ]]; then
    print -u 2 -- "Usage: hermes-sync [-h|--help] <ssh_host>"
    return 1
  fi

  local local_plugin="$(_hw_resolve_plugin_file)"
  if [[ ! -f "$local_plugin" ]]; then
    print -u 2 -- "hermes-sync: local plugin not found at $local_plugin"
    return 1
  fi

  local src_man="${HERMES_TMUX_PLUGIN_DIR}/man/man1/hermes-tmux.1"
  local local_tmux_conf
  local_tmux_conf="$(_hw_find_tmux_conf 2>/dev/null || true)"

  local b64_plugin b64_tmux b64_man
  b64_plugin="$(base64 < "$local_plugin" | tr -d '\n')"
  if [[ -n "$local_tmux_conf" && -f "$local_tmux_conf" ]]; then
    b64_tmux="$(base64 < "$local_tmux_conf" | tr -d '\n')"
  else
    b64_tmux=""
  fi
  if [[ -f "$src_man" ]]; then
    b64_man="$(base64 < "$src_man" | tr -d '\n')"
  else
    b64_man=""
  fi

  ssh "$host" "B64_PLUGIN='${b64_plugin}' B64_TMUX='${b64_tmux}' B64_MAN='${b64_man}' sh -s" <<'EOF'
set -eu

ZSH_BASE_DIR="${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}"
PLUGIN_DIR="${ZSH_BASE_DIR}/plugins/hermes-tmux"
mkdir -p "$PLUGIN_DIR"
printf '%s' "$B64_PLUGIN" | base64 -d > "${PLUGIN_DIR}/hermes-tmux.plugin.zsh"

if [ -n "$B64_MAN" ]; then
  USER_MAN_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/man/man1"
  mkdir -p "$USER_MAN_DIR"
  printf '%s' "$B64_MAN" | base64 -d > "${USER_MAN_DIR}/hermes-tmux.1"
fi

RC_FILE="${ZDOTDIR:-$HOME}/.zshrc"
touch "$RC_FILE"
SOURCE_LINE="[ -f \"${PLUGIN_DIR}/hermes-tmux.plugin.zsh\" ] && source \"${PLUGIN_DIR}/hermes-tmux.plugin.zsh\""
if ! grep -Fq "hermes-tmux.plugin.zsh" "$RC_FILE"; then
  printf '\n# Hermes tmux Zsh plugin\n%s\n' "$SOURCE_LINE" >> "$RC_FILE"
fi

ALIAS_BLOCK_BEGIN="# >>> hermes-tmux aliases >>>"
ALIAS_BLOCK_END="# <<< hermes-tmux aliases <<<"
ALIAS_SNIPPET="${ALIAS_BLOCK_BEGIN}
alias hw='hermes-watch'
alias hssh='hermes-ssh'
alias hd='hermes-detach'
alias hk='hermes-kill'
alias hsync='hermes-sync'
alias gs='git status -s'
alias gd='git diff'
alias tl='tmux ls'
${ALIAS_BLOCK_END}"

if ! grep -Fq "$ALIAS_BLOCK_BEGIN" "$RC_FILE"; then
  printf '\n%s\n' "$ALIAS_SNIPPET" >> "$RC_FILE"
fi

if [ -n "$B64_TMUX" ]; then
  TMUX_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/tmux"
  mkdir -p "$TMUX_DIR"
  printf '%s' "$B64_TMUX" | base64 -d > "${TMUX_DIR}/tmux.conf"
fi

if command -v brew >/dev/null 2>&1; then
  for pkg in tmux neovim git; do
    command -v "$pkg" >/dev/null 2>&1 || brew install "$pkg" 2>/dev/null || true
  done
fi
EOF

  print -r -- "hermes-sync: synced plugin, user manpage, aliases, and tmux config to $host."
}

hermes-ssh() {
  emulate -L zsh
  setopt pipe_fail no_unset

  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    _hw_help_ssh
    return 0
  fi

  local host="${1:-}"
  if [[ -z "$host" ]]; then
    print -u 2 -- "Usage: hermes-ssh [-h|--help] <ssh_host> [remote_dir] [session_name]"
    return 1
  fi

  local remote_dir="${2:-~}"
  local session="${3:-}"

  hermes-sync "$host" || return 1

  local q_dir="${(q)remote_dir}"
  local q_sess="${(q)session}"
  local remote_cmd
  if [[ -n "$session" ]]; then
    remote_cmd="zsh -ic 'cd ${q_dir} && hermes-watch \"\$PWD\" ${q_sess}'"
  else
    remote_cmd="zsh -ic 'cd ${q_dir} && hermes-watch'"
  fi

  ssh -t "$host" "$remote_cmd"
}

_hw_cleanup_local_residuals() {
  local target_pattern="${1:-}"
  local cleaned=0

  local line pid cmd
  while IFS= read -r line; do
    pid="${line%% *}"
    cmd="${line#* }"
    [[ -z "$pid" || "$pid" == "$$" ]] && continue
    if [[ "$cmd" == *"ssh "* && ( "$cmd" == *" -L "* || "$cmd" == *" -R "* || "$cmd" == *" -D "* || "$cmd" == *" -fN"* ) ]]; then
      if [[ -z "$target_pattern" || "$cmd" == *"$target_pattern"* ]]; then
        kill -TERM "$pid" 2>/dev/null && ((cleaned++)) || true
      fi
    fi
  done < <(ps -eo pid=,args= 2>/dev/null || true)

  local k v
  for k v in "${(@kv)_HERMES_SSH_PIDS}"; do
    if [[ -z "$target_pattern" || "$k" == *"$target_pattern"* ]]; then
      kill -TERM "$v" 2>/dev/null && ((cleaned++)) || true
      unset "_HERMES_SSH_PIDS[$k]"
    fi
  done
  for k v in "${(@kv)_HERMES_WATCH_PIDS}"; do
    if [[ -z "$target_pattern" || "$k" == *"$target_pattern"* ]]; then
      kill -TERM "$v" 2>/dev/null && ((cleaned++)) || true
      unset "_HERMES_WATCH_PIDS[$k]"
    fi
  done

  print -r -- "$cleaned"
}

hermes-detach() {
  emulate -L zsh
  setopt pipe_fail no_unset

  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    _hw_help_detach
    return 0
  fi

  local session="${1:-}"

  if [[ -n "${TMUX:-}" ]]; then
    if [[ -n "$session" ]]; then
      tmux detach-client -s "$session" 2>/dev/null || tmux detach-client 2>/dev/null || true
    else
      tmux detach-client 2>/dev/null || true
    fi
  elif [[ -n "$session" ]]; then
    tmux detach-client -s "$session" 2>/dev/null || true
  fi

  local removed
  removed="$(_hw_cleanup_local_residuals "$session")"
  print -r -- "hermes-detach: detached cleanly and cleaned ${removed} local forward/watcher process(es)."
}

hermes-kill() {
  emulate -L zsh
  setopt pipe_fail no_unset

  if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    _hw_help_kill
    return 0
  fi

  local session="${1:-}"
  if [[ -z "$session" && -n "${TMUX:-}" ]]; then
    session="$(tmux display-message -p '#S' 2>/dev/null || true)"
  fi

  if [[ -n "$session" ]]; then
    tmux kill-session -t "$session" 2>/dev/null || true
  fi

  local removed
  removed="$(_hw_cleanup_local_residuals "$session")"
  print -r -- "hermes-kill: stopped session '${session:-current}' and cleaned${removed} local process(es)."
}

_hw_complete_sessions() {
  local -a sessions
  if command -v tmux >/dev/null 2>&1; then
    sessions=(${(f)"$(tmux list-sessions -F '#S' 2>/dev/null || true)"})
    _describe -t tmux-sessions 'tmux session' sessions
  fi
}

_hw_complete_ssh_hosts() {
  local -a hosts
  if [[ -r "$HOME/.ssh/config" ]]; then
    hosts+=(${=${(M)${(f)"$(<"$HOME/.ssh/config")"}:#[Hh][Oo][Ss][Tt] ##*}#*[Hh][Oo][Ss][Tt] })
  fi
  if command -v tailscale >/dev/null 2>&1; then
    hosts+=(${=${(f)"$(tailscale status --peers=false --self=true 2>/dev/null | awk '{print $2}' || true)"}})
  fi
  _describe -t ssh-hosts 'ssh host' hosts
}

_hermes_watch_comp() {
  _arguments -s \
    '(-h --help)'{-h,--help}'[Show help]' \
    '1:target directory:_directories' \
    '2:session name:_hw_complete_sessions'
}

_hermes_ssh_comp() {
  _arguments -s \
    '(-h --help)'{-h,--help}'[Show help]' \
    '1:ssh host:_hw_complete_ssh_hosts' \
    '2:remote directory:_directories' \
    '3:session name:_hw_complete_sessions'
}

_hermes_detach_comp() {
  _arguments -s \
    '(-h --help)'{-h,--help}'[Show help]' \
    '1:session name:_hw_complete_sessions'
}

_hermes_kill_comp() {
  _arguments -s \
    '(-h --help)'{-h,--help}'[Show help]' \
    '1:session name:_hw_complete_sessions'
}

_hermes_sync_comp() {
  _arguments -s \
    '(-h --help)'{-h,--help}'[Show help]' \
    '1:ssh host:_hw_complete_ssh_hosts'
}

if command -v compdef >/dev/null 2>&1; then
  compdef _hermes_watch_comp hermes-watch hw
  compdef _hermes_ssh_comp hermes-ssh hssh
  compdef _hermes_detach_comp hermes-detach hd
  compdef _hermes_kill_comp hermes-kill hk
  compdef _hermes_sync_comp hermes-sync hsync
fi

_hw_install_user_manpage

alias hw='hermes-watch'
alias hssh='hermes-ssh'
alias hd='hermes-detach'
alias hk='hermes-kill'
alias hsync='hermes-sync'
