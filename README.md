<div align="center">

# 🏛️ H E M U X &nbsp;`v0.1.0`

**The Live Three-Pane `tmux` Flight Deck for [Hermes Agent](https://github.com/NousResearch/hermes-agent)**  
*Steer the agent on the left. Watch Neovim rewrite itself top-right. Stream live diffs and tool logs bottom-right.*  
*Locally, over SSH, or across your Tailscale tailnet—with zero `sudo` and zero config clobbering.*

<p>
  <a href="#%EF%B8%8F-evolution--roadmap"><img src="https://img.shields.io/badge/Release-v0.1.0_(Initial_Launch)-cba6f7?style=for-the-badge" alt="Version v0.1.0" /></a>
  <a href="#-installation"><img src="https://img.shields.io/badge/Zsh-Plugin-89e051?style=for-the-badge&logo=zsh&logoColor=black" alt="Zsh Plugin" /></a>
  <a href="#-the-flight-deck-layout"><img src="https://img.shields.io/badge/tmux-3--Pane_Cockpit-1bb91f?style=for-the-badge&logo=tmux&logoColor=white" alt="tmux 3-Pane Cockpit" /></a>
  <a href="#-under-the-hood"><img src="https://img.shields.io/badge/Neovim-Live_Autoread-57a143?style=for-the-badge&logo=neovim&logoColor=white" alt="Neovim Live Autoread" /></a>
  <a href="#-zero-config-ssh--tailscale-teleport"><img src="https://img.shields.io/badge/SSH_%26_Tailscale-Zero--Config_Sync-4A90E2?style=for-the-badge&logo=tailscale&logoColor=white" alt="SSH & Tailscale Ready" /></a>
  <a href="#-installation"><img src="https://img.shields.io/badge/Rootless-No_Sudo_Required-f5a97f?style=for-the-badge" alt="No Sudo Required" /></a>
</p>

<p>
  <kbd><a href="#-the-flight-deck-layout">Flight Deck</a></kbd> ·
  <kbd><a href="#-installation">Installation</a></kbd> ·
  <kbd><a href="#-command-arsenal">Commands</a></kbd> ·
  <kbd><a href="#-zero-config-ssh--tailscale-teleport">Remote Teleport</a></kbd> ·
  <kbd><a href="#%EF%B8%8F-configuration--environment">Configuration</a></kbd> ·
  <kbd><a href="#%EF%B8%8F-evolution--roadmap">Roadmap</a></kbd> ·
  <kbd><a href="#-practical-field-notes">Field Notes</a></kbd>
</p>

</div>

---

> [!TIP]
> **TL;DR:** Type `hw` inside any repo to launch a persistent 3-pane workspace around Hermes Agent. Type `hssh devbox ~/repo` to beam your plugin, `tmux.conf`, aliases, and `man` page onto a fresh remote box and attach in one keystroke.

## 🤔 Why Hemux?

Watching an autonomous coding agent in a single terminal forces an awkward choice: either scroll back endlessly through chat output to guess what changed on disk, or juggle half a dozen manual tabs that break the moment your laptop lid closes.

**Hemux** (`hermes-tmux`) turns `tmux` + `nvim` into a purpose-built **glass-box observatory** for Hermes Agent:

- **Live Unfocused Buffer Reloads:** Plain Neovim `autoread` waits until you focus the editor pane. Hemux injects an ephemeral `vim.uv` timer + `checktime` hook inline via `--cmd` / `-c` so buffers update on screen **the instant Hermes writes to disk**—while your cursor never leaves the prompt—and **never touches your `init.lua`**.
- **`tmux.conf`-Aware by Design:** Uses `base-index 1`, `pane-base-index 1`, custom prefixes (`Ctrl-a`), or TPM plugins like `tmux-resurrect` and `vim-tmux-navigator`? Hemux inspects your config before splitting so pane targeting never misfires.
- **One-Command Remote Teleport (`hssh`):** Beam the plugin, aliases, `tmux.conf`, and user-scoped manpage over SSH/Tailscale via stdin—no `sudo`, no pre-baked remote dotfiles, and completely idempotent across repeated runs.
- **Clean Detach & Tunnel Sweep (`hd`):** Drop off a remote or local session while leaving Hermes working in the background, and automatically reap orphaned local SSH `-L`/`-R`/`-D`/`-fN` port forwards and background watchers.

---

## 🖥️ The Flight Deck Layout

Running `hw` (`hermes-watch`) inside a project spins up (or re-attaches/switches to) a deterministic `main-vertical` session (`hermes-<repo>`):

```text
╭──────────────────────────────────────────┬───────────────────────────────────╮
│   hermes-my-repo  │  hermes            │             󰖩 on │ 󰅐 14:32        │
├──────────────────────────────────────────┼───────────────────────────────────┤
│                                          │  Pane 1 · Live Neovim Buffer      │
│  Pane 0 · Hermes Agent Control (55%)     │  ───────────────────────────────  │
│  ──────────────────────────────────────  │   14 │ export async function run  │
│  > Refactor auth middleware and run      │   15 │   const token = verify(req │
│    the integration tests.                │ + 16 │   if (!token.valid) throw  │
│                                          │ + 17 │   return next(token.claims │
│  ⚡ tool: edit src/auth/middleware.ts     │                                   │
│  ⚡ tool: shell pytest -q                 │  [autoread · 350ms live poll]     │
│                                          ├───────────────────────────────────┤
│  ✔ 18 passed in 0.41s                    │  Pane 2 · Live Diff & Log Stream  │
│                                          │  ───────────────────────────────  │
│  █                                       │   M src/auth/middleware.ts        │
│                                          │   A tests/auth.spec.ts            │
│                                          │  ---                              │
│                                          │   2 files changed, 38(+), 6(-)    │
╰──────────────────────────────────────────┴───────────────────────────────────╯
  ▲ Steer, interrupt & approve turns         ▲ Watch edits & diffs happen live
```

| Pane | Position | What Runs Inside | Fallback / Customization |
| :--- | :--- | :--- | :--- |
| **Pane 0** | Left (`55%`) | `hermes --tui` | `$HERMES_CMD`, or `hermes chat` if `--tui` is absent |
| **Pane 1** | Top-Right | `nvim` with inline `autoread` + `checktime` + `350ms` `vim.uv` poll | Opens target directory or a specific passed file; never alters `init.lua` |
| **Pane 2** | Bottom-Right | `tail -F "$HERMES_LOG_FILE"` (when set & present) | Falls back in order: `watchexec`, then `watch -n 0.5 -c`, then a pure POSIX shell `git status` / `git diff` loop |

---

## 📦 Installation

Hemux is **100% user-scoped**—it never asks for `sudo`, never modifies `/usr/share/man`, and never touches your Neovim `init.lua`.  
On load, it automatically installs `hermes-tmux(1)` into `${XDG_DATA_HOME:-~/.local/share}/man/man1` and prepends your user `MANPATH`.

### 1. Prerequisites

| Dependency | Role | Install Check |
| :--- | :--- | :--- |
| **`zsh`** (5.1+) | Interactive shell & `compdef` completions | `zsh --version` |
| **`tmux`** (2.6+) | Multi-pane session multiplexer | `tmux -V` |
| **`nvim`** (0.8+) | Live buffer viewer (`vim.uv` / `vim.loop` + `autoread`) | `nvim --version` |
| **`hermes`** | [Hermes Agent](https://github.com/NousResearch/hermes-agent) CLI/TUI (or custom `$HERMES_CMD`) | `hermes --version` |
| *Optional* | `git`, `watchexec` or `watch`, `ssh`, `tailscale`, `man` | Enhances diff streaming & remote sync |

<details>
<summary><b>Need to install missing base tools (`tmux`, `neovim`, `git`, `watchexec`)?</b></summary>

- **Arch / Omarchy:** `sudo pacman -S --needed tmux neovim git watchexec`
- **macOS (Homebrew):** `brew install tmux neovim git watchexec`
- **Ubuntu / Debian:** `sudo apt update && sudo apt install -y tmux neovim git`
- **Fedora:** `sudo dnf install -y tmux neovim git`

</details>

### 2. Install the Zsh Plugin

Hemux resolves your Zsh config directory in standard precedence order:  
`$ZSH_CUSTOM` &rsaquo; `$ZDOTDIR` &rsaquo; `${XDG_CONFIG_HOME:-~/.config}/zsh`.

<details open>
<summary><b>Method 1 — Standalone / Native Zsh (Recommended, Zero Plugin Manager Required)</b></summary>

Copy-paste this block into your Zsh terminal—it clones the plugin into your resolved Zsh directory and idempotently wires `~/.zshrc`:

```zsh
# 1. Clone Hemux and place hermes-tmux into your Zsh plugins directory
PLUGIN_ROOT="${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins/hermes-tmux"
rm -rf /tmp/hemux-install "$PLUGIN_ROOT"
git clone --depth=1 https://github.com/Lance-N3rdlov3/hemux.git /tmp/hemux-install
mkdir -p "$(dirname "$PLUGIN_ROOT")"
cp -R /tmp/hemux-install/hermes-tmux "$PLUGIN_ROOT"
rm -rf /tmp/hemux-install
```

```zsh
# 2. Idempotently add the loader block to ~/.zshrc
RC_FILE="${ZDOTDIR:-$HOME}/.zshrc"
if ! grep -Fq "hermes-tmux.plugin.zsh" "$RC_FILE" 2>/dev/null; then
  cat << 'EOF' >> "$RC_FILE"
```

```zsh
# >>> hermes-tmux loader >>>
_hermes_plugin="${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins/hermes-tmux/hermes-tmux.plugin.zsh"
[[ -f "$_hermes_plugin" ]] && source "$_hermes_plugin"
unset _hermes_plugin
# <<< hermes-tmux loader <<<
EOF
fi
```

```zsh
# 3. Reload Zsh
exec zsh
```

</details>

<details>
<summary><b>Method 2 — Oh My Zsh</b></summary>

```zsh
OMZ_PLUGIN="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/hermes-tmux"
git clone --depth=1 https://github.com/Lance-N3rdlov3/hemux.git /tmp/hemux-install
rm -rf "$OMZ_PLUGIN" && mkdir -p "$(dirname "$OMZ_PLUGIN")"
cp -R /tmp/hemux-install/hermes-tmux "$OMZ_PLUGIN"
rm -rf /tmp/hemux-install
```

Add `hermes-tmux` to your `plugins=(...)` list in `~/.zshrc`:

```zsh
plugins=(git hermes-tmux)
```

Then reload with `exec zsh`.

</details>

<details>
<summary><b>Method 3 — Zinit / Antidote / Zplug / Sheldon</b></summary>

Because the plugin lives in the `hermes-tmux/` subdirectory of this repository, point your plugin manager at the `hermes-tmux` subpath:

- **Zinit:**
  ```zsh
  zinit ice pick"hermes-tmux/hermes-tmux.plugin.zsh"
  zinit light Lance-N3rdlov3/hemux
  ```
- **Antidote (`~/.zsh_plugins.txt`):**
  ```text
  Lance-N3rdlov3/hemux path:hermes-tmux
  ```
- **Zplug:**
  ```zsh
  zplug "Lance-N3rdlov3/hemux", use:"hermes-tmux/hermes-tmux.plugin.zsh"
  ```
- **Sheldon (`~/.config/sheldon/plugins.toml`):**
  ```toml
  [plugins.hemux]
  github = "Lance-N3rdlov3/hemux"
  dir = "hermes-tmux"
  ```

</details>

<details>
<summary><b>Method 4 — Symlink Directly from a Local Repo Checkout (Live Dev Mode)</b></summary>

Ideal if you already have `hemux` cloned locally (or want `git pull` inside `~/Projects/hemux` to update your live shell immediately):

```zsh
# 1. Symlink the repo's hermes-tmux directory into your resolved Zsh plugins path
PLUGIN_ROOT="${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins"
mkdir -p "$PLUGIN_ROOT"
rm -rf "$PLUGIN_ROOT/hermes-tmux"
ln -sfn "$HOME/Projects/hemux/hermes-tmux" "$PLUGIN_ROOT/hermes-tmux"

# 2. Idempotently add the loader block to ~/.zshrc (if not already present)
RC_FILE="${ZDOTDIR:-$HOME}/.zshrc"
if ! grep -Fq "hermes-tmux.plugin.zsh" "$RC_FILE" 2>/dev/null; then
  cat << 'EOF' >> "$RC_FILE"

# >>> hermes-tmux loader >>>
_hermes_plugin="${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins/hermes-tmux/hermes-tmux.plugin.zsh"
[[ -f "$_hermes_plugin" ]] && source "$_hermes_plugin"
unset _hermes_plugin
# <<< hermes-tmux loader <<<
EOF
fi

# 3. Reload Zsh
exec zsh
```

</details>

<details>
<summary><b>Remote Hosts — Zero Manual Install Needed (`hsync` / `hssh`)</b></summary>

You **do not** need to repeat installation on your remote workstations, VPS boxes, or Tailscale nodes. Once Hemux is installed on your local machine, bootstrap any remote host in a single command:

```zsh
hsync my-remote-host                 # Sync plugin, aliases, tmux.conf & manpage
# — or jump straight into a remote 3-pane session —
hssh my-remote-host ~/Projects/app
```

</details>

### 3. Verify, Update & Uninstall

```zsh
hw --help          # Confirm CLI & aliases are active
man hermes-tmux    # Open the user-scoped manpage (~/.local/share/man/man1/hermes-tmux.1)
hw                 # Launch the 3-pane flight deck in your current directory
```

<details>
<summary><b>Updating or Uninstalling Hemux</b></summary>

- **Update:** Re-run the Method 1/2 `git clone` copy snippet (or `git pull` if symlinked via Method 4), then `exec zsh`. Re-run `hsync <host>` to push updates to remote machines.
- **Uninstall:**
  ```zsh
  rm -rf "${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins/hermes-tmux"
  rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/man/man1/hermes-tmux.1"
  ```
  Then remove the `# >>> hermes-tmux loader >>>` (and any `# >>> hermes-tmux remote helpers >>>` / `# >>> hermes-tmux aliases >>>`) block from `~/.zshrc`.

</details>

---

## 🧰 Command Arsenal

Every command ships with a short alias, `-h` / `--help` documentation, and native `compdef` **Tab completion** for files, `tmux` sessions, `~/.ssh/config` hosts, and live **Tailscale** peers.

| Command | Alias | Arguments | What It Does |
| :--- | :---: | :--- | :--- |
| **`hermes-watch`** | `hw` | `[dir\|file] [session]` | Creates a 3-pane session—or **attaches** (outside `tmux`) / **switches client** (inside `tmux`) if it already exists. Passing a file opens it straight in Pane 1 and roots the session in its parent folder. |
| **`hermes-ssh`** | `hssh` | `<host> [remote_dir] [session]` | Runs `hermes-sync <host>` automatically, then opens an interactive `ssh -t` connection directly into `hermes-watch` on the remote machine. |
| **`hermes-detach`** | `hd` | `[session_or_host]` | Detaches cleanly without stopping Hermes, and sweeps orphaned local SSH tunnels (`-L`, `-R`, `-D`, `-fN`, `-N`) and tracked watcher PIDs matching the target. |
| **`hermes-kill`** | `hk` | `[session]` | Terminates the named (or currently active) `tmux` session and cleans up any associated local forwards/watchers. |
| **`hermes-sync`** | `hsync` | `<host>` | Idempotently pushes `hermes-tmux.plugin.zsh`, shell aliases, your local `tmux.conf`, and `hermes-tmux(1)` to `<host>` in user space. |

### Everyday Workflows

```zsh
# Watch the current repository (session named 'hermes-<folder>')
hw

# Open a specific hot file in Pane 1 while rooting Hermes in the repo
hw ./src/engine/router.rs router-refactor

# Spin up a wider 65% prompt pane and tail a dedicated tool log in Pane 2
HERMES_TMUX_MAIN_WIDTH=65% HERMES_LOG_FILE=~/.hermes/logs/tools.log hw

# Detach cleanly + reap stale local SSH port forwards
hd

# Tear down a finished workspace from anywhere
hk router-refactor
```

---

## 🌐 Zero-Config SSH & Tailscale Teleport

Keep heavy agent runs on a beefy workstation, homelab node, or cloud VPS while steering from a lightweight laptop over SSH or Tailscale.

```mermaid
sequenceDiagram
    autonumber
    participant Local as 💻 Local Zsh (hssh)
    participant SSH as 🔐 SSH / Tailscale Tunnel
    participant Remote as 🖥️ Remote Host (User Space)

    Local->>SSH: hssh bromarchy ~/Projects/api
    SSH->>Remote: Stream base64 plugin + tmux.conf + manpage via stdin
    Remote->>Remote: Idempotently wire ~/.zshrc + ~/.local/share/man (zero sudo)
    SSH->>Remote: ssh -t zsh -ic "cd ~/Projects/api && hermes-watch"
    Remote-->>Local: Attach live 3-pane tmux cockpit (persists across disconnects!)
```

### Automatic Notice on Plain `ssh <host>`

Want plain `ssh devbox` to remind you if a host hasn't been synced yet? Drop an optional block into `~/.ssh/config`:

```sshconfig
Host devbox
  HostName 100.117.51.56
  User nrd
  RequestTTY yes
  RemoteCommand zsh -lc 'if [ ! -f "${ZSH_CUSTOM:-${ZDOTDIR:-${XDG_CONFIG_HOME:-$HOME/.config}/zsh}}/plugins/hermes-tmux/hermes-tmux.plugin.zsh" ]; then echo "[hemux] Tip: run hsync devbox locally to bootstrap hermes-tmux"; fi; exec "${SHELL:-zsh}" -l'
```

> [!NOTE]
> Once synced via `hsync <host>` or `hssh <host>`, the sourced plugin exposes `hw`, `hssh`, `hd`, `hk`, and `hsync` automatically, and remote shells also get convenience git/tmux shortcuts (`gs`, `gd`, `tl`) inside an idempotent `# >>> hermes-tmux remote helpers >>>` block. Running `hsync` 100 times will never duplicate a single line in `~/.zshrc`.

---

## ⚙️ Configuration & Environment

Customize Hemux in `~/.zshrc` or per-invocation without editing plugin source:

| Variable | Default | Description |
| :--- | :--- | :--- |
| `HERMES_TMUX_MAIN_WIDTH` | `55%` | Width percentage of Pane 0 (Hermes control pane) in `main-vertical` layout. |
| `HERMES_CMD` | *auto* | Override command for Pane 0 (defaults to `hermes --tui`, falling back to `hermes chat`). Works great for passing flags like `HERMES_CMD="hermes --tui --continue"`. |
| `HERMES_LOG_FILE` | *(unset)* | When set to an existing file path, Pane 2 runs `tail -F "$HERMES_LOG_FILE"` instead of the workspace `git status` / `git diff` watcher. |
| `HERMES_TMUX_NO_ATTACH` | `0` | Set to `1` to build the 3-pane session in the background, print its session name, and return without attaching (ideal for scripts and pre-warming). |
| `ZSH_CUSTOM` / `ZDOTDIR` / `XDG_CONFIG_HOME` | *standard* | Respected in order when locating `plugins/hermes-tmux/hermes-tmux.plugin.zsh`. |
| `XDG_DATA_HOME` | `~/.local/share` | Target root for rootless manual page installation (`$XDG_DATA_HOME/man/man1/hermes-tmux.1`) and `MANPATH` registration. |

---

## 🧠 Under the Hood

<details>
<summary><b>🔬 How Live Unfocused Neovim Reloads Work (Without Touching <code>init.lua</code>)</b></summary>

Standard Neovim `autoread` only checks file timestamps on `FocusGained` or `CursorHold` *inside* the active Neovim client. When you are typing prompts in Pane 0, Pane 1 is unfocused—so ordinary `autoread` sits stale until you switch panes.

Hemux solves this purely at launch time:
1. Passes `--cmd 'set autoread updatetime=300'`
2. Attaches `checktime` to `FocusGained`, `BufEnter`, `CursorHold`, and `CursorHoldI`
3. Starts a lightweight 350ms `vim.uv.new_timer()` loop that runs `silent! checktime` whenever Neovim isn't in command-line (`c`) mode

Result: files morph live in Pane 1 as Hermes edits them, and your personal `~/.config/nvim` stays 100% untouched.

</details>

<details>
<summary><b>🧭 Dynamic <code>tmux.conf</code> Inspection (0-Based & 1-Based Index Safe)</b></summary>

Many power-user `tmux` setups (Catppuccin, Omarchy, Oh My Tmux) set `base-index 1` and `pane-base-index 1`, which breaks scripts hardcoded to `session:0.0`.

Before splitting panes, `_hw_inspect_tmux_conf` scans `$XDG_CONFIG_HOME/tmux/tmux.conf`, `~/.config/tmux/tmux.conf`, and `~/.tmux.conf` for:
- `base-index 1` and `pane-base-index 1` (plus queries `tmux list-windows` / `tmux list-panes` dynamically on the live session)
- `mouse on` and custom `prefix` bindings
- Installed TPM plugins (`tmux-resurrect`, `tmux-continuum`, `tmux-yank`, `tmux-fzf`, `extrakto`, `vim-tmux-navigator`, `tmux-floax`, `tmux-sessionx`)

</details>

<details>
<summary><b>🗂️ Repository Structure</b></summary>

```text
hemux/
├── README.md
├── hermes-tmux/
│   ├── hermes-tmux.plugin.zsh     # Core Zsh plugin, commands, completions & SSH sync
│   └── man/
│       └── man1/
│           └── hermes-tmux.1      # Rootless user-scoped troff manual page
└── tests/
    └── test_hemux.zsh             # Isolated end-to-end verification suite
```

</details>

---

## 🗺️ Evolution & Roadmap

Hemux grew organically from a raw three-pane `tmux` workflow into a zero-`sudo`, remote-aware Zsh plugin—and `v0.1.0` is just the foundation.

```mermaid
timeline
    title Hemux Trajectory: From Ideation to Multi-Agent Cockpit
    section Shipped (v0.1.0)
      Phase 0 · Ideation       : 3-pane glass-box concept around Hermes Agent
                               : Inline Neovim autoread + live git diff/log observation
      Phase 1 · Shell Module   : Standalone hermes-tmux.zsh workflow (hw, hssh, hk)
                               : Session persistence across SSH & Tailscale disconnects
      Phase 2 · Host Awareness : Dynamic tmux.conf inspection (1-based indices, prefix, TPM)
                               : Clean detach (hd) reaping orphaned SSH port-forward tunnels
      Phase 3 · v0.1.0 Launch  : Full Zsh plugin, compdef Tab completions & rootless manpage
                               : 350ms unfocused Neovim live-poll & 40-assertion E2E test suite
    section Upcoming Horizons
      Phase 4 · v0.2.0         : First-class Multi-Agent adapters (OpenCode, Claude Code, Codex, Gemini CLI, Aider)
                               : Auto-follow active edited file in Neovim & delta syntax-highlighted diffs
      Phase 5 · v0.3.0         : Polished Cockpit UI — themed status bar, pane badges, popup pickers (fzf/floax)
                               : Parallel git-worktree swarm mode (watch multiple agents side-by-side)
      Phase 6 · v1.0.0         : Interactive TUI launcher / control dashboard & Bash/Fish parity
                               : Session recording, replay & one-flag browser streaming (ttyd)
```

### From Sketchpad to `v0.1.0` (Completed)
- [x] **Ideation & Glass-Box Architecture:** Paired Hermes Agent (`Pane 0`) with a live-reloading Neovim buffer (`Pane 1`) and a real-time command/diff stream (`Pane 2`) so agent actions are visible without interrupting prompt turns.
- [x] **Zero-Clobber Live Neovim Reloads:** Evolved from basic `FocusGained`/`CursorHold` `checktime` hooks to an inline 350ms `vim.uv` background timer so edits appear live in Pane 1 even while Pane 0 holds focus—without touching `init.lua`.
- [x] **`tmux.conf` Intelligence & Tunnel Hygiene:** Added runtime detection for `base-index 1`, `pane-base-index 1`, custom prefixes, and TPM plugins, plus `hermes-detach` (`hd`) to sweep orphaned local SSH `-L`/`-R`/`-D`/`-fN` port forwards.
- [x] **Idempotent SSH & Tailscale Teleport (`hsync` / `hssh`):** Streamed base64 payloads over SSH `stdin` to wire remote Zsh configs, aliases, `tmux.conf`, and user-scoped manual pages without `sudo`.
- [x] **Standard Zsh Plugin, Completions & Automated Suite (`v0.1.0`):** Packaged as `hermes-tmux.plugin.zsh` with `-h`/`--help` across all commands, `compdef` completions (including Tailscale peers), rootless `man hermes-tmux`, and `tests/test_hemux.zsh`.

### Where We're Heading Next

<details open>
<summary><b>🤖 `v0.2.0` — Multi-Agent Profiles & Smart Buffer Tracking</b></summary>

- [ ] **Pluggable Coding Agent Adapters (`--agent` / `$HEMUX_AGENT`):** Out-of-the-box presets and log hooks not just for **Hermes Agent**, but also **OpenCode**, **Claude Code**, **OpenAI Codex CLI**, **Gemini CLI**, **Crush**, and **Aider**—turning Hemux into a universal coding-agent flight deck.
- [ ] **Auto-Follow Active File Mode:** Optional Neovim RPC / watcher bridge that automatically jumps Pane 1 to whichever file and line the active coding agent just touched, highlighting changed hunks inline (`gitsigns` / diff marks).
- [ ] **Rich Diff Renderer:** Automatic detection of `delta` or `difftastic` in Pane 2 for syntax-highlighted, side-by-side live diffs.

</details>

<details open>
<summary><b>✨ `v0.3.0` — Polished Cockpit UI & Parallel Worktree Swarms</b></summary>

- [ ] **Polished Cockpit Chrome:** Dedicated, non-invasive Hemux pane border headers, live agent activity indicators (thinking / running tool / idle), active model & token telemetry badges, and cohesive theme presets (Catppuccin, Tokyo Night, Gruvbox, Omarchy-native).
- [ ] **Interactive Floating Pickers:** `fzf` / `tmux-floax` popup menus for switching active agent sessions, previewing remote Tailscale hosts before `hssh`, and toggling Pane 2 between tool logs, `git diff`, and test runners.
- [ ] **Multi-Worktree Swarm Mode:** Spin up and tile/tab parallel isolated `git worktree` sessions so you can supervise 2–4 agents tackling independent tasks simultaneously without merge collisions.

</details>

<details>
<summary><b>🚀 `v1.0.0` — Standalone TUI Dashboard, Replay & Cross-Shell Parity</b></summary>

- [ ] **Interactive Cockpit TUI (`hemux`):** A sleek terminal dashboard for launching, inspecting, diff-reviewing, and pruning local + remote agent workspaces from one screen.
- [ ] **Cross-Shell & Plugin Registry Publishing:** First-class support for **Bash** and **Fish** alongside Zsh, plus tap/AUR formulas (`brew install hemux`, `yay -S hemux`).
- [ ] **One-Flag Team Sharing & Session Replay:** Built-in read-only `ttyd` / Tailscale Funnel sharing and lightweight asciinema-compatible turn timelines.

</details>

---

## 🧭 Practical Field Notes

> [!IMPORTANT]
> **Avoid Edit Collisions in Pane 1:** While Hermes is actively modifying a file on disk, treat Pane 1 as a live read/review lens. If a buffer has unsaved manual edits in Neovim, Neovim intentionally protects your unsaved changes from being overwritten by `checktime`—save or `:e!` to resume live tracking, or run parallel edits in a separate `git worktree`.

- **Multiline Prompts Inside `tmux`:** Depending on your terminal emulator's CSI-u / kitty keyboard protocol support inside `tmux`, <kbd>Alt</kbd>+<kbd>Enter</kbd> or <kbd>Ctrl</kbd>+<kbd>J</kbd> inserts newlines reliably in the Hermes TUI prompt.
- **Mouse Scrolling & Selection:** Hemux enables `mouse on` per session automatically so trackpad scrolling works out of the box in all three panes. Hold <kbd>Shift</kbd> while dragging in most terminals for native text selection, or use `tmux-yank` (`v` / `y` in `copy-mode-vi`).
- **Second-Screen / Teammate Read-Only View:** Want to throw the cockpit onto an iPad or share a read-only view over HTTP? Run `ttyd tmux attach -r -t hermes-<repo>` alongside your session, or attach directly over Tailscale SSH for lowest latency.

---

## 🧪 Verification & Test Suite

Hemux includes a self-contained test suite (`tests/test_hemux.zsh`) that spins up an isolated `tmux -L` socket with `base-index 1` and `pane-base-index 1`, verifies every CLI flag, checks `man hermes-tmux` resolution, simulates external disk writes to confirm live unfocused Neovim reloads, tests orphaned SSH port-forward reaping, and validates remote `~/.zshrc` bootstrap idempotency:

```zsh
./tests/test_hemux.zsh
```

---

<div align="center">
  <sub>Built for operators who like to watch their agents think, edit, and ship in real time.</sub>
</div>
