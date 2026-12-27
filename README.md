<div align="center">

<img src="docs/icon.png" width="128" alt="Nova Stats">

# Nova Stats

**What your Mac is doing, in Nova's colors.**

CPU, GPU, memory, disk, network, battery and temperatures, in a dashboard,
the menu bar, desktop widgets and a game mode overlay.

![macOS](https://img.shields.io/badge/macOS-15%2B-black)
![SwiftUI](https://img.shields.io/badge/SwiftUI-native-black)
![License](https://img.shields.io/badge/license-MIT-black)

**[Download for Mac](https://github.com/Mammad-Ali/nova-stats/releases/latest/download/Nova-Stats.dmg)** ·
**[Website](https://mammad-ali.github.io/nova-stats/)**

<br>

<img src="docs/dashboard.png" alt="The Nova Stats dashboard: CPU, GPU and memory gauges, network and disk charts and temperatures over a dark starfield" width="100%">

</div>

---

Nova Stats is the little brother of [Nova](https://github.com/Mammad-Ali/nova), my
network app. I wanted to see what my MacBook Air is doing without opening Activity
Monitor, and I wanted it to look like Nova: black, white stars and one yellow accent.
It's a native SwiftUI app, made for Apple Silicon.

## What it shows

- **CPU** load overall and per core, with efficiency and performance cores apart
- **GPU** load and the memory it's using
- **Memory** counted the way Activity Monitor counts it: app, wired, compressed,
  cached, swap and memory pressure
- **Apps** and what each one uses right now: memory, CPU, the GPU, and how many watts it
  costs you (all of Chrome's helpers count as one Chrome)
- **Disk** space and read/write speed, every connected drive, and an Eject button for
  external ones
- **Network** download and upload speed, Wi-Fi or Ethernet, local IP
- **Battery** charge, health, charge cycles, time left, the charger, and how many
  watts the whole Mac uses right now
- **Temperatures** for the CPU, GPU, SSD and battery, plus every other sensor the chip
  has, in °C or °F, and a **chip heat map**: a 3D chip with every core lit by its own
  temperature
- **Storage map** of your home folder: which folders and files take the most space,
  folder by folder, with a button to show each one in Finder
- **History** for the last 5 minutes, 30 minutes or hour

<img src="docs/sensors.png" alt="The Sensors tab: the 3D chip heat map with performance cores, efficiency cores and GPU lit by temperature, next to the list of every sensor" width="100%">

The storage map never makes macOS pop up permission dialogs. Folders macOS guards
(Desktop, Documents, Downloads, Photos, other apps' data) are skipped and marked as
locked, unless you give Nova Stats Full Disk Access.

<img src="docs/battery.png" alt="The Battery tab: the charge, watts for the whole Mac, health and charge cycles, a power chart and the apps that use the most power" width="100%">

## Why is my Mac slow?

There's a button for that. Nova Stats watches your Mac for five seconds: heat, memory,
the apps, free disk space and the battery. Then it says in plain words what holds the Mac
back and what helps. If nothing does, it says that too.

<img src="docs/checkup.png" alt="The answer to Why is my Mac slow: one app works hard and memory is tight, each with an explanation and a button, and a list of what's fine" width="100%">

## Where it shows it

| Menu bar | Widgets |
|:---:|:---:|
| <img src="docs/menu.png" alt="The menu bar panel with CPU, GPU, memory and disk bars, network speed, temperatures, the check for a slow Mac and buttons for the dashboard, game mode, settings and quit" width="300"> | <img src="docs/widgets.png" alt="Nine widgets: CPU, memory, temperatures, battery, buttons, network, everything at a glance, the last benchmark and the last game" width="100%"> |

The menu bar shows the numbers you pick, with an optional tiny CPU graph. Its panel
has buttons for the dashboard, game mode and settings.

There are eleven **widgets**: CPU, memory, storage, battery and power, temperatures,
network, two with everything at a glance, your last benchmark, your last game, and one
that's all buttons. They keep measuring when Nova Stats is closed. The buttons start game
mode, the overlay, a benchmark or the check for what slows your Mac down, right from the
desktop, and on macOS 26 you can put the same ones in **Control Center** or the menu bar.

**Game mode** puts an overlay on top of your game, even in full screen: outlined text
with no box behind it, and clicks go right through it. It shows the game's FPS right now
and on average, plus any stats you pick, in any corner, as a row or a column. It warns
you when the Mac gets so hot that macOS slows it down, and when you stop you get a
report: how long you played, the average FPS, and the average and peak CPU, GPU,
temperatures and power. Turn it on from the menu bar, with a shortcut, or let
it start by itself when a game goes full screen.

<p align="center">
  <img src="docs/hud.png" alt="The game mode overlay in a column: live and average FPS, CPU, GPU, RAM, temperatures and power" width="260">
  &nbsp;&nbsp;
  <img src="docs/report.png" alt="A session report: time played, average FPS, average and peak CPU, GPU, power and temperatures, and a temperature chart" width="380">
</p>

**Keyboard shortcuts** work from any app: <kbd>⌃⌥N</kbd> opens or closes the dashboard,
<kbd>⌃⌥G</kbd> starts or stops game mode and <kbd>⌃⌥H</kbd> shows or hides its overlay.
You can change all three in Settings.

**Siri and Shortcuts** know Nova Stats too. Say "How hot is my Mac in Nova Stats" or
"Ask Nova Stats why my Mac is slow", or use its actions in the Shortcuts app: the
temperature, a one-line check of the whole Mac, what slows it down, game mode on and off,
and the benchmark.

**Alerts** tell you when the Mac runs hot, memory gets tight, the disk is almost full
or the CPU has been busy for a minute. Each one at most every half hour.

Everything is optional and set up in **Settings**, a panel inside the dashboard
(<kbd>⌘,</kbd>), which also has an About page with the common questions:

<p align="center">
  <img src="docs/settings.png" alt="The Settings panel inside the dashboard, on the Game mode section: start, start automatically, the overlay's corner, layout and stats" width="640">
</p>

## Benchmark and stress test

The **Tests** tab benchmarks the CPU (one core and all cores), the GPU, AI matrix math,
the video engine (4K HEVC encoding), memory and the SSD. Each test warms up first, runs
several rounds and keeps the middle one, and shows how far apart the rounds were, so you
know how much to trust the number. The full run takes about 80 seconds.

You can watch it work. While a benchmark runs, the window shows what the Mac is doing
right now: the CPU draws a 3D chip square by square, the GPU flies round it in real time,
the video engine turns that into 4K video, and in the other tests every block that lights
up is a piece of work that just got done. You can stop it at any point.

<img src="docs/benchmark.png" alt="Four moments of a benchmark: blocks lighting up in a lane for every CPU core, the CPU drawing a gold 3D chip square by square, the GPU flying round the same chip, and blocks of memory being copied" width="100%">

Your past runs are kept, marked on battery or plugged in. The history chart shows any
score over time, and clicking an older run compares it with the latest one. The scores
are on Nova Stats' own scale, so they're for comparing your own runs, not Geekbench
numbers.

Its **stress tests** push the CPU, the GPU, both, the RAM, the SSD, or everything at once
(the max power test) for 1, 5 or 10 minutes or until you stop. Live charts show the speed
against the start and the temperature, so you can watch a fanless Mac slow down as it
heats up. The CPU, GPU, Memory, Disk and Battery tabs have their own buttons for the
same tests, so you can watch the cores fill up right where they're shown.

Tests stop by themselves above 110°, under 20% battery or when the time is up. The SSD
test only reads, so it doesn't wear the SSD, and the RAM test never takes so much memory
that macOS has to swap.

<img src="docs/tests.png" alt="The Tests tab: benchmark scores for CPU, GPU, AI, video, memory and SSD with how steady each one was, the history chart, the stress test picker, and charts from the last stress test" width="100%">

## Download

Get **[Nova-Stats.dmg](https://github.com/Mammad-Ali/nova-stats/releases/latest/download/Nova-Stats.dmg)**,
open it and drag Nova Stats into Applications. You need macOS 15 or newer.

The app isn't signed with a paid Apple developer account, so the first time macOS
says it can't check it. Open **System Settings → Privacy & Security**, scroll down and
press **Open Anyway**. You only do this once.

After that it updates itself. Once a day it looks for a new version on GitHub and shows an
Update button when there is one. You can also let it install them on its own while the
screen is off, or turn the whole thing off in Settings.

To get the widgets, right-click the desktop, choose **Edit Widgets** and look for Nova Stats.
For the buttons in Control Center, open it, press **Edit Controls** and do the same.

## Build it yourself

You need Xcode.

```bash
git clone https://github.com/Mammad-Ali/nova-stats.git
cd nova-stats
./tool/install.sh
```

The script builds a release copy, checks the widget extension is sandboxed (macOS
won't load widgets otherwise) and puts the app in `/Applications`.
`./tool/release.sh 1.0.0` makes the DMG and the update, signs the update with my key and
publishes both as a GitHub release.

## Questions

The common ones (is it free, why macOS warns about it, does it send data anywhere,
how much it slows the Mac) are answered on the [website](https://mammad-ali.github.io/nova-stats/#questions)
and in the app under Settings → About.

## How it works

- **CPU**: `host_processor_info` tick counters, compared every second
- **Memory**: `host_statistics64`, with the same formula Activity Monitor uses
- **GPU**: `PerformanceStatistics` of the `IOAccelerator` in the IOKit registry
- **Disk**: `IOBlockStorageDriver` statistics for speed, the volumes' capacity for space
- **Network**: 64-bit interface counters from `sysctl` (`NET_RT_IFLIST2`), so they
  don't wrap around at 4 GB
- **Temperatures**: SMC keys through a small C helper (`Tp`/`Te` for CPU cores, `Tg`
  for the GPU on Apple Silicon) and the IOHID temperature sensors for the SSD and battery
- **Battery and power**: the `AppleSmartBattery` registry entry, macOS's own estimate for
  the time left and its system report for the health, and the SMC's `PSTR` (whole system)
  and `PDTR` (charger) power keys
- **Apps**: `proc_pid_rusage` for every process, grouped by the `.app` they belong to. It
  has the energy the CPU cores spent on each one too. For the GPU, macOS lists how long
  every process kept it busy in the IOKit registry, and `IOReport` knows the energy it
  used in total, so each app gets its share of that
- **Why is my Mac slow?**: macOS's own thermal state, memory pressure and how much it reads
  back from swap, free space, Low Power Mode, and `ps` for the system's own processes
  like Spotlight or a Time Machine backup, which an app can't look at directly
- **Shortcuts**: Carbon hot keys, which need no accessibility permission
- **Background work**: anything you can't see right now (a closed dashboard, a tab
  you're not on) is measured every 5 to 30 seconds instead of every second, so with
  only the menu bar it costs about 2–3% of one CPU core
- **FPS**: the display hardware counts the frames it shows, and `IOReport` hands those
  counters to any app, with no permission needed
- **Benchmarks and stress tests**: three kinds of CPU work (integer math, vector math
  and sorting, scored by their geometric mean), a Metal shader made of independent
  multiply-adds for the GPU, a 3D scene made of pure math that the CPU ray traces and the
  GPU draws in 1440p, `cblas_sgemm` from Accelerate on 2048×2048 matrices for AI
  math, VideoToolbox's hardware HEVC encoder at 4K, a parallel copy of big buffers for
  memory, and a 4 GB file written and read past the system cache (`F_NOCACHE`) for the SSD
- **Storage map**: one pass over the home folder that adds every folder's size into its
  parent, so moving around the result is instant. Without Full Disk Access it doesn't
  open the folders macOS guards, because opening them is what shows the popups
- **Siri and Shortcuts**: App Intents with App Shortcuts, so they work without setup
- **Stars**: drawn with Metal, so the open dashboard costs about 7% of one CPU core. The
  shader compiles at launch, so the project builds without Xcode's separate Metal toolchain
- **Widgets**: the app writes a small JSON file to `~/Library/Application Support/Nova Stats`
  and the sandboxed widget reads it through a read-only exception. An app group would
  be the usual way, but that needs a paid developer account. When the app is closed and
  the file gets old, the widget measures by itself with the same code. The widget's file
  name has the build number in it, because after an update macOS keeps the old widget
  process and refuses what it draws. With a new path it starts the new one
- **Updates**: [Sparkle](https://sparkle-project.org) with Nova Stats' own look. An update
  only installs if it's signed with the same key as the app

The app isn't sandboxed itself, because it reads things the sandbox hides, like what other
apps use. The only place it ever connects to is GitHub, to look for a new version, and it
sends nothing about you or your Mac.

## Layout

```
NovaStats/         the app: sensors, model, windows and views
NovaStatsWidgets/  the widget extension
Shared/            sensors, theme, formatting, charts and widget data, used by both
Config/            Info.plists and the widget's entitlements
docs/              the website (GitHub Pages) and the pictures in this README
tool/              install and release scripts, and the app icon generator
```

## License

[MIT](LICENSE). The app comes with Sparkle, which has
[its own](https://github.com/sparkle-project/Sparkle/blob/2.x/LICENSE), also MIT.
