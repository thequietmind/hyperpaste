<div align="center">

<picture>
  <img src="./.github/assets/logo.svg" alt="HyperPaste" width="80">
</picture>

# HyperPaste

**A free, open source clipboard manager for macOS.**

Fast. Native. Private.

[Download for macOS](https://github.com/thequietmind/hyperpaste/releases/latest) •
[Website](https://hyperpaste.io/) •
[User guide](https://hyperpaste.io/mac-clipboard-history/) •
[Report an Issue](https://github.com/thequietmind/hyperpaste/issues) •
[Discussions](https://github.com/thequietmind/hyperpaste/discussions)

<p align="center">
  <picture>
    <source
      media="(prefers-color-scheme: dark)"
      srcset=".github/assets/screenshot-dark.png">
    <source
      media="(prefers-color-scheme: light)"
      srcset=".github/assets/screenshot-light.png">
    <img
      src=".github/assets/screenshot-dark.png"
      alt="HyperPaste"
      width="600">
  </picture>
</p>

</div>

---

HyperPaste gives your clipboard a memory.

Instead of losing what you copied a few minutes ago, HyperPaste keeps it close at hand with instant search, keyboard-first navigation, and native macOS design.

Built with SwiftUI and AppKit, HyperPaste feels like something that could have shipped with macOS.

## Features

- ⚡ Instant search
- ⌨️ Keyboard-first workflow
- ❤️ Save favorites
- 🎨 Automatic color detection and previews
- 🔗 Rich support for links
- 🖼️ Image thumbnails
- 📄 File previews and metadata
- 💻 Code-aware clipboard history
- 🔒 Local-first storage
- 🚫 No telemetry
- 📵 No network access
- ☁️ No cloud sync
- 🍎 Native SwiftUI + AppKit

---

## Supported Clipboard Types

- Plain text
- Rich text
- Code snippets
- URLs
- Images
- Colors (HEX, RGB, RGBA, etc)
- Files
- PDFs

---

## Privacy

Privacy is a core feature—not an afterthought.

HyperPaste:

- stores everything locally
- never uploads your clipboard
- cannot connect to the network
- contains no analytics
- contains no advertising
- requires no account

Sensitive clipboard types and excluded applications are respected whenever possible.

### Verify it yourself

Released builds of HyperPaste run in the macOS App Sandbox without any network entitlement, and you can check this on your own Mac. This command prints the signed entitlements of the installed app:

```sh
codesign -d --entitlements - /Applications/HyperPaste.app
```

The output must show `com.apple.security.app-sandbox` as true and must not contain `com.apple.security.network.client` or `com.apple.security.network.server`. Because the app is sandboxed and has neither network entitlement, macOS blocks any network connection HyperPaste itself tries to open.

This guarantee has limits:

- It covers released builds from the Releases page. Debug builds made from source are not sandboxed, because the Debug configuration sets `ENABLE_APP_SANDBOX = NO`.
- macOS may make its own requests about apps, independently of HyperPaste, such as Gatekeeper checks when an app is opened.
- **Check for Updates…** opens the Releases page in your default browser, so your browser makes a request, but only when you choose that menu item.

---

## Requirements

- macOS 15.4 or later
- Apple Silicon or Intel

---

## Installation

Download the latest release from the Releases page.

https://github.com/thequietmind/hyperpaste/releases/latest

Or install it with Homebrew. Homebrew may ask you to confirm that you trust the cask.

```bash
brew install --cask thequietmind/tap/hyperpaste
```

If you already installed HyperPaste from a download, Homebrew stops because the app is already in your Applications folder. Update it to the latest release first, then let Homebrew take over that copy. Your clipboard history is kept.

```bash
brew install --cask --adopt thequietmind/tap/hyperpaste
```

Requires macOS 15.4 or later.

### Updating

HyperPaste deliberately does not update itself. The menu bar menu shows your installed version, and **Check for Updates…** opens the Releases page in your browser. To update, download the latest release from that page and replace the app in your Applications folder.

If you installed HyperPaste with Homebrew, upgrade it with Homebrew instead.

```bash
brew upgrade --cask hyperpaste
```

## Build from Source

To build the project from source, first clone the repo

```bash
git clone https://github.com/thequietmind/hyperpaste.git
```

Change into the repository directory

```sh
cd hyperpaste
```

Open the project in XCode

```sh
open HyperPaste.xcodeproj
```

Build and run using Xcode.

## Releasing

Before uploading a release, run the no-network guard on the app exported from Xcode. It inspects the signed entitlements of the app and every executable inside it, and fails if any of them is unsandboxed or has a network entitlement.

```sh
Scripts/verify-no-network.sh path/to/HyperPaste.app
```

After publishing a release, update `version` and `sha256` in `Casks/hyperpaste.rb` in [thequietmind/homebrew-tap](https://github.com/thequietmind/homebrew-tap), using the checksum of `HyperPaste-vX.Y.Z-macOS.zip`, and push the change.

---

## Contributing

Issues, feature requests, bug reports, and pull requests are welcome.

Before opening a pull request, please:

- keep changes focused
- prefer native macOS patterns
- prioritize performance and simplicity
- preserve the keyboard-first workflow

---

## Philosophy

HyperPaste exists to make clipboard history feel like a natural extension of macOS.

It is designed around a few principles:

- Fast
- Native
- Private
- Reliable
- Thoughtful

The goal isn't to become another productivity suite.

It's simply to make copying and pasting better.

---

## License

MIT License

See [LICENSE](LICENSE) for details.
