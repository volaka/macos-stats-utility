# Popups

Every popup has the same layout.

- A header with the item name and the current value
- A history graph of the last 120 samples, with gridlines and unit labels on the left
- Rows with details for that item
- A footer with **Settings…** and **Quit**

Move the pointer over a graph to see the value at that point and its age, for example
`23% · 12s ago`. Graphs with two lines have a legend. How far back a graph goes depends on the
[update interval](settings.md).

The age is worked out from the sample's position and the current interval. It is approximate for
samples restored from an earlier run, or taken at another interval.

![The CPU popup](../images/cpu-popup.png){ width="400" }

## CPU

The header shows total CPU use.

| Row | Meaning | Source |
|---|---|---|
| User | Share of time spent in apps | CPU tick counters from the kernel |
| System | Share of time spent in the kernel | CPU tick counters |
| Idle | Share of time doing nothing | CPU tick counters |
| Cores | One bar per core. Efficiency and performance cores are grouped when the Mac reports the split | Per-core tick counters |
| Top processes | The five processes using the most CPU, with their share | Process CPU time, between two samples |

Cores and Top processes are read only while the CPU popup is open, so they appear a moment after
you open it. Top processes lists only processes your user account can read.

## GPU

The header shows GPU utilization.

![The GPU popup](../images/gpu-popup.png){ width="400" }

| Row | Meaning | Source |
|---|---|---|
| Name | The GPU's name | Graphics driver registry |
| Renderer | Renderer utilization. Shown when the GPU reports it | Graphics driver statistics |
| Tiler | Tiler utilization. Shown when the GPU reports it | Graphics driver statistics |

If the Mac does not report utilization, the graph is replaced by "GPU statistics are not
available on this Mac."

## Memory

The header shows memory used and installed memory, for example `18.2 GB / 36.0 GB`.

![The Memory popup](../images/memory-popup.png){ width="400" }

| Row | Meaning |
|---|---|
| App | Memory used by apps |
| Wired | Memory the system keeps in RAM |
| Compressed | Memory the system has compressed to make room |
| Cached files | File data kept in RAM. Not counted as used |
| Swap used | Swap in use, and the swap size. Shown when the system reports it |
| Pressure | Normal (green), Warning (yellow) or Critical (red) |

Used is App plus Wired plus Compressed. This matches Activity Monitor's **Memory Used**.
Sizes in this popup use binary units (1 GB is 1024³ bytes).

## Disk

The header shows how full the startup volume is.

![The Disk popup](../images/disk-popup.png){ width="400" }

| Row | Meaning | Source |
|---|---|---|
| Read | Current read speed | Internal block storage statistics |
| Write | Current write speed | Internal block storage statistics |
| One row per volume | Name, used of total space and a capacity bar | Mounted volumes |

Volume rows have an internal or external drive icon. The bar is blue, turns orange above 75% and red above 90%.
The list updates when a volume is mounted or ejected. Network volumes show the sizes macOS already
holds for them, without asking the server. Read and Write cover internal drives only.

## Network

The header shows upload and download speed.

![The Network popup](../images/network-popup.png){ width="400" }

| Row | Meaning | Source |
|---|---|---|
| Download | Current download speed | Byte counters on physical interfaces |
| Upload | Current upload speed | Byte counters on physical interfaces |
| Interface | Name and BSD name of the main connection, such as `Wi-Fi (en0)` | System network configuration |
| Local IP | IPv4 address of that interface. `—` if none | The interface |
| Received | Bytes received since MenuStats started | Byte counters |
| Sent | Bytes sent since MenuStats started | Byte counters |

Sizes use decimal units (1 GB is 1000³ bytes).

## Battery

Available only on a Mac with a battery, and only when its item is turned on. The graph shows charge.

| Row | Meaning |
|---|---|
| Charge | Current charge |
| State | Charging, Plugged in or On battery |
| Health | Maximum capacity compared with the design capacity. It may differ from the figure in System Settings |
| Cycles | Charge cycle count |
| Temperature | Battery temperature in °C |

The values come from the battery's entry in the system registry. A value the system does not report
shows as `—`. If no battery is found, the popup says "No battery found."
