# Install and see your first stats

In this tutorial you will install MenuStats with Homebrew, open a popup and change which items
show. By the end the app will be running in your menu bar and starting at login.

## Before you start

You need macOS 26 or later and [Homebrew](https://brew.sh). Open Terminal and confirm Homebrew works:

```bash
brew --version
```

## 1. Install MenuStats

```bash
brew install volaka/tap/menustats
```

Use the full name shown. It adds the `volaka/tap` tap and tells Homebrew you trust this
formula from it. Homebrew downloads a prebuilt app, so this takes a few seconds.

## 2. Start it

```bash
brew services start volaka/tap/menustats
```

You will see a line beginning `Successfully started`. The app is now running, and will
start whenever you log in.

## 3. Find the items

Look at the right side of your menu bar. MenuStats has no Dock icon and no main window.
You should see five items from left to right: CPU, GPU, Memory, Disk and Network. Each shows
an icon and a live number.

![The MenuStats items in the menu bar](../images/menubar.png){ width="428" }

## 4. Open a popup

Click the CPU item. A popup opens with a graph of recent load, the User, System and Idle
percentages, the load on each core and the five busiest processes.

![The CPU popup](../images/cpu-popup.png){ width="400" }

Move the pointer over the graph. A label shows the value at that point and how long ago it was.
Click anywhere outside the popup to close it. Click another item to open its popup instead.

Open the Disk popup too. It lists every volume with its free space. Plug in a USB drive and
it appears in the list within a moment.

## 5. Change what shows

Click any item, then **Settings…**. In the **Menu bar items** list, turn **GPU** off and
**Battery** on if your Mac has a battery. The items change straight away.

![The MenuStats Settings window](../images/settings.png){ width="400" }

Under **Update interval**, choose **5 s** to make the numbers change more slowly.
Set it back to **2 s** when you are done.

## What you learned

You installed MenuStats, opened a popup and changed the items and interval. Next, you might:

- [Choose which items show](../how-to/choose-items.md)
- [See external drives](../how-to/external-drives.md)
- [Read how the numbers are measured](../explanation/how-numbers-are-measured.md)
