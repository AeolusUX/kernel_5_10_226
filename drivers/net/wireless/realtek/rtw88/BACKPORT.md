# RTW88 backport for X35

The driver source is from [lwfinger/rtw88 at f1dd7c3](https://github.com/lwfinger/rtw88/tree/f1dd7c3a5b87478ab23c3dbb1f8f0d6b82f3f71c),
which includes compatibility code for the Linux 5.10 wireless and USB APIs.
The original in-tree Kconfig and module names are retained. The Makefile uses
the backport's C dialect and links its PCI descriptor handling when PCI is enabled.
The MAC address fallback uses Linux 5.10's three-argument device property API.
Failed USB submissions drain the acknowledgement queue through the exported
`ieee80211_free_txskb` function because the queue purge helper is private in 5.10.
The firmware is packaged separately from Debian with its redistribution notices.
