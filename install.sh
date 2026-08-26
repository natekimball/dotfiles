#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS="$(uname -s)"
SHELL_NAME="$(basename "${SHELL:-bash}")"

# Pinned so every machine lands on the same Neovim. nvim-treesitter's main
# branch tracks the latest stable release and its parsers are version-locked
# to the plugin, so drifting between machines breaks the config.
NVIM_VERSION="0.12.5"
TS_CLI_VERSION="0.26.13"
TECTONIC_VERSION="0.17.0"
TYPST_VERSION="0.15.1"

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

arch_tag() {
  case "$(uname -m)" in
    x86_64|amd64)  echo "x86_64" ;;
    aarch64|arm64) echo "arm64" ;;
    *) echo "unsupported architecture: $(uname -m)" >&2; return 1 ;;
  esac
}

# tree-sitter names its x86 assets "x64" rather than "x86_64"
ts_arch_tag() {
  case "$(uname -m)" in
    x86_64|amd64)  echo "x64" ;;
    aarch64|arm64) echo "arm64" ;;
    *) echo "unsupported architecture: $(uname -m)" >&2; return 1 ;;
  esac
}

# rust-style target triple, used by tectonic and typst release archives
target_triple() {
  local cpu
  case "$(uname -m)" in
    x86_64|amd64)  cpu="x86_64" ;;
    aarch64|arm64) cpu="aarch64" ;;
    *) echo "unsupported architecture: $(uname -m)" >&2; return 1 ;;
  esac
  if [[ "$OS" == "Darwin" ]]; then
    echo "${cpu}-apple-darwin"
  else
    echo "${cpu}-unknown-linux-musl"
  fi
}

# ── Packages ────────────────────────────────────────────────────────────────

if [[ "$OS" == "Darwin" ]]; then
  if needs brew; then
    echo "installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  fi
  for pkg in mosh tmux fzf zoxide lazygit imagemagick ghostscript tectonic typst; do
    brew list "$pkg" &>/dev/null || brew install "$pkg"
  done
