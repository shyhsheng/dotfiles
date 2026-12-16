#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASHRC_FILE="${HOME}/.bashrc"

usage() {
    cat <<EOF
Usage: ${0##*/} [-f|--force] [-h|--help]

  -f, --force   Repoint existing symlinks that target somewhere else
  -h, --help    Show this help
EOF
}

FORCE=false
for arg in "$@"; do
    case "${arg}" in
    -f | --force) FORCE=true ;;
    -h | --help)
        usage
        exit 0
        ;;
    *)
        echo "Unknown option: ${arg}" >&2
        usage >&2
        exit 1
        ;;
    esac
done

log_info() { echo "[INFO] $*"; }
log_skip() { echo "[SKIP] $*"; }
log_link() { echo "[LINK] $*"; }
log_warn() { echo "[WARN] $*" >&2; }

have() { command -v "$1" >/dev/null 2>&1; }

### ============================================================================
### Helpers
### ============================================================================
APT_UPDATED=false
apt_install() {
    if ! have apt-get; then
        log_warn "apt-get not found, please install manually: $*"
        return 1
    fi
    if [ "${APT_UPDATED}" = false ]; then
        sudo apt-get update
        APT_UPDATED=true
    fi
    sudo apt-get install -y "$@"
}

# Print the latest release tag of a GitHub repo (e.g. "v0.44.1").
github_latest_tag() {
    curl -fsSL "https://api.github.com/repos/$1/releases/latest" |
        sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n1
}

TMP_DIRS=()
make_tmp_dir() {
    local dir
    dir="$(mktemp -d)"
    TMP_DIRS+=("${dir}")
    echo "${dir}"
}
cleanup() {
    if [ "${#TMP_DIRS[@]}" -gt 0 ]; then
        rm -rf "${TMP_DIRS[@]}"
    fi
}
trap cleanup EXIT

case "$(uname -m)" in
x86_64 | amd64)
    ARCH_DEB="amd64"
    ARCH_LAZYGIT="x86_64"
    ;;
aarch64 | arm64)
    ARCH_DEB="arm64"
    ARCH_LAZYGIT="arm64"
    ;;
*)
    ARCH_DEB=""
    ARCH_LAZYGIT=""
    ;;
esac

