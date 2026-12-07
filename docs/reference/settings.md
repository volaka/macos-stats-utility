# Settings

Open Settings from the **Settings…** button in any popup. Only one Settings window opens at a time.

![The MenuStats Settings window](../images/settings.png){ width="400" }

| Control | Values | Default |
|---|---|---|
| **Menu bar items**: CPU, GPU, Memory, Disk, Network | On, off | On |
| **Menu bar items**: Battery | On, off. Listed only on a Mac with a battery | Off |
| **Update interval** | 1 s, 2 s, 5 s | 2 s |
| **History**: how long graph history is kept | 1 hour, 1 day, 7 days | 1 day |

The window also shows the version and a link to the documentation.

Items appear and disappear at once. A new update interval applies when the current wait ends, which
takes up to 5 seconds. The graphs keep their history.

**History** sets how long samples stay in the [history database](files.md#history-database). Older
samples are deleted when MenuStats starts and then once an hour, so a shorter period takes effect at
the next of those. The popups show the last 120 samples whatever you choose.

## Rules

- At least one item must be on. The toggle of the last item is disabled.
- The toggles follow what is shown on this Mac. If a saved choice would leave nothing visible, for
  example because it only lists Battery and this Mac has none, the defaults come back.
- Only 1, 2 and 5 seconds are accepted. Any other saved value is replaced by 2 seconds.
- Only the three history periods are accepted. Any other saved value is replaced by 1 day.

## Saved preferences

Domain: `com.volaka.menustats` for the installed app.

| Key | Type | Meaning |
|---|---|---|
| `enabledMetrics` | string array | Items that are on: any of `cpu`, `gpu`, `memory`, `disk`, `network`, `battery` |
| `updateInterval` | number | Seconds between samples: 1, 2 or 5 |
| `historyRetention` | number | Seconds history is kept: 3600, 86400 or 604800 |

A key is absent until you change that setting, and MenuStats uses the default. View your values with:

```bash
defaults read com.volaka.menustats
```
