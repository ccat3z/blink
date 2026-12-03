# Logging

## File log

`Zuse` is the app-wide logger (`Blink/Logging/Zuse.swift`). By default it
writes to stdout only, which an OTA-installed build cannot show. **Settings >
Diagnostics > File log** (standard defaults key `ZuseFileLogging`) makes the
next launch also append to `Documents/blink.log` (5 MB, wiped on the launch
after it exceeds that). The file is reachable from Files (On My iPhone >
Blink) and from the shell as `~/Documents/blink.log`.

The handlers are built once per process, so the switch applies on relaunch.
Use `Zuse.logger(.machine, "<Sub>")` in Swift and `[[ZuseLog machine:@"<Sub>"]
info:...]` in Objective-C; the subcomponent is the label to grep for.

## Mosh diagnostics

The mosh client is a black box (binary xcframework), so Blink logs around it,
all under `Machine/Mosh`:

- `main: restore|bootstrap` — which path a session took.
- `bootstrap ip/family/port` — the server address the client will send to.
  It is a literal address the client never re-resolves.
- `mosh_main start … state=N B … <network path>` — right before the client
  runs: address family, snapshot size, terminal size and the `NWPathMonitor`
  snapshot (`Machine/Network` logs every path change).
- `first mosh output after Xs …; N input bytes written before it` — from
  `TermDevice`, which watches the output pipes. A resumed client that is
  never answered shows input bytes but no first output. mosh's stderr is
  logged (truncated) as `stderr: …`.
- `mosh_main exit after Xs`.
- `suspend: state captured in Xs` / `no state within Xs` — the snapshot
  capture on lock/background (main thread, 2 s cap). `state encoded …` is the
  callback from the mosh thread.
- `payload suspend: snapshot=…`, `warm resume: client restarts from the
  archived state`, `cold start with snapshot NB` — the archive lifecycle in
  `TermSessionPayload`. A warm resume means the client ran *past* the archived
  snapshot; if the process then dies without another suspend, the archive is
  stale and the server will silently drop the resumed client (mosh rejects
  state older than what it has already seen).
- `archive <key> … written Xs ago` — `SessionStore` on a cold resume, to
  compare against the last `warm resume`.
- `page rebuilt in the background: leaving the suspended session asleep` /
  `… in the foreground: resuming` — `TermController` when WebKit rebuilt the
  page (`deviceIsReady` / `viewIsReadyAgain`). Only a foreground rebuild may
  resume a suspended session: one resumed in the background runs past the
  archive with nobody to see it, and the next cold restore from that archive
  hangs on "last contact" (seen on 2026-12-03: background rebuild at 12:24,
  stale cold restore at 13:08, every archive derived from it poisoned too).

Server side, when a resumed client hangs on "last contact Xs ago":
`tcpdump -ni any udp port <port>` shows whether its packets arrive and
whether the server answers; the syslog "connected from host" entry shows
whether the server ever re-attached to it.
