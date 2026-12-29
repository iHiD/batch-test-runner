/*
 * Line tracing for Wine's cmd.
 *
 * If WORLDS_TRACE_FILE names a batch file (such as interop.main.bat) and
 * INTEROP_CALLS names the calls pipe, cmd sends @line_started before each
 * command of that file, and @variable_changed for each variable that a line
 * changed. Otherwise cmd behaves as it always has.
 */

#include "wcmd.h"

#define WORLDS_LINE_LIMIT 10000

BOOL worlds_enabled;
HANDLE worlds_original_stdout, worlds_original_stderr;
int worlds_last_line;
int worlds_parse_line, worlds_parse_first_line;

static BOOL started_up, lines_stopped;
static HANDLE pipe = INVALID_HANDLE_VALUE;
static WCHAR trace_name[MAX_PATH];

/* Byte offsets where each line of the traced file starts. */
static ULONGLONG *line_starts;
static unsigned line_count;

/* A second command on the same line sends no second @line_started, unless a
   call came between them, such as in "call maze move & call maze move". */
static struct batch_context *last_context;
static unsigned calls_made, calls_at_last_line, lines_sent;

/* The environment as it was when the last changes were sent. */
static WCHAR *snapshot;

/* Events wait here until the next call, so that a long loop makes few writes. */
static char *out;
static size_t out_len, out_size;

static void append(const char *text, size_t n)
{
    if (out_len + n + 1 > out_size)
    {
        out_size = (out_len + n + 1) * 2;
        out = xrealloc(out, out_size);
    }
    memcpy(out + out_len, text, n);
    out_len += n;
    out[out_len] = 0;
}

void worlds_flush(void)
{
    DWORD written;
    if (!worlds_enabled || !out_len) return;
    WriteFile(pipe, out, out_len, &written, NULL);
    out_len = 0;
}

void worlds_start_event(const char *name)
{
    append(name, strlen(name));
}

void worlds_end_event(void)
{
    append("\n", 1);
    if (out_len > 60000) worlds_flush();
}

/* Adds one field in UTF-8, with a tab, a new line, a carriage return and a
   backslash written as \t, \n, \r and \\. */
void worlds_add_field(const WCHAR *text, int length)
{
    char *utf8;
    int i, size;

    if (length < 0) length = wcslen(text);
    size = WideCharToMultiByte(CP_UTF8, 0, text, length, NULL, 0, NULL, NULL);
    utf8 = xalloc(size + 1);
    WideCharToMultiByte(CP_UTF8, 0, text, length, utf8, size, NULL, NULL);
    append("\t", 1);
    for (i = 0; i < size; i++)
    {
        switch (utf8[i])
        {
        case '\\': append("\\\\", 2); break;
        case '\t': append("\\t", 2); break;
        case '\n': append("\\n", 2); break;
        case '\r': append("\\r", 2); break;
        default: append(utf8 + i, 1);
        }
    }
    free(utf8);
}

void worlds_add_field_a(const char *text)
{
    append("\t", 1);
    append(text, strlen(text));
}

/* Adds a line number, or an empty field when there is none. */
void worlds_add_number(int number)
{
    char text[16];
    int n = number > 0 ? snprintf(text, sizeof(text), "\t%d", number) : snprintf(text, sizeof(text), "\t");
    append(text, n);
}

BOOL worlds_is_traced(const struct batch_context *ctx)
{
    const WCHAR *path, *slash;
    if (!worlds_enabled || !ctx || !ctx->batch_file) return FALSE;
    path = ctx->batch_file->path_name;
    slash = wcsrchr(path, L'\\');
    return !wcsicmp(slash ? slash + 1 : path, trace_name);
}

static void load_line_starts(const WCHAR *path)
{
    HANDLE h = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING, 0, NULL);
    char buffer[4096];
    ULONGLONG position = 0;
    DWORD got, i;
    unsigned allocated = 256;

    line_starts = xalloc(allocated * sizeof(*line_starts));
    line_starts[0] = 0;
    line_count = 1;
    if (h == INVALID_HANDLE_VALUE) return;
    while (ReadFile(h, buffer, sizeof(buffer), &got, NULL) && got)
    {
        for (i = 0; i < got; i++)
        {
            if (buffer[i] != '\n') continue;
            if (line_count == allocated)
            {
                allocated *= 2;
                line_starts = xrealloc(line_starts, allocated * sizeof(*line_starts));
            }
            line_starts[line_count++] = position + i + 1;
        }
        position += got;
    }
    CloseHandle(h);
}

