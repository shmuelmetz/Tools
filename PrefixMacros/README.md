# PrefixMacros

Prefix macros for THE and for XEDIT under CMS that insert prettyprinted
control structures, with automatic adjustment of indentation level and
cursor. Seymour J. Metz (H: Shmuel שמואל בן לייביש ולאה) wrote the
XEDIT macros for REXX, assembler structured programming macros and GML
at Logicon, under VM/SP HPO V6. Claude Opus 5.5 (Anthropic) wrote the
ooRexx, NetRexx and PL/I macros, updated the assembler prefix macro for
the HLASM Toolkit structured programming macros, and extended the REXX
and GML macros.

| Macro (THE / XEDIT) | Language |
|---------------------|----------|
| `pfxrexx.the` / `PFXREXX XEDIT` | REXX |
| `pfxoorexx.the` / `PFXOOREX XEDIT` | ooRexx |
| `pfxnetrexx.the` / `PFXNETRE XEDIT` | NetRexx |
| `pfxpli.the` / `PFXPLI XEDIT` | PL/I |
| `pfxhlasm.the` / `PFXHLASM XEDIT` | HLASM Toolkit structured macros |
| `pfxgmlw.the` / `PFXGMLW XEDIT` | Waterloo GML |
| `pfxgmlss.the` / `PFXGMLSS XEDIT` | DCF GML Starter Set |

The macros are in Classic Rexx, and run under CMS and under THE with
Regina.

## Use

You make each prefix command known to the editor with
`SET PREFIX SYNONYM`, normally from a profile for the file type, e.g.,
`SET PREFIX SYNONYM DO PFXREXX`. The command inserts a template for a
control structure, sets the cursor and indentation from the line above,
and sets commands pending on the body lines: when you complete a body
line, the macro adds a new one below it, and it deletes a body line you
leave as inserted. The GML macros take one synonym, `:`, with the tag
as the operand (`:H1`). `Prefix.Macros.pdf` (also
`Prefix.Macros.odt`) lists the commands for each language;
`pfx.slides.pdf` and `.odp` hold the slides.

For THE, `PROFILE.THE` sets XEDIT compatibility and calls `pfx.the`,
which issues the `SET PREFIX SYNONYM` commands for the file's type
(ASM, HLASM; CMD, EXEC, REXX ...; SCRIPT; CLS, ORX, REX; NRX; PLI,
PL1). For XEDIT, the comments at the top of each macro list the
commands for its profile.

## Package

The package holds the THE and XEDIT macros, the THE setup files
(`PROFILE.THE`, `pfx.the`), the documentation, `pfx-credits.txt`,
`README.md` and the license.

## License

MIT; see LICENSE.
