#!/bin/sh
# Builds Wine's cmd.exe with the Worlds tracing in this folder.
# Run it with Wine's sources unpacked (programs/cmd is enough), with wine-dev,
# clang and lld installed.
# Usage: build.sh <wine source folder> <output cmd.exe>
set -e
here=$(cd "$(dirname "$0")" && pwd)
cd "$1"
patch -p1 < "${here}/lines.patch"
for p in "${here}"/*.patch; do
    [ "$p" = "${here}/lines.patch" ] || patch -p1 < "$p"
done
cd programs/cmd
cp "${here}"/*.c "${here}"/*.h .
mkdir -p /tmp/wine-include && ln -sfn /usr/include/wine /tmp/wine-include/wine
wrc --nostdinc -I. -I/usr/include/wine/windows -o cmd.res cmd.rc
winegcc -b "$(uname -m)-windows" -mconsole -municode -O2 -D__WINESRC__ -I/tmp/wine-include \
    -o "$2" batch.c builtins.c directory.c wcmdmain.c $(ls "${here}"/*.c | xargs -n1 basename) cmd.res \
    -lshell32 -luser32 -ladvapi32 -lkernelbase
