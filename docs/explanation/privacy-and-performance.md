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

The only thing MenuStats saves is the settings in `com.volaka.menustats`. It keeps graph history in memory
only, and the history is gone when the app quits.

## Performance

The aim is to stay under about 1% of CPU on Apple Silicon at the default 2 s interval with every item on.

MenuStats keeps the cost low in these ways:

- One timer drives all sampling.
- Only items that are shown are sampled.
- The costly extras, which are per-core load and top processes, run only while the CPU popup is open.
- Each graph keeps 120 samples and no more.
- The volume list refreshes on each sample and when a drive is mounted or ejected.

If you want it lighter still, choose the **5 s** interval or turn off items you do not use.
See [Change the update interval](../how-to/change-interval.md).

## Signing

MenuStats is signed ad hoc and is not notarized. Homebrew installs it without the quarantine flag,
so it opens normally. See [Troubleshoot](../how-to/troubleshoot.md#macos-asks-whether-to-open-the-app).
