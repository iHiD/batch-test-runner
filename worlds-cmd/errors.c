/*
 * Structured errors for Wine's cmd.
 *
 * When cmd writes an error message to the original stderr, this sends
 * @error_raised with the line, a type named from the message and the message,
 * then one @error_frame_added for each level of the traced file. cmd still
 * writes the message to stderr, and the program carries on as before.
 */

#include "wcmd.h"

UINT worlds_last_message;

static const char *message_type(UINT id, BOOL *syntax)
{
    *syntax = FALSE;
    switch (id)
    {
    case WCMD_SYNTAXERR:        *syntax = TRUE; return "SyntaxError";
    case WCMD_BADPAREN:         *syntax = TRUE; return "MismatchedParentheses";
    case WCMD_BADTOKEN:         *syntax = TRUE; return "UnexpectedToken";
    case WCMD_ENDOFLINE:        *syntax = TRUE; return "UnexpectedEndOfLine";
    case WCMD_ENDOFFILE:        *syntax = TRUE; return "UnexpectedEndOfFile";
    case WCMD_NO_COMMAND_FOUND: return "CommandNotFound";
    case WCMD_NOTARGET:         return "LabelNotFound";
    case WCMD_MISSINGENV:       return "VariableNotDefined";
    case WCMD_DIVIDEBYZERO:     return "DivideByZero";
    case WCMD_NOOPERAND:        return "MissingOperand";
    case WCMD_NOOPERATOR:       return "MissingOperator";
    case WCMD_BADHEXOCT:        return "InvalidNumber";
    case WCMD_NOARG:            return "MissingArgument";
    case WCMD_ARGERR:           return "InvalidArgument";
    case WCMD_FILENOTFOUND:     return "FileNotFound";
    case WCMD_READFAIL:         return "ReadFailed";
    case WCMD_CALLINSCRIPT:     return "CallOutsideScript";
    case WCMD_LINETOOLONG:      return "LineTooLong";
    case WCMD_FILENAMETOOLONG:  return "FileNameTooLong";
    case WCMD_NYI:              return "NotImplemented";
    }
    return NULL;
}

static const char *system_type(DWORD code)
{
    switch (code)
    {
    case ERROR_FILE_NOT_FOUND:   return "FileNotFound";
    case ERROR_PATH_NOT_FOUND:   return "PathNotFound";
    case ERROR_ACCESS_DENIED:    return "AccessDenied";
    case ERROR_INVALID_FUNCTION: return "InvalidFunction";
    }
    return "SystemError";
}

/* message_id is the id of a message from cmd.rc, or 0 for the system's
   message for system_code. */
void worlds_error(const WCHAR *message, DWORD length, HANDLE handle, UINT message_id, DWORD system_code)
{
    const char *type;
    struct batch_context *ctx;
    BOOL syntax = FALSE;
    int line;

    /* A message that the program sends to nul, as the interop layer does, is no error. */
    if (!worlds_enabled || handle != worlds_original_stderr || !length) return;
    type = message_id ? message_type(message_id, &syntax) : system_type(system_code);
    if (!type) return;

    /* A syntax error stops its own line from running, so its line is the one
       being read. A parenthesis left open is reported where its block starts. */
    line = worlds_last_line;
    if (syntax && worlds_parse_line)
        line = message_id == WCMD_BADPAREN || message_id == WCMD_ENDOFFILE ? worlds_parse_first_line : worlds_parse_line;

    while (length && (message[length - 1] == L'\n' || message[length - 1] == L'\r')) length--;
    worlds_send_pending();
    worlds_start_event("@error_raised");
    worlds_add_field_a(syntax ? "syntax" : "runtime");
    worlds_add_number(line);
    worlds_add_field_a(type);
    worlds_add_field(message, length);
    worlds_end_event();

    /* One frame for each level of the traced file, innermost first. A level
       started by "call :label" is named after its label. */
    for (ctx = context; ctx; ctx = ctx->prev_context)
    {
        const WCHAR *label, *end;
        if (!worlds_is_traced(ctx)) continue;
        worlds_start_event("@error_frame_added");
        worlds_add_number(ctx == context && line ? line : ctx->worlds_line);
        worlds_add_field(L"main.bat", -1);
        label = ctx->command;
        while (label && (*label == L' ' || *label == L'\t')) label++;
        if (label && *label == L':')
        {
            for (end = label + 1; *end && *end != L' ' && *end != L'\t'; end++) {}
            worlds_add_field(label + 1, end - label - 1);
        }
        else worlds_add_field(L"", 0);
        worlds_end_event();
    }
    worlds_flush();
}
