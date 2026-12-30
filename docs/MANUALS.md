# The reference manuals

Every reference manual this project is read against, with where it is on this
machine and where anyone else may fetch it. Shmuel's rule, 30 December 2026:
"Every project should include the link to reference manuals: locally as full
paths and in github as urls."

Local paths are written with environment variables, not a home directory,
since this repository is public: they are full paths once the shell expands
them. The roots are

| Root | What is in it |
|---|---|
| `%LOCALAPPDATA%\manuals\z_OS_V3R2.text\` | the z/OS V3R2 set as extracted text, one `.pdf.txt` per manual -- what to grep. `z_OS_V3R2.tsv` indexes it, and its `#root` line names the directory of PDFs |
| `%LOCALAPPDATA%\manuals\z_VM_V7R5.text\` | the z/VM V7R5 set, the same way, indexed by `z_VM_V7R5.tsv` |
| `%USERPROFILE%\Documents\IBM\zOS\V3R2\zOS320-Indexed-PDF-package-(2026-07-31)\` | the z/OS PDFs -- read a syntax diagram here, since the extraction turns one into rubble |

Every URL below answered 200 when it was written. A manual with no local copy
is listed saying so rather than left out: the absence is information, and an
invented URL is not.

The tools are read against the manuals of the systems they
run on or target.

## On this machine

| FORM | Title | Local (under a root above) | URL |
|---|---|---|---|
| SC19-3621-70 | *z/OS ISPF Edit and Edit Macros* | `z_OS_V3R2.text\f54em00_v3r2.pdf.txt` | <https://www.ibm.com/docs/en/SSLTBW_3.2.0/pdf/f54em00_v3r2.pdf> |
| SC24-6252-01 | *z/VM: CMS Pipelines User's Guide and Reference* (the documents cite SC24-6252 without an edition) | `z_VM_V7R5.text\c2462521.pdf.txt` | <https://www.ibm.com/docs/en/SSB27U_7.5.0/pdf/c2462521.pdf> |

## Cited, with no local copy

| What | Where it stands |
|---|---|
| GC20-0001-03 | *IBM System/370 and 4300 Processors Bibliography*, cited for how form numbers work; no copy on this machine |

## Adding to this file

A manual joins the table when the project first cites it, in the same change
as the citation. For a z/OS manual the URL is
`https://www.ibm.com/docs/en/SSLTBW_3.2.0/pdf/` followed by the catalogue's own
file name, and for a z/VM one `https://www.ibm.com/docs/en/SSB27U_7.5.0/pdf/`
the same way. **Take the file name from the catalogue, never from the pattern
of a sibling's** -- six ISPF names guessed that way on 30 December 2026 were
all wrong -- and check the URL before committing it.
