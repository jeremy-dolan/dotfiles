# jd's zshrc for Linux/Darwin
# use .zshrc.local for per-host config

###################################################################################################
# zsh meta-config
# (1) enable hooks, e.g., for adding discrete precmd functions instead of one big precmd()
#     precmd functions are executed before each command prompt
#     `typeset precmd_functions` will list registered functions
#     on macOS, /etc/zshrc_Apple_Terminal also registers a precmd for titlebar updating
autoload -Uz add-zsh-hook # general note, for autoload, always -Uz when loading from system library

# (2) `help` for builtins on the command line
(( ${+aliases[run-help]} )) && unalias run-help  # some systems alias it to `man`
autoload -Uz run-help
HELPDIR=/usr/share/zsh/"${ZSH_VERSION}"/help
alias help=run-help

# (3) PATH and function PATH
#     `typeset -U` makes them unique-valued (-U), to prevent duplicates
#     Note: lowercase path/fpath are zsh's array view of the same value
#     we prepend to the lists, so that local versions win over system
typeset -U PATH path FPATH fpath
[[ -d ~/.local/bin ]]       &&  path=(~/.local/bin $path)
[[ -d ~/.zsh/completions ]] && fpath=(~/.zsh/completions $fpath)
# (brew, terminal-tools, and git-tools will further prepend)

# (4) Not meta, just misc
bindkey -e          # emacs mode explicitly (EDITOR=vim below, which makes subshells use vi keymap)
unsetopt bg_nice    # we are multicore; don't drop background jobs to a lower scheduling priority
unsetopt beep       # shhhh
uname_s=`uname -s`  # for conditioning on Linux vs. Darwin. TODO: parse $OSTYPE to save a fork?


###################################################################################################
# brew package manager
if [[ $uname_s == "Darwin" ]]; then
    if [[ -x /opt/homebrew/bin/brew ]]; then
        # let brew set the env vars it wants
        eval "$(/opt/homebrew/bin/brew shellenv)"
    else
        print -u2 "zshrc: Notice: Homebrew not found"
    fi
fi

###################################################################################################
# terminal-tools and git-tools
#
# Load my terminal-tools and git-tools if they are installed (or warn that they aren't)
# Helper install functions clone missing repos and load them into the current shell
# check-tools reports whether each is installed and current with upstream

load-toolset() {
    local name=$1
    local tools_path=~/.local/share/$name

    if [[ -d $tools_path/bin ]]; then
        path=($tools_path/bin $path)
    else
        print -u2 "zshrc: Notice: $name not found (consider \`install-$name\`)"
        return 1
    fi

    if [[ -d $tools_path/completions/zsh ]]; then
        fpath=($tools_path/completions/zsh $fpath)
    fi
}

