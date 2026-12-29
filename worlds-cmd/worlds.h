/* Worlds tracing for Wine's cmd, shared by the files in this folder. */

#ifndef WORLDS_H
#define WORLDS_H

/* The lines being read, set by fetch_next_line. */
extern int worlds_parse_line, worlds_parse_first_line;

/* Set when WORLDS_TRACE_FILE and INTEROP_CALLS are both set. */
extern BOOL worlds_enabled;
extern HANDLE worlds_original_stdout, worlds_original_stderr;

/* The line of the last @line_started. */
extern int worlds_last_line;

void worlds_start(void);
int worlds_line_at(struct batch_context *ctx, ULONGLONG position);
BOOL worlds_is_traced(const struct batch_context *ctx);
void worlds_line_started(int line);
void worlds_call_started(void);
void worlds_context_ending(void);
void worlds_finish(void);

/* Events are built with these and wait in a buffer until the next flush. */
void worlds_start_event(const char *name);
void worlds_add_field(const WCHAR *text, int length);
void worlds_add_field_a(const char *text);
void worlds_add_number(int number);
void worlds_end_event(void);
void worlds_flush(void);

/* Sends what is waiting before any other event: changes, and in later features, prints. */
void worlds_send_pending(void);
void worlds_send_changes(void);

#endif
