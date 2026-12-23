# Show the Git branch in the Powerlevel10k prompt for worktrees created by Git for Windows.
#
# Such worktrees are linked with Windows paths ("gitdir: C:/..."), which gitstatusd (Linux)
# cannot resolve. For them only, build a small mirror gitdir in ~/.cache, made of symlinks to
# the real files, and point the *unexported* GIT_DIR parameter at it: Powerlevel10k reads it
# from the shell, while child processes (git, editors, agents...) never see it.
# The repositories and worktrees are never written to.

typeset -g _wsl_wt_gitdir=

_wsl_wt_update() {
  emulate -L zsh
  # Leave a GIT_DIR set by the user alone.
  [[ -n $GIT_DIR && $GIT_DIR != $_wsl_wt_gitdir ]] && return 0
  [[ -n $_wsl_wt_gitdir ]] && unset GIT_DIR
  _wsl_wt_gitdir=

  local top=${PWD:A} line admin common mirror f
  [[ $top == /mnt/[a-z]/* ]] || return 0
  until [[ -e $top/.git ]]; do
    top=${top:h}
    [[ $top == /mnt/[a-z]/* ]] || return 0
  done
  [[ -f $top/.git ]] || return 0

  IFS= read -r line <$top/.git
  line=${${line%$'\r'}#gitdir: }
  [[ $line == [A-Za-z]:[/\\]* ]] || return 0
  admin=/mnt/${(L)line[1]}${${line[3,-1]}//\\//}
  [[ -r $admin/HEAD && -r $admin/commondir ]] || return 0
  IFS= read -r common <$admin/commondir
  common=${common%$'\r'}
  case $common in
    [A-Za-z]:[/\\]*) common=/mnt/${(L)common[1]}${${common[3,-1]}//\\//};;
    /*) ;;
    *) common=$admin/$common;;
  esac
  common=${common:A}

  mirror=${XDG_CACHE_HOME:-$HOME/.cache}/wsl-worktree-prompt/${admin//\//%}
  if [[ ! -r $mirror/gitdir || "$(<$mirror/gitdir)" != $top/.git ||
        ! -r $mirror/commondir || "$(<$mirror/commondir)" != $common ]]; then
    command mkdir -p -- $mirror || return 0
    # Links to files that don't exist yet are fine: they become valid during a merge, rebase...
    for f in HEAD index config.worktree logs info ORIG_HEAD MERGE_HEAD REVERT_HEAD \
             CHERRY_PICK_HEAD BISECT_LOG rebase-merge rebase-apply; do
      command ln -sfn -- $admin/$f $mirror/$f || return 0
    done
    print -r -- $common >|$mirror/commondir
    print -r -- $top/.git >|$mirror/gitdir
  fi

  _wsl_wt_gitdir=$mirror
  typeset -g GIT_DIR=$mirror
}

autoload -Uz add-zsh-hook
add-zsh-hook chpwd _wsl_wt_update
_wsl_wt_update
