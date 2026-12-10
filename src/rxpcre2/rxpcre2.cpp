/* rxpcre2.cpp -- native methods of the ooRexx PCRE2 class (pcre2.cls)
 *
 * Perl-compatible regular expressions for ooRexx, by the PCRE2 library
 * (8-bit code units; https://www.pcre.org/).  pcre2.cls holds the public
 * classes and calls these private methods; see it for the interface.
 *
 * Every method reports a failure by returning a string beginning with
 * "\0" followed by the message, and pcre2.cls raises the condition, so
 * that the messages and their documentation are in one place.  No C++
 * exception is thrown (built with -fno-exceptions): one must never cross
 * into the interpreter.
 *
 * Requires: ooRexx 5.3 headers (oorexxapi.h), PCRE2 10.34 or later
 * (PCRE2_MATCH_INVALID_UTF).  Build: GNUmakefile.
 *
 * Written by Claude (Opus 5.5), 9 Dec 2026, for Seymour J. Metz (Shmuel).
 */

#define PCRE2_CODE_UNIT_WIDTH 8
#include <pcre2.h>
#ifdef __MINGW32__
#undef SSIZE_MAX                // MinGW's limits.h and ooRexx's rexxapitypes.h
#endif                          // both define it (the same value)
#include <oorexxapi.h>
#include <string.h>
#include <stdio.h>

namespace {

// The compiled pattern of self (.nil once freed or never compiled).
pcre2_code *codeOf(RexxMethodContext *context)
{
    RexxObjectPtr p = context->GetObjectVariable("CODE");
    if (p == NULLOBJECT || p == context->Nil())
        return NULL;
    return (pcre2_code *)context->PointerValue((RexxPointerObject)p);
}

// A failure, as pcre2.cls expects it: "\0" and the message.
RexxObjectPtr failure(RexxMethodContext *context, const char *msg)
{
    char buf[400];
    buf[0] = '\0';
    size_t n = strlen(msg);
    if (n > sizeof buf - 1)
        n = sizeof buf - 1;
    memcpy(buf + 1, msg, n);
    return context->NewString(buf, n + 1);
}

// PCRE2's text for an error code.
void errorText(int code, char *buf, size_t size)
{
    if (pcre2_get_error_message(code, (PCRE2_UCHAR *)buf, size) < 0)
        snprintf(buf, size, "PCRE2 error %d", code);
}

// Compile options for the flag letters; false if a letter is not one.
bool optionsOf(const char *flags, uint32_t *options, char *bad)
{
    *options = 0;
    for (const char *f = flags; *f; f++)
    {
        switch (*f)
        {
            case 'i': case 'I': *options |= PCRE2_CASELESS; break;
            case 'm': case 'M': *options |= PCRE2_MULTILINE; break;
            case 's': case 'S': *options |= PCRE2_DOTALL; break;
            case 'x': case 'X': *options |= PCRE2_EXTENDED; break;
            case 'n': case 'N': *options |= PCRE2_NO_AUTO_CAPTURE; break;
            case 'u': case 'U': *options |= PCRE2_UTF | PCRE2_MATCH_INVALID_UTF; break;
            case ' ': break;
            default: *bad = *f; return false;
        }
    }
    return true;
}

}  // namespace

/* compile(pattern, flags): compile pattern into self's CODE variable.
 * Returns "" or a failure:
 *   flag 'c' is not one of i m s x n u
 *   at offset n: PCRE2's message
 */
RexxMethod2(RexxObjectPtr, pcre2_compile_method, RexxStringObject, pattern, CSTRING, flags)
{
    uint32_t options;
    char bad = 0;
    char msg[300];
    if (!optionsOf(flags, &options, &bad))
    {
        snprintf(msg, sizeof msg, "flag '%c' is not one of i m s x n u", bad);
        return failure(context, msg);
    }
    int code;
    PCRE2_SIZE offset;
    pcre2_code *re = pcre2_compile((PCRE2_SPTR)context->StringData(pattern),
                                   context->StringLength(pattern), options,
                                   &code, &offset, NULL);
    if (re == NULL)
    {
        char text[256];
        errorText(code, text, sizeof text);
        snprintf(msg, sizeof msg, "at offset %zu: %s", (size_t)offset, text);
        return failure(context, msg);
    }
    pcre2_jit_compile(re, PCRE2_JIT_COMPLETE);  // where JIT is available; else interpreted
    pcre2_code *old = codeOf(context);
    if (old != NULL)
        pcre2_code_free(old);
    context->SetObjectVariable("CODE", context->NewPointer(re));
    return context->NullString();
}

/* uninit: free the compiled pattern. */
RexxMethod0(RexxObjectPtr, pcre2_free_method)
{
    pcre2_code *re = codeOf(context);
    if (re != NULL)
        pcre2_code_free(re);
    context->SetObjectVariable("CODE", context->Nil());
    return NULLOBJECT;
}

/* exec(subject, start): match from byte start (1-based).  Returns .nil
 * (no match), an array (position, length) for the match and each group
 * (position 0, length 0 for a group that did not take part), or a
 * failure: "matching failed: PCRE2's message".
 */
