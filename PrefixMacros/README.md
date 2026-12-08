# PrefixMacros

Prefix macros for THE and for XEDIT under CMS that insert prettyprinted
control structures, by Seymour J. Metz (H: Shmuel שמואל בן לייביש ולאה).
The author originally wrote the XEDIT macros by hand under VM/SP HPO
V6. The generator, the GML, ooRexx, NetRexx and PL/I macros, and the
November 2026 changes to the others were developed with AI assistance
from Claude Opus 5.5 (Anthropic); the first line of each macro says
which.

| Macro (THE / XEDIT) | Language |
|---------------------|----------|
| `pfxrexx.the` / `PFXREXX XEDIT` | REXX |
| `pfxoorexx.the` / `PFXOOREX XEDIT` | ooRexx |
| `pfxnetrexx.the` / `PFXNETRE XEDIT` | NetRexx |
| `pfxpli.the` / `PFXPLI XEDIT` | PL/I |
| `pfxhlasm.the` / `PFXHLASM XEDIT` | HLASM Toolkit structured macros |
| `pfxgmlw.the` / `PFXGMLW XEDIT` | Waterloo GML |
| `pfxgmlss.the` / `PFXGMLSS XEDIT` | DCF GML Starter Set |

The macros are in Classic Rexx, to run under CMS and under THE with
Regina.

## Use

Each command is a prefix command, made known to the editor with
`SET PREFIX SYNONYM`, normally from a profile for the file type, e.g.
`SET PREFIX SYNONYM DO PFXREXX`. It inserts a template for a control
structure, with the cursor and indentation set from the line above, and
with commands set pending on the body lines: a body line you complete
gets a new one below it, and a body line left as inserted is deleted.
The GML macros take one synonym, `:`, with the tag as the operand
(`:H1`). The full list of commands for each language is in
`Prefix.Macros.pdf` (also `Prefix.Macros.odt`), with slides in
`pfx.slides.pdf` and `.odp`.

For THE, `PROFILE.THE` sets XEDIT compatibility and calls `pfx.the`,
which issues the `SET PREFIX SYNONYM` commands for the file's type
(ASM, HLASM; CMD, EXEC, REXX ...; SCRIPT; CLS, ORX, REX; NRX; PLI,
PL1). For XEDIT, the comments at the top of each macro list the
commands for its profile.

## Package

The release zip (`make release`) holds the THE and XEDIT macros, the
THE setup files, the documentation, `pfx-credits.txt`, this README and
the license. The macros are generated from `src/` and `lang/` by the
ooRexx generator in `gen/`; see `GNUmakefile` and
`docs/prefix-macro-framework.md`. Sources for the language definitions
are in `BIBLIOGRAPHY.md`.

## License

MIT; see LICENSE.
