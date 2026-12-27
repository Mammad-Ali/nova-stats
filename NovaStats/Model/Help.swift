import Foundation

// the same questions are on the website, docs/index.html
enum Help {
    static let about = "Nova Stats is a free, open-source system monitor for the Mac. It shows what the CPU, GPU, memory, disk, network, battery and temperatures are doing, in a dashboard, the menu bar, desktop widgets and, while you play, an overlay on top of the game, and it can tell you what slows your Mac down. It's the sibling of Nova, the network app, and looks like it."

    static let questions: [(String, String)] = [
        ("Is Nova Stats free?",
         "Yes, completely. It's open source under the MIT license, so you can read the code, change it and share it."),
        ("Why does macOS say it can't check the app?",
         "Apple only vouches for apps from developers who pay for a yearly account. Nova Stats isn't signed that way, so the first time macOS blocks it. Open System Settings, go to Privacy & Security, scroll down and press Open Anyway. You only do this once."),
        ("Does it send my data anywhere?",
         "No. Everything it measures stays on your Mac. The only thing Nova Stats does online is look on GitHub once a day for a new version, and you can turn that off in Settings."),
        ("How do updates work?",
         "Once a day Nova Stats looks for a new version and tells you on the Overview tab and in the menu bar panel. Press Update and it downloads the new version, checks its signature, installs it and comes back by itself. In Settings you can let it install them automatically, while the screen is off or locked."),
        ("Does it slow my Mac down?",
         "Barely. With the dashboard closed it uses about 2–3% of one CPU core: anything you can't see is measured less often. The open dashboard with moving stars uses about 7%; turn the stars off in Settings if you like."),
        ("Why is my Mac slow?",
         "Press the button with that name on the Overview tab or in the menu bar panel, best while the Mac feels slow. Nova Stats watches the heat, memory, apps, free disk space and Low Power Mode for five seconds, then says in plain words what holds your Mac back and what helps."),
        ("Which app drains my battery?",
         "Open the Battery tab. The list \"Uses the most power\" shows how many watts each app needs right now for its work on the processor and the graphics chip. The screen, Wi-Fi and macOS itself use the rest."),
        ("Where do the temperatures come from?",
         "Straight from the chip's own sensors (the SMC and the system's temperature sensors), the same ones macOS uses to run the fans. The CPU number is the average of the core sensors."),
        ("Which Macs does it work on?",
         "Macs with Apple Silicon (M1 to M5) on macOS 15 or newer. It doesn't run on Intel Macs."),
        ("What is game mode?",
         "Turn it on from the menu bar or with ⌃⌥G, or let it start by itself when a game goes full screen. While it's on, an overlay shows the game's FPS and your stats, and warns you if the Mac gets so hot that macOS slows it down. When you stop, you get a report: how long you played, the average FPS, and the average and peak CPU, GPU, temperatures and power."),
        ("How does it count FPS?",
         "It counts the frames that reach your screen, once a second, and the average covers the time the game was in front. That needs no permission and doesn't touch the game. It fits games in full screen: in a window, anything else that moves on the screen counts too. It can't go above your screen's refresh rate, so on a 60 Hz screen 60 is the most you'll see."),
        ("Can a stress test damage my Mac?",
         "No. Apple Silicon protects itself: when it gets too hot, macOS slows it down, which is exactly what the test shows. Nova Stats also stops a test by itself above 110°, under 20% battery or when its time is up. The SSD test only reads, so it doesn't wear the SSD, and the RAM test never takes so much memory that macOS has to swap."),
        ("What do the blocks in the benchmark mean?",
         "They're the real work, not an animation: every block that lights up is a piece the test just finished, like 1 GB copied or 8 MB of the test file written. The 3D chip is real too. First the CPU draws it square by square, then the GPU flies round it as fast as it can. Drawing the show costs the scores about 1–2%."),
        ("Why don't my scores match Geekbench or Cinebench?",
         "Every benchmark uses its own work and its own scale. Nova Stats' scores are for comparing your own runs: plugged in or on battery, before and after an update, or with another Mac running Nova Stats."),
        ("What does the ± next to a score mean?",
         "Each test runs several rounds and keeps the middle one. The ± is how far apart the rounds were. Under 1–2% means the score is solid. A bigger number means something else was busy, so close heavy apps and run it again."),
        ("Why does the storage map say some folders are locked?",
         "macOS guards folders like Desktop, Documents, Downloads, Photos and other apps' data, and asks you first when an app wants to open them. So you never get a pile of popups, Nova Stats skips them. To include them, give it Full Disk Access: press Unlock in the storage map, or open System Settings → Privacy & Security → Full Disk Access and turn on Nova Stats."),
        ("Can I use Siri or Shortcuts?",
         "Yes. Say \"How hot is my Mac in Nova Stats\", \"Check my Mac with Nova Stats\" or \"Ask Nova Stats why my Mac is slow\", or look for Nova Stats in the Shortcuts app. It has actions for the temperature, a quick check of the whole Mac, what slows it down, game mode on and off, and the benchmark."),
        ("How do I add the widgets?",
         "Right-click the desktop, choose Edit Widgets and look for Nova Stats. There are eleven, from the CPU to the last benchmark, and one with buttons for game mode, the overlay, the benchmark and the check for what slows your Mac down. On macOS 26 and newer the same buttons are in Control Center: open it, press Edit Controls and look for Nova Stats. You can drag them into the menu bar too."),
        ("How often do the widgets update?",
         "Once a minute while Nova Stats is running. When it's closed they measure by themselves every few minutes, because macOS limits how often widgets may refresh. For numbers that change every second, use the menu bar or game mode's overlay."),
        ("Why are some apps missing from the Apps list?",
         "Without an administrator password macOS only lets an app look at your own processes, not the system's. Everything you run yourself is there."),
        ("Why don't alerts show up?",
         "macOS needs your permission for notifications. Open System Settings, then Notifications, find Nova Stats and allow them. Settings → Alerts has a button that takes you there."),
        ("How do I remove it?",
         "Quit it from the menu bar panel, then drag Nova Stats from Applications to the Bin. Its settings are in ~/Library/Preferences/com.mammadali.novastats.plist."),
    ]

    static let website = URL(string: "https://mammad-ali.github.io/nova-stats/")!
    static let source = URL(string: "https://github.com/Mammad-Ali/nova-stats")!
    static let license = URL(string: "https://github.com/Mammad-Ali/nova-stats/blob/main/LICENSE")!
    static let issues = URL(string: "https://github.com/Mammad-Ali/nova-stats/issues")!
}
