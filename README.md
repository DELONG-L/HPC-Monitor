<p align="center">
  <img src="Docs/icon.png" width="100" alt="HPC Monitor app icon">
</p>
<h1 align="center">HPC Monitor</h1>
<p align="center">See which nodes have free GPUs and where your jobs are running on HPC and CETUS.</p>
<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
</p>

![Light and dark desktop panels showing zero free GPUs on HPC and three on CETUS, including a pair on the first node](Docs/preview-en.png)

<p align="center"><sub>Light and dark modes · Sample data</sub></p>

> [!IMPORTANT]
> **[HPC Access](https://github.com/DELONG-L/HPC-Access) is required.** [Set up your own SSH profile](Docs/Connections.md) on this Mac first. The group shares connection routes. Each member needs their own account and keys.

## Run on your Mac

Use an **Apple silicon Mac running macOS 14 or later**, with Apple’s Command Line Tools, Swift and Python 3.9+ at `/usr/bin/python3`. Once HPC Access is configured, run these commands from the repository root.

```sh
./Scripts/build.zsh
open ".build/HPC Monitor.app"
```

The panel opens on your desktop behind regular windows. It checks the schedulers every two minutes through the profile in `~/.ssh/hpc-access/`. You can leave HPC Access closed.

## Read the panel

**Need two GPUs on one node?** Look for two gray blocks in the same group. In the example above, CETUS has three free GPUs, but only its first node has a free pair.

| Indicator | Meaning |
| --- | --- |
| Gray | Unallocated GPU |
| Blue with a white dot | Allocated to your account |
| Green | Allocated to another user |
| Dashed outline | Node unavailable or data missing or stale |

Hover over a node for a summary or click for details. A single allocation appears on the left unless the scheduler identifies **GPU 1**. CETUS currently reports counts only, so the left block alone cannot identify GPU 0.

**Free** counts unallocated GPUs. Queue rules and job requirements still determine when a job can start. **Queue** counts visible waiting jobs on the HPC `gpu` partition or CETUS `cyber` queue, including jobs waiting on dependencies. Zero counts are hidden. **My jobs** combines your running and waiting jobs across both accounts.

## Desktop controls

**Language** defaults to **Follow System**. Open the H icon in the macOS menu bar or the panel’s **Menu** button, then choose **Language / 语言 → English** or **简体中文**. The change is immediate and persists across launches. Follow System uses the first supported language in your macOS preferences and falls back to English.

The same menu lets you refresh, change the interval, pause polling or switch appearance. To start at login, move the app to its permanent location before enabling **Launch at Login**.

If a cluster stops updating, open the [connection guide](Docs/Connections.md) and check the status shown in the menu. For a [bug report](https://github.com/DELONG-L/HPC-Monitor/issues/new/choose), share the version, route type and status message. Keep SSH files, job details and terminal logs private.

<details>
<summary>Development and offline tests</summary>

Run `./Scripts/test.zsh` to test parsing, connection selection and panel states with synthetic data. The tests do not connect to either cluster. See the [maintainer guide](Docs/Release.md) for build and distribution notes.

</details>
