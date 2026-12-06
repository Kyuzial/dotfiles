#!/usr/bin/env bash
# apply.sh — install config symlinks, then commit & push the repo.
#
# Usage:
#   ./apply.sh                     # apply symlinks, commit & push (auto message)
#   ./apply.sh "my message"        # same, with a custom commit message
#   ./apply.sh --no-push           # apply + commit only, skip the push
#   ./apply.sh --no-push "msg"     # apply + commit only, with a custom message
#   ./apply.sh -h | --help         # show this usage and exit
#   ./apply.sh -- "-msg with dash" # "--" ends option parsing
#
# Options are recognised anywhere before "--"; the first non-flag argument is
# the commit message. Any other flag is rejected.
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"

: "${HOME:?✗ HOME is not set}"

# ---------------------------------------------------------------------------
# Config symlinks. Add a link with one add_link call: target then link path.
# No in-band separator is used, so any path character is safe.
# ---------------------------------------------------------------------------
TARGETS=()
LINK_PATHS=()

add_link() {
    TARGETS+=("$1")
    LINK_PATHS+=("$2")
}

add_link "${REPO}/config/hyprland" "${HOME}/.config/hypr"
add_link "${REPO}/config/waybar" "${HOME}/.config/waybar"
add_link "${REPO}/config/mpv" "${HOME}/.config/mpv"
add_link "${REPO}/config/kitty" "${HOME}/.config/kitty"
add_link "${REPO}/config/rofi" "${HOME}/.config/rofi"
add_link "${REPO}/config/dunst" "${HOME}/.config/dunst"
add_link "${REPO}/config/environment.d" "${HOME}/.config/environment.d"
add_link "${REPO}/config/zsh/zshrc" "${HOME}/.zshrc"
add_link "${REPO}/config/zsh/zprofile" "${HOME}/.zprofile"
add_link "${REPO}/config/zsh/zshenv" "${HOME}/.zshenv"
add_link "${REPO}/config/gnupg/gpg-agent.conf" "${HOME}/.gnupg/gpg-agent.conf"
add_link "${REPO}/config/gitconfig" "${HOME}/.gitconfig"
add_link "${REPO}/config/btop/btop.conf" "${HOME}/.config/btop/btop.conf"
add_link "${REPO}/config/htop/htoprc" "${HOME}/.config/htop/htoprc"

