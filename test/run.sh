#!/usr/bin/env bash
# Starts stand-in browsers, runs the cleaner on them and checks who is left. Real browsers are safe:
# the test copy of the cleaner only looks at the stand-ins.
set -u
cd "$(dirname "$0")"
tmp=$(mktemp -d); trap 'kill "${pids[@]}" 2>/dev/null; rm -rf "$tmp"' EXIT
ln -s "$(command -v python3)" "$tmp/chrome"
sed "s#^done < <(ps .*#done < <(ps -eo pid=,ppid=,etimes=,args= -ww | grep '$tmp/chrome')#" ../clean-orphan-browsers.sh > "$tmp/clean.sh"
pids=() fails=0
orphan() { ( setsid "$tmp/chrome" fake.py "$@" >/dev/null 2>&1 & echo $! > "$tmp/pid" ); got=$(cat "$tmp/pid"); pids+=("$got"); }
owned()  { "$tmp/chrome" fake.py "$@" >/dev/null 2>&1 & got=$!; pids+=("$got"); }
alive()  { kill -0 "$1" 2>/dev/null && [ "$(ps -o stat= -p "$1" | cut -c1)" != Z ]; }
want()   { if { [ "$2" = alive ] && alive "$1"; } || { [ "$2" = gone ] && ! alive "$1"; }; then echo "ok    $3"; else echo "FAIL  $3"; fails=$((fails + 1)); fi; }

orphan --headless=new --remote-debugging-port=39221; idle=$got
orphan --headless --remote-debugging-port=0;         anyport=$got
orphan --headless=new --remote-debugging-port=39222; busy=$got
orphan --remote-debugging-port=39223;                window=$got
orphan --headless=new;                               noport=$got
owned  --headless=new --remote-debugging-port=39224; mine=$got
sleep 2
if [ "$(ps -o ppid= -p "$idle" | tr -d ' ')" != 1 ] && [ "$(ps -o comm= -p "$(ps -o ppid= -p "$idle")")" != systemd ]; then echo "This system doesn't hand orphans to init, so it can't be tested here."; exit 1; fi
exec 3<>/dev/tcp/127.0.0.1/39222

MIN_AGE=0 bash "$tmp/clean.sh"
want "$idle" alive "a plain run stops nothing"
MIN_AGE=600 bash "$tmp/clean.sh" --stop
want "$idle" alive "a young browser is left alone"
MIN_AGE=0 bash "$tmp/clean.sh" --stop; sleep 1
want "$idle" gone "an idle orphan is stopped"
want "$anyport" gone "an idle orphan that picked its own port is stopped"
want "$busy" alive "a browser in use is left alone"
want "$window" alive "a browser with a window is left alone"
want "$noport" alive "a browser with no debugging port is left alone"
want "$mine" alive "a browser that still has an owner is left alone"
bash "$tmp/clean.sh" --nonsense >/dev/null && { echo "FAIL  an unknown option is refused"; fails=$((fails + 1)); }
[ "$fails" = 0 ] && echo "All passed." || exit 1
