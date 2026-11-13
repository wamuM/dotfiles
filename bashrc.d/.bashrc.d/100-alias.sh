# ==============================
# 	.basrc.d/alias.sh
# ==============================
# List of user defined aliases

SCRIPTS_DIR="~/.bashrc.d/scripts/"

## refresh
alias refresh='source $HOME/.bashrc && echo .bashrc sourced correctly!'


## ls 
alias ls='ls --color=auto'
alias l='ls -l -a'
alias la='ls -A'

## VIm NeoVIm
alias vim='nvim'
alias vi='nvim'

## Clear and Cls
alias cls='clear && fastfetch'
alias fetch='fastfetch'

## Rename window
alias title="$SCRIPTS_DIR/title.sh"
## emacs
alias emacs='echo "Did you mean vim?"'

## Edit .bashrc.d
alias shconf="$EDITOR ~/.bashrc.d/"

## Power
alias poweroff="systemctl poweroff"
alias reboot="systemctl reboot"
alias suspend="systemctl suspend"

## To see stdout and stderr clearly
alias std="$SCRIPTS_DIR/std.sh"

alias today='date +%Y-%m-%d'
alias now='date +%H:%M:%S'

## To launch a program independently
detach() {
    echo $@
    setsid $@ </dev/null >/dev/null 2>&1 &
}
alias dch="detach"

alias open="xdg-open"
alias o="open"

## Fuzzy Finder
alias f="fzf"

## Alert long commands
beep() {
    if ! play -q -n synth 0.05 sine 800 2>/dev/null; then
        echo "[beep] play (SoX) not installed" >&2
        echo -e "\a"
    fi
}
safe-notify() {
    local title="${1:-Notification}"
    local message="${2:-$*}"

    if command -v notify-send &>/dev/null; then
        if ! notify-send "$title" "$message" 2>/dev/null; then
            echo "[$title] $message"
            echo "[safe-notify] notify-send failed" &>2
        fi
    else
        echo "[$title] $message"
        echo "[safe-notify] notify-send not installed" &>2
    fi
}
alert() {
    "$@"
    local status=$?

    if [ "$status" -eq 0 ]; then
        safe-notify "Successful command" "$*"
    else
        safe-notify "Error with command" "$*"
    fi

    beep
    return "$status"
}

