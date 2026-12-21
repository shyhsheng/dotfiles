PS1='\[\033[01;32m\]\u \[\033[01;33m\]$(git_branch)\[\033[00m\]#\# [\[\033[01;34m\]\w\[\033[00m\]]\[\033[00;39m\] \$ '

alias e='nautilus'

alias nvimo='NVIM_APPNAME=nvim-old nvim'
alias v='nvim'
alias wf='adb wait-for-device'
alias ar='adb wait-for-device root'
alias as='adb wait-for-device shell'
alias ars='ar;as'
alias arb='wf;adb reboot bootloader;foh'

alias fr='fastboot reboot'
alias frb='fastboot reboot-bootloader'
alias foh='fastboot oem hellow'

alias gg='lazygit'
alias ggl='lazygit log'

alias rgf='rg --line-number --no-heading --color=always'

export CCACHE_DIR=~/.ccache
export USE_CCACHE=1

export PATH=~/.ccache:$PATH
export PATH=~/.config/dotfiles/bin:$PATH
export PATH=~/bin:$PATH
export PATH=~/bin/android_tool/adb:$PATH
export PATH="$HOME/.fzf/bin:$PATH"
export PATH="$HOME/go/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"

#show the current branch in Git
function git_branch {
    ref=$(git symbolic-ref HEAD 2> /dev/null) || return;
    echo "("${ref#refs/heads/}") ";
}

function git_since_last_commit {
    now=`date +%s`;
    last_commit=$(git log --pretty=format:%at -1 2> /dev/null) || return;
    seconds_since_last_commit=$((now-last_commit));
    minutes_since_last_commit=$((seconds_since_last_commit/60));
    hours_since_last_commit=$((minutes_since_last_commit/60));
    minutes_since_last_commit=$((minutes_since_last_commit%60));
    echo "${hours_since_last_commit}h${minutes_since_last_commit}m ";
}

function tmux-sync-env {
    command -v tmux >/dev/null 2>&1 || return
    [ -n "$TMUX" ] || return

    local vars="
        DISPLAY
        SSH_AUTH_SOCK
        SSH_CONNECTION
        SSH_CLIENT
        SSH_ASKPASS
        XAUTHORITY
    "

    local v val
    for v in $vars; do
        eval "val=\${$v}"
        [ -n "$val" ] && tmux set-environment -g "$v" "$val"
    done

    export DISPLAY=$(tmux show-env | grep "^DISPLAY=" | cut -d= -f2); export SSH_AUTH_SOCK=$(tmux show-env | grep "^SSH_AUTH_SOCK=" | cut -d= -f2)
}

function y() {
	local tmp cwd; tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
	command yazi "$@" --cwd-file="$tmp"
	IFS= read -r -d '' cwd < "$tmp"
	[ "$cwd" != "$PWD" ] && [ -d "$cwd" ] && builtin cd -- "$cwd" || builtin true
	command rm -f -- "$tmp"
}

. ~/.config/dotfiles/bashenv/android/android_envsetup.sh

. ~/.config/dotfiles//bashenv/completion/tig-completion.bash
. ~/.config/dotfiles/bashenv/completion/iw-completion.bash
. ~/.config/dotfiles/bashenv/completion/ifconfig-completion.bash
. ~/.config/dotfiles/bashenv/completion/adb-completion.bash
. ~/.config/dotfiles/bashenv/completion/fastboot-completion.bash
. ~/.config/dotfiles/bashenv/completion/kdb-completion.bash

source ~/.config/dotfiles/fzf/theme/catppuccin-fzf-mocha.sh

# Sync FZF theme into tmux
if [ -n "$TMUX" ]; then
    tmux set-environment -g FZF_DEFAULT_OPTS "$FZF_DEFAULT_OPTS"
    tmux set-environment FZF_DEFAULT_OPTS "$FZF_DEFAULT_OPTS"
fi

tmux-sync-env

eval "$(zoxide init bash)"
