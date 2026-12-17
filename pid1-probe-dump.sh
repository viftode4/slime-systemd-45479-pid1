#!/bin/bash
# Each trial: systemd 255 as PID 1 of a new PID namespace; kill -SEGV that PID 1 from outside.
# Designed outcome: crash() logs "Caught <SEGV>" and freezes (PID 1 freezes by design).
# Claimed fault: crash() hangs before logging ("Caught <SEGV>" never appears).
N=${N:-10}; OUT=$PWD/results; mkdir -p "$OUT"; : > "$OUT/summary.txt"
for i in $(seq 1 $N); do
  log=$OUT/trial-$i.log
  sudo unshare --pid --fork --mount-proc --mount sh -c 'exec /usr/lib/systemd/systemd --system --log-target=console --log-level=info' >"$log" 2>&1 &
  upid=$!
  sleep $((3 + RANDOM % 4))
  init=""
  for p in $(sudo pgrep -f 'lib/systemd/systemd --system --log-target=console'); do
    if sudo grep -qE '^NSpid:.*\s1$' /proc/$p/status 2>/dev/null; then init=$p; break; fi
  done
  if [ -z "$init" ]; then echo "trial $i: no PID 1 found" | tee -a "$OUT/summary.txt"; sudo pkill -f 'lib/systemd/systemd --system --log-target=console'; continue; fi
  sudo kill -SEGV "$init"; sleep 2; sudo cat /proc/$init/status | grep -E "^(SigCgt|SigIgn|State)"; echo "--- log tail"; tail -15 "$log"
  alive=0
  for t in $(seq 1 20); do
    sleep 0.5
    if sudo kill -0 "$init" 2>/dev/null; then alive=1; else alive=0; break; fi
  done
  caught=$(grep -c 'Caught <SEGV>' "$log"); freeze=$(grep -ci 'freez' "$log")
  echo "trial $i: init=$init alive_after_10s=$alive caught_SEGV_lines=$caught freeze_lines=$freeze" | tee -a "$OUT/summary.txt"
  sudo kill -9 "$init" 2>/dev/null; sudo pkill -9 -f 'lib/systemd/systemd --system --log-target=console'; wait $upid 2>/dev/null
done
echo finished
