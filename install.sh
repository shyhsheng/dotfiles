#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASHRC_FILE="${HOME}/.bashrc"

FORCE=false
if [[ "${1:-}" == "-f" || "${1:-}" == "--force" ]]; then
    FORCE=true
fi

log_info() { echo "[INFO] $*"; }
log_skip() { echo "[SKIP] $*"; }
log_link() { echo "[LINK] $*"; }

### ============================================================================
### 1. Bash Environment
### ============================================================================
touch "${BASHRC_FILE}"
if grep -Fq "bashenv/bashenv.bash" "${BASHRC_FILE}"; then
    log_skip "bashenv.bash already sourced in ${BASHRC_FILE}"
    if [ "${FORCE}" = false ]; then
        log_info "Already installed. Use -f to force re-run."
        exit 0
    fi
elif [ "${FORCE}" = false ]; then
    echo ". \"${DOTFILES_DIR}/bashenv/bashenv.bash\"" >> "${BASHRC_FILE}"
    log_info "Added bashenv.bash to ${BASHRC_FILE}"
fi

### ============================================================================
### 2. Symlinks
### ============================================================================
link_if_not_exists() {
    local src="$1"
    local dst="$2"

    mkdir -p "$(dirname "$dst")"

    if [ -L "$dst" ]; then
        log_skip "symlink already exists: $dst"
    elif [ -e "$dst" ]; then
        log_skip "target already exists and is not a symlink: $dst"
    else
        ln -snfT "$src" "$dst"
        log_link "$dst -> $src"
    fi
}

link_if_not_exists "${DOTFILES_DIR}/nvim" "${HOME}/.config/nvim"
link_if_not_exists "${DOTFILES_DIR}/tmux" "${HOME}/.config/tmux"
link_if_not_exists "${DOTFILES_DIR}/kitty" "${HOME}/.config/kitty"
link_if_not_exists "${DOTFILES_DIR}/bashenv/inputrc" "${HOME}/.inputrc"
link_if_not_exists "${DOTFILES_DIR}/sesh" "${HOME}/.config/sesh"

link_if_not_exists "${DOTFILES_DIR}/ai/instructions" "${HOME}/.copilot/instructions"
link_if_not_exists "${DOTFILES_DIR}/ai/instructions" "${HOME}/.gemini/rules"
link_if_not_exists "${DOTFILES_DIR}/ai/instructions" "${HOME}/.claude/rules"

DOTFILES_AI_DIR="${DOTFILES_DIR}/ai/skills"
for DST_AI_DIR in "${HOME}/.copilot/skills" "${HOME}/.gemini/skills" "${HOME}/.claude/skills"; do
    mkdir -p "$DST_AI_DIR"
    link_if_not_exists "${DOTFILES_AI_DIR}/superpowers/skills/brainstorming" "${DST_AI_DIR}/brainstorming"
    link_if_not_exists "${DOTFILES_AI_DIR}/superpowers/skills/systematic-debugging" "${DST_AI_DIR}/systematic-debugging"
    link_if_not_exists "${DOTFILES_AI_DIR}/superpowers/skills/test-driven-development" "${DST_AI_DIR}/test-driven-development"
    link_if_not_exists "${DOTFILES_AI_DIR}/superpowers/skills/verification-before-completion" "${DST_AI_DIR}/verification-before-completion"
    link_if_not_exists "${DOTFILES_AI_DIR}/agent-skills/skills/debugging-and-error-recovery" "${DST_AI_DIR}/debugging-and-error-recovery"
    link_if_not_exists "${DOTFILES_AI_DIR}/agent-skills/skills/git-workflow-and-versioning" "${DST_AI_DIR}/git-workflow-and-versioning"
    link_if_not_exists "${DOTFILES_AI_DIR}/andrej-karpathy-skills/skills/karpathy-guidelines" "${DST_AI_DIR}/karpathy-guidelines"
    link_if_not_exists "${DOTFILES_AI_DIR}/drawio-skill/skills/drawio-skill" "${DST_AI_DIR}/drowio-skill"
    link_if_not_exists "${DOTFILES_AI_DIR}/github-issue-writing-editor" "${DST_AI_DIR}/github-issue-writing-editor"
    link_if_not_exists "${DOTFILES_AI_DIR}/wifi-expert" "${DST_AI_DIR}/wifi-expert"
    link_if_not_exists "${DOTFILES_AI_DIR}/wifi-daemon-expert" "${DST_AI_DIR}/wifi-daemon-expert"
    link_if_not_exists "${DOTFILES_AI_DIR}/handoff" "${DST_AI_DIR}/handoff"
    link_if_not_exists "${DOTFILES_AI_DIR}/resume-handoff" "${DST_AI_DIR}/resume-handoff"
done
### ============================================================================
### 3. Git Configuration
### ============================================================================
log_info "Configuring Git..."

name=$(git config --global user.name || true)
email=$(git config --global user.email || true)

if [ -z "${name}" ]; then
    read -rp "Git User Name: " name
