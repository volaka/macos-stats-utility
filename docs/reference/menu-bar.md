# Menu bar items

MenuStats shows one item per metric. Each item is an icon and a value in a fixed-width label, so the
item does not change width as the numbers change. Click an item to open its [popup](popups.md).

![The MenuStats items in the menu bar](../images/menubar.png){ width="428" }

Items appear in this order, left to right.

| Item | Icon | Value | On by default |
|---|---|---|---|
| CPU | `cpu` | Total CPU use, in whole percent | Yes |
| GPU | `rectangle.3.group` | GPU utilization, in whole percent. `—` if unavailable | Yes |
| Memory | `memorychip` | Memory used as a percent of installed memory | Yes |
| Disk | `internaldrive` | How full the startup volume is, in whole percent | Yes |
| Network | `network` | Two stacked lines: upload (↑) and download (↓) speed | Yes |
| Battery | A battery symbol that follows the charge level | Charge, in whole percent | No |

Notes:

- The Battery item is available only on a Mac with a battery.
- A value of `—` means the number could not be read.
- Network speeds use decimal units, such as KB/s and MB/s.
- Opening one popup closes any other. Clicking outside closes it.