if [ -f /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
fi
OS_ID="${ID:-unknown}"
UBUNTU_MAJOR=0
if [ "${OS_ID}" = "ubuntu" ]; then
    UBUNTU_MAJOR="${VERSION_ID%%.*}"
fi

### ============================================================================
### 1. Bash Environment
### ============================================================================
touch "${BASHRC_FILE}"
if grep -Fq "bashenv/bashenv.bash" "${BASHRC_FILE}"; then
    log_skip "bashenv.bash already sourced in ${BASHRC_FILE}"
else
    echo ". \"${DOTFILES_DIR}/bashenv/bashenv.bash\"" >>"${BASHRC_FILE}"
    log_info "Added bashenv.bash to ${BASHRC_FILE}"
fi

### ============================================================================
### 2. Symlinks
### ============================================================================
link_dotfile() {
    local src="$1"
    local dst="$2"

    mkdir -p "$(dirname "${dst}")"

    if [ -L "${dst}" ]; then
        if [ "$(readlink "${dst}")" = "${src}" ]; then
            log_skip "symlink already exists: ${dst}"
        elif [ "${FORCE}" = true ]; then
            ln -snfT "${src}" "${dst}"
            log_link "${dst} -> ${src} (replaced)"
        else
            log_warn "symlink ${dst} points to $(readlink "${dst}"), expected ${src} (use -f to replace)"
        fi
    elif [ -e "${dst}" ]; then
        log_warn "target exists and is not a symlink, skipped: ${dst}"
    else
        ln -snfT "${src}" "${dst}"
        log_link "${dst} -> ${src}"
    fi
}

link_dotfile "${DOTFILES_DIR}/nvim" "${HOME}/.config/nvim"
link_dotfile "${DOTFILES_DIR}/tmux" "${HOME}/.config/tmux"
link_dotfile "${DOTFILES_DIR}/kitty" "${HOME}/.config/kitty"
link_dotfile "${DOTFILES_DIR}/bashenv/inputrc" "${HOME}/.inputrc"
link_dotfile "${DOTFILES_DIR}/sesh" "${HOME}/.config/sesh"

link_dotfile "${DOTFILES_DIR}/ai/instructions" "${HOME}/.copilot/instructions"
link_dotfile "${DOTFILES_DIR}/ai/instructions" "${HOME}/.gemini/rules"
link_dotfile "${DOTFILES_DIR}/ai/instructions" "${HOME}/.claude/rules"

link_dotfile "${DOTFILES_DIR}/ai/skillshare" "${HOME}/.config/skillshare"

### ============================================================================
### 3. Git Configuration
### ============================================================================
log_info "Configuring Git..."

name=$(git config --global user.name || true)
email=$(git config --global user.email || true)

if [ -z "${name}" ] && [ -t 0 ]; then
    read -rp "Git User Name: " name
fi
if [ -z "${email}" ] && [ -t 0 ]; then
    read -rp "Git User Email: " email
fi

if [ -n "${name}" ]; then
    git config --global user.name "${name}"
else
    log_warn "git user.name not set (no input available)"
fi
if [ -n "${email}" ]; then
    git config --global user.email "${email}"
else
    log_warn "git user.email not set (no input available)"
fi

git config --global alias.co checkout
git config --global alias.ci commit
git config --global alias.cia "commit --amend"
git config --global alias.st status
git config --global alias.br branch
git config --global alias.chp cherry-pick
git config --global alias.rb rebase
git config --global color.ui auto
git config --global color.status auto
git config --global color.diff auto
git config --global color.branch auto
git config --global color.interactive auto
if have nvim; then
    git config --global core.editor "$(command -v nvim)"
else
    log_warn "nvim not found, leaving git core.editor unchanged"
fi
git config --global core.fileMode false
git config --global merge.tool kdiff3
git config --global diff.tool kdiff3
log_info "Git configured successfully"

### ============================================================================
### 4. Packages & CLI Tools
### ============================================================================
if [ "${UBUNTU_MAJOR}" -gt 0 ] && [ "${UBUNTU_MAJOR}" -lt 24 ]; then
    # Install Node.js first before using npm
    if ! have node; then
        log_info "node not found, installing Node.js 22.x..."
        curl -fsSL https://deb.nodesource.com/setup_22.x | sudo bash -
        apt_install nodejs
    fi

    if ! have tree-sitter; then
        log_info "tree-sitter not found, installing via npm..."
        sudo npm install -g tree-sitter-cli@0.24.7
    fi
fi

if ! have fdfind && ! have fd; then
    log_info "fd-find not found, installing..."
    apt_install fd-find || true
fi

if ! have kitty; then
    log_info "kitty not found, installing..."
    curl -fsSL https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin

    mkdir -p "${HOME}/.local/bin"
    ln -sf "${HOME}/.local/kitty.app/bin/kitty" "${HOME}/.local/bin/kitty"

    apt_install kitty-terminfo || true
fi

if ! have lazygit; then
    if [ -z "${ARCH_LAZYGIT}" ]; then
        log_skip "unsupported architecture $(uname -m), skip installing lazygit"
    else
        log_info "lazygit not found, installing..."
        LAZYGIT_TAG="$(github_latest_tag jesseduffield/lazygit)"
        if [ -z "${LAZYGIT_TAG}" ]; then
            log_warn "could not resolve latest lazygit release, skipped"
        else
            TMP_DIR="$(make_tmp_dir)"
            curl -fLo "${TMP_DIR}/lazygit.tar.gz" \
                "https://github.com/jesseduffield/lazygit/releases/download/${LAZYGIT_TAG}/lazygit_${LAZYGIT_TAG#v}_Linux_${ARCH_LAZYGIT}.tar.gz"
            tar xf "${TMP_DIR}/lazygit.tar.gz" -C "${TMP_DIR}" lazygit
            sudo install "${TMP_DIR}/lazygit" /usr/local/bin
            log_info "lazygit ${LAZYGIT_TAG} installed successfully"
        fi
    fi
fi

if [ "${UBUNTU_MAJOR}" -ge 24 ]; then
    if ! have delta; then
        if [ -z "${ARCH_DEB}" ]; then
            log_skip "unsupported architecture $(uname -m), skip installing delta"
        else
            log_info "delta not found, installing..."
            DELTA_TAG="$(github_latest_tag dandavison/delta)"
            if [ -z "${DELTA_TAG}" ]; then
                log_warn "could not resolve latest delta release, skipped"
            else
                TMP_DIR="$(make_tmp_dir)"
                curl -fLo "${TMP_DIR}/delta.deb" \
                    "https://github.com/dandavison/delta/releases/download/${DELTA_TAG}/git-delta_${DELTA_TAG}_${ARCH_DEB}.deb"
                sudo apt-get install -y "${TMP_DIR}/delta.deb"
                log_info "delta ${DELTA_TAG} installed successfully"
            fi
        fi
    fi

    if have delta; then
        git config --global core.pager delta
        git config --global interactive.diffFilter 'delta --color-only'
        git config --global delta.navigate true
        git config --global delta.dark true
        git config --global delta.line-numbers true
        #
        # Command for list all syntax themes
        # $ delta --list-syntax-themes
        #
        # Quickly test theme :
        # $ git diff | delta --syntax-theme Nord
        #
        git config --global delta.syntax-theme "Catppuccin Mocha"
        git config --global merge.conflictStyle zdiff3
    fi
fi

if ! have zoxide; then
    log_info "zoxide not found, installing..."
    curl -sSfL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh
fi

if ! have sesh; then
    if have go; then
        log_info "sesh not found, installing..."
        go install github.com/joshmedeski/sesh/v2@latest
        if have sesh; then
            sesh completion bash | sudo tee /etc/bash_completion.d/sesh-completion.bash >/dev/null
        fi
    else
        log_skip "go not found, skip installing sesh"
    fi
fi

### for tmux-window-name
if ! python3 -c "import libtmux" >/dev/null 2>&1; then
    log_info "libtmux not found, installing..."
    python3 -m pip install --user libtmux || apt_install python3-libtmux
fi

### for tmux-jump
if ! have ruby; then
    log_info "ruby not found, installing..."
    apt_install ruby
fi

if ! have clang-format; then
    log_info "clang-format not found, installing..."
    apt_install clang-format
fi

if ! have shfmt; then
    if have go; then
        log_info "shfmt not found, installing..."
        go install mvdan.cc/sh/v3/cmd/shfmt@latest
    else
        log_skip "go not found, skip installing shfmt"
    fi
fi

### ============================================================================
### 5. AI Skills (skillshare)
### ============================================================================
export PATH="${HOME}/.local/bin:${PATH}"
if ! have skillshare; then
    log_info "skillshare not found, installing..."
    curl -fsSL https://raw.githubusercontent.com/runkids/skillshare/main/install.sh | sh
fi

if have skillshare; then
    skillshare init --discover </dev/null || true
    skillshare install </dev/null || log_warn "skillshare install failed, continuing"
    skillshare sync </dev/null
else
    log_warn "skillshare not available, skipped AI skills sync"
fi

log_info "All done!"