void worlds_start(void)
{
    WCHAR calls[MAX_PATH];

    if (started_up) return;
    started_up = TRUE;
    worlds_original_stdout = GetStdHandle(STD_OUTPUT_HANDLE);
    worlds_original_stderr = GetStdHandle(STD_ERROR_HANDLE);
    if (!GetEnvironmentVariableW(L"WORLDS_TRACE_FILE", trace_name, ARRAY_SIZE(trace_name))) return;
    if (!GetEnvironmentVariableW(L"INTEROP_CALLS", calls, ARRAY_SIZE(calls))) return;
    pipe = CreateFileW(calls, GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING, 0, NULL);
    worlds_enabled = pipe != INVALID_HANDLE_VALUE;
}

/* The line of the traced file that starts at this byte offset, or 0 for any other file. */
int worlds_line_at(struct batch_context *ctx, ULONGLONG position)
{
    unsigned low = 0, high;
    if (!worlds_is_traced(ctx)) return 0;
    if (!line_starts) load_line_starts(ctx->batch_file->path_name);
    high = line_count;
    while (high - low > 1)
    {
        unsigned middle = (low + high) / 2;
        if (line_starts[middle] <= position) low = middle; else high = middle;
    }
    return low + 1;
}

/* Names that are cmd's own (=C:) or the interop layer's. */
static BOOL ignored_name(const WCHAR *entry)
{
    return entry[0] == L'=' || !wcsnicmp(entry, L"INTEROP_", 8) || !wcsnicmp(entry, L"WORLDS_", 7);
}

static WCHAR *copy_environment(void)
{
    WCHAR *env = GetEnvironmentStringsW(), *end = env, *copy;
    while (*end) end += wcslen(end) + 1;
    copy = xalloc((end - env + 1) * sizeof(WCHAR));
    memcpy(copy, env, (end - env + 1) * sizeof(WCHAR));
    FreeEnvironmentStringsW(env);
    return copy;
}

static const WCHAR *find_entry(const WCHAR *env, const WCHAR *name, size_t name_length)
{
    for (; *env; env += wcslen(env) + 1)
        if (!wcsnicmp(env, name, name_length) && env[name_length] == L'=') return env;
    return NULL;
}

/* Sends a @variable_changed for each variable that differs from the snapshot.
   A variable that a line removes sends nothing. */
void worlds_send_changes(void)
{
    WCHAR *now;
    const WCHAR *entry;

    /* Inside the world's library, the library's own local variables are set. */
    if (lines_stopped || !worlds_is_traced(context)) return;
    now = copy_environment();
    if (snapshot && worlds_last_line)
    {
        for (entry = now; *entry; entry += wcslen(entry) + 1)
        {
            const WCHAR *equals = wcschr(entry + 1, L'='), *before;
            if (!equals || ignored_name(entry)) continue;
            before = find_entry(snapshot, entry, equals - entry);
            if (before && !wcscmp(before, entry)) continue;
            worlds_start_event("@variable_changed");
            worlds_add_number(worlds_last_line);
            worlds_add_field(entry, equals - entry);
            worlds_add_field(equals + 1, -1);
            worlds_end_event();
        }
    }
    free(snapshot);
    snapshot = now;
}

/* In stdout.c */
void worlds_send_stdout(void);

void worlds_send_pending(void)
{
    worlds_send_stdout();
    worlds_send_changes();
}

void worlds_line_started(int line)
{
    if (!worlds_enabled || lines_stopped || line <= 0) return;
    if (line == worlds_last_line && context == last_context && calls_made == calls_at_last_line) return;
    worlds_send_pending();
    worlds_start_event("@line_started");
    worlds_add_number(line);
    worlds_end_event();
    worlds_last_line = line;
    last_context = context;
    context->worlds_line = line;
    calls_at_last_line = calls_made;
    if (++lines_sent >= WORLDS_LINE_LIMIT)
    {
        worlds_start_event("@lines_stopped");
        worlds_add_number(line);
        worlds_end_event();
        lines_stopped = TRUE;
        worlds_flush();
    }
}

/* A call is about to run, maybe to the world, so everything waiting goes first. */
void worlds_call_started(void)
{
    if (!worlds_enabled) return;
    calls_made++;
    worlds_send_pending();
    worlds_flush();
}

/* A level of the traced file is ending. Its last line's changes go now,
   before cmd undoes the level's setlocal. */
void worlds_context_ending(void)
{
    if (!worlds_is_traced(context)) return;
    worlds_send_pending();
}

/* The program is ending, so everything waiting goes now. */
void worlds_finish(void)
{
    if (!worlds_enabled) return;
    worlds_send_pending();
    worlds_flush();
}
