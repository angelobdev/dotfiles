# Releasing

[← Docs](../README.md)

Installs follow releases, not `develop`, where the work lands. A release is an annotated tag `vMAJOR.MINOR.PATCH` on a commit of `develop`, the `stable` branch (the default branch on GitHub) moved to it, a section of [`CHANGELOG.md`](../../CHANGELOG.md) and a GitHub release with that section. Users see the section before they update (the repository card of the updates panel, the Repository line of `desktop-manager updates`) and once after it, in **What's new**.

## Versions

- **Patch** (`v1.0.1`): fixes only.
- **Minor** (`v1.1.0`): new features, new shortcuts, new options; nothing the user has to do.
- **Major** (`v2.0.0`): something the user may have to act on: a profile removed or renamed, a shortcut that now does something else, a setting moved. Its notes say what to do.

## Making a release

From a clone with `git config desktop.maintainer true` on `develop`, all of it merged and pushed:

```sh
./scripts/release.py draft v1.1.0      # a section from the commits since the last release (feat, fix, perf, refactor; --all for every commit)
$EDITOR CHANGELOG.md                   # paste it under the intro, newest first, and write it for users
git commit -m 'docs: changelog for v1.1.0' CHANGELOG.md && git push
./scripts/release.py publish v1.1.0    # checks, then asks before it pushes anything
```

