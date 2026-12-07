# Privacy and performance

## Privacy

MenuStats works fully offline. It makes no network connections of any kind: it does not check for
updates, send usage data or look up your public IP address. Updates come from Homebrew.

It needs no special permissions. It does not ask for Accessibility, Full Disk Access, Screen
Recording or admin rights, and it has no helper tool. Everything it shows comes from counters that any app
can read: CPU, memory, disk and network counters, the graphics driver's statistics and the battery's
registry entry.

The Top processes list shows process names and CPU use. It stays on your Mac and is read only while
the CPU popup is open.

MenuStats saves two things: the settings in `com.volaka.menustats`, and the graph history in
`~/Library/Application Support/MenuStats`. The history holds only the numbers behind the graphs, with
the time of each. It never leaves your Mac, and it is deleted after the period you choose in
[Settings](../reference/settings.md), 1 day by default. The exception is a damaged history file that
MenuStats has set aside as `history.sqlite.corrupt-<timestamp>`: it stays until you delete it. See
[History database](../reference/files.md#history-database).

## Performance

The aim is to stay under about 1% of CPU on Apple Silicon at the default 2 s interval with every item on.

MenuStats keeps the cost low in these ways:

- One timer drives all sampling.
- Only items that are shown are sampled.
- The costly extras, which are per-core load and top processes, run only while the CPU popup is open.
- Each graph keeps 120 samples in memory and no more.
- History is written to disk in one batch every 30 seconds, not on every sample. A crash loses at most
  about the last 30 seconds.
- The volume list refreshes every 30 seconds and when a drive is mounted or ejected. While the Disk
  popup is open, it refreshes on each sample.
- Volumes are read in the background, so a drive that stops answering does not freeze the app. Network
  volumes are not queried: their sizes are the ones macOS already holds.

If you want it lighter still, choose the **5 s** interval or turn off items you do not use.
See [Change the update interval](../how-to/change-interval.md).

## Signing

MenuStats is signed ad hoc and is not notarized. Homebrew installs it without the quarantine flag,
so it opens normally. See [Troubleshoot](../how-to/troubleshoot.md#macos-asks-whether-to-open-the-app).
