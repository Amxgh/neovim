# Config files (~/.config)

| Path | What it configures |
| --- | --- |
| `nvim/` | Neovim (below) |
| `zsh/zshrc`, `bash/bashrc` | zsh and bash |
| `starship.toml` | the Starship prompt, in both shells |
| `kitty/` | the kitty terminal |
| `clangd/` | clangd, the C and C++ language server |
| `opencode/tui.json` | opencode |

## Set up on a new computer

If `~/.config` doesn't exist yet, or is empty:

```bash
git clone https://github.com/Amxgh/neovim.git ~/.config
```

Usually it already holds some files, and `git clone` won't write into a folder
that isn't empty. Fetch the repository into it instead:

```bash
cd ~/.config
git init -b main
git remote add origin https://github.com/Amxgh/neovim.git
git fetch origin
git checkout -t origin/main
```

If the checkout stops because it would overwrite a file (a default
`kitty/kitty.conf`, say), move that file out of the way and run the checkout
again.

Then point the shells at their config. This replaces `~/.bashrc` and
`~/.zshrc`, so copy anything you want from them first:

```bash
ln -sf ~/.config/bash/bashrc ~/.bashrc
echo 'source "$HOME/.config/zsh/zshrc"' > ~/.zshrc
```

The shells use [Starship](https://starship.rs), zoxide and fzf, and zsh also
uses its autosuggestions and syntax highlighting plugins. On Ubuntu/WSL:

```bash
sudo apt install zsh fzf zoxide zsh-autosuggestions zsh-syntax-highlighting
curl -sS https://starship.rs/install.sh | sh
```

## Neovim

Start `nvim` once the files are in place. On first start:

- **lazy.nvim** installs itself and every plugin, at the versions pinned in `lazy-lock.json`.
- **Mason** installs the language servers and tools in the background: clangd, jdtls,
  lua-language-server, basedpyright, Ruff, tree-sitter CLI and Checkstyle (see
  `nvim/lua/config/core.lua`). `:Mason` shows their progress.
- **Tree-sitter** parsers build the first time you open each kind of file.

To install everything up front instead, for example in a setup script:

```bash
nvim --headless +MasonToolsInstallSync +qa
```

On Windows (PowerShell), Neovim reads its config from `$env:LOCALAPPDATA\nvim`.
Clone this repository anywhere and link its `nvim` folder there:

```powershell
New-Item -ItemType Junction -Path $env:LOCALAPPDATA\nvim -Target <clone>\nvim
```

### Needs installing first

- Neovim 0.12 or newer. Ubuntu's `apt` version is too old: use a release from
  https://github.com/neovim/neovim/releases (or `brew install neovim`, `winget install Neovim.Neovim`).
- `git`, `curl`, `unzip`, `tar`, `gzip`, which lazy.nvim and Mason use to download things
- A C compiler (`gcc` or `clang`), which builds the Tree-sitter parsers
- Java 21 or newer, for jdtls and Checkstyle
- Python 3 with its `venv` module, which Mason installs basedpyright into
  (Ubuntu leaves `venv` out of Python: it comes in the `python3-venv` package)
- A [Nerd Font](https://www.nerdfonts.com) set as the terminal font, for file icons
- `ripgrep`, which Telescope searches text in files with
- Optional: `pdftotext` (poppler-utils), to open PDFs as text

On Ubuntu/WSL: `sudo apt install git curl unzip tar gzip build-essential openjdk-21-jdk python3-venv poppler-utils ripgrep`

### Caps Lock (oil and Telescope)

Oil and Telescope keys start with Caps Lock, which [PowerToys](https://learn.microsoft.com/windows/powertoys/)
Keyboard Manager remaps to F13 (Windows Terminal sends nothing for F21 to F24, so don't pick
those).

WakaTime asks for its API key on first start (it is stored in `~/.wakatime.cfg`, outside this repo).

## Keeping computers in sync

All of these run in `~/.config`.

- After changing a config: run `git status` first. Apps also write their own files into
  `~/.config`, and anything private (logins, tokens) belongs in `.gitignore`, not the
  repository. Then `git add -A && git commit -m "..." && git push`.
- On another computer: `git pull`, then `:Lazy restore` in Neovim if `nvim/lazy-lock.json` changed
- To update plugins: `:Lazy update`, then commit the new `nvim/lazy-lock.json`
