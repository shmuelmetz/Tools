# Baen-Extractor

ooRexx script that extracts each book in a Baen Free Library archive
to a separate zip file. Supports HTML (`.htm`, `.html`) and PDF
(`.pdf`) book formats.

## Usage

```
rexx baen-extract.rex [srcDir] [outDir] [dryRun] [verbose] [overwrite]
```

The arguments go by position; put a path with blanks in double quotes.

| Argument | Default | Description |
|---|---|---|
| `srcDir` | `BAEN_SOURCE`, else `M:\BAEN` | Source directory tree |
| `outDir` | Current directory | Output directory for per-book zips |
| `dryRun` | `0` | `1`: list books found, and their files, without creating zips |
| `verbose` | `0` | `1`: show each file added to each zip |
| `overwrite` | `0` | `1`: replace existing output zips |

Environment:
- `BAEN_SOURCE` — the source directory tree, if `srcDir` is not given

## Directory structure assumed

```
M:\BAEN\
  BookTitle\          ← book directory → BookTitle.zip
    book.html
    book.pdf
  SeriesName\         ← series grouping (no book files directly)
    Volume1\          ← book directory → Volume1.zip
      vol1.html
    Volume2\
      vol2.html
```

If books in different series have the same directory name, each zip gets
the series name too: `SeriesName - Volume1.zip`.

## Requirements

- ooRexx 5.x
- info-zip `zip.exe` (MSYS2, Git for Windows, or standalone)

## Author

Seymour J. Metz (H: Shmuel שמואל בן לייביש ולאה) <smetz3@gmu.edu>

## License

MIT — see [LICENSE](LICENSE).
