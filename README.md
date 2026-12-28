![Grub, a grumpy purple monster, sitting in a heap of floppy disks and crumpled paper](docs/banner.png)

Grub is a grumpy little monster who lives in your menu bar. He gets fatter as junk piles up, eats it when you tell him to, and burps.

<p align="center"><img src="docs/meal.gif" width="560" alt="Grub eating his way through a heap of junk, burping, then looking smug"></p>

## Feed him

<img src="docs/panel.png" width="300" align="right" alt="Grub's menu: a list of junk to tick and one Clean button">

Tick what he can have. Press one button. Done.

**On the menu**

- npm, pnpm, Yarn, node-gyp and npx
- Go, golangci-lint, pip, uv and pre-commit
- Homebrew, CocoaPods, Swift packages and Xcode builds
- Chrome, Firefox, Slack, Linear and Discord caches
- Playwright, Gradle, Pulumi and minikube downloads
- Installers left in Downloads for two weeks
- The Trash

Caches are deleted for good, and your tools build or download them again. Your own files, like installers and the Trash, are never ticked for you and take a second click.

<br clear="right">

## What's big?

<img src="docs/big.png" width="440" align="left" alt="A list of project folders by size, each with a note on whether the size is normal">

Point him at a folder and he sniffs out the heavy stuff, then tells you if it's normal.

A 4 GB project that is mostly `node_modules`? Normal. A 9 GB one that isn't? Go look.

Remove things right there. Packages and builds are deleted, everything else goes to the Trash.

<br clear="left">

## He bites only what you point at

A thing that deletes files should be easy to distrust, so:

- **macOS holds the leash.** Grub runs in the App Sandbox and can only reach the folders [listed here](Support/Grub.entitlements), plus any folder you pick yourself.
- **No network.** He can't phone home, or phone anyone.
- **No admin password, no background helper, no third-party code.**
- **You see it first.** Every item is listed before it goes, and checked again right before it does.
- **No sneaky shortcuts.** Links are never followed, and a folder swapped after the scan is left alone.
- **Hands off.** Your Library, main folders, hidden home folders and `.git` history can't be removed from What's big?.
- **Busy apps are left in peace.** Chrome, Xcode, Slack and friends are skipped while they're open.

Emptying the Trash goes through Finder, so macOS asks you to allow that the first time.

The deleting happens in two short files: [`Cleaner.swift`](Sources/GrubCore/Cleaner.swift) and [`Remover.swift`](Sources/GrubCore/Remover.swift). Please read them.

## Adopt him

You need macOS 14 or later and a recent Xcode with Swift 6. There's no download yet, so you build him yourself:

```sh
git clone https://github.com/rebelchris/grub-mac.git
cd grub-mac
scripts/build.sh
open build/Grub.app
```

Look for the spiky blob in your menu bar.

![Grub's moods: hungry, busy, pardon, smug and bored](docs/moods.png)

## Teach him new tricks

To add a folder, put it in [`Place.swift`](Sources/GrubCore/Place.swift) and in [`Grub.entitlements`](Support/Grub.entitlements). A test fails if the two don't match. Only add folders that hold nothing but rebuildable files.

```sh
swift test                            # safety tests, in throwaway folders
scripts/check-sandbox.sh              # what macOS really lets him reach
swift run GrubSnapshots docs --readme # redraw these pictures
```

[MIT](LICENSE). Not related to the GNU GRUB bootloader, who is much more serious.
