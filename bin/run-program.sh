#!/usr/bin/env sh

# Synopsis:
# Run the program in a folder once.

# Arguments:
# $1: path to the folder that holds the program, with main.bat as its entry file

# Output:
# The program's output, error output and exit code.

# Example:
# ./bin/run-program.sh path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/run-program.sh path/to/program/folder/" >&2
    exit 1
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched	programs.stdout	programs.executed_lines	programs.structured_errors	programs.stdout_per_line
' >&9
fi

cd "$1" || exit 1

# Wine looks up the machine's own name when it starts. With no network that
# takes five seconds, unless the name is in /etc/hosts.
if ! grep -qw "$(hostname)" /etc/hosts 2> /dev/null; then
    echo "127.0.0.1 $(hostname)" >> /etc/hosts 2> /dev/null
fi

# Wine prints its own warnings to the error output unless this is set.
export WINEDEBUG=-all

# Wine's server stays for a few seconds after the last program ends, so it is
# stopped here, also when this script is asked to stop.
trap 'wineserver -k' EXIT
trap 'exit 143' TERM INT

# /opt/worlds/cmd.exe is Wine's cmd built with the tracer in worlds-cmd/.
# It sends the lines of the copy of main.bat that the interop layer runs,
# which has the same lines as main.bat.
export WORLDS_TRACE_FILE=interop.main.bat
wine /opt/worlds/cmd.exe /c main.bat