else
  missing=()
  # neovim is deliberately absent: apt ships 0.9.5 on Ubuntu 24.04, far below
  # what nvim-treesitter needs. It is installed from the official tarball below.
  for pkg in mosh tmux fzf zoxide gs; do needs "$pkg" && missing+=("$pkg"); done
  missing=("${missing[@]/gs/ghostscript}")
  # Ubuntu 24.04 ships ImageMagick 6, which provides convert/identify but no
  # "magick" binary. snacks falls back to those, so probe for either.
  if needs magick && needs convert; then missing+=(imagemagick); fi
  if [[ ${#missing[@]} -gt 0 ]]; then
    sudo apt-get install -y "${missing[@]}"
  fi

  # lazygit: not in apt, install from GitHub releases into ~/.local/bin
  if needs lazygit; then
    echo "installing lazygit..."
    LG_VERSION=$(curl -s "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" \
      | grep -Po '"tag_name": "v\K[^"]*')
    ARCH=$(uname -m | sed 's/aarch64/arm64/')
    curl -Lo /tmp/lazygit.tar.gz \
      "https://github.com/jesseduffield/lazygit/releases/latest/download/lazygit_${LG_VERSION}_Linux_${ARCH}.tar.gz"
    tar xf /tmp/lazygit.tar.gz -C /tmp lazygit
    install /tmp/lazygit ~/.local/bin/lazygit
    rm /tmp/lazygit.tar.gz /tmp/lazygit
  fi

  grep -qF 'stty -ixon' ~/.bashrc || echo '[[ $- == *i* ]] && stty -ixon' >> ~/.bashrc

  # fzf shell integration (Ubuntu ships an older fzf without --bash flag)
  if ! grep -qF 'fzf' ~/.bashrc; then
    cat >> ~/.bashrc << 'EOF'
[[ -f /usr/share/doc/fzf/examples/key-bindings.bash ]] && source /usr/share/doc/fzf/examples/key-bindings.bash
[[ -f /usr/share/bash-completion/completions/fzf ]] && source /usr/share/bash-completion/completions/fzf
EOF
  fi

  grep -qF 'zoxide init' ~/.bashrc || \
    echo 'command -v zoxide &>/dev/null && eval "$(zoxide init bash)"' >> ~/.bashrc
fi

# ── Neovim ──────────────────────────────────────────────────────────────────

# Installed under ~/.local so no step here needs sudo. ~/.local/bin is already
# on PATH (see the shell section below).
NVIM_PREFIX="$HOME/.local/nvim"

install_neovim() {
  local current=""
  if ! needs nvim; then
    current="$(nvim --version | head -1 | sed 's/^NVIM v//')"
  fi

  if [[ "$current" == "$NVIM_VERSION" ]]; then
    echo "neovim $NVIM_VERSION already installed"
    return
  fi

  local os_tag arch tarball
  arch="$(arch_tag)"
  [[ "$OS" == "Darwin" ]] && os_tag="macos" || os_tag="linux"
  tarball="nvim-${os_tag}-${arch}.tar.gz"

  echo "installing neovim $NVIM_VERSION (${tarball})..."
  curl -fsSL -o /tmp/"$tarball" \
    "https://github.com/neovim/neovim/releases/download/v${NVIM_VERSION}/${tarball}"

  rm -rf "$NVIM_PREFIX"
  mkdir -p "$NVIM_PREFIX"
  tar xzf /tmp/"$tarball" -C "$NVIM_PREFIX" --strip-components=1
  rm -f /tmp/"$tarball"

  mkdir -p ~/.local/bin
  ln -sfn "$NVIM_PREFIX/bin/nvim" ~/.local/bin/nvim
  echo "linked ~/.local/bin/nvim -> $NVIM_PREFIX/bin/nvim"

  # A distro/brew neovim earlier on PATH would shadow this one.
  local resolved
  resolved="$(PATH="$HOME/.local/bin:$PATH" command -v nvim)"
  if [[ "$resolved" != "$HOME/.local/bin/nvim" ]]; then
    echo "WARNING: another nvim at $resolved may shadow ~/.local/bin/nvim" >&2
  fi
}

# nvim-treesitter's main branch requires tree-sitter-cli >= 0.26.1, which is
# newer than apt provides (0.20.8 on Ubuntu 24.04). Must not come from npm.
install_tree_sitter() {
  if ! needs tree-sitter; then
    local have
    have="$(tree-sitter --version | awk '{print $2}')"
    if [[ "$(printf '%s\n' "$TS_CLI_VERSION" "$have" | sort -V | head -1)" == "$TS_CLI_VERSION" ]]; then
      echo "tree-sitter $have already installed"
      return
    fi
  fi

  local os_tag arch
  arch="$(ts_arch_tag)"
  [[ "$OS" == "Darwin" ]] && os_tag="macos" || os_tag="linux"

  echo "installing tree-sitter-cli $TS_CLI_VERSION..."
  curl -fsSL -o /tmp/tree-sitter.gz \
    "https://github.com/tree-sitter/tree-sitter/releases/download/v${TS_CLI_VERSION}/tree-sitter-${os_tag}-${arch}.gz"
  gunzip -f /tmp/tree-sitter.gz
  mkdir -p ~/.local/bin
  install /tmp/tree-sitter ~/.local/bin/tree-sitter
  rm -f /tmp/tree-sitter
}

# snacks.nvim's image module shells out to these. ImageMagick handles every
# format except PNG, ghostscript backs PDF, tectonic renders LaTeX math and
# typst renders Typst math. On macOS brew covers all four; on Linux only the
# first two are packaged, so the renderers come from GitHub releases.
install_image_tools() {
  [[ "$OS" == "Darwin" ]] && return 0  # handled by brew above

  local triple
  triple="$(target_triple)"
  mkdir -p ~/.local/bin

  if needs tectonic; then
    echo "installing tectonic $TECTONIC_VERSION..."
    curl -fsSL -o /tmp/tectonic.tar.gz \
      "https://github.com/tectonic-typesetting/tectonic/releases/download/tectonic%40${TECTONIC_VERSION}/tectonic-${TECTONIC_VERSION}-${triple}.tar.gz"
    tar xzf /tmp/tectonic.tar.gz -C /tmp tectonic
    install /tmp/tectonic ~/.local/bin/tectonic
    rm -f /tmp/tectonic.tar.gz /tmp/tectonic
  fi

  if needs typst; then
    echo "installing typst $TYPST_VERSION..."
    curl -fsSL -o /tmp/typst.tar.xz \
      "https://github.com/typst/typst/releases/download/v${TYPST_VERSION}/typst-${triple}.tar.xz"
    tar xJf /tmp/typst.tar.xz -C /tmp "typst-${triple}/typst"
    install "/tmp/typst-${triple}/typst" ~/.local/bin/typst
    rm -rf /tmp/typst.tar.xz "/tmp/typst-${triple}"
  fi
}

# mermaid rendering is optional: mmdc only ships via npm and pulls in a
# headless Chromium, so it is installed only where npm already exists.
install_mermaid() {
  if needs mmdc; then
    if needs npm; then
      echo "skipping mermaid-cli (no npm); snacks will not render .mmd diagrams"
    else
      echo "installing mermaid-cli..."
      npm install -g @mermaid-js/mermaid-cli
    fi
  fi
}

install_neovim
install_tree_sitter
install_image_tools
install_mermaid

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
# On bash/Linux, shell additions (PATH, stty, fzf, zoxide) are handled inline above.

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
