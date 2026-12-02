#!/bin/bash
# Claude Code status line, modeled on jd's zsh PS1 (~/.zshrc)
#
# Original PS1 pieces reproduced here: user@host:path branch!+
#   yellow  user@host
#   cyan    truncated cwd (tilde-collapsed, like zsh's %22<...<%~%<<)
#   blue    git branch (only shown inside a git repo)
#   red     "!" if there are unstaged/modified tracked changes
#   yellow  "+" if there are staged changes
#
# Omitted from the original PS1 (no meaningful equivalent in a status line):
#   last exit code, active python venv, subshell nesting depth, trailing prompt char
#
# Additional Claude Code-specific segments (all dim, all optional/degrade to
# nothing when the underlying field is absent from the JSON input):
#   model display name + context window used %
#   output style name
#   reasoning effort level
#   vim mode indicator (only when vim mode enabled)
#   worktree name (only in --worktree sessions)
#   open PR badge: number + review state (only when a PR exists)
#   claude.ai subscription rate limits: 5h / 7d used % (subscribers only)

# TODO: make right-aligned stuff (undimmed) white, for the more important parts
# alternate structure for this:
#   https://github.com/danielmackay/claude-code-statusline/blob/main/statusline-command.sh
input=$(cat)
cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
[ -z "$cwd" ] && cwd="$PWD"

model=$(echo "$input" | jq -r '.model.display_name // "Unknown Model"')
effort=$(echo "$input" | jq -r '.effort.level // empty')
ctx_used=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
worktree=$(echo "$input" | jq -r '.worktree.name // empty')
pr_number=$(echo "$input" | jq -r '.pr.number // empty')
pr_state=$(echo "$input" | jq -r '.pr.review_state // empty')
rl_5h_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
rl_5h_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
rl_7d_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

user=$(whoami)
host=$(hostname -s)

# tilde-collapse home dir, then truncate to last 22 chars (like %22<...<%~%<<)
path="$cwd"
case "$path" in
  "$HOME"/*) path="~${path#"$HOME"}" ;;
  "$HOME") path="~" ;;
esac
maxlen=22
if [ "${#path}" -gt "$maxlen" ]; then
  path="...${path: -$((maxlen - 3))}"
fi

# git branch / dirty(unstaged) / staged indicators; skip optional locks so we
# never block on a concurrent git process
branch=""
dirty=""
staged=""
if git -C "$cwd" --no-optional-locks rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "$cwd" --no-optional-locks branch --show-current 2>/dev/null)
  status_lines=$(git -C "$cwd" --no-optional-locks status --porcelain 2>/dev/null)
  if [ -n "$status_lines" ]; then
    echo "$status_lines" | grep -qE '^[MADRC]' && staged="+"
    echo "$status_lines" | grep -qE '^.[MD]' && dirty="!"
  fi
fi

left=$(printf '\033[33m%s@%s\033[0m:\033[36m%s\033[0m' "$user" "$host" "$path")
[ -n "$branch" ] && left+=$(printf ' \033[94m%s\033[0m' "$branch")
[ -n "$dirty" ] && left+=$(printf '\033[31m%s\033[0m' "$dirty")
[ -n "$staged" ] && left+=$(printf '\033[33m%s\033[0m' "$staged")

# ---- right-aligned segment group: model/effort/ctx/worktree/PR/rate-limits ----
# (built separately from $left so it can be pushed to the right edge below;
# no leading space here since padding provides the separation)
right=$(printf '\033[2m')

# model name
if [ -n "$model" ]; then
  right+=$(printf '%s' "$model")
fi
# reasoning effort level (dim)
[ -n "$effort" ] && right+=$(printf ':%s' "$effort")

# context window usage (dim gray)
if [ -n "$ctx_used" ]; then
  ctx_int=$(printf '%.0f' "$ctx_used")
  right+=$(printf ' | Ctx:%s%%' "$ctx_int")
fi

# worktree name (dim) -- only present in --worktree sessions
[ -n "$worktree" ] && right+=$(printf ' | wt:%s' "$worktree")

# open PR badge (dim) -- number + review state, only when a PR exists for the branch
if [ -n "$pr_number" ]; then
  if [ -n "$pr_state" ]; then
    right+=$(printf ' \033[2mPR#%s(%s)\033[0m' "$pr_number" "$pr_state")
  else
    right+=$(printf ' \033[2mPR#%s\033[0m' "$pr_number")
  fi
fi

# claude.ai subscription rate limits (dim) -- only present for subscribers
# after the first API response of the session
rl=""
if [ -n "$rl_5h_pct" ]; then
  rl="5h:$(printf '%.0f' "$rl_5h_pct")%"
fi
if [ -n "$rl_5h_reset" ]; then
  # convert to hh:mmAM on BSD/macOS date first, or failing that, GNU/Linux
  # remove a leading 0 (macOS date does not reliably support the - padding modifier)
  reset_time=$(
    {
      date -r "$rl_5h_reset" "+%I:%M%p" 2>/dev/null ||
      date -d "@$rl_5h_reset" "+%I:%M%p" 2>/dev/null
    } | sed 's/^0//'
  )
  rlr="($(printf '%s' "$reset_time"))"
  if [ -n "$rl" ]; then rl="$rl $rlr"; else rl="$rlr"; fi
fi
if [ -n "$rl_7d_pct" ]; then
  wk="7d:$(printf '%.0f' "$rl_7d_pct")%"
  if [ -n "$rl" ]; then rl="$rl $wk"; else rl="$wk"; fi
fi
[ -n "$rl" ] && right+=$(printf ' | \033[2m%s\033[0m' "$rl")

# ---- right-align: pad between $left and $right out to terminal width ----
# strip ANSI SGR escape sequences before measuring visible width
esc=$(printf '\033')
strip_ansi() {
  printf '%s' "$1" | sed -E "s/${esc}\[[0-9;]*m//g"
}

term_width=$(tput cols 2>/dev/null)
case "$term_width" in
  ''|*[!0-9]*) term_width="${COLUMNS:-80}" ;;
esac
case "$term_width" in
  ''|*[!0-9]*) term_width=80 ;;
esac

# small defensive safety margin: `tput cols` is querying fd 1, which Claude
# Code has piped to capture our output rather than connected to the real
# terminal, so the value it returns (or its fallbacks above) may not exactly
# match the width actually available for rendering the status line. Trim a
# couple of columns off the budget so the right-hand group can't get clipped
# right at the edge.
margin=3
term_width=$(( term_width - margin ))
[ "$term_width" -lt 1 ] && term_width=1

left_len=$(strip_ansi "$left" | wc -m | tr -d ' ')
right_len=$(strip_ansi "$right" | wc -m | tr -d ' ')

pad=$(( term_width - left_len - right_len ))
[ "$pad" -lt 1 ] && pad=1

printf '%s' "$left"
printf '%*s' "$pad" ''
printf '%s' "$right"
