/*
 * Prints with their lines for Wine's cmd.
 *
 * Text that cmd writes to the original stdout goes down the pipe as
 * @stdout_written, with the line that was running, in place of stdout.
 * Text that a command sends elsewhere (> file, > nul, into the calls pipe)
 * is left alone.
 */

#include "wcmd.h"

/* Prints wait here until another line starts, a call is made or an event is sent. */
static char *text;
static size_t text_length, text_size;
static int text_line;

void worlds_send_stdout(void)
{
    int n;
    WCHAR *wide;

    if (!text_length) return;
    n = MultiByteToWideChar(CP_UTF8, 0, text, text_length, NULL, 0);
    wide = xalloc((n + 1) * sizeof(WCHAR));
    MultiByteToWideChar(CP_UTF8, 0, text, text_length, wide, n);
    worlds_start_event("@stdout_written");
    worlds_add_number(text_line);
    worlds_add_field(wide, n);
    worlds_end_event();
    free(wide);
    text_length = 0;
}

/* Returns TRUE when the text went to the pipe in place of stdout. */
BOOL worlds_output(const WCHAR *message, DWORD length, HANDLE handle)
{
    int size;

    if (!worlds_enabled || handle != worlds_original_stdout || !length) return FALSE;
    if (text_length && text_line != worlds_last_line) worlds_send_stdout();
    text_line = worlds_last_line;
    size = WideCharToMultiByte(CP_UTF8, 0, message, length, NULL, 0, NULL, NULL);
    if (text_length + size + 1 > text_size)
    {
        text_size = (text_length + size + 1) * 2;
        text = xrealloc(text, text_size);
    }
    WideCharToMultiByte(CP_UTF8, 0, message, length, text + text_length, size, NULL, NULL);
    text_length += size;
    /* echo ends a line with \r\n, and the page wants \n. */
    if (text_length >= 2 && text[text_length - 2] == '\r' && text[text_length - 1] == '\n')
    {
        text[text_length - 2] = '\n';
        text_length--;
    }
    return TRUE;
}
