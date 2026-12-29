# Dotfiles: Hyprland + Quickshell desktop (Fedora 45, Arch Linux)

Personal desktop managed as GNU Stow packages: Hyprland configured in Lua, a Quickshell (QML) shell that provides every panel, small Bash wrappers and Python helpers. The repository is the source of truth; `$HOME` only holds symlinks to it.

## Hard rules

- **Behavior is the contract.** Refactors must not change what the user sees or does unless explicitly asked. Separate "cleanup" from "behavior change" in plans, commits and reports.
- **The live session runs from this repo.** Hyprland and Quickshell hot-reload symlinked files on save. A broken edit breaks the running desktop immediately; see [workflow](../docs/development/workflow.md#live-reload).
- **English everywhere** (code, comments, docs, default labels). Italian text lives only in `quickshell/.config/quickshell/desktop/i18n/it_IT.json`.
- **Every user-visible string goes through i18n**: `I18n.tr()` / `I18n.plural()` in QML, `tr()` in Python helpers, with the key added to *both* catalogs.
- **Never run Stow with sudo**, never `git add -A` blindly (state and backups live outside the repo but check `git status`), never edit `build.py` or `hyprpm.toml` in `scripts/hyprpm/`, or `native/desktop-hypr/`, casually (it changes the plugin bundle digest: the plugins rebuild at the next login), and never replace loaded plugins in the live session.
- Commit only when asked; message style is `type: summary` (`chore:`, `fix:`, …). Work lands on `develop`; `stable` (the default branch) moves only through `scripts/release.py publish`.

## Map

| Path | What |
| --- | --- |
| `hypr/` | `hyprland.lua` + `config/*.lua` modules (`machines/` = model profiles by DMI, `displays.lua` = internal panel, modes, lid, refresh; `~/.config/desktop/hypr.lua` = the user's own, loaded last, outside the repo), `xdph.conf` |
| `quickshell/.config/quickshell/desktop/` | Shell: `shell.qml` (entry), `share.qml` (screen-share picker), singletons `Config`/`Theme`/`ShellState`/`I18n`, `services/`, `bar/`, `panels/`, `controlcenter/`, `components/`, `notifications/`, `session/`, `osd/`, `i18n/` |
| `shell/.local/bin/desktop-*` | Bash entry points (session, shell IPC, power, theme, wallpaper, steam, gamescope, …) |
| `shell/.config/systemd/user/` | User units started by `desktop-session` (`desktop-updates.timer`) |
| `shell/.local/libexec/desktop/*.py` | Python helpers spawned by QML services and wrappers; `i18n.py` shares the QML catalogs |
| `hypridle/ hyprlock/ hyprpaper/ gtk/ kitty/ fastfetch/ portals/ udiskie/ electron/ zsh/` | Plain config packages; `steam-hidpi/` is optional (`stow.py --with`) |
| `docs/` | User guides (`guide/`), one page per area (`features/`), developer docs (`development/`) |
| `scripts/` | `install-desktop.py` (the command line; the installer is `install/install_*.py`, see [architecture](../docs/development/architecture.md#installer)) and its guided front end `install-tui.py`, with `install/manifest.toml` (the only package list) and `install/fedora.py` / `install/arch.py`, `stow.py` (explicit package list), `check.sh`, `check-i18n.py`, `check-links.py`, hyprpm plugin packaging |
| `.github/workflows/` | CI: `check.yml` runs `check.sh` on Fedora 45 and Arch on pushes to `develop` and pull requests; `install.yml` runs the installer in a fresh Fedora 45 and Arch when it changes |

## Commands

```sh
./scripts/check.sh              # bash -n, Python compile, i18n tests, doc links, cc, desktop-file-validate, qmllint, Lua tests, Hyprland --verify-config
./scripts/stow.py dry-run       # then: ./scripts/stow.py apply (needed after ADDING files)
./scripts/install-desktop.py    # preview of a full install (dry-run by default; `apply` does it)
./scripts/install-tui.py        # the same, guided: profiles, firmware, review, then apply; --updates: the updates screen
desktop-manager [updates]      # that guided installer from any terminal (shell/.local/bin)
./scripts/install-desktop.py pins   # commits newer than the pins, AUR packages and zsh clones (--update writes them into the manifest)
./scripts/release.py draft vX.Y.Z   # a CHANGELOG.md section from the commits; publish vX.Y.Z tags it, moves stable, makes the GitHub release
hyprctl configerrors            # live Hyprland config state
qs log -p ~/.config/quickshell/desktop | tail   # live shell reload result
~/.local/bin/desktop-shell status               # JSON snapshot of every service
```

## Development docs

- [Architecture](../docs/development/architecture.md): how session startup, IPC, services, helpers and panels connect.
- [Conventions](../docs/development/conventions.md): style rules per language, i18n and theme usage.
- [Workflow](../docs/development/workflow.md): making changes safely, sync points, verification.
- [Releasing](../docs/development/releasing.md): `vX.Y.Z` tags, `stable`, `CHANGELOG.md`, What's new.
- [Roadmap](../docs/development/roadmap.md): current direction, completed work, open items and review follow-ups.

## User documentation

The index is [docs/README.md](../docs/README.md); each area of the desktop has its page in `docs/features/`.

[Installation](../docs/guide/installation.md) · [Plugins](../docs/guide/plugins.md) · [Interface & shortcuts](../docs/guide/interface.md) · [Configuration](../docs/guide/configuration.md) · [Integrations](../docs/guide/integrations.md) · [Troubleshooting](../docs/guide/troubleshooting.md)

Keep these guides accurate when behavior changes; record verification results in `docs/development/verification-log.md` and progress in `docs/development/roadmap.md`.

## graphify

This project has a knowledge graph at graphify-out/ with god nodes, community structure, and cross-file relationships.

Rules:
- When graphify-out/graph.json exists, use the graph before your first grep, search or source-file read for a codebase question, and put this rule in every subagent prompt that explores code. For a precise structural lookup, run a terse `file:line` command — `graphify def NAME`, `graphify callers NAME` / `graphify callees NAME` (add `--depth 3` for callers of callers), `graphify chain FROM TO`, `graphify importers FILE`, `graphify tests NAME`, or `graphify outline FILE`; `callers` already cross-checks with rg, so do not grep again to confirm. Use `graphify query "<question>"` for a broad question about how a feature spans files. Read raw files only for the lines these commands point to. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. When the answer is under a Markdown heading, `graphify section "<heading>"` prints that section's text, so the .md need not be opened. These return a scoped subgraph, usually much smaller than GRAPH_REPORT.md or raw grep output.
- If graphify-out/wiki/index.md exists, use it for broad navigation instead of raw source browsing.
- Read graphify-out/GRAPH_REPORT.md only for broad architecture review or when query/path/explain do not surface enough context.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost).
- A committed graphify-out/graph.json is rewritten whole on every build, so a large diff to it in a pull request is expected. Do not flag it as churn or suggest skipping the graph rebuild or its hooks.

# graphify
- **graphify** (`.claude/skills/graphify/SKILL.md`) - any input to knowledge graph. Trigger: `/graphify`
When the user types `/graphify`, use the installed graphify skill or instructions before doing anything else.

### graphify limits in this repository

- QML is parsed as JavaScript (`.graphifyrc`): functions and the calls inside one file are in the graph; imports (`import "X.js" as X`), component usage, properties, signals and calls through an id or a singleton (`Theme.x()`, `ShellState.x()`) are not linked. For those, search the QML files as well: an empty `importers` or `callers` is not proof that something is unused.
- `graphify-out/` is local and ignored by git; the git hooks of `graphify hook install` rebuild it.
