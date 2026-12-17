#!/bin/bash
# Does PID 1 run the SEGV handler (freeze) or stay in its main loop? Compare wchan/stat before and after kill -SEGV.
sudo unshare --pid --fork --mount-proc --mount sh -c 'exec /usr/lib/systemd/systemd --system --log-target=console' >/tmp/w.log 2>&1 &
sleep 8
init=""; for p in $(sudo pgrep -f 'lib/systemd/systemd --system --log-target=console'); do sudo grep -qE '^NSpid:.*\s1$' /proc/$p/status 2>/dev/null && init=$p && break; done
echo "init=$init"
echo "before: wchan=$(sudo cat /proc/$init/wchan) sigcgt=$(sudo grep SigCgt /proc/$init/status|cut -f2) threads=$(sudo ls /proc/$init/task|wc -l)"
sudo cat /proc/$init/stat | awk '{print "before utime="$14" stime="$15" state="$3}'
sudo kill -SEGV $init; sleep 5
echo "after: alive=$(sudo kill -0 $init 2>/dev/null && echo 1 || echo 0) wchan=$(sudo cat /proc/$init/wchan 2>/dev/null)"
sudo cat /proc/$init/stat 2>/dev/null | awk '{print "after utime="$14" stime="$15" state="$3}'
sudo cat /proc/$init/status 2>/dev/null | grep -E '^(State|SigPnd|ShdPnd)'
sleep 5; sudo cat /proc/$init/stat 2>/dev/null | awk '{print "after+5s utime="$14" stime="$15" state="$3}'
sudo pkill -9 -f 'lib/systemd/systemd --system --log-target=console'; echo done
