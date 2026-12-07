# How the numbers are measured

MenuStats reads counters the system already keeps. It does not run other programs or ask for
permissions. This page explains what each number means, and why a few differ from what you might expect.

## CPU

The kernel counts how many ticks each core spends in user code, system code and idle. At each sample
MenuStats subtracts the previous counts from the current ones. The result is the share of time spent
in each state since the last sample. The first value therefore appears one interval after launch.

The top processes come from the CPU time each process has used, compared between two samples. Only
processes your account is allowed to inspect appear, so the list does not need admin rights. It can
miss work done by system processes.

## Memory

**Memory used** is App plus Wired plus Compressed. This is the same figure Activity Monitor calls
Memory Used. Cached files are shown, but they are not counted as used, because the system gives
them back when an app needs the space. A Mac with a lot of cached files can therefore show high
"cached" and modest "used". That is normal.

Pressure is the level the system reports itself: normal, warning or critical. Judge memory by
pressure rather than by how much is used.

## Network

MenuStats adds up the byte counters of physical interfaces only: those named `en0`, `en1` and so on.
A VPN adds tunnel interfaces on top of the physical one, and counting both would count the same
traffic twice. Reading only physical interfaces gives the real traffic leaving and entering your Mac.

The speed is the change in the counters divided by the time between samples. Counters can wrap or
reset when an interface goes down. MenuStats compares each interface with itself and ignores a step
that goes backwards, instead of showing a spike. The Received and Sent totals start at zero each time the app starts.

## GPU

GPU utilization comes from the performance statistics the graphics driver publishes to the system
registry. Apple Silicon Macs publish a device utilization figure, and often renderer and tiler figures
too. This was verified on Apple Silicon. On some Intel and AMD Macs the driver publishes nothing
usable. Then the menu bar shows `—` rather than a guess, and the popup says the statistics are not
available.

## Battery health

Health is the battery's current maximum capacity divided by its design capacity, both as the battery
reports them. System Settings uses Apple's own calculation, so its **Maximum Capacity** figure may
differ from the one in MenuStats.

## Disk space and disk activity

The Disk item shows how full the startup volume is. That is **space**, and it changes slowly. The
Read and Write rows and graph show **activity**: bytes per second moved to and from internal
drives. They are different things. A nearly full disk can be idle, and an empty disk can be busy.

Each volume row shows used and total space for a mounted volume. External drives appear while they are
mounted and disappear when ejected. Activity is measured for internal drives only.

## When something is missing

If a reading is not available, MenuStats shows `—` or leaves the row out. A GPU or battery reading that
fails after earlier ones worked keeps the last value on screen. Examples are no battery, no GPU statistics,
no network connection or a drive that was ejected in the middle of a sample. The app does not stop.
