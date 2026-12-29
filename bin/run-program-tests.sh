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
    if [ -n "${main_file:-}" ]; then cp "${main_file}" "${work_dir}/program/main.bat"; fi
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
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t4\nmove\t4\n@line_started\t5\ncan_move\t5\n@line_started\t6\n@line_started\t7\nturn_left\t7\n@line_started\t11\n@stdout_written\t11\tfinished\\n\n@line_started\t12' "" 3 \
    'ok' 'ok' 'ok\ttrue' 'ok'

check "a false reply takes the other branch" \
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t4\nmove\t4\n@line_started\t5\ncan_move\t5\n@line_started\t6\n@line_started\t9\nturn_right\t9\n@line_started\t11\n@stdout_written\t11\tfinished\\n\n@line_started\t12' "" 3 \
    'ok' 'ok' 'ok\tfalse' 'ok'

check "an error reply stops the program with exit code 1" \
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t4\nmove\t4' "" 1 \
    'ok' 'error\tYou walked into a wall'

check "a done reply stops the program with exit code 0" \
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t4\nmove\t4' "" 0 \
    'ok' 'done'

main_file=program-tests/variables.bat check "each line sends the variables it changed, and a call into a label sends its lines" \
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t3\n@variable_changed\t3\tsteps\t0\n@line_started\t4\n@line_started\t9\n@variable_changed\t9\tsteps\t2\n@line_started\t10\nmove\t10\n@line_started\t11\n@line_started\t5\n@variable_changed\t5\tpath\tC:\\\\maze\n@line_started\t6' "" 0

main_file=program-tests/loop.bat check "a loop on one line sends its line again for each call" \
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t3\nturn_left\t3\n@line_started\t3\nturn_left\t3\n@line_started\t4\n@variable_changed\t4\tn\t3\n@line_started\t5' "" 0

main_file=program-tests/many-lines.bat check "after 10,000 lines the tracer stops and the program carries on" \
    "$(printf '@launched\\tprograms.stdout\\tprograms.executed_lines\\tprograms.structured_errors\\tprograms.stdout_per_line\\nprogram_started\\t0\\n@line_started\\t1\\n@line_started\\t2\\n@line_started\\t3'
       awk 'BEGIN { printf "\n@variable_changed\t3\tn\t0"
                    for (k = 1; k < 4999; k++) printf "\n@line_started\t5\n@variable_changed\t5\tn\t%d\n@line_started\t6", k
                    printf "\n@line_started\t5\n@lines_stopped\t5\n@stdout_written\t5\tdone 6000\\\\n" }')" \
    "" 0

main_file=program-tests/prints.bat check "each print goes on the pipe with its line, and a print into a file stays out" \
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t3\n@stdout_written\t3\tbefore\\n\n@line_started\t4\n@line_started\t10\n@stdout_written\t10\tsaid hi\\n\n@line_started\t11\n@line_started\t5\n@stdout_written\t5\tno new line\n@line_started\t6\nmove\t6\n@line_started\t7\n@line_started\t8' "" 0

main_file=program-tests/errors.bat check "each error sends its line, its type and a frame for each level" \
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t3\nmove\t3\n@line_started\t4\n@line_started\t10\n@error_raised\truntime\t10\tCommandNotFound\tCan'"'"'t recognize '"'"'nosuch'"'"' as an internal or external command, or batch script.\n@error_frame_added\t10\tmain.bat\tinner\n@error_frame_added\t4\tmain.bat\t\n@line_started\t11\n@error_raised\tsyntax\t5\tUnexpectedToken\tSyntax error: unexpected x echo hi\n@error_frame_added\t5\tmain.bat\t\n@line_started\t6\n@stdout_written\t6\tafter\\n\n@line_started\t7\n@error_raised\truntime\t7\tDivideByZero\tDivision by zero error.\n@error_frame_added\t7\tmain.bat\t\n@line_started\t8' \
    "Can't recognize 'nosuch' as an internal or external command, or batch script.
Syntax error: unexpected x echo hi
Division by zero error." 0

main_file=program-tests/unclosed.bat check "a block left open is reported where it starts" \
    '@launched\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\nprogram_started\t0\n@line_started\t1\n@line_started\t2\n@line_started\t3\nmove\t3\n@error_raised\tsyntax\t4\tMismatchedParentheses\tMismatch in parentheses.\n@error_frame_added\t4\tmain.bat\t' \
    "Mismatch in parentheses." 255

exit ${exit_code}
