#!/usr/bin/env sh

# Synopsis:
# Test bin/run-program.sh by running the program in program-tests/maze with a
# stand-in for the caller on the other end of the two named pipes.

# Output:
# One line per test, and the differences for each test that fails.

# Example:
# ./bin/run-program-tests.sh

program_dir=$(realpath program-tests/maze)
exit_code=0

# Runs the program, answers each call with the next argument (or "ok" once
# they run out), and compares the calls, the output and the exit code.
check() {
    name="$1"
    expected_calls=$(printf '%b' "$2")
    expected_output="$3"
    expected_exit_code="$4"
    shift 4

    work_dir=$(mktemp -d)
    cp -r "${program_dir}" "${work_dir}/program"
    mkfifo "${work_dir}/calls" "${work_dir}/replies"

    # The pipes are opened for reading and writing, so that neither open waits
    # for the program. A last line tells the loop that the program has ended.
    exec 3<> "${work_dir}/calls" 4<> "${work_dir}/replies"
    (
        INTEROP_CALLS="${work_dir}/calls" INTEROP_REPLIES="${work_dir}/replies" \
            bin/run-program.sh "${work_dir}/program" > "${work_dir}/output" 2>&1
        echo $? > "${work_dir}/exit_code"
        echo "program_ended" >&3
    ) &

    calls=""
    while IFS= read -r line <&3 && [ "${line}" != "program_ended" ]; do
        calls="${calls}${line}
"
        case "${line}" in @*) continue ;; esac
        printf '%b\n' "${1:-ok}" >&4
        if [ $# -gt 0 ]; then shift; fi
    done
    exec 3<&- 4<&-

    actual_exit_code=$(cat "${work_dir}/exit_code")
    calls=$(printf '%s' "${calls}")
    output=$(tr -d '\r' < "${work_dir}/output")
    left_behind=$(pgrep wineserver)

    if [ "${calls}" = "${expected_calls}" ] && [ "${output}" = "${expected_output}" ] \
        && [ "${actual_exit_code}" = "${expected_exit_code}" ] && [ -z "${left_behind}" ]; then
        echo "${name}: passed"
    else
        echo "${name}: failed"
        echo "calls: expected '${expected_calls}', got '${calls}'"
        echo "output: expected '${expected_output}', got '${output}'"
        echo "exit code: expected ${expected_exit_code}, got ${actual_exit_code}"
        echo "Wine's server left running: ${left_behind:-no}"
        exit_code=1
    fi
}

check "calls carry their lines and replies reach the program" \
    '@launched\tprograms.stdout\nprogram_started\t0\nmove\t4\ncan_move\t5\nturn_left\t7' "finished" 3 \
    'ok' 'ok' 'ok\ttrue' 'ok'

check "a false reply takes the other branch" \
    '@launched\tprograms.stdout\nprogram_started\t0\nmove\t4\ncan_move\t5\nturn_right\t9' "finished" 3 \
    'ok' 'ok' 'ok\tfalse' 'ok'

check "an error reply stops the program with exit code 1" \
    '@launched\tprograms.stdout\nprogram_started\t0\nmove\t4' "" 1 \
    'ok' 'error\tYou walked into a wall'

check "a done reply stops the program with exit code 0" \
    '@launched\tprograms.stdout\nprogram_started\t0\nmove\t4' "" 0 \
    'ok' 'done'

exit ${exit_code}
