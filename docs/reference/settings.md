# Settings

Open Settings from the **Settings…** button in any popup. Only one Settings window opens at a time.

<!-- screenshot: images/settings.png -->

| Control | Values | Default |
|---|---|---|
| **Menu bar items**: CPU, GPU, Memory, Disk, Network | On, off | On |
| **Menu bar items**: Battery | On, off. Listed only on a Mac with a battery | Off |
| **Update interval** | 1 s, 2 s, 5 s | 2 s |

The window also shows the version and a link to the documentation.

Changes take effect at once. Items appear and disappear, the timer restarts with the new interval,
and the graphs keep their history.

## Rules

- At least one item must be on. The toggle of the last item is disabled.
- The toggles follow what is shown on this Mac. If a saved choice would leave nothing visible, for
  example because it only lists Battery and this Mac has none, the defaults come back.
- Only 1, 2 and 5 seconds are accepted. Any other saved value is replaced by 2 seconds.

## Saved preferences

Domain: `com.volaka.menustats` for the installed app.

| Key | Type | Meaning |
|---|---|---|
| `enabledMetrics` | string array | Items that are on: any of `cpu`, `gpu`, `memory`, `disk`, `network`, `battery` |
| `updateInterval` | number | Seconds between samples: 1, 2 or 5 |

A key is absent until you change that setting, and MenuStats uses the default. View your values with:

```bash
defaults read com.volaka.menustats
```