fi
if [ -z "${email}" ]; then
    read -rp "Git User Email: " email
fi

git config --global user.name "$name"
git config --global user.email "$email"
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
git config --global core.editor "$(command -v nvim)"
git config --global core.fileMode false
git config --global merge.tool kdiff3
git config --global diff.tool kdiff3
log_info "Git configured successfully"

### ============================================================================
### 4. Packages & CLI Tools
### ============================================================================
if [ -f /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
fi
UBUNTU_MAJOR="${VERSION_ID%%.*}"

if [ "${UBUNTU_MAJOR:-0}" -lt 24 ]; then
    # Install Node.js first before using npm
    if ! command -v node >/dev/null 2>&1; then
        log_info "node not found, installing Node.js 22.x..."
        curl -fsSL https://deb.nodesource.com/setup_22.x | sudo bash -
        sudo apt-get install -y nodejs
    fi

    if ! command -v tree-sitter >/dev/null 2>&1; then
        log_info "tree-sitter not found, installing via npm..."
        npm install -g tree-sitter-cli@0.24.7
    fi
fi

if ! command -v fdfind >/dev/null 2>&1 && ! command -v fd >/dev/null 2>&1; then
    log_info "fd-find not found, installing..."
    sudo apt-get install -y fd-find
fi

if ! command -v kitty >/dev/null 2>&1; then
    log_info "kitty not found, installing..."
    curl -fsSL https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin

    mkdir -p "${HOME}/.local/bin"
    ln -sf "${HOME}/.local/kitty.app/bin/kitty" "${HOME}/.local/bin/kitty"

    sudo apt-get install -y kitty-terminfo
fi

if ! command -v lazygit >/dev/null 2>&1; then
    log_info "lazygit not found, installing..."

    LAZYGIT_VERSION=$(
        curl -fsSL "https://api.github.com/repos/jesseduffield/lazygit/releases/latest" \
            | grep -Po '"tag_name": "v\K[^"]*'
    )

    TMP_DIR=$(mktemp -d)
    curl -fLo "${TMP_DIR}/lazygit.tar.gz" \
        "https://github.com/jesseduffield/lazygit/releases/latest/download/lazygit_${LAZYGIT_VERSION}_Linux_x86_64.tar.gz"
    tar xf "${TMP_DIR}/lazygit.tar.gz" -C "${TMP_DIR}" lazygit
    sudo install "${TMP_DIR}/lazygit" /usr/local/bin
    rm -rf "${TMP_DIR}"

    log_info "lazygit ${LAZYGIT_VERSION} installed successfully"
fi

if [ "${UBUNTU_MAJOR:-0}" -ge 24 ]; then
    if ! command -v delta >/dev/null 2>&1; then
        log_info "delta not found, installing..."
        DELTA_VERSION=$(
            curl -fsSL "https://api.github.com/repos/dandavison/delta/releases/latest" \
                | grep -Po '"tag_name": "\K[^"]*'
        )
        TMP_DIR=$(mktemp -d)
        curl -fLo "${TMP_DIR}/delta_amd64.deb" \
            "https://github.com/dandavison/delta/releases/download/${DELTA_VERSION}/git-delta_${DELTA_VERSION}_amd64.deb"
        sudo dpkg -i "${TMP_DIR}/delta_amd64.deb"
        rm -rf "${TMP_DIR}"
        log_info "delta ${DELTA_VERSION} installed successfully"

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

if ! command -v zoxide >/dev/null 2>&1; then
    log_info "zoxide not found, installing..."
    curl -sSfL https://raw.githubusercontent.com/ajeetdsouza/zoxide/main/install.sh | sh
fi

if ! command -v sesh >/dev/null 2>&1; then
    if command -v go >/dev/null 2>&1; then
        log_info "sesh not found, installing..."
        go install github.com/joshmedeski/sesh/v2@latest
        if command -v sesh >/dev/null 2>&1; then
            sesh completion bash | sudo tee /etc/bash_completion.d/sesh-completion.bash >/dev/null
        fi
    else
        log_skip "go not found, skip installing sesh"
    fi
fi

### for tmux-window-name
if ! python3 -c "import libtmux" >/dev/null 2>&1; then
    log_info "libtmux not found, installing..."
    python3 -m pip install --user libtmux || sudo apt-get install -y python3-libtmux
fi

### for tmux-jump
if ! command -v ruby >/dev/null 2>&1; then
    log_info "ruby not found, installing..."
    sudo apt-get install -y ruby
fi

if ! command -v clang-format >/dev/null 2>&1; then
    log_info "clang-format not found, installing..."
    sudo apt-get install -y clang-format
fi

if ! command -v shfmt >/dev/null 2>&1; then
    if command -v go >/dev/null 2>&1; then
        log_info "shfmt not found, installing..."
        go install mvdan.cc/sh/v3/cmd/shfmt@latest
    else
        log_skip "go not found, skip installing shfmt"
    fi
fi

log_info "All done!"
