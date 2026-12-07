# MenuStats

MenuStats is a macOS menu bar app that shows how busy your Mac is. Each of CPU, GPU, memory,
disk and network gets its own menu bar item with a live number. Click an item to open a popup
with a history graph and a few details.

![The MenuStats items in the menu bar](images/menubar.png){ width="408" }

## What it does

- Shows one menu bar item per metric: CPU, GPU, Memory, Disk and Network, and Battery if you turn it on
- Opens a popup from each item with a graph of the last 120 samples and a hover readout
- Lists the busiest processes and the load on each CPU core
- Lists every mounted volume with its free space, and shows external drives while they are connected
- Shows network speed, your local IP address and the totals since the app started
- Lets you choose which items show, and how often the numbers update
- Works offline and asks for no permissions

## Requirements

- macOS 26 (Tahoe) or later
- [Homebrew](https://brew.sh)

## Install

```bash
brew install volaka/tap/menustats
brew services start volaka/tap/menustats
```

Homebrew installs a prebuilt app, so you do not need Xcode. The [tutorial](tutorials/first-stats.md) walks you through these steps.

## Where to go

| If you want to… | Read |
|---|---|
| Learn the app from the beginning | [Tutorial](tutorials/first-stats.md) |
| Get a specific job done | [How-to guides](how-to/choose-items.md) |
| Look up an item, a popup row, a setting or a file | [Reference](reference/menu-bar.md) |
| Understand how the numbers are measured | [Explanation](explanation/how-numbers-are-measured.md) |