`publish` refuses unless the version is newer than the last tag, `develop` is clean and equal to `origin/develop`, `CHANGELOG.md` at that commit has a non-empty `## v1.1.0 - DATE` section, `origin/stable` is an ancestor (a release only moves it forward) and `check.yml` passed on that commit (`gh run list`; `--skip-ci` when GitHub is down), and unless the release can be [signed](#signing-releases). Then it tags the commit with the section as the message, checks the signature as every computer will, pushes the tag, pushes the commit to `stable` (and to each branch of `LEGACY`) and creates the GitHub release (`gh release create --verify-tag`). Last it records the version as seen by What's new on this machine (`whats-new.json`): the tag lands on the maintainer's own `HEAD`, and their shell would otherwise open the notes they just wrote at its next update check.

Write the section for the person using the desktop: what they can now do and where, what looks or behaves differently, what was fixed that they may have met. Leave out refactors, tests and docs unless they change something visible. It is Markdown shown by Qt's `Text.MarkdownText` and by GitHub: headings `###`, lists, bold, inline code and links work in both. It stays in English, like every other text in the repository but the Italian catalog.

## Signing releases

The branch rules of GitHub say who can move `stable`; a signature says who made the release. `release-signers`, in `scripts/`, names the keys that may sign one (the `allowed_signers` format of `ssh-keygen`). Until a release ships that file, releases are unsigned, updates check nothing, and `publish` stops and says so (`--unsigned` publishes anyway).

### One-time setup

An SSH key for releases alone, with a passphrase: not the one that pushes to GitHub, or whoever steals that one can sign too. A second one, kept offline, is what saves you when the first is lost.

```sh
ssh-keygen -t ed25519 -C dotfiles-release -f ~/.ssh/dotfiles-release
ssh-keygen -t ed25519 -C dotfiles-release-backup -f ~/.ssh/dotfiles-release-backup    # then move the private key offline
cd ~/.dotfiles
for key in dotfiles-release dotfiles-release-backup; do
    echo "$key namespaces=\"git\" $(cut -d' ' -f1,2 ~/.ssh/$key.pub)"
done > scripts/release-signers
git config user.signingkey ~/.ssh/dotfiles-release.pub
git add scripts/release-signers && git commit -m 'feat: sign releases' && git push
gh ssh-key add ~/.ssh/dotfiles-release.pub --type signing    # optional: GitHub shows the tags as Verified
```

`publish` signs with `gpg.format=ssh` by itself, for the tag alone; `ssh-keygen` asks for the passphrase, or the agent has the key. From then on every release must be signed, and `publish` takes no `--unsigned`. Put the fingerprints (`ssh-keygen -lf ~/.ssh/dotfiles-release.pub`, and the backup's) somewhere that is not this repository, for whoever wants to check a first install.

With the key in 1Password, no private key is on the disk and each signature asks for approval. `ssh-keygen` does not read the `IdentityAgent` of `~/.ssh/config`, so git signs through 1Password's own program, and takes the public key itself instead of a file:

```sh
key=$(SSH_AUTH_SOCK=~/.1password/agent.sock ssh-add -L | grep 'NAME OF THE KEY' | cut -d' ' -f1,2)
echo "NAME namespaces=\"git\" $key" > scripts/release-signers
git config user.signingkey "key::$key"
git config gpg.ssh.program /opt/1Password/op-ssh-sign
```

This is how the releases of this repository are signed, by `angelobdev` (`SHA256:Ct5ozotqZDyUr4IhopJIGGql6hFk32ktthsVcNZ6EQY`), a key that also opens GitHub. Before replacing or deleting it, for whatever reason, publish a release that adds the new one ([changing the keys](#changing-the-keys)).

### What a computer checks

`channel.verify()` runs at every update check and again right before the update:

- The first check of an installed version that ships `release-signers` saves its keys in `~/.local/state/desktop-shell/release-signers.json`, outside the clone. From then on the head of `stable` must be the commit of a `vX.Y.Z` tag of that name signed by one of the saved keys, or the release is not offered and the updates panel says why. The update takes the commit that was checked, not the branch.
- Only a release signed by a key already trusted changes the saved keys, to the ones it ships. A release without the file leaves them as they are.
- A maintainer (`desktop.maintainer`) follows a branch with commits between releases, so nothing is checked there. A fork that publishes its own releases sets it too, or ships its own keys from its first install.

What it does not cover:

- **The first install** trusts what GitHub serves over HTTPS, keys included.
- **The transition**: a computer is protected from the check after it installed the first release with the file. That release itself, and every one before, is taken as before.
- **A withheld release**: whoever controls `stable` can stop updates or leave it at an older release; they cannot go back past the installed one.
- **A pull by hand** (`git pull`) checks nothing, and a stolen signing key signs like its owner.

### Changing the keys

A new key goes in with a release signed by an old one: add its line to `release-signers`, publish with the old key, then set `user.signingkey` to the new one; take the old line out in a later release. Computers that skipped releases follow each change in order, from the tags. `publish` refuses a tag that computers with the last release would refuse.

If every key is lost, no computer accepts a release again: each one needs `git fetch && git merge --ff-only origin/stable` by hand, then `rm ~/.local/state/desktop-shell/release-signers.json`, which trusts the keys of the installed version anew. If a tag of a refused release reached the computers, use the next version number: git does not replace a tag it has.

## Branches

- `develop`: the daily work, where pull requests go; CI runs on every push to it.
- `stable`: the default branch on GitHub, moved only by `publish`, so a plain `git clone` gets the latest release and the README on GitHub is the released one.
- `main`: what every clone followed before releases began (renamed to `develop` on 2026-11-26). The code those clones run follows only the branch they track, so `publish` moves a `main` with `stable` (`LEGACY` in `release.py`): their next update brings them the code that moves them to `stable`. Once the clones in use are on `stable`, empty `LEGACY` and delete `main` on GitHub; a clone still on it then follows `stable` anyway, as `channel.upstream()` does for a branch gone from the remote.

## How a clone follows them

`shell/.local/libexec/desktop/channel.py` is shared by `updates.py` (the update icon and Settings), `install-tui.py` (the updates screen and `--apply-updates`) and `about.py`:

- `upstream()`: the branch tracked and its remote; when that branch is gone from the remote, `origin/stable` takes its place.
- `target()`: after the fetch, the branch to follow is `<remote>/stable`; the upstream instead for a maintainer, or while the remote has no `stable` yet.
- `update_command()`: `git merge --ff-only <remote>/stable` on `stable`; `git switch -C stable --track <remote>/stable` for a clone still on another branch (offered only as a fast-forward: clean, nothing newer than `stable`).
- `verify()`: whether that branch may be installed ([signing](#what-a-computer-checks)), and `update_commands()`: the same commands with the commit it checked.
- `version()`: `git describe --tags --abbrev=0 --match 'v[0-9]*'`, `''` before the first release.
- `between()`: the changelog sections after the installed version up to the new one, read from the new commit (`git show <remote>/stable:CHANGELOG.md`).
- `whats_new()`: the sections installed since `~/.local/state/desktop-shell/whats-new.json` (`seen`). With no file, a shell that has run update checks before (`updates.json` exists) sees the notes of every release up to its version once (it may come straight to a later one), and a new install records its version silently. A downgrade shows nothing.

`services/Release.qml` asks `channel.py whats-new` four seconds after the shell starts and after every update check (a pull ends with one), opens `panels/WhatsNewPanel.qml` when there is something, and records the version as seen (`channel.py seen`) when it closes. **About** asks `whats-new --current`, which does not record anything.

## Tests

`scripts/tests/test_signing.py` runs real git repositories with throwaway keys: the transition, unsigned releases, other keys, a branch past its tag, a change of keys, and `publish`. `scripts/tests/test_channel.py` covers the parsing, the version order, the branch choice, What's new for a new install, an old install, an update over several releases and a downgrade, and the draft. `test_updates.py` and `test_install_tui.py` cover a clone following `stable`, the changelog of the new release and a clone newer than `stable`.
