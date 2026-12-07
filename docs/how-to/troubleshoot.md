# Troubleshoot

## An item is missing from the menu bar

macOS hides menu bar items that do not fit. On a Mac with a notch, items that would end up behind
the notch are not shown, and the system gives no warning.

1. Turn off items you do not need. See [Choose which items show](choose-items.md).
2. Quit some other menu bar apps, or move them with <kbd>Cmd</kbd> and drag.

If an item is off in Settings, it is not missing; it is switched off. Battery is off by default and
is not offered on a Mac without a battery.

## The GPU shows a dash

The GPU item shows `—` when macOS does not report GPU utilization for your Mac. The GPU popup then
says "GPU statistics are not available on this Mac." This is expected on some Intel Macs. It is
tested on Apple Silicon. The rest of the app is not affected, and you can turn the item off in Settings.
See [How the numbers are measured](../explanation/how-numbers-are-measured.md#gpu).

## The app does not start

Check whether the service is running:

```bash
brew services info menustats
```

Read the log:

```bash
cat "$(brew --prefix)/var/log/menustats.log"
```

Then try to restart it:

```bash
brew services restart volaka/tap/menustats
```

Only one copy runs at a time. If the log says `MenuStats is already running.`, quit the running copy
first.

MenuStats has no Dock icon and no window. If it is running, you will see its items in the menu bar.
To open Settings when nothing is visible, see [Files and commands](../reference/files.md).

## macOS asks whether to open the app

MenuStats is signed ad hoc, not with an Apple Developer ID, and it is not notarized. Installed with
Homebrew, it is not quarantined, so macOS opens it without a prompt. If you downloaded the zip from
the release page in a browser instead, macOS may block it the first time. Right-click `MenuStats.app`,
choose **Open**, then confirm.

## A number looks wrong

Compare it with Activity Monitor. The memory figure matches Activity Monitor's **Memory Used**.
The Disk item shows how full the startup volume is, not disk activity. See
[How the numbers are measured](../explanation/how-numbers-are-measured.md).
