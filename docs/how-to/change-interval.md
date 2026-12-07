# Change the update interval

1. Click any MenuStats item and choose **Settings…**.
2. Under **Update interval**, choose **1 s**, **2 s** or **5 s**.

The default is 2 s. The new interval applies after the current wait, up to 5 s, and the graphs keep
their history.

A shorter interval makes the numbers react faster. Each graph holds 120 samples, so the time it
covers depends on the interval:

| Interval | Time covered by a graph |
|---|---|
| 1 s | 2 minutes |
| 2 s | 4 minutes |
| 5 s | 10 minutes |

A longer interval uses slightly less CPU. See [Privacy and performance](../explanation/privacy-and-performance.md).
