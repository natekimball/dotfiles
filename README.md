# dotfiles

Configs for neovim, tmux, and shell. One script sets up a new machine.

## Bootstrap

The install script is in the repo, so you need to get your SSH key onto the
machine and clone before you can run it.

### Option A — copy your existing key (fastest)

From your current machine:

```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub user@newmachine   # copies public key to authorized_keys
scp ~/.ssh/id_ed25519 ~/.ssh/id_ed25519.pub user@newmachine:~/.ssh/
```

Then on the new machine, strip the passphrase so outbound SSH doesn't prompt:

```bash
ssh-keygen -p -N "" -f ~/.ssh/id_ed25519
```

### Option B — generate a new key

On the new machine:

```bash
ssh-keygen -t ed25519 -C "your@email.com"
cat ~/.ssh/id_ed25519.pub   # add this to https://github.com/settings/keys
```

---

Once the key is authorized with GitHub, clone and install:

```bash
git clone git@github.com:natekimball/dotfiles.git ~/dotfiles
bash ~/dotfiles/install.sh
```

Then open a new shell.

## What install.sh does

| Thing | macOS | Linux |
|---|---|---|
| Packages | `brew install mosh tmux neovim` (skips installed) | `apt install` only what's missing |
| Neovim config | `~/.config/nvim` → dotfiles/nvim | same |
| tmux config | `~/.tmux.conf` → tmux.conf.macos | → tmux.conf.linux |
| tmux plugins | tpm + resurrect + continuum | same |
| Shell | `~/.zshrc` symlinked | PATH + stty added to `~/.bashrc` |
| `dev` helper | `~/.local/bin/dev` symlinked | same |
| SSH sockets | `~/.ssh/sockets/` created | same |

Neovim plugins (lazy.nvim) install automatically on first `nvim` open.

## Reference

### Shell

| Command | What it does |
|---|---|
| `r [session]` | attach/create a tmux session (default: `work`) on `$R_HOST` via mosh (set in `~/.zshrc.local`); local tmux if unset |
| `z <name>` | jump to a frequently-used directory (zoxide) |
| `dev <name>` | attach/create tmux session rooted at a matching project dir |
| `Ctrl-R` | fuzzy search shell history (fzf) |
| `Ctrl-T` | fuzzy find files (fzf) |

### tmux (prefix: `Ctrl-S`)

| Key | What it does |
|---|---|
| `prefix \|` | split horizontal |
| `prefix -` | split vertical |
| `prefix h/j/k/l` | move between panes |
| `prefix S-Left/Right` or `S-Left/Right` | previous/next window |
| `prefix S` / `prefix R` | save / restore session (resurrect) |
| `prefix r` | reload tmux config |
| `prefix a` | toggle sync input to all panes |
| `prefix /` | search scrollback |
| `prefix y` | clear screen and scrollback |
| `prefix d` | detach |

### Neovim

| Key | What it does |
|---|---|
| `-` | open file explorer (oil.nvim) |
| `<leader>lg` | open lazygit |
| `<leader>ff` | find files (telescope) |
| `<leader>fg` | live grep (telescope) |
| `gd` | go to definition |
| `gr` | go to references |
| `gi` | go to implementation |
| `K` | hover documentation |
| `<leader>rn` | rename symbol |
| `<leader>ca` | code action |
| `[d` / `]d` | previous/next diagnostic |
| Format on save | lua (stylua), python (ruff), rust (rustfmt) |

### Machine-specific config

Put anything that shouldn't be committed in `~/.zshrc.local` — it's sourced at
the end of `.zshrc` and is gitignored by convention (add it yourself if you
clone on a new machine).

## Keeping machines in sync

```bash
cd ~/dotfiles && git pull && tmux source-file ~/.tmux.conf
```

Neovim picks up plugin changes on next open via lazy.nvim.

## What's not automated

- **`~/.ssh/config`** — machine-specific (hosts, jump servers). Set up manually.
- **Neovim plugin install** — happens on first `nvim` open, not during install.
