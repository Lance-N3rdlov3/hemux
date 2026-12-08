# Hemux

**Hemux** is a Zsh plugin and command suite for watching **Hermes Agent** run terminal commands and edit files in real time across a three-pane `tmux` workspace—locally or over SSH and Tailscale.

## Architecture & Three-Pane Layout

When you run `hermes-watch` (`hw`), Hemux creates (or attaches/switches to) a `tmux` session using `main-vertical` (default width `55%`, configurable via `$HERMES_TMUX_MAIN_WIDTH`):

- **Pane 0 (Left):** Runs Hermes Agent (`$HERMES_CMD`, or `hermes --tui` / `hermes chat`).
- **Pane 1 (Top-Right):** Opens `nvim` with inline `--cmd` / `-c` flags (`autoread`, `updatetime=300`, and `checktime` autocmds on `FocusGained`, `BufEnter`, `CursorHold`, and `CursorHoldI`) so file changes made by Hermes reload automatically without modifying your existing Neovim config.
- **Pane 2 (Bottom-Right):** Streams live logs (`tail -F "$HERMES_LOG_FILE"` when set and present) or watches live workspace changes (`watchexec`, `watch`, or a shell `git status` / `git diff` loop).

## Commands & Aliases

| Command | Alias | Purpose |
| :--- | :--- | :--- |
| `hermes-watch [target_dir] [session_name]` | `hw` | Create or attach/switch to a three-pane tmux session |
| `hermes-ssh <host> [remote_dir] [session_name]` | `hssh` | Sync Hemux to a host, then run `hermes-watch` remotely |
| `hermes-detach [session_name]` | `hd` | Detach and clean orphaned local SSH forwards/watchers |
| `hermes-kill [session_name]` | `hk` | Kill a session and clean associated local processes |
| `hermes-sync <host>` | `hsync` | Sync plugin, aliases, `tmux.conf`, and manpage to a host |

Every command supports `-h` / `--help`. Tab completion is registered via `compdef` for directories, tmux sessions, and SSH/Tailscale hosts.

## Directory Structure

```text
hermes-tmux/
├── hermes-tmux.plugin.zsh
└── man/
    └── man1/
        └── hermes-tmux.1
```

## Installation (User-Scoped, No sudo Required)

Place `hermes-tmux` under your Zsh custom/config path:

```sh
PLUGIN_ROOT="${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins/hermes-tmux"
mkdir -p "$PLUGIN_ROOT/man/man1"
```

Source the plugin in `~/.zshrc` (or add `hermes-tmux` to your plugin manager's plugin list):

```sh
# >>> hermes-tmux loader >>>
_hermes_plugin="${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins/hermes-tmux/hermes-tmux.plugin.zsh"
[[ -f "$_hermes_plugin" ]] && source "$_hermes_plugin"
unset _hermes_plugin
# <<< hermes-tmux loader <<<
```

On load, Hemux inspects `$XDG_CONFIG_HOME/tmux/tmux.conf`, `~/.config/tmux/tmux.conf`, or `~/.tmux.conf` (detecting `pane-base-index 1`, `mouse on`, and plugins like `tmux-resurrect`, `tmux-continuum`, `tmux-yank`, `tmux-fzf`, and `extrakto`), and installs `hermes-tmux.1` into `${XDG_DATA_HOME:-$HOME/.local/share}/man/man1/hermes-tmux.1` with `MANPATH` updated in user space.

## Usage & Verification

```sh
hw --help
man hermes-tmux
hw /path/to/repo
hsync my-remote-host
hssh my-remote-host /path/to/repo
hd
```

## Optional `~/.ssh/config` Hook

```sshconfig
Host hermes-remote
  HostName your-remote-host-or-tailscale-ip
  User your-user
  RemoteCommand zsh -lc 'if [ ! -f "${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins/hermes-tmux/hermes-tmux.plugin.zsh" ]; then echo "Run hermes-sync from local client to install hermes-tmux"; fi; exec "${SHELL:-zsh}" -l'
  RequestTTY yes
```
