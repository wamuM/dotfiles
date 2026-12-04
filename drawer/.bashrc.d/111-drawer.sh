#!/usr/bin/env bash
# Refactored with Gemini

: "${DRAWER_DIR:=$HOME/.drawer}"
: "${DRAWER_META_FILE:=.drawer-meta}"


# ------------------------------------------------------------------------------
# FZF PREVIEW HELPER
# ------------------------------------------------------------------------------
drawer_preview() {
    local dir="$1"
    local meta="${DRAWER_META_FILE:-.drawer-meta}"
    local found=0
    local f=""

    shopt -s nullglob dotglob
    for f in "$dir"/*; do
        [ "${f##*/}" = "$meta" ] && continue
        found=1
        printf '%s  %s\n' "$(stat -c '%.16y' "$f")" "${f##*/}"
    done
    shopt -u nullglob dotglob

    if [ "$found" -eq 0 ]; then
        echo "(empty)"
    fi
}


drawer() {
    local DRAWERS_SUBDIR="$DRAWER_DIR/drawers"
    local TITLES_SUBDIR="$DRAWER_DIR/titles"

    local command="${1:-help}"
    local drawers=()
    local drawer=""
    local active_drawer=""
    local choice=""
    local answer=""
    local count=0
    local total=0
    local item=""
    local resolved=""
    local title=""
    local new_title=""
    local content_count=0

    mkdir -p "$DRAWERS_SUBDIR" "$TITLES_SUBDIR"


    # --------------------------------------------------------------------------
    # VALIDATE TITLE (No slashes, no duplicates in ./titles/)
    # --------------------------------------------------------------------------
    drawer_validate_title() {
        local candidate="$1"
        local current_title="${2:-}"

        if [ -z "$candidate" ]; then
            echo "Title cannot be empty."
            return 1
        fi

        if [[ "$candidate" == *"/"* ]]; then
            echo "Title cannot contain '/' characters."
            return 1
        fi

        if [ "$candidate" = "." ] || [ "$candidate" = ".." ]; then
            echo "Invalid title: $candidate"
            return 1
        fi

        # Allow keeping the same title during an edit, otherwise block duplicates
        if [ "$candidate" != "$current_title" ] && { [ -e "$TITLES_SUBDIR/$candidate" ] || [ -L "$TITLES_SUBDIR/$candidate" ]; }; then
            echo "A drawer titled '$candidate' already exists."
            return 1
        fi

        return 0
    }


    # --------------------------------------------------------------------------
    # GENERATE UNIQUE DEFAULT TITLE
    # --------------------------------------------------------------------------
    drawer_default_title() {
        local n=1
        while [ -e "$TITLES_SUBDIR/Untitled-$n" ] || [ -L "$TITLES_SUBDIR/Untitled-$n" ]; do
            n=$((n + 1))
        done
        printf 'Untitled-%d' "$n"
    }


    # --------------------------------------------------------------------------
    # READ DRAWER TITLE
    # --------------------------------------------------------------------------
    drawer_read_title() {
        local path="$1"
        title=""

        if [ -f "$path/$DRAWER_META_FILE" ]; then
            title=$(cat "$path/$DRAWER_META_FILE")
        fi

        # Fallback: find symlink in ./titles/ pointing to this drawer
        if [ -z "$title" ]; then
            local link=""
            local target_real=""
            local path_real=""
            path_real=$(readlink -f "$path" 2>/dev/null)

            shopt -s nullglob dotglob
            for link in "$TITLES_SUBDIR"/*; do
                target_real=$(readlink -f "$link" 2>/dev/null)
                if [ "$target_real" = "$path_real" ]; then
                    title=$(basename "$link")
                    break
                fi
            done
            shopt -u nullglob dotglob
        fi

        [ -z "$title" ] && title="Untitled"
    }


    # --------------------------------------------------------------------------
    # WRITE DRAWER TITLE & SYNC SYMLINK IN ./titles/
    # --------------------------------------------------------------------------
    drawer_set_title() {
        local path="$1"
        local old_title="$2"
        local next_title="$3"
        local drawer_basename=""

        drawer_basename=$(basename "$path")

        if [ -n "$old_title" ] && [ -L "$TITLES_SUBDIR/$old_title" ]; then
            rm -f -- "$TITLES_SUBDIR/$old_title"
        fi

        printf '%s\n' "$next_title" > "$path/$DRAWER_META_FILE"
        ln -sfn "../drawers/$drawer_basename" "$TITLES_SUBDIR/$next_title"
    }


    # --------------------------------------------------------------------------
    # COLLECT ALL DRAWERS
    # --------------------------------------------------------------------------
    drawer_load_all() {
        mapfile -t drawers < <(
            find "$DRAWERS_SUBDIR" \
                -maxdepth 1 \
                -mindepth 1 \
                -type d \
                -name "drawer-*" \
                -print 2>/dev/null |
                sort -r
        )
        total="${#drawers[@]}"
    }


    # --------------------------------------------------------------------------
    # PICK TITLE VIA FZF
    # --------------------------------------------------------------------------
    drawer_pick_title() {
        local prompt_text="${1:-Select drawer > }"

        if ! command -v fzf >/dev/null 2>&1; then
            echo "fzf is required for interactive selection."
            return 1
        fi

        local titles_list=()
        shopt -s nullglob dotglob
        for item in "$TITLES_SUBDIR"/*; do
            if [ -L "$item" ] && [ -d "$item" ]; then
                titles_list+=("$(basename "$item")")
            fi
        done
        shopt -u nullglob dotglob

        if [ "${#titles_list[@]}" -eq 0 ]; then
            echo "No drawers found. Create one with: drawer new <title>"
            return 1
        fi

        printf '%s\n' "${titles_list[@]}" |
            sort |
            fzf --prompt="$prompt_text" \
                --height=40% \
                --reverse \
                --border \
                --preview="drawer_preview '$TITLES_SUBDIR/'{}"
    }


    # --------------------------------------------------------------------------
    # RESOLVE DRAWER BY TITLE (or fzf if omitted)
    # --------------------------------------------------------------------------
    drawer_resolve_title() {
        local query="$1"
        local prompt_text="${2:-Select drawer > }"

        if [ -z "$query" ]; then
            query=$(drawer_pick_title "$prompt_text") || return 1
            [ -z "$query" ] && return 1
        fi

        if [ -L "$TITLES_SUBDIR/$query" ] && [ -d "$TITLES_SUBDIR/$query" ]; then
            title="$query"
            resolved=$(readlink -f "$TITLES_SUBDIR/$query")
            return 0
        fi

        echo "Drawer not found: $query"
        return 1
    }


    # --------------------------------------------------------------------------
    # LINK ~/Desktop TO DRAWER & CD INTO IT
    # --------------------------------------------------------------------------
    drawer_activate() {
        local target_dir="$1"
        local target_title="$2"

        # Protect a non-symlink ~/Desktop if it already contains files
        if [ -e "$HOME/Desktop" ] && [ ! -L "$HOME/Desktop" ]; then
            if [ -d "$HOME/Desktop" ]; then
                shopt -s nullglob dotglob
                local desktop_items=("$HOME/Desktop"/*)
                shopt -u nullglob dotglob

                if [ "${#desktop_items[@]}" -gt 0 ]; then
                    echo "Refusing to overwrite ~/Desktop because it is a real directory with files."
                    echo "Move its contents into a drawer first, then remove ~/Desktop."
                    return 1
                fi
                rmdir "$HOME/Desktop" || return 1
            else
                echo "Refusing to overwrite ~/Desktop (not a directory or symlink)."
                return 1
            fi
        fi

        ln -sfn "$target_dir" "$HOME/Desktop"
        cd "$HOME/Desktop" || return 1
        echo "Switched Desktop to: $target_title"
    }


    case "$command" in

        # ----------------------------------------------------------------------
        # NEW
        # ----------------------------------------------------------------------
        new|n)
            local stamp=""
            shift
            title="$*"

            if [ -z "$title" ]; then
                title=$(drawer_default_title)
            else
                if ! drawer_validate_title "$title"; then
                    return 1
                fi
            fi

            stamp=$(date +"%Y-%m-%d_%H-%M-%S-%3N")
            drawer="$DRAWERS_SUBDIR/drawer-${stamp}_${RANDOM}"

            mkdir -p "$drawer"
            drawer_set_title "$drawer" "" "$title"

            echo "Created drawer '$title'"
            drawer_activate "$drawer" "$title"
            ;;


        # ----------------------------------------------------------------------
        # OPEN
        # ----------------------------------------------------------------------
        open|o)
            shift
            if ! drawer_resolve_title "$*" "Open drawer > "; then
                return 1
            fi

            drawer_activate "$resolved" "$title"
            ;;


        # ----------------------------------------------------------------------
        # LIST
        # ----------------------------------------------------------------------
        list|l)
            drawer_load_all

            if [ "$total" -eq 0 ]; then
                echo "No drawers found."
                return
            fi

            if [ -L "$HOME/Desktop" ]; then
                active_drawer=$(readlink -f "$HOME/Desktop" 2>/dev/null)
            fi

            echo "Drawers:"
            echo

            for drawer in "${drawers[@]}"; do
                drawer_read_title "$drawer"

                if [ -n "$active_drawer" ] && [ "$(readlink -f "$drawer")" = "$active_drawer" ]; then
                    printf '  * %s (active)\n' "$title"
                else
                    printf '    %s\n' "$title"
                fi
            done
            ;;


        # ----------------------------------------------------------------------
        # EDIT
        # ----------------------------------------------------------------------
        edit|e)
            shift
            local target_title="${1:-}"
            new_title="${2:-}"

            if ! drawer_resolve_title "$target_title" "Edit drawer > "; then
                return 1
            fi

            if [ -z "$new_title" ]; then
                echo "Current title: $title"
                read -r -p "New title: " new_title
            fi

            if [ -z "$new_title" ] || [ "$new_title" = "$title" ]; then
                echo "Title unchanged."
                return 0
            fi

            if ! drawer_validate_title "$new_title" "$title"; then
                return 1
            fi

            drawer_set_title "$resolved" "$title" "$new_title"

            echo "Title updated:"
            echo "  $title -> $new_title"
            ;;


        # ----------------------------------------------------------------------
        # REMOVE
        # ----------------------------------------------------------------------
        remove|rm)
            shift
            if ! drawer_resolve_title "$*" "Remove drawer > "; then
                return 1
            fi

            echo "Remove drawer:"
            echo "  $title"
            echo
            echo "Contents:"

            shopt -s nullglob dotglob
            count=0
            for item in "$resolved"/*; do
                if [ "$(basename "$item")" = "$DRAWER_META_FILE" ]; then
                    continue
                fi
                count=$((count + 1))
                printf '  %s\n' "$(basename "$item")"
            done
            shopt -u nullglob dotglob

            if [ "$count" -eq 0 ]; then
                echo "  (empty)"
            fi

            echo
            read -r -p "Permanently remove this drawer? [y/N] " answer

            case "$answer" in
                y|Y|yes|YES)
                    local resolved_real=""
                    resolved_real=$(readlink -f "$resolved" 2>/dev/null)

                    rm -rf -- "$resolved"
                    rm -f -- "$TITLES_SUBDIR/$title"

                    # If ~/Desktop pointed to the removed drawer, unlink it
                    if [ -L "$HOME/Desktop" ]; then
                        if [ "$(readlink -f "$HOME/Desktop" 2>/dev/null)" = "$resolved_real" ]; then
                            rm -f "$HOME/Desktop"
                            echo "Unlinked ~/Desktop (removed active drawer)."
                        fi
                    fi

                    echo "Removed drawer."
                    ;;

                *)
                    echo "Cancelled."
                    ;;
            esac
            ;;


        # ----------------------------------------------------------------------
        # CLEAN
        # ----------------------------------------------------------------------
        clean|c)
            drawer_load_all

            if [ "$total" -eq 0 ]; then
                echo "No drawers found."
                return
            fi

            echo "The following drawers will be removed:"
            echo

            for drawer in "${drawers[@]}"; do
                drawer_read_title "$drawer"
                echo "  $title"
            done

            echo
            read -r -p "Remove ALL drawers permanently? [y/N] " answer

            case "$answer" in
                y|Y|yes|YES)
                    for drawer in "${drawers[@]}"; do
                        rm -rf -- "$drawer"
                    done

                    shopt -s nullglob dotglob
                    rm -f -- "$TITLES_SUBDIR"/*
                    shopt -u nullglob dotglob

                    if [ -L "$HOME/Desktop" ]; then
                        rm -f "$HOME/Desktop"
                    fi

                    echo "All drawers removed."
                    ;;

                *)
                    echo "Cancelled."
                    ;;
            esac
            ;;


        # ----------------------------------------------------------------------
        # TIDY
        # ----------------------------------------------------------------------
        tidy|t)
            drawer_load_all

            if [ "$total" -eq 0 ]; then
                echo "No drawers found."
                return
            fi

            count=0
            local status_msg=""

            for drawer in "${drawers[@]}"; do
                count=$((count + 1))
                drawer_read_title "$drawer"
                status_msg=""

                while true; do
                    clear
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo "Drawer $count/$total"
                    echo "Title: $title"
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo
                    echo "Contents:"

                    shopt -s nullglob dotglob
                    content_count=0
                    for item in "$drawer"/*; do
                        if [ "$(basename "$item")" = "$DRAWER_META_FILE" ]; then
                            continue
                        fi
                        content_count=$((content_count + 1))
                        printf '  %s\n' "$(basename "$item")"
                    done
                    shopt -u nullglob dotglob

                    if [ "$content_count" -eq 0 ]; then
                        echo "  (empty)"
                    fi

                    if [ -n "$status_msg" ]; then
                        echo
                        echo ">> $status_msg"
                        status_msg=""
                    fi

                    echo
                    echo "  [o] Open (switch Desktop)"
                    echo "  [e] Edit title"
                    echo "  [s] Skip"
                    echo "  [r] Remove"
                    echo "  [q] Quit"
                    echo

                    read -r -p "> " choice

                    case "$choice" in
                        o|O|open)
                            if drawer_activate "$drawer" "$title"; then
                                status_msg="Opened '$title' (~/Desktop linked)"
                            else
                                status_msg="Failed to link ~/Desktop"
                            fi
                            ;;

                        e|E|edit)
                            echo
                            echo "Current title: $title"
                            read -r -p "New title: " new_title

                            if [ -z "$new_title" ] || [ "$new_title" = "$title" ]; then
                                status_msg="Title unchanged."
                            elif ! drawer_validate_title "$new_title" "$title"; then
                                status_msg="Error: Title invalid or already exists."
                            else
                                drawer_set_title "$drawer" "$title" "$new_title"
                                title="$new_title"
                                status_msg="Renamed to '$title'."
                            fi
                            ;;

                        s|S|skip|"")
                            break
                            ;;

                        r|R|remove)
                            echo
                            read -r -p "Permanently remove '$title'? [y/N] " answer

                            case "$answer" in
                                y|Y|yes|YES)
                                    local drawer_real=""
                                    drawer_real=$(readlink -f "$drawer" 2>/dev/null)

                                    rm -rf -- "$drawer"
                                    rm -f -- "$TITLES_SUBDIR/$title"

                                    if [ -L "$HOME/Desktop" ] && [ "$(readlink -f "$HOME/Desktop" 2>/dev/null)" = "$drawer_real" ]; then
                                        rm -f "$HOME/Desktop"
                                    fi
                                    break
                                    ;;

                                *)
                                    status_msg="Removal cancelled."
                                    ;;
                            esac
                            ;;

                        q|Q|quit)
                            clear
                            echo "Tidy stopped."
                            return 0
                            ;;

                        *)
                            status_msg="Invalid choice. Choose o, e, s, r, or q."
                            ;;
                    esac
                done
            done

            clear
            echo "Tidy complete."
            ;;


        # ----------------------------------------------------------------------
        # DESKTOP
        # ----------------------------------------------------------------------
        desktop|d)
            cd "$HOME/Desktop" || return 1
            ;;


        # ----------------------------------------------------------------------
        # HELP
        # ----------------------------------------------------------------------
        h|help|"")
            cat <<EOF
Usage:
  drawer new [title]                  Create a new drawer and switch Desktop to it
  drawer open [title]                 Open a drawer (uses fzf if omitted)
  drawer list                         List all drawer titles
  drawer edit [title] [new_title]     Edit a drawer's title (uses fzf/prompt if omitted)
  drawer remove [title]               Permanently remove a drawer (uses fzf if omitted)
  drawer clean                        Remove all drawers
  drawer tidy                         Interactively review drawers one by one
  drawer desktop                      Go to ~/Desktop
  drawer help                         Show this message

Examples:
  drawer new "Client project"
  drawer open
  drawer open "Client project"
  drawer edit "Client project" "Archived client"
  drawer edit "Client project"
  drawer edit
  drawer remove

Environment:
  DRAWER_DIR                          Storage location (default: ~/.drawer)
  DRAWER_META_FILE                    Metadata filename (default: .drawer-meta)
EOF
            ;;


        # ----------------------------------------------------------------------
        # UNKNOWN
        # ----------------------------------------------------------------------
        *)
            echo "Unknown command: $command"
            echo
            echo "Run 'drawer help' for usage."
            return 1
            ;;
    esac
}


# ------------------------------------------------------------------------------
# BASH COMPLETION
# ------------------------------------------------------------------------------
_drawer_complete() {
    local cur cmd
    cur="${COMP_WORDS[COMP_CWORD]}"

    local drawer_dir="${DRAWER_DIR:-$HOME/.drawer}"
    local titles_dir="$drawer_dir/titles"
    local subcommands="new open list edit remove clean tidy desktop help"

    if [ "$COMP_CWORD" -eq 1 ]; then
        COMPREPLY=($(compgen -W "$subcommands" -- "$cur"))
        return 0
    fi

    cmd="${COMP_WORDS[1]}"

    if [ "$COMP_CWORD" -eq 2 ]; then
        case "$cmd" in
            open|o|edit|e|remove|rm)
                if [ -d "$titles_dir" ]; then
                    local titles=()
                    local item=""
                    shopt -s nullglob dotglob
                    for item in "$titles_dir"/*; do
                        if [ -L "$item" ] && [ -d "$item" ]; then
                            titles+=("$(basename "$item")")
                        fi
                    done
                    shopt -u nullglob dotglob

                    local IFS=$'\n'
                    COMPREPLY=($(compgen -W "${titles[*]}" -- "$cur"))
                fi
                ;;
        esac
    fi

    return 0
}


# ------------------------------------------------------------------------------
# BASH PROMPT HELPER
# ------------------------------------------------------------------------------
_active_drawer() {
    case "$PWD" in
        "$HOME/Desktop"|"$HOME/Desktop"/*)
            local meta="$HOME/Desktop/${DRAWER_META_FILE:-.drawer-meta}"
            if [ -L "$HOME/Desktop" ] && [ -f "$meta" ]; then
                printf '[%s] ' "$(<"$meta")"
            fi
            ;;
    esac
}


export -f drawer
export -f drawer_preview
alias "d=drawer"
complete -F _drawer_complete drawer
complete -F _drawer_complete d

case "$PS1" in
    *'$(_active_drawer)'*) ;;
    *) PS1="\$(_active_drawer)$PS1" ;;
esac
