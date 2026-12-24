#!/bin/bash
# Parse and run the updater-script with Android 4.4's own edify parser and stand-in functions
set -eu; cd "$(dirname "$0")"; H=$PWD; T=$(mktemp -d); cd "$T"
curl -fsSL --retry 4 https://android.googlesource.com/platform/bootable/recovery/+archive/refs/tags/android-4.4.4_r1/edify.tar.gz | tar xz
bison -d -o parser.c parser.y 2>/dev/null; flex -o lexer.c lexer.l 2>/dev/null
cat > run.c <<'C'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "expr.h"
extern int yyparse(Expr** root, int* error_count);
struct yy_buffer_state; struct yy_buffer_state* yy_scan_string(const char*);
static Value* Fake(const char* name, State* st, int argc, Expr* argv[]) {
    char** a = ReadVarArgs(st, argc, argv); if (!a) return NULL; int rc = 0;
    if (!strcmp(name, "run_program")) { const char* k = argc > 1 ? a[1] : "kernel"; rc = getenv("BAD") && !strcmp(getenv("BAD"), k); printf("run %s\n", k); }
    else if (!strcmp(name, "package_extract_dir")) printf("extract %s\n", a[0]);
    else if (!strcmp(name, "ui_print")) printf("  | %s\n", a[0]);
    char b[9]; sprintf(b, "%d", rc); return StringValue(strdup(b)); }
int main(int c, char** v) {
    const char* f[] = {"ui_print","show_progress","package_extract_dir","set_perm","set_perm_recursive","set_metadata","set_metadata_recursive","symlink","run_program"};
    RegisterBuiltins(); for (int i = 0; i < 9; i++) RegisterFunction(f[i], Fake); FinishRegistration();
    static char s[1 << 20]; s[fread(s, 1, sizeof s - 1, stdin)] = 0; Expr* e; int n = 0; yy_scan_string(s);
    int r = yyparse(&e, &n); if (r || n) { printf("PARSE ERROR\n"); return 2; }
    State st = {NULL, s, NULL}; char* x = Evaluate(&st, e); printf(x ? "end: ok\n" : "end: aborted\n"); return x ? 0 : 1; }
C
gcc -w -std=gnu99 -o run run.c expr.c parser.c lexer.c
sed 's#^@SYSTEM@$#symlink("toolbox", "/system/bin/ls");\nset_metadata("/system/bin/su", "uid", 0, "gid", 0, "mode", 06755);#' "$H/updater-script" > s
t() { got=$(BAD=$2 ./run < s | grep -v '^  |' | tr '\n' ',') || true; if [ "$got" = "$3" ]; then echo "PASS $1"; else echo "FAIL $1: $got"; exit 1; fi; }
A="extract p1010,extract k,run check,"
t "everything works" none "${A}run kernel,run ready,run format,extract system,run verify,end: ok,"
t "other tablet: kernel not written" check "${A}end: aborted,"
t "kernel fails: CM11 not touched" kernel "${A}run kernel,end: aborted,"
t "old kernel running: asks to reboot" ready "${A}run kernel,run ready,end: ok,"
t "format fails: nothing copied" format "${A}run kernel,run ready,run format,end: aborted,"
t "bad copy: reported" verify "${A}run kernel,run ready,run format,extract system,run verify,end: aborted,"
BAD=ready ./run < s | grep '^  |'; echo "updater-script: ALL PASSED"
