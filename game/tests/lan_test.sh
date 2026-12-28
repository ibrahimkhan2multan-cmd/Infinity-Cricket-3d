#!/bin/sh
# Plays LAN matches between two separate processes and compares the final state.
# Usage: tests/lan_test.sh /path/to/godot
G=${1:-godot}
run() {
	echo "== $1"
	shift
	$G --headless --path . -s tests/lan_test.gd -- host "$@" >/tmp/lan_host.log 2>&1 &
	H=$!
	sleep 1
	timeout 200 $G --headless --path . -s tests/lan_test.gd -- guest "$@" >/tmp/lan_guest.log 2>&1
	g=$?
	wait $H
	h=$?
	grep -hE "RESULT|guest|SCRIPT ERROR|TIMEOUT" /tmp/lan_host.log /tmp/lan_guest.log
	a=$(grep RESULT /tmp/lan_host.log | sed 's/.*state //' | tail -1)
	b=$(grep RESULT /tmp/lan_guest.log | sed 's/.*state //' | tail -1)
	if [ $g -ne 0 ] || [ $h -ne 0 ] || [ -z "$a" ] || [ "$a" != "$b" ] || grep -q "SCRIPT ERROR" /tmp/lan_host.log /tmp/lan_guest.log; then
		echo "LAN FAIL (host $h guest $g)"
		exit 1
	fi
	echo "LAN OK"
}
run "no delay" 0
run "250 ms delay each way" 0.25
run "disconnect and rejoin" 0.05 drop
