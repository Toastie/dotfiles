All my dotfiles in one repository.

## Install

    ./install.sh

Needs `fzf`. Asks which files you want and shows a summary before changing anything.
Files are symlinked into `~`; whatever they replace goes to `~/.dotfiles-backup/<date>/`.

`~/.bashrc` is not a symlink but a small local file that sources the shared one, so
machine-specific settings can go below that line. Rerunning the installer to switch
variants keeps them.

## Adding files

Files are discovered automatically from `<group>/<path relative to ~>`:

- `tmux/.tmux.conf` → `~/.tmux.conf`
- `tools/tigrc` → `~/.tigrc` (a missing leading dot is added)
- `foo/.config/foo/config` → `~/.config/foo/config`
- `tmux/.tmux.conf.remote` is a variant of `.tmux.conf`, because that exists next to it.
  The installer asks which one to use.

Files in the top level, hidden folders and readmes are ignored.
