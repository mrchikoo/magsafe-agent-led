#!/bin/sh
# Claude Code hook: records agent activity as files that the LED daemon reads.
# Usage: hook.sh working | done | substart | substop | end   (event JSON arrives on stdin)
DIR=/private/tmp/claude-led
[ -d "$DIR" ] || exit 0                    # daemon not running: do nothing

input=$(cat)
field() { printf '%s' "$input" | sed -n "s/.*\"$1\" *: *\"\\([^\"]*\\)\".*/\\1/p" | head -1 | tr -cd 'A-Za-z0-9_-'; }
sid=$(field session_id); aid=$(field agent_id)
[ -n "$sid" ] || exit 0

case "$1" in
  working)  rm -f "${DIR:?}/${sid:?}.done"; touch "${DIR:?}/${sid:?}.main" ;;
  done)     rm -f "${DIR:?}/${sid:?}.main" "${DIR:?}/${sid:?}".sub.*; touch "${DIR:?}/${sid:?}.done" ;;
  substart) [ -n "$aid" ] && touch "${DIR:?}/${sid:?}.sub.${aid:?}" ;;
  substop)  [ -n "$aid" ] && rm -f "${DIR:?}/${sid:?}.sub.${aid:?}" ;;
  end)      rm -f "${DIR:?}/${sid:?}.main" "${DIR:?}/${sid:?}.done" "${DIR:?}/${sid:?}".sub.* ;;
esac
exit 0
