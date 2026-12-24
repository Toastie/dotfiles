All my dotfiles in one repository, with an interactive installer.

    install.sh   the installer
    files/       the dotfiles, laid out exactly like ~

## Install

    ./install.sh             # pick files, check the summary, confirm
    ./install.sh --dry-run   # same menus and summary, but changes nothing
    ./install.sh --no-backup # do not save files that get overwritten

The menu shows one folder at a time, starting with what is directly in `files/`:

| Key      | Action                                                        |
|----------|---------------------------------------------------------------|
| `Tab`    | select or deselect a file, or a folder with everything in it  |
| `Ctrl-A` | select or deselect everything listed                          |
| `→`, `←` | open the folder, go back                                      |
| `Enter`  | continue with the selection (or the current row if it is empty) |
| `Esc`    | quit                                                          |

Selections are kept while moving between folders. `●` is selected, `◐` marks a folder that
is partly selected. Typing filters the current folder only.

Needs `fzf` and bash. Uses `bat` for the preview if available.

`--no-backup` is meant for quickly testing changes without filling up
`~/.dotfiles-backup/`. Existing files that get replaced are lost, the summary marks them in
red. Both flags can be combined.

The installer can be rerun at any time, e.g. to add more files or to switch variants.
It does not uninstall: leaving a file unselected keeps its existing link. To remove one,
delete the link in `~`.

## How it works

There is no list of files to maintain. On every run the installer:

1. Finds all files in `files/`, including untracked ones. Editor leftovers (`*~`, `*.swp`,
   `*.bak`) are skipped.
2. Maps each one to the same path in `~`: `files/<path>` → `~/<path>`.
3. Groups variants: `X.something` is a variant of `X` if `X` exists in the same folder.
4. Asks which files or folders, and which variant of each file, to install.
5. Links the chosen files into `~`. Anything that would be overwritten is first saved to
   `~/.dotfiles-backup/<date>/`, unless `--no-backup` is given. Links that already
   point into this repo are just replaced.

Only files are linked, never whole folders (selecting a folder links each file in it), so programs can keep other files next to them.
Since they are links, edits in `~` change the repo directly, and `git pull` updates
installed files without rerunning the installer.

### .bashrc

`~/.bashrc` is the exception: it is not a link, but a small local file that sources the
chosen shared version. Machine-specific settings go below that line and stay out of git.

- Switching variants only changes the line with the path, local settings are kept.
- If there already is a different `~/.bashrc`, the installer asks whether to keep its
  contents below the shared config or to start fresh. An untouched system default is
  replaced without asking. All cases are backed up, unless `--no-backup` is given.

## Adding a file

Put it in `files/` at the path it has in `~`, then run the installer:

    mkdir -p files/.config/foo
    mv ~/.config/foo/config files/.config/foo/config
    ./install.sh

## Adding a variant

Put it next to the original, with a suffix appended to the full file name:

    files/.tmux.conf          # the original
    files/.tmux.conf.remote   # variant for servers accessed with ssh

The installer then asks which one to use. Both install to `~/.tmux.conf`, the suffix can be
anything. Things to keep in mind:

- The original has to exist. Without `.tmux.conf`, `.tmux.conf.remote` would be a normal
  file that installs to `~/.tmux.conf.remote`.
- The suffix goes at the end: `config.laptop.toml` is not a variant of `config.toml`,
  `config.toml.laptop` is.
- Two unrelated files named like this, e.g. `foo` and `foo.conf` in the same folder, are
  also treated as variants, so only one of them can be installed.
- Variants are complete files, they do not build on the original.
