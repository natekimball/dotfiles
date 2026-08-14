#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS="$(uname -s)"
SHELL_NAME="$(basename "${SHELL:-bash}")"

link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [[ -e "$dst" && ! -L "$dst" ]]; then
    mv "$dst" "${dst}.bak"
    echo "backed up $dst → ${dst}.bak"
  fi
  ln -sfn "$src" "$dst"
  echo "linked $dst"
}

needs() { ! command -v "$1" &>/dev/null; }

# ── Packages ────────────────────────────────────────────────────────────────

if [[ "$OS" == "Darwin" ]]; then
  if needs brew; then
    echo "installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
  for pkg in mosh tmux neovim; do
    brew list "$pkg" &>/dev/null || brew install "$pkg"
  done
else
  missing=()
  for pkg in mosh tmux nvim; do needs "$pkg" && missing+=("$pkg"); done
  # nvim binary vs package name
  [[ " ${missing[*]} " == *" nvim "* ]] && missing=("${missing[@]/nvim/neovim}")
  if [[ ${#missing[@]} -gt 0 ]]; then
    sudo apt-get install -y "${missing[@]}"
  fi
  grep -qF 'stty -ixon' ~/.bashrc || echo '[[ $- == *i* ]] && stty -ixon' >> ~/.bashrc
fi

# ── Neovim ──────────────────────────────────────────────────────────────────

link "$DOTFILES/nvim" ~/.config/nvim

# ── tmux ────────────────────────────────────────────────────────────────────

if [[ "$OS" == "Darwin" ]]; then
  link "$DOTFILES/tmux/tmux.conf.macos" ~/.tmux.conf
else
  link "$DOTFILES/tmux/tmux.conf.linux" ~/.tmux.conf
fi

if [[ ! -d ~/.tmux/plugins/tpm ]]; then
  git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
fi

tmux start-server
tmux new-session -d -s _install 2>/dev/null || true
tmux source-file ~/.tmux.conf
~/.tmux/plugins/tpm/bin/install_plugins
tmux kill-session -t _install 2>/dev/null || true

# ── Shell ───────────────────────────────────────────────────────────────────

if [[ "$SHELL_NAME" == "zsh" ]]; then
  link "$DOTFILES/zsh/zshrc" ~/.zshrc
fi
# On bash/Linux, shell additions (PATH, stty) are handled inline above.

# ── bin ─────────────────────────────────────────────────────────────────────

mkdir -p ~/.local/bin
link "$DOTFILES/bin/dev" ~/.local/bin/dev
grep -qF '$HOME/.local/bin' ~/.bashrc 2>/dev/null || \
  echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc

# ── SSH sockets dir (needed for ControlMaster) ───────────────────────────────

mkdir -p ~/.ssh/sockets && chmod 700 ~/.ssh/sockets

echo ""
echo "Done. Open a new shell (or: source ~/.bashrc / source ~/.zshrc) to pick up changes."
if [[ "$OS" != "Darwin" ]]; then
  echo "SSH: add your public key to ~/.ssh/authorized_keys if not already there."
fi
