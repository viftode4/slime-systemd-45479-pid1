#!/bin/bash
# Needs /tmp/src/build/systemd from build-and-probe.sh. Start e20cb47 systemd as PID 1 of a namespace,
# attach gdb, trigger a malloc in PID 1 (SIGHUP = daemon-reload), stop it inside _int_malloc (arena lock held
# when the process is multithreaded), deliver SIGSEGV there with gdb's `signal`, then read PID 1's wchan.
set -u
N=${N:-3}; OUT=$PWD/aimed; mkdir -p "$OUT"; : > "$OUT/summary.txt"
cat > "$OUT/cmds.gdb" <<'G'
set pagination off
set confirm off
break _int_malloc
continue
printf "HIT _int_malloc: __libc_single_threaded=%d\n", __libc_single_threaded
bt 4
signal SIGSEGV
G
for i in $(seq 1 $N); do
  sudo unshare --pid --fork --mount-proc --mount --propagation private sh -c \
    'mount -t tmpfs tmpfs /run && exec /tmp/src/build/systemd --system --log-target=console' > "$OUT/ns-$i.log" 2>&1 &
  sleep 10
  init=""
  for p in $(sudo pgrep -f 'build/systemd --system'); do
    sudo grep -qE '^NSpid:.*\s1$' /proc/$p/status 2>/dev/null && init=$p && break
  done
  if [ -z "$init" ]; then echo "trial $i: no PID 1" | tee -a "$OUT/summary.txt"; sudo pkill -9 -f 'build/systemd --system'; continue; fi
  echo "trial $i: init=$init threads_before=$(sudo ls /proc/$init/task | wc -l) wchan_before=$(sudo cat /proc/$init/wchan)" | tee -a "$OUT/summary.txt"
  sudo timeout 150 gdb -p "$init" -batch -x "$OUT/cmds.gdb" > "$OUT/gdb-$i.log" 2>&1 &
  gpid=$!
  sleep 15; sudo kill -HUP "$init"
  wait $gpid
  echo "--- gdb log $i:" ; grep -E "HIT|Breakpoint|#[0-9]|single|error" "$OUT/gdb-$i.log" | head -12
  for t in 2 10 30; do sleep "$([ $t = 2 ] && echo 2 || echo 8)"; st=$(sudo cat /proc/$init/stat 2>/dev/null | awk '{print $3}'); echo "trial $i t+${t}: alive=$([ -n "$st" ] && echo 1 || echo 0) state=$st wchan=$(sudo cat /proc/$init/wchan 2>/dev/null)" | tee -a "$OUT/summary.txt"; done
  sudo pkill -9 -f 'build/systemd --system'; wait 2>/dev/null
done
echo finished
echo "=== ns log trial 1 (tail)"; tail -25 "$OUT/ns-1.log" 2>/dev/null
echo "=== gdb log trial 1 (tail)"; tail -12 "$OUT/gdb-1.log" 2>/dev/null