if (( ${#TARGETS[@]} != ${#LINK_PATHS[@]} )); then
    echo "✗ internal error: TARGETS and LINK_PATHS differ in length" >&2
    exit 1
fi

usage() {
    cat <<'EOF'
Usage: ./apply.sh [--no-push] [-h|--help] [--] [commit message]

Install the config symlinks into $HOME, then commit the repo and sync it
with the remote (pull --rebase, push).

Options:
  --no-push    commit locally, but do not pull or push
  -h, --help   show this help and exit
  --           end option parsing (a message may then begin with "-")
EOF
}

apply_links() {
    local i j target link parent parent_ok seen_parent norm_i norm_j
    local conflicts=0 parents_failed=0 applied=0 earlier_dup=0
    local failed_parents=()

    # Pre-flight: duplicate link paths would silently overwrite each other.
    # Paths are compared after lexical normalisation, so an alias such as
    # ~/.config/../.config/hypr cannot slip past an exact-string check.
    for (( i = 0; i < ${#LINK_PATHS[@]}; i++ )); do
        norm_i="$(realpath -ms -- "${LINK_PATHS[i]}" 2>/dev/null || printf '%s' "${LINK_PATHS[i]}")"

        earlier_dup=0
        for (( j = 0; j < i; j++ )); do
            norm_j="$(realpath -ms -- "${LINK_PATHS[j]}" 2>/dev/null || printf '%s' "${LINK_PATHS[j]}")"
            if [[ "$norm_i" == "$norm_j" ]]; then
                earlier_dup=1
                break
            fi
        done
        if (( earlier_dup )); then
            continue
        fi

        for (( j = i + 1; j < ${#LINK_PATHS[@]}; j++ )); do
            norm_j="$(realpath -ms -- "${LINK_PATHS[j]}" 2>/dev/null || printf '%s' "${LINK_PATHS[j]}")"
            if [[ "$norm_i" == "$norm_j" ]]; then
                echo "✗ duplicate link path: ${LINK_PATHS[j]} (same as ${LINK_PATHS[i]})" >&2
                conflicts=$((conflicts + 1))
            fi
        done
    done

    # Pre-flight: report every existing non-symlink before touching any link.
    for (( i = 0; i < ${#TARGETS[@]}; i++ )); do
        target="${TARGETS[i]}"
        link="${LINK_PATHS[i]}"

        if [[ ! -e "$target" ]]; then
            continue
        fi

        if [[ ! -L "$link" && -e "$link" ]]; then
            echo "✗ $link exists and is not a symlink — move it aside first:" >&2
            echo "    mv $link $link.bak" >&2
            conflicts=$((conflicts + 1))
        fi
    done

    if (( conflicts > 0 )); then
        echo "✗ $conflicts conflict(s) found — no links were changed" >&2
        exit 1
    fi

    # Pre-flight: make sure every needed parent directory is usable, so a bad
    # parent cannot abort after some links were already made. A parent that
    # exists but is not writable would let `ln` fail halfway through, so it
    # counts as unusable too — unless the link is already correct and needs
    # no write at all.
    for (( i = 0; i < ${#TARGETS[@]}; i++ )); do
        target="${TARGETS[i]}"
        link="${LINK_PATHS[i]}"

        if [[ ! -e "$target" ]]; then
            continue
        fi

        parent="$(dirname "$link")"
        parent_ok=1
        if ! mkdir -p "$parent" 2>/dev/null || [[ ! -d "$parent" ]]; then
            parent_ok=0
        elif [[ ! -L "$link" || "$(readlink "$link")" != "$target" ]] \
            && [[ ! -w "$parent" || ! -x "$parent" ]]; then
            parent_ok=0
        fi

        if (( ! parent_ok )); then
            seen_parent=0
            for (( j = 0; j < ${#failed_parents[@]}; j++ )); do
                if [[ "${failed_parents[j]}" == "$parent" ]]; then
                    seen_parent=1
                    break
                fi
            done
            if (( ! seen_parent )); then
                failed_parents+=("$parent")
                echo "✗ cannot create or write to parent directory $parent" >&2
                parents_failed=$((parents_failed + 1))
            fi
        fi
    done

    if (( parents_failed > 0 )); then
        echo "✗ $parents_failed parent directory(ies) unusable — no links were created" >&2
        exit 1
    fi

    for (( i = 0; i < ${#TARGETS[@]}; i++ )); do
        target="${TARGETS[i]}"
        link="${LINK_PATHS[i]}"

        if [[ ! -e "$target" ]]; then
            echo "✗ target $target does not exist, skipping" >&2
            continue
        fi

        if [[ -L "$link" ]]; then
            if [[ "$(readlink "$link")" == "$target" ]]; then
                echo "✓ $link (already linked)"
            else
                if ! ln -sfn "$target" "$link"; then
                    echo "✗ failed to link $link — $applied of ${#TARGETS[@]} entries were applied before this failure" >&2
                    exit 1
                fi
                echo "↻ $link repointed → $target"
                applied=$((applied + 1))
            fi
        else
            if ! ln -s "$target" "$link"; then
                echo "✗ failed to link $link — $applied of ${#TARGETS[@]} entries were applied before this failure" >&2
                exit 1
            fi
            echo "+ $link → $target"
            applied=$((applied + 1))
        fi
    done
}

# ---------------------------------------------------------------------------
# Command line: scan every argument before touching any link.
# ---------------------------------------------------------------------------
PUSH=1
MSG=""

parse_args() {
    local arg have_msg=0 end_of_opts=0

    for arg in "$@"; do
        if (( end_of_opts )); then
            if (( have_msg )); then
                echo "✗ unexpected argument: $arg" >&2
                usage >&2
                exit 2
            fi
            MSG="$arg"
            have_msg=1
            continue
        fi

        case "$arg" in
            --)
                end_of_opts=1
                ;;
            --no-push)
                PUSH=0
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            -*)
                echo "✗ unknown option: $arg" >&2
                usage >&2
                exit 2
                ;;
            *)
                if (( have_msg )); then
                    echo "✗ unexpected argument: $arg" >&2
                    usage >&2
                    exit 2
                fi
                MSG="$arg"
                have_msg=1
                ;;
        esac
    done
}

# ---------------------------------------------------------------------------
# Git: commit & push
# ---------------------------------------------------------------------------
sync_git() {
    local msg committed=0 git_dir leftovers unsafe=0
    msg="${MSG:-Dotfiles update $(date '+%Y-%m-%d %H:%M')}"

    cd "$REPO"

    git_dir="$(git rev-parse --git-dir)"
    [[ "$git_dir" == /* ]] || git_dir="$PWD/$git_dir"
    if [[ -d "$git_dir/rebase-merge" || -d "$git_dir/rebase-apply" ]]; then
        echo "✗ rebase in progress in $REPO — resolve it or run 'git rebase --abort' first" >&2
        unsafe=1
    fi
    if [[ -f "$git_dir/MERGE_HEAD" ]]; then
        echo "✗ merge in progress in $REPO — resolve it or run 'git merge --abort' first" >&2
        unsafe=1
    fi
    if [[ -f "$git_dir/CHERRY_PICK_HEAD" ]]; then
        echo "✗ cherry-pick in progress in $REPO — resolve it or run 'git cherry-pick --abort' first" >&2
        unsafe=1
    fi
    if [[ -f "$git_dir/REVERT_HEAD" ]]; then
        echo "✗ revert in progress in $REPO — resolve it or run 'git revert --abort' first" >&2
        unsafe=1
    fi
    if [[ -n "$(git ls-files --unmerged)" ]]; then
        echo "✗ unresolved conflicts in $REPO (git ls-files --unmerged is not empty)" >&2
        echo "  resolve them or abort with 'git merge --abort', 'git rebase --abort', 'git cherry-pick --abort' or 'git revert --abort'" >&2
        unsafe=1
    fi
    if (( unsafe )); then
        echo "✗ refusing to stage or commit with an operation in progress" >&2
        exit 1
    fi

    # Stage tracked changes plus new files under config/ only, so stray
    # files (secrets, scratch files) elsewhere in the repo stay uncommitted.
    git add -u
    if [[ -d config ]]; then
        git add -- config/
    fi

    leftovers="$(git status --porcelain | awk 'substr($0, 1, 2) == "??" || substr($0, 2, 1) != " "')"
    if [[ -n "$leftovers" ]]; then
        echo "⚠ left out of this commit (unstaged changes or untracked files outside config/):" >&2
        printf '%s\n' "$leftovers" | sed 's/^/    /' >&2
    fi

    if git diff --cached --quiet; then
        echo "✓ nothing to commit"
    else
        git commit -m "$msg"
        echo "✓ committed: $msg"
        committed=1
    fi

    if (( PUSH )); then
        if ! git pull --rebase --autostash; then
            if (( committed )); then
                echo "✗ pull failed — commit '$msg' exists locally but was NOT pushed" >&2
            else
                echo "✗ pull failed — local commits were NOT pushed" >&2
            fi
            exit 1
        fi
        if ! git push; then
            if (( committed )); then
                echo "✗ push failed — commit '$msg' exists locally but was NOT pushed" >&2
            else
                echo "✗ push failed — local commits were NOT pushed" >&2
            fi
            exit 1
        fi
        if (( committed )); then
            echo "✓ pushed: $msg"
        else
            echo "✓ synced (nothing to commit)"
        fi
    fi
}

parse_args "$@"
apply_links
sync_git
