All my dotfiles in one repository.

## Install

    ./install.sh

Needs `fzf`. Asks which files you want and shows a summary before changing anything.
Use `./install.sh --dry-run` to only see that summary.
Files are symlinked into `~`; whatever they replace goes to `~/.dotfiles-backup/<date>/`.

`~/.bashrc` is not a symlink but a small local file that sources the shared one, so
machine-specific settings can go below that line. Rerunning the installer to switch
variants keeps them.

## Adding files

Everything in `files/` is discovered automatically and mirrors the layout of `~`:

- `files/.tmux.conf` → `~/.tmux.conf`
- `files/.config/foo/config` → `~/.config/foo/config`
- `files/.tmux.conf.remote` is a variant of `.tmux.conf`, because that exists next to it.
  The installer asks which one to use.
