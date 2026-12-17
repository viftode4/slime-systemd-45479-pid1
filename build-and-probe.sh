#!/bin/bash
# Build systemd at e20cb47 and aim a SIGSEGV at PID 1 while it is inside malloc (gdb breakpoint on _int_malloc).
set -e
SHA=e20cb47f029be94ea01678d03094ab27559a9651
sudo apt-get update -qq >/dev/null
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq gdb libc6-dbg gperf libcap-dev libmount-dev libblkid-dev \
  libkmod-dev libseccomp-dev libaudit-dev libacl1-dev libselinux1-dev libzstd-dev liblz4-dev liblzma-dev \
  libcryptsetup-dev libssl-dev libpcre2-dev ninja-build python3-pip >/dev/null
pip3 install -q --break-system-packages meson >/dev/null
meson --version; gdb --version | head -1
mkdir -p /tmp/src && cd /tmp/src && git init -q && git fetch -q --depth=1 https://github.com/systemd/systemd $SHA && git checkout -q FETCH_HEAD
git log -1 --format='source %H %s'
meson setup build -Dauto_features=disabled -Dtests=false -Dman=false -Dhtml=false -Dtranslations=false \
  -Dsysvinit-path= -Dsysvrcnd-path= -Dmode=developer >/tmp/meson.log 2>&1 || { tail -40 /tmp/meson.log; exit 1; }
ninja -C build systemd >/tmp/ninja.log 2>&1 || { tail -40 /tmp/ninja.log; exit 1; }
ls -la build/systemd && build/systemd --version | head -1
