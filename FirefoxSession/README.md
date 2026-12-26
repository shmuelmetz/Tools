# FirefoxSession (ooRexx)

Report on and tidy a Firefox session store: count the tabs, list them,
sort them, close duplicates, and close the YouTube tabs whose video is
private or gone.

A session store is a `mozLz40` container holding JSON. Both halves
already exist here, so this package adds neither: the container comes
from [RexxLZ4](../RexxLZ4/README.md) (`mozlz4.cls`, with the optional
native encoder for the rewrite), and the JSON from `json.cls`, which
ships with ooRexx. There is no third implementation of either format.

| File | What it holds |
|------|---------------|
| `ffsession.cls` | the session: read, write, windows, tabs, URLs, hosts, sorting |
| `ffyoutube.cls` | what a YouTube video is, and whether it is still there |
| `ffsession.rex` | the command |

## Running it

`mozlz4.cls` and `lz4.cls` must be findable, so put RexxLZ4's directory
and this one on `REXX_PATH`:

    set REXX_PATH=<tools>\RexxLZ4;<tools>\FirefoxSession
    rexx ffsession.rex count

where `<tools>` is wherever this repository is checked out.

The session file is `--file`, else the `FFSESSION_FILE` environment
variable, else the recovery file of the only Firefox profile. No path
is built into the code.

    rexx ffsession.rex count
    rexx ffsession.rex list [--youtube] [--max n] [--out file]
    rexx ffsession.rex hosts [--out file]
    rexx ffsession.rex sort title|url|host|accessed|length [--apply]
    rexx ffsession.rex dupes [--apply]
    rexx ffsession.rex dead [--apply] [--pause n]
    rexx ffsession.rex backup

`sort length` asks YouTube for the length of every video, 50 at a time,
and sorts shortest first; tabs it has no length for keep their order at
the end.

## Not losing a session

A session store is thousands of tabs that cannot be got back, so:

- **Nothing is written without `--apply`.** Every command reports first.
- **Every write copies the file aside first**, in the same directory, as
  `sessionstore-before-write-<stamp>.jsonlz4`. `backup` makes one on
  demand.
- **Every write is verified before it replaces anything**: the new
  session is serialized, compressed, decompressed, parsed again, and the
  text and the tab count compared. A mismatch raises an exception and
  writes nothing.
- **A write is refused while Firefox is running**, because Firefox
  would overwrite it at its next save. `--force` is for a session file
  that is not the live one.
- **"I could not tell" is never "it is gone".** `ffYouTubeStatus`
  answers `LIVE`, `PRIVATE`, `REMOVED` or `UNKNOWN`, and `dead --apply`
  closes only the private and removed ones. A rate limit, a failed
  fetch or a batch that reported nothing leaves the tab alone.

## How the YouTube lookups work

Two public endpoints, neither of which needs a key or a sign-in:

- `/oembed` — 200 the video is there, 401 or 403 private, 404 or 400
  removed or never existed.
- `/watch_videos?video_ids=` — up to 50 ids at a time; the page it
  returns holds `ytInitialData`, whose playlist panel gives each
  video's length, title and channel. A batch led by a dead video
  returns no playlist, so every batch is led by one known to answer,
  and that leader is dropped from the result unless it was asked for.

The fetches go through `curl`.

## Speed

Measured on 26 Dec 2026, on a session of 2,795 tabs (3.2 MB
compressed, 16.9 MB of JSON):

| Step | Time |
|------|------|
| decompress the container | 0.5 s |
| parse the JSON (`json.cls`) | 3.1 s |
| compress it again, native encoder | 0.03 s |
| compress it again, ooRexx encoder | 15.1 s |

So a report costs about four seconds, and a rewrite costs four more
with the native encoder in place, or nineteen without it.

## Requires

- ooRexx 5.2 or later, with `json.cls` (part of the distribution)
- [RexxLZ4](../RexxLZ4/README.md) on `REXX_PATH`
- `curl` on `PATH`, for the YouTube commands only

Written by Claude (Opus 5), 26 December 2026, for Seymour J. Metz
(H: Shmuel שמואל בן לייביש ולאה). License: MIT.
