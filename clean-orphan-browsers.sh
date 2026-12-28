#!/usr/bin/env bash
# Finds hidden Chrome and Chromium browsers that an automation tool started and left running.
#
#   ./clean-orphan-browsers.sh            show what it would stop, and stop nothing
#   ./clean-orphan-browsers.sh --stop     stop them
#   MIN_AGE=3600 ./clean-orphan-browsers.sh   only look at browsers older than an hour (seconds, 1800 to start)
#
# Why: when a coding agent or test tool quits, the headless browser it opened can live on.
# If the page draws 3D, it keeps drawing on your processor for hours.
#
# A browser is only stopped when ALL of this is true:
#   1. Nothing owns it any more: its parent is init or systemd, and it isn't a systemd service itself.
#   2. It is headless, so nobody is looking at it.
#   3. It has a remote debugging port, so a program started it and not a person.
#   4. Nothing is connected to that port, so no program is driving it.
#   5. It is older than MIN_AGE, so a job that just began is left alone.
# When it can't tell, it leaves the browser alone.
set -uo pipefail

MIN_AGE=${MIN_AGE:-1800}
STOP=0
case "${1:-}" in
  "") ;;
  --stop) STOP=1 ;;
  *) sed -n '2,7s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
[[ $MIN_AGE =~ ^[0-9]+$ ]] || { echo "MIN_AGE has to be a number of seconds." >&2; exit 1; }
[ "$(uname -s)" = Linux ] || { echo "This only works on Linux." >&2; exit 1; }
for tool in ps ss; do command -v "$tool" >/dev/null || { echo "This needs the '$tool' command." >&2; exit 1; }; done

say() { printf '%s  %s\n' "$(date '+%F %T')" "$*"; }

is_service() {   # true when systemd started this very process as a service
  local unit scope=()
  unit=$(grep -oE '[^/]+\.service' "/proc/$1/cgroup" 2>/dev/null | tail -1)
  [ -n "$unit" ] || return 1
  grep -q '/user@' "/proc/$1/cgroup" && scope=(--user)
  [ "$(systemctl "${scope[@]}" show -p MainPID --value "$unit" 2>/dev/null)" = "$1" ]
}

found=0 stopped=0
while read -r pid ppid age args; do
  case " $args " in *" --headless "*|*" --headless="*) ;; *) continue ;; esac
  [[ $args =~ --remote-debugging-port=([0-9]+) ]] || continue
  port=${BASH_REMATCH[1]}
  if [ "$ppid" != 1 ]; then
    [ "$(ps -o comm= -p "$ppid" 2>/dev/null)" = systemd ] || continue
  fi
  found=$((found + 1))
  who="browser $pid on port $port"

  if is_service "$pid"; then say "$who: runs as a service, left alone"; continue; fi
  if [ "$age" -lt "$MIN_AGE" ]; then say "$who: only ${age}s old, left alone"; continue; fi
  if [ "$port" = 0 ]; then          # 0 means "pick any free port", so ask which one it got
    port=$(ss -Hltnp 2>/dev/null | grep "pid=$pid," | awk '{sub(/.*:/, "", $4); print $4}' | head -1)
    [ -n "$port" ] || { say "$who: can't see its real port, left alone"; continue; }
  fi
  if ! busy=$(ss -Htn state established "( sport = :$port or dport = :$port )" 2>/dev/null); then
    say "$who: can't check its connections, left alone"; continue
  fi
  if [ -n "$busy" ]; then say "$who: in use, left alone"; continue; fi

  cpu=$(ps -o pcpu= -p "$pid" 2>/dev/null | tr -d ' ')
  if [ "$STOP" = 1 ]; then
    if kill "$pid" 2>/dev/null; then
      stopped=$((stopped + 1)); say "$who: stopped (${age}s old, ${cpu}% of a processor core)"
    else
      say "$who: not stopped. It may belong to another user, or have just closed"
    fi
  else
    say "$who: would be stopped (${age}s old, ${cpu}% of a processor core)"
  fi
done < <(ps -eo pid=,ppid=,etimes=,args= -ww | grep -iE '^ *[0-9]+ +[0-9]+ +[0-9]+ +[^ ]*(chrom|headless[_-]shell)')

if [ "$STOP" = 1 ]; then say "Found $found, stopped $stopped."; else say "Found $found. Nothing was stopped. Add --stop to stop them."; fi