RexxMethod2(RexxObjectPtr, pcre2_exec_method, RexxStringObject, subject, stringsize_t, start)
{
    pcre2_code *re = codeOf(context);
    if (re == NULL)
        return failure(context, "the pattern is not compiled");
    const char *s = context->StringData(subject);
    size_t len = context->StringLength(subject);
    if (start < 1 || start > len + 1)
        return context->Nil();
    pcre2_match_data *md = pcre2_match_data_create_from_pattern(re, NULL);
    int rc = pcre2_match(re, (PCRE2_SPTR)s, len, start - 1, 0, md, NULL);
    RexxObjectPtr result;
    if (rc == PCRE2_ERROR_NOMATCH)
        result = context->Nil();
    else if (rc < 0)
    {
        char text[256], msg[300];
        errorText(rc, text, sizeof text);
        snprintf(msg, sizeof msg, "matching failed: %s", text);
        result = failure(context, msg);
    }
    else
    {
        uint32_t groups = pcre2_get_ovector_count(md);
        PCRE2_SIZE *ov = pcre2_get_ovector_pointer(md);
        RexxArrayObject a = context->NewArray(2 * groups);
        for (uint32_t g = 0; g < groups; g++)
        {
            bool unset = ov[2 * g] == PCRE2_UNSET;
            context->ArrayAppend(a, context->StringSizeToObject(unset ? 0 : ov[2 * g] + 1));
            context->ArrayAppend(a, context->StringSizeToObject(unset ? 0 : ov[2 * g + 1] - ov[2 * g]));
        }
        result = a;
    }
    pcre2_match_data_free(md);
    return result;
}

/* lines(text): the lines of text (separated by line feeds; a final line
 * feed ends the last line) that the pattern matches, each line matched
 * alone: an array (line number, position in the line, matched text) for
 * each, the first match in the line, or a failure: "matching failed on
 * line n: PCRE2's message".
 */
RexxMethod1(RexxObjectPtr, pcre2_lines_method, RexxStringObject, text)
{
    pcre2_code *re = codeOf(context);
    if (re == NULL)
        return failure(context, "the pattern is not compiled");
    const char *s = context->StringData(text);
    size_t len = context->StringLength(text);
    pcre2_match_data *md = pcre2_match_data_create_from_pattern(re, NULL);
    RexxArrayObject out = context->NewArray(16);
    RexxObjectPtr result = out;
    size_t at = 0, line = 0;
    while (at < len)
    {
        const char *nl = (const char *)memchr(s + at, '\n', len - at);
        size_t end = nl ? (size_t)(nl - s) : len;
        line++;
        int rc = pcre2_match(re, (PCRE2_SPTR)(s + at), end - at, 0, 0, md, NULL);
        if (rc >= 0)
        {
            PCRE2_SIZE *ov = pcre2_get_ovector_pointer(md);
            RexxArrayObject hit = context->NewArray(3);
            context->ArrayAppend(hit, context->StringSizeToObject(line));
            context->ArrayAppend(hit, context->StringSizeToObject(ov[0] + 1));
            context->ArrayAppend(hit, context->NewString(s + at + ov[0], ov[1] - ov[0]));
            context->ArrayAppend(out, hit);
        }
        else if (rc != PCRE2_ERROR_NOMATCH)
        {
            char t[256], msg[340];
            errorText(rc, t, sizeof t);
            snprintf(msg, sizeof msg, "matching failed on line %zu: %s", line, t);
            result = failure(context, msg);
            break;
        }
        at = end + 1;
    }
    pcre2_match_data_free(md);
    return result;
}

/* names: an array (name, group number) for each named group. */
RexxMethod0(RexxObjectPtr, pcre2_names_method)
{
    pcre2_code *re = codeOf(context);
    RexxArrayObject out = context->NewArray(4);
    if (re == NULL)
        return out;
    uint32_t count = 0, size = 0;
    PCRE2_SPTR table = NULL;
    pcre2_pattern_info(re, PCRE2_INFO_NAMECOUNT, &count);
    pcre2_pattern_info(re, PCRE2_INFO_NAMEENTRYSIZE, &size);
    pcre2_pattern_info(re, PCRE2_INFO_NAMETABLE, &table);
    for (uint32_t i = 0; i < count; i++)
    {
        PCRE2_SPTR e = table + (size_t)i * size;
        context->ArrayAppend(out, context->NewStringFromAsciiz((const char *)e + 2));
        context->ArrayAppend(out, context->StringSizeToObject((e[0] << 8) | e[1]));
    }
    return out;
}

/* version: the PCRE2 library's version, e.g. "10.49 2026-10-24". */
RexxMethod0(RexxObjectPtr, pcre2_version_method)
{
    char v[64];
    if (pcre2_config(PCRE2_CONFIG_VERSION, v) < 0)
        strcpy(v, "unknown");
    return context->NewStringFromAsciiz(v);
}

RexxMethodEntry rxpcre2_methods[] = {
    REXX_METHOD(pcre2_compile_method, pcre2_compile_method),
    REXX_METHOD(pcre2_free_method, pcre2_free_method),
    REXX_METHOD(pcre2_exec_method, pcre2_exec_method),
    REXX_METHOD(pcre2_lines_method, pcre2_lines_method),
    REXX_METHOD(pcre2_names_method, pcre2_names_method),
    REXX_METHOD(pcre2_version_method, pcre2_version_method),
    REXX_LAST_METHOD()
};

RexxPackageEntry rxpcre2_package_entry = {
    STANDARD_PACKAGE_HEADER
    REXX_INTERPRETER_5_0_0,     // ooRexx 5.0 or later
    "rxpcre2",
    "1.0.0",
    NULL,                       // no load function
    NULL,                       // no unload function
    NULL,                       // no routines
    rxpcre2_methods
};

OOREXX_GET_PACKAGE(rxpcre2);