install-toolset() {
    if (( $# != 2 )) || [[ -z $1 || -z $2 ]]; then
        print -u2 "usage: install-toolset <name> <repo-url>"
        return 2
    fi

    local name=$1 repo=$2
    local tools_path=~/.local/share/$name

    if [[ -e $tools_path || -L $tools_path ]]; then
        print -u2 "$tools_path already exists"
        return 1
    fi

    autoload -Uz compinit
    mkdir -p "${tools_path:h}" &&
        git clone "$repo" "$tools_path" &&
        git -C "$tools_path" remote set-url --push origin CLONE_ONLY &&
        load-toolset "$name" &&
        compinit &&
        print -r -- "Successfully installed to \"$tools_path\""
}

install-terminal-tools() {
    install-toolset terminal-tools \
        https://github.com/jeremy-dolan/terminal-tools.git
}

install-git-tools() {
    install-toolset git-tools \
        https://github.com/jeremy-dolan/git-tools.git
}

# Report one line on whether a toolset is installed and in sync with upstream.
# Read-only: never fetches; asks the remote via ls-remote and, for the
# commit count, GitHub's compare API. Returns 1 if it isn't current.
check-toolset() {
    local name=$1
    local dir=~/.local/share/$name
    local upstream remote_ref out local_sha remote_sha detail
    local state hint url slug json behind ahead rc=0
    local -a match mbegin mend

    if [[ ! -e $dir ]]; then
        printf '%-15s %s\n' $name "not installed — run install-$name"
        return 1
    fi
    if ! local_sha=$(git -C $dir rev-parse -q --verify HEAD 2>/dev/null); then
        printf '%-15s %s\n' $name "${(D)dir} exists but isn't a git repo"
        return 1
    fi

    # local-only facts
    detail="version from $(git -C $dir log -1 --format=%cr)"
    # --no-optional-locks: don't let status refresh (write) the index
    [[ -n $(git -C $dir --no-optional-locks status --porcelain 2>/dev/null) ]] &&
        detail+=", local changes"

    # upstream tip: tracking branch if there is one, else remote HEAD
    upstream=$(git -C $dir rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null) ||
        upstream=
    remote_ref=${upstream:+refs/heads/${upstream#*/}}
    out=$(GIT_TERMINAL_PROMPT=0 git -C $dir \
            -c http.lowSpeedLimit=1 -c http.lowSpeedTime=10 \
            ls-remote origin ${remote_ref:-HEAD} 2>/dev/null)
    remote_sha=${out%%[[:space:]]*}

    if [[ -z $remote_sha ]]; then
        state="couldn't reach upstream"; rc=1
    elif [[ $remote_sha == $local_sha ]]; then
        state="up to date"
    elif git -C $dir merge-base --is-ancestor $remote_sha HEAD 2>/dev/null; then
        ahead=$(git -C $dir rev-list --count $remote_sha..HEAD)
        state="$ahead commit${${ahead:#1}:+s} ahead of upstream"; rc=1
    else
        url=$(git -C $dir remote get-url origin)
        if [[ $url == (https://github.com/|git@github.com:)* ]]; then
            slug=${${${url#*github.com[:/]}%/}%.git}
            json=$(curl -fsS --max-time 5 \
                "https://api.github.com/repos/$slug/compare/$remote_sha...$local_sha" 2>/dev/null)
            [[ $json =~ '"behind_by": *([0-9]+)' ]] && behind=$match[1]
            [[ $json =~ '"ahead_by": *([0-9]+)' ]] && ahead=$match[1]
        fi
        if (( behind && ahead )); then
            state="diverged from upstream ($behind behind, $ahead ahead)"
        elif (( behind )); then
            state="$behind commit${${behind:#1}:+s} behind"
        else
            state="behind (count unknown)"
        fi
        hint=$'\n    To update: '"git -C ${(D)dir} pull"; rc=1
    fi
    printf '%-15s %s (%s)%s\n' $name $state $detail $hint
    return rc
}

check-tools() {
    local rc=0
    check-toolset terminal-tools || rc=1
    check-toolset git-tools      || rc=1
    return rc
}

load-toolset terminal-tools
load-toolset git-tools


###################################################################################################
# standarize colors
# define these early so anyone can consume

# colors for GNU `ls` and zsh tab completion of files (see "list-colors" below)
LS_COLORS='rs=0'          # reset
LS_COLORS+=':di=96'       # directories: bright cyan
LS_COLORS+=':ln=95'       # symbolic links: bright magenta
LS_COLORS+=':so=91'       # sockets: bright red
LS_COLORS+=':pi=93'       # pipes: bright yellow
LS_COLORS+=':ex=92'       # executable: bright green
LS_COLORS+=':bd=40;33;01' # block devices
LS_COLORS+=':cd=40;33;01' # character devices
LS_COLORS+=':su=37;41'    # setuid
LS_COLORS+=':sg=30;43'    # setgid
LS_COLORS+=':tw=30;42'    # sticky, other-writable directory
LS_COLORS+=':st=37;44'    # sticky directory
LS_COLORS+=':mh=97;01'    # multiple hard links: bright white + bold
LS_COLORS+=':do=01;35'    # doors: bold magenta
LS_COLORS+=':or=40;31;01' # orphaned symlinks
LS_COLORS+=':mi=00'       # orphaned symlink's missing targets: default
LS_COLORS+=':ca=30;41'    # capabilities
LS_COLORS+=':ow=34;42'    # other-writable directory
export LS_COLORS

# colors for BSD/Darwin `ls` (only supports the basic 8 ANSI colors, with or without bold)
# Format: <fg><bg> color pairs, with a–h for codes 30-37/40-47, A-H for bolded, x for default
# Pairs: dir, symlink, socket, pipe, +x, 
if [[ $uname_s == "Darwin" ]]; then
	LSCOLORS='Gx'     # directories: bold cyan
	LSCOLORS+='Fx'    # symlinks: bold magenta
	LSCOLORS+='Bx'    # sockets: bold red
	LSCOLORS+='Dx'    # pipes: bold yellow
	LSCOLORS+='Cx'    # executables: bold green
    # left unset: blockdev, chardev, setuid, setgid, o+w sticky, o-w sticky, empty (uses defaults)
	export LSCOLORS
fi

###################################################################################################
# zsh CLE, including tab completion/glob expansion
# 2026-04-27 - monkey patch _diff_options: case $OSTYPE lacks darwin* branch; fixed in zsh 5.9.1
# 2026-07-27 - combine completion and CLE, move fpath setting to front matter, use $zsh_cache_dir
# https://zsh.sourceforge.io/Doc/Release/Completion-Widgets.html
# https://zsh.sourceforge.io/Doc/Release/Completion-System.html
# https://zsh.sourceforge.io/Doc/Release/Zsh-Modules.html#The-zsh_002fcomplist-Module

# (1) enable completion system
zmodload zsh/complist  # loads mappings for bindkey, below
autoload -Uz compinit  # make sure fpath already includes any custom completion functions
() {
    local cache_dir=${XDG_CACHE_HOME:-$HOME/.cache}/zsh
    [[ -d $cache_dir ]] || mkdir -p -- "$cache_dir"

    compinit -d $cache_dir/zcompdump
    zstyle ':completion:*' cache-path $cache_dir/zcompcache
}

# (2) Repurpose ESC since we are in Emacs mode. Also break out of interactive completion
bindkey -M emacs '\e' send-break
bindkey -M menuselect '\e' send-break
KEYTIMEOUT=10  # the defailt wait of 40 (=400ms) after ESC is sluggish

# (3) remove / from WORDCHARS so ^W deletes logical chunks of paths, not the entire path
WORDCHARS=${WORDCHARS//\/}

# (4) ^X^E edits current command line in $EDITOR (matches bash and Claude Code)
autoload -Uz edit-command-line    # load function
zle -N edit-command-line          # register function as a ZLE widget
bindkey '^X^E' edit-command-line  # bind widget to a key

# zstyle <pattern> <style> <value>,
#    where a <pattern> is a colon-delimited namespace:
#       :completion:<function>:<completer>:<command>:<argument>:<tag>

# interactive completion on double-tab
zstyle ':completion:*' menu select

# group possible completions (by tag name)
zstyle ':completion:*' group-name ''

zstyle ':completion:*:descriptions' format $'%{\e[0;31m%}---- completing %B%d%b%{\e[0m%}'
zstyle ':completion:*:warnings'     format $'%{\e[0;31m%}---- no match for %B%d%b%{\e[0m%}'
zstyle ':completion:*:messages'     format '%B%U---- %d%u%b'

# colorize files the same as `ls`
zstyle ':completion:*:default' list-colors ${(s.:.)LS_COLORS}

# let OpenDocument files qualify as zip archives for completion purposes
zstyle ':completion:*:*:unzip:*:*' file-patterns \
    '%p:archive-files (#i)*.(od?|ot?)(-.):odf-files *(-/):directories'

# use _diff_options from zsh 5.9.1 to fix `diff -u` on macOS 25
# TODO: THIS SHOULD GET INSTALLED DURING DOTFILES SETUP ON DARWIN ONLY
#if [[ $uname_s == "Darwin" ]] ; then
    #curl -fsSL \
    # https://raw.githubusercontent.com/zsh-users/zsh/zsh-5.9.1/Completion/Unix/Type/_diff_options \
    # > ~/.local/share/zsh/site-functions/_diff_options
#fi


###################################################################################################
# zsh history
# 2008-03-17 - must give absolute path for HISTFILE or subshells may leave scattered history files
# 2022-11-28 - history is affected by OS X's session state saving, see /etc/zshrc_Apple_Terminal
# 2026-05-12 - use shared history again, disable macOS session resume system, add hist-[un]sync
HISTFILE=$HOME/.zsh/history
SAVEHIST=10000   # on disk
HISTSIZE=10000   # in memory (must be >= SAVEHIST)

# on macOS, in Apple Terminal.app, /etc/zshrc_Apple_Terminal sets up a session resume system
# it's very clever, but it interacts poorly with a more intuitive shared history, so we opt out
if [[ "$TERM_PROGRAM" == "Apple_Terminal" ]]; then
    SHELL_SESSIONS_DISABLE=1
fi

setopt inc_append_history      # append history to disk immediately, not when the shell exits
#setopt share_history          # live-import from other shells (can pull on-demand with fc -RI)

setopt extended_history        # store start time
setopt hist_ignore_space       # don't add commands that begin with a space
setopt hist_ignore_dups        # don't add if it duplicates the immediately-previous command

setopt hist_verify             # CLE: confirm history expansions before running (sudo !!, cat !$)

alias hist-sync='fc -p $HISTFILE'  # push in-memory history to a stack, load (shared) $HISTFILE
alias hist-unsync='fc -P'          # pop the shell's original history back

## old per-tty histories:
## PTTY=`echo $TTY|sed -e 's/.*\///'`
## HISTFILE=~/.zsh_hist.$PTTY


###################################################################################################
# glob handling
#setopt nomatch       # zsh default; error when no match, so "for f in *.txt" can't set f=*.txt
#setopt no_nomatch    # bash default; pass through unmatched globs. Allows: curl 'host/?a=b'
#setopt extended_glob # enable zsh's extra pattern operators: ^ ~ #
                      #   ls ^*.o        - negation: everything except *.o (same as "*~*.o" ?)
                      #   ls *.c~test_*  - exception: .c files except test_ ones
                      #   ls ab##c       - ##: one-or-more of the preceding, #: zero-or-more
                      #   ls foo(#i)BAR  - flags: e.g., case-insensitive


###################################################################################################
# terminal control

# free ^S and ^Q from obsolete software XON/XOFF flow control
stty -ixon
# With flow control, a terminal sends ^S (0x13, XOFF) or ^Q (0x11, XON) to tell
#   the kernel to stop (or resume) sending output; these bytes are not passed
#   along to the foreground application (similar to ^C, ^Z, ^\).
# Historically, flow control prevented a physical terminal's receive buffer from
#   overflowing and dropping data. When processing couldn't keep pace and the
#   buffer approached capacity, a terminal sent ^S; the host would stop
#   transmitting, and (once its own output buffer filled) the application would
#   block on further writes. With a modern PTY device, a terminal emulator reads
#   directly from the kernel's output buffer, so no separate signal is needed.

# resize terminal to a given column width (keeping rows the same)
cols() {
    local r c
    read -r r c < <(stty size) || return
    case $1 in
        '')        echo "current size: ${c}x${r}"
                   echo "usage: cols <num_columns>" >&2; return 2 ;;
        *[!0-9]*)  echo "cols: not a number: $1" >&2; return 2 ;;
    esac
    printf '\e[8;%s;%st' "$r" "$1"
}
for n in 80 100 132; do alias "$n=cols $n"; done

# for measuring output (`ruler` or `ruler 80`)
ruler() {
    local width=${1:-${COLUMNS:-$(tput cols)}} tens ones
    if [[ $width == *[!0-9]* ]]; then echo "ruler: invalid width: $1" >&2; return 2; fi
    printf -v tens '%10d' {1..$(( width / 10 ))}   # brace expanded 1 2 3, in 10-wide fields
    ones=${(r:$width::1234567890:)}                # the digit cycle, width-columns wide
    printf '%s\n%s\n' "${tens:0:$width}" "${ones}" # trim tens (expansion counts down for width<10)
}

# ANSI SGR commands
#sgr()        { echo -e "\e[${1}m${*:2}\e[0m"; }
#bold()       { sgr 1 "$@"; }
#italic()     { sgr 3 "$@"; }
#underline()  { sgr 4 "$@"; }
#red()        { sgr 31 "$@"; }

# Synchronize terminal output to prevent partially rendered frames (DEC mode 2026).
freeze()   { printf '\e[?2026h'; }
unfreeze() { printf '\e[?2026l'; }
freezerun() {
    freeze
    "$@"
    local rc=$?
    unfreeze
    return $rc
}


###################################################################################################
# ls
if [[ $uname_s == "Darwin" ]]; then
	alias l='ls -skFG'
		# s: show rounded-up file size (in 512-byte blocks)
		# k: use kilobytes instead of blocks
		# G: mark file type (/ appended on directories, * on +x, etc)
		# F: enable color (according to $LSCOLORS)
	alias la='l -A'
		# A: include dot files (except . and ..)
	alias ll='ls -oOFG'
		# o is long (-l) but without group owner
		# O is show flags (hidden, restricted, etc)
	alias lla='ls -a@TlOFG'
        # show it all, really
        # a: all files, even . and ..
        # @: extended attrs (xattr(1) to edit: eg, xattr -c file clears)
        # T: full time info
        # l: long WITH group owner
elif [[ $uname_s == "Linux" ]]; then
	alias l='ls -skF --color=auto'
        # s: print the allocated size of each file, in blocks
        # k: default to 1024-byte blocks for -s
        # F: mark file type (/ appended on directories, * on +x, etc)
	alias la='l -A'
	alias ll='ls -lGF --color=auto'
        # G: in a long listing, don't print group names
	alias lla='ls -ailF --color=auto --time-style=long-iso'
        # a: all files
        # i: inode number, first column
fi


###################################################################################################
# prompt

### (1) Python venv
# ask Python venv activation not to change the prompt (we read $VIRTUAL_ENV ourselves)
export VIRTUAL_ENV_DISABLE_PROMPT=1

precmd_python_venv() {
    # Python venv support: venv name -> psvar[6]
    if [[ -n $VIRTUAL_ENV ]]; then
        # VIRTUAL_ENV_PROMPT: not set in Python 3.9/10, "(name) " in 3.11/12, "name" in 3.13+
        local normalized=${${VIRTUAL_ENV_PROMPT#\(}%%\)*}

        if [[ -z $normalized || $normalized == (.venv|venv|.env|env) ]]; then
            # absent or generic name: use the containing folder's name instead
            psvar[6]=${VIRTUAL_ENV:h:t}  # head/tail modifiers: ".../project/.venv" -> "project"
        else
            psvar[6]=$normalized
        fi
    else
        psvar[6]=""  # clear the Python prompt element
    fi
}
add-zsh-hook precmd precmd_python_venv

### (2) Git
autoload -Uz vcs_info
zstyle ':vcs_info:*' enable git  # disables all other VCS checks
zstyle ':vcs_info:*' max-exports 4  # defaults to 2; we use 4 output variables

zstyle ':vcs_info:git:*' check-for-changes true   # check for all changes; slow in large repos
#zstyle ':vcs_info:git:*' check-for-staged-changes true

zstyle ':vcs_info:git:*' unstagedstr   '!'
zstyle ':vcs_info:git:*' stagedstr     '+'
zstyle ':vcs_info:git:*' formats       '%b'    '%u' '%c' '%m' # assign to vcs_info_msg_0_, _1_, ...
zstyle ':vcs_info:git:*' actionformats '%b|%a' '%u' '%c' '%m' # when merge/rebase/cherry in flight

# %m is vcs_info's "misc" field; we use it here to store an indicator iff a stash exists
zstyle ':vcs_info:git+set-message:*' hooks stash
# "hooks stash" tells vcs_info to call a function named +vi-stash when setting vcs_info_msg_N_
+vi-stash() {
    # if we are building vcs_info_msg_3_...
    (( $1 == 3 )) || return 0

    if git show-ref --verify --quiet refs/stash; then
        hook_com[misc]=' $'
    else
        hook_com[misc]=''
    fi
}

precmd_vcs () {
    # run the helper
    vcs_info

    # PS1 uses prompt expansion to insert psvar values, but the expansion isn't recursive,
    # so psvars can't include %F-style color codes inside. Thus, we need to separate out
    # discrete elements so they can be interleaved with the desired formatting in PS1.
    # (setopt prompt_subst would make expansion recursive, but then we have to worry about
    # % appearing in a branch name or other psvar data)
    psvar[2]=$vcs_info_msg_1_  # "!" for unstaged changes or empty
    psvar[3]=$vcs_info_msg_2_  # "+" for staged changes or empty
    psvar[4]=$vcs_info_msg_0_  # "main" or "main|rebase-i" / TODO: split action out, for coloring
    psvar[5]=$vcs_info_msg_3_  # "$" for stashes or empty
}
add-zsh-hook precmd precmd_vcs

### (3) Print any stopped jobs (with PID, -l)
precmd_jobs() {
    jobs -sl
}
add-zsh-hook precmd precmd_jobs

### (4) Indicate shell level for subshells
precmd_shlvl() {
    # empty when $SHLVL is 1, + when it's 2, ++ when it's 3, ...
    #local subshell_pluses=${(l:SHLVL-1::+:)}
    # append a space if we have any pluses
    #psvar[1]=${subshell_pluses:+$subshell_pluses }
    psvar[1]=${(l:SHLVL-1::+:)}
}
add-zsh-hook precmd precmd_shlvl

### (5) Determine a psuedo-distinct color for user@host, for quick visual ID of where we're at
if [[ -z $PS1_COLOR ]]; then  # allow manual setting of PS1_COLOR=0-255 in .zshenv
    if [[ $HOST == "gaia" ]]; then
        PS1_COLOR="yellow"
    elif [[ $USER == "claude" ]]; then
        PS1_COLOR=202  # anthropic-orange
    else
        # hash $USER and $HOST into an integer 18<=i<=230 for a random but stable color
        PS1_COLOR=$(( 18 + ${$(print -rn -- "$USER:$HOST" | cksum)%% *} % 213 ))
        echo "zshrc: DEBUG: $USER:$HOST hashed to color $PS1_COLOR; or declare another in .zshenv"
    fi
fi

# console login is the one case we might not have color support...
if (( $(echoti colors 2>/dev/null || print 0) >= 256 )); then 
  # %F = start given foreground color (zsh/terminfo decide how to emit it)
  # %f = reset foreground colorA
  # %(foo..%?) = test $foo.sub-on-success.sub-on-error
  # %1v = first index in `psvar` array

  PS1="%K{$PS1_COLOR} %k "    # big chonky block to mark the prompt
  PS1+='%(1V.%f%1v .)'        # if subshell > 0, insert the +'s and a space
  PS1+='%(?..%? )'            # return code if non-zero
  PS1+='%(6V.%F{2} %6v .)'   # display active Python venv (green)
  PS1+="%F{$PS1_COLOR}%n@%m:" # user@host:
  PS1+='%F{6}%22<...<%~%<<'   # truncated path (cyan)
  PS1+='%(4V. %F{12} %4v.)'  # psvar[4]: branch name (light blue)
  PS1+='%(2V.%F{1}%2v.)'      # psvar[2]: ! if git is dirty (red)
  PS1+='%(3V.%F{3}%3v.)'      # psvar[3]: + if staged (yellow)
  PS1+='%(5V.%F{3}%5v.)'      # psvar[5]: $ if stash exists (yellow)
  PS1+=' %f%# '               # reset color, % for user/# for root
else
  PS1='%(?..%? )%1v%n@%m:%20<...<%~%<< %2v%# '
fi


###################################################################################################
## iTerm2 setup

if [[ "$LC_TERMINAL" == "iTerm2" ]]; then
    # over ssh and su, LC_TERMINAL survives but TERM_PROGRAM doesn't; restore it
    # (Claude Code, e.g., relies on TERM_PROGRAM to differentiate shift+ENTER from ENTER)
    [[ -n "$TERM_PROGRAM" ]] || export TERM_PROGRAM=iTerm.app

    # We have set iTerm2 to emit unambiguous CSI sequences for modified arrow keys (xterm
    # "modified arrow" encoding), so now tell zsh what to do with them
    # iTerm>Profile>Keys>General>Treat option as alt (instead of meta) should be enabled
    bindkey '^[[1;3D' backward-word   # option-left
    bindkey '^[[1;3C' forward-word    # option-right
    bindkey '^[[H' beginning-of-line  # apple-left
    bindkey '^[[F' end-of-line        # apple-right

    # shell integration
    () {
        local bundled=/Applications/iTerm.app/Contents/Resources/iterm2_shell_integration.zsh
        local vendored=$HOME/.local/share/iterm2/iterm2_shell_integration.zsh
        local f

        # if both are present, flag drift so we can update vendored copy
        if [[ -r "$bundled" && -r "$vendored" ]] && ! cmp -s "$bundled" "$vendored" ; then
            print -u2 "zshrc: Notice: vendored iTerm2 shell integration script has drifted"
        fi
        # todo: add all of iTerm2's Contents/Resources/utilities to dotfiles?

        # prefer the app bundle: it's version-matched to the running app
        for f in "$bundled" "$vendored"; do
            [[ -r "$f" ]] || continue
            # Pre-set hostname to avoid per-prompt fork. Per the integration script:
            #   "If hostname -f is slow on your system set iterm2_hostname prior to
            #   sourcing this script. We know it is fast on macOS so we don't cache it.
            #   That lets us handle the hostname changing like when you attach to a VPN."
            # However, the fork causes bad title bar flickering (to display 'hostname')
            iterm2_hostname=$HOST
            source "$f"
            return
        done
        print -u2 "zshrc: Notice: LC_TERMINAL=iTerm2 but no shell integration script available"
    }
fi

###################################################################################################
# basic commands
# 2026-08-29 - lazily resolve $VIMRUNTIME when running vless, rather than at every shell startup
alias cp="cp -i"
alias mv="mv -i"
alias j="jobs -l"
#alias r="fc -s"  # zsh already has 'r' as a built-in equiv to fc -s (fix command but no editor)
alias dc="cd"
alias grep='grep --color=auto'
alias diff='diff --color=auto'

if command -v vim >/dev/null 2>&1; then
    export EDITOR=vim
    # "vim less": pager with syntax highlighting and other vim goodies, but WAY less performant
    alias vless='$(vim -es "+put=\$VIMRUNTIME|print|quit!")/macros/less.sh'
else
    export EDITOR=vi
    print -u2 "zshrc: Notice: Vim not found, setting EDITOR to \`vi\`"
fi

if [[ $uname_s == "Darwin" ]]; then
    # Only Darwin ping supports -A for audible bell on ABSENCE of response
    alias p='ping -v -A 4.2.2.2'
    alias stat='stat -x'  # use more verbose Linux-style output
else
    alias p='ping -v 4.2.2.2'
fi
# -w2 wait time 2s (default 5s), -f3 set TTL to 3 (skip first two hops)
alias p2='traceroute -n -w2 4.2.2.2'

#alias nullcat='cat>/dev/null'
#alias take="sudo chown $USER.$USER"
alias pause="echo 'Press any key to continue...';read -k1 -s"

# determine if a file is ASCII (perl -0777 reads entire file into $_)
ascii() {
  perl -0777 -ne '
    if (/([^\x00-\x7F])/) {
      printf "%s: not ASCII, first offending byte: 0x%02X at offset %d\n", $ARGV, ord($1), $-[1];
    } elsif (/([^\x09\x0A\x0D\x20-\x7E])/) {
      printf "%s: ASCII (includes C0 control characters)\n", $ARGV;
    } else {
      printf "%s: printable ASCII\n", $ARGV;
    }
  ' -- "$@"
}


###################################################################################################
# SWE
alias py='python3'
alias activate='source .venv/bin/activate'
#alias gl='git log --graph --oneline'
# new gl function
# same format as --oneline, plus a 'signed' indicator (stripped off when no sig -- [N])
# also, show HEAD and @{upstream} (if it exists), for a more comprehensive view
gl() {
  local -a revisions
  revisions=(HEAD)

  if git rev-parse --verify --quiet '@{upstream}' >/dev/null 2>&1; then
    revisions+=('@{upstream}')
  fi

  # less -FRX is git's default. F=only if needed; R=raw colors; X=don't clear screen after
  git log --color --graph --format='%C(auto)%h%d %s%C(dim italic) [%G?]%C(reset)' \
    "${revisions[@]}" "$@" | sed 's/ \[N\]//' | less -FRX
}
# show all branches
alias gla='gl --all'
alias gs='git status'
alias gd='git diff'
alias gb='git branch'
alias O='git overview'  # calls my git-overview which must be in $path
alias cO='claude daemon status ; claude agents --json'

# git worktree hopping
wt() {
  local query="$1"
  local directory

  if [[ -z "$query" ]]; then
    git worktree list
    return
  fi

  directory=$(
    git worktree list --porcelain |
      sed -n 's/^worktree //p' |
      grep -i -- "$query" |
      head -n 1
  )

  if [[ -z "$directory" ]]; then
    print -u2 "No worktree matching: $query"
    return 1
  fi

  cd -- "$directory"
}

# list tracked files with their most recent commit message
gitls() {
    local ref="${1:-HEAD}"
    local file

    git ls-tree -rz "$ref" --name-only |  # -r: recurse              -z: NUL delimit
    while IFS= read -r -d '' file; do     # -r: literal backslashes  -d '': NUL delimit
        printf "%-30s %s\n" \
            "$file" \
            "$(git log -1 --color --format="%C(auto)%h %s" "$ref" -- "$file")"
    done
}
# cd to python venv or git repo root
cdr() {
    if [ -n "$VIRTUAL_ENV" ]; then
        cd "$(dirname "$VIRTUAL_ENV")"
    else
        cd "$(git rev-parse --show-toplevel)"
    fi
}
# cd to Commonplace root
alias cdc='cd "$(commonplace worktree)"'
# color and paginate diff output
# this doesn't work well, less still resets terminal state each line so colors don't continue
diffu() {
    diff --color=always -u "$@" | less -R
}


###################################################################################################
# provenance - decode the com.apple.provenance xattr (which app wrote a file)
# The raw value is 11 bytes: version, uint16 flags, then an 8-byte ID which is
# the pk of a row in /var/db/SystemPolicyConfiguration/ExecPolicy.
# Plain `xattr -p` looks empty because byte 3 is NUL; -x gives the whole thing.

provenance() {
    if [[ $(uname -s) != "Darwin" ]]; then
        echo "provenance: Darwin only" >&2
        return 2
    fi
    local resolve=0
    if [[ "$1" == "-r" ]]; then
        resolve=1
        shift
    fi
    if [[ -z "$1" ]]; then
        echo "usage: provenance [-r] <file>...  (-r resolves via ExecPolicy, needs sudo)" >&2
        return 2
    fi

    local db=/var/db/SystemPolicyConfiguration/ExecPolicy
    local f hex ver flags id be le row
    for f in "$@"; do
        hex=$(xattr -px com.apple.provenance "$f" 2>/dev/null | tr -d ' \n')
        if [ -z "$hex" ]; then
            printf '%s: none\n' "$f"
            continue
        fi
        if [ ${#hex} -ne 22 ]; then
            printf '%s: unexpected %d-byte value: %s\n' "$f" $((${#hex} / 2)) "$hex"
            continue
        fi
        ver=$((16#${hex:0:2}))
        flags=$((16#${hex:4:2}${hex:2:2}))      # uint16, little-endian
        id=${hex:6:16}
        printf '%s: v%d flags=0x%04X id=%s\n' "$f" "$ver" "$flags" "$id"

        [ "$resolve" -eq 1 ] || continue
        # The ID is the pk of a provenance *root* row, stored little-endian.
        # SQLite INTEGERs are signed, so read it as a signed 64-bit quantity.
        le=$(perl -e 'printf "%d", unpack("q<", pack("H*", $ARGV[0]))' "$id")
        row=$(sudo sqlite3 -readonly "$db" \
            "SELECT bundle_id, team_identifier, url FROM
             provenance_tracking WHERE pk = $le;" 2>&1)
        if [ $? -ne 0 ]; then
            printf '    lookup failed: %s\n' "$row"
        else
            printf '    root: %s\n' "${row:-(no matching row in ExecPolicy)}"
        fi
    done
}


###################################################################################################
# mozilla dev
#alias wgetmoz="wget http://komodo.mozilla.org/pub/mozilla/nightly/latest/mozilla-i686-pc-linux-gnu-installer.tar.gz"
#alias lftpmoz="lftp ftp.mozilla.org/pub/mozilla/nightly/latest"


###################################################################################################
# multimedia
alias ffmpeg='ffmpeg -hide_banner'
alias ffprobe='ffprobe -hide_banner'
alias ffplay='ffplay -hide_banner'

alias wipeexif='exiftool -exif:all='  # http://www.sno.phy.queensu.ca/~phil/exiftool/faq.html#Q7
# Note this also removes the thumbnail (which is about 10k on iPhone 3gs images)
# Also impressive is this: exiftool -htmlDump file.jpg > x.html


###################################################################################################
# mutt mail management
#alias m='mutt'
#alias mm='mutt -Z'
#alias mS='mutt -f=Saved'
#alias ms='mutt -f=spam'
#alias mss='mutt -f=spamspam'
#alias mSs='mutt -f=superspam'
#alias msd='mutt -f=spamd'
#alias mw='mutt -f=W'
#alias mwt='mutt -f=Wt'
#alias mwd='mutt -f=Wd'
#alias mz='mutt -f=mozilla'
#alias bayes='sa-learn --mbox --showdots --spam ~/Mail/spamd'


###################################################################################################
###################################################################################################
###################################################################################################


# source local zshrc (not version-controled)
if [[ -r $HOME/.zshrc.local ]]; then
    source "$HOME/.zshrc.local"
fi

# login shells print hostname and system info
if [[ $0 == -* ]]; then
    logininfo
fi

# tear down
unset uname_s
