# Edit config files

vff() {
    local p="${1:-.}"
    local query="${2:-}"
    local file

    file=$(cd "$p" && fzf --query="$query")
    local status=$?

    if (( $status != 0 )); then
        echo "fzf cancelled or failed (exit $status)"
        return "$status"
    fi

    nvim "$p/$file"
}

alias vf="vff ."
alias vne="vff ~/.config/nvim/"
