<p align="center">
  <a href="https://glid.cash"><img src="docs/images/banner.jpg" alt="Glid, a Bitcoin wallet for iPhone" width="100%"></a>
</p>

<h1 align="center">Glid</h1>

<p align="center">
  A non-custodial Bitcoin wallet for iPhone, built with SwiftUI.<br>
  The keys stay on your phone. No login, no account. Open source code you can audit.
</p>

<p align="center">
  <a href="https://glid.cash">Website</a> ·
  <a href="https://glid.cash/faqs">FAQs</a> ·
  <a href="docs/KEY-HANDLING.md">Key handling</a> ·
  <a href="docs/SECURITY.md">Security</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

---

## Features

| | |
| --- | --- |
| **Create or import** | A 12 or 24 word recovery phrase, in any of the four usual address types (legacy, nested SegWit, native SegWit, Taproot). A wallet made on the phone has its keys made on the phone. |
| **Send, receive and scan** | Amounts in your own currency (USD, EUR, GBP, CAD, CHF, AUD, JPY) or in bitcoin. The review shows the address, the network fee and the total before anything is signed. The fee is capped at about a dollar. |
| **Stay safe** | A PIN, Face ID or Touch ID to open the app and to approve every payment. A privacy cover in the app switcher. A wait after wrong PINs. |
| **Back up your way** | Write the recovery phrase down, or keep an iCloud backup that is **encrypted on the phone first**, with a password only you know (Argon2id, then ChaCha20-Poly1305). Apple only ever holds ciphertext. |
| **Contacts** | Save a name against an address and pay it later. A contact is only a label for a public address: it holds no key. With the iCloud backup on, they are kept in it, encrypted the same way. |
| **Several wallets** | Each with its own theme. History for the last 6 months, with what each payment was worth at the time. |
| **Accessible** | Dynamic Type, VoiceOver, and layouts for small phones and the folding iPhone. |

## Screens

<a href="https://glid.cash/screens"><img src="docs/images/screens.jpg" alt="Glid's screens: the wallet, the transactions and a second theme" width="100%"></a>

Every screen of the app is shown at [glid.cash/screens](https://glid.cash/screens). It is a living document: it follows the
app and is updated as screens change, so it always shows the current design.

## Try the beta

Glid is in beta on [TestFlight](https://testflight.apple.com/join/46EBt3te), on Bitcoin's **mainnet**. It is not on the
App Store yet.

| | |
| --- | --- |
| **What works** | Keys in the Keychain, syncing, sending and receiving, a PIN and Face ID lock, encrypted iCloud backup, importing and removing wallets. |
| **What to expect** | Beta software that handles real money. **Use only what you can afford to lose.** |
| **Feedback** | [Open an issue](../../issues), or send a note through [glid.cash](https://glid.cash). |

[**Join the beta on TestFlight →**](https://testflight.apple.com/join/46EBt3te)

## How to check it

Everything that touches keys, backup, sending and receiving is in this repository, and nothing relies on being secret.

| Where | What |
| --- | --- |
| [`docs/KEY-HANDLING.md`](docs/KEY-HANDLING.md) | How Glid handles keys, money and data, and why. |
| [`docs/SECURITY.md`](docs/SECURITY.md) | What Glid depends on, what is protected and how, who could do what, and what is still open. |
| [`Glid/Live/`](Glid/Live) | The real wallet. `WalletEngine` is the only place that talks to BDK; `KeyStore`, `BackupCrypto` and `FeeService` are here too. |
| [`Glid/Security/`](Glid/Security) | The app lock and the privacy cover. |
| [`GlidTests/`](GlidTests) | Offline tests: the published BIP39 and address vectors, the backup encryption (checked against OpenSSL's Argon2id and an independent ChaCha20-Poly1305), send edge cases and fee limits. |

Glid asks public servers (mempool.space, Blockstream and, if both fail, a community-run mempool server) about the chain, fees and prices. [`SECURITY.md`](docs/SECURITY.md)
says what they can see.

## Build and run

**Requirements:** Xcode with the iOS 27 SDK, and an iPhone or the iOS 27 simulator (iPhone only, for now). The deployment target
is iOS 26.

1. Open `Glid.xcodeproj` in Xcode.
2. Choose the **Glid** scheme and an iPhone, then Run.

Three package dependencies, pinned to exact versions, are fetched on the first build:

| Package | Used for |
| --- | --- |
| [BDK](https://github.com/bitcoindevkit/bdk-swift) | The wallet: addresses, balance, history, building and signing a payment |
| [libsodium](https://github.com/jedisct1/swift-sodium) | Argon2id for the iCloud backup's password |
| [ConfettiSwiftUI](https://github.com/simibac/ConfettiSwiftUI) | The confetti on the sent screen |

iCloud backup needs an iCloud account on the phone, and your own signing team and CloudKit container (the container name is in
`Glid/Glid.entitlements`).

### Environments

`DevSettings.debugEnvironment` picks what a build you run from Xcode uses:

| Environment | What it is | Money |
| --- | --- | --- |
| `.signet` (default) | Bitcoin's test network | Test coins with no value |
| `.mainnet` | Bitcoin | Real money |
| `.mock` | Made-up wallets from `Glid/MockData`, for designing screens | None. The recovery phrase it shows is public: never put money on it. |

**A release build is always mainnet**, whatever is set there.

## Project layout

```
Glid/
  Components/   Views used by more than one screen (buttons, inputs, surfaces, motion, step flows)
  Views/        Onboarding and Wallet screens
  Theme/        Wallet themes and their backgrounds
  Live/         The real wallet: keys, syncing, fees, prices, sending, backup (BDK, libsodium, CloudKit)
  Security/     The app lock and the privacy cover
  Models/       Wallet, transactions, addresses, recovery phrases
  Settings/     UISettings (all sizes and type), DevSettings
  MockData/     Made-up wallets for `.mock`
GlidTests/      Tests
docs/           Key handling and the security review
```

How the code is organised (sizes from `UISettings`, glass and flat surfaces, how each flow is built, data and storage) is
written down in [`CLAUDE.md`](CLAUDE.md).

## Contributing and security reports

Pull requests and issues are welcome: see [`CONTRIBUTING.md`](CONTRIBUTING.md). To report a security problem, please don't
open a public issue: see [`docs/SECURITY.md`](docs/SECURITY.md).

## Licence

Glid's code is published under [Creative Commons Attribution-NonCommercial 4.0](LICENSE) (CC BY-NC 4.0). The source is open so
that anyone can check how the app handles their money. In plain words:

| You can | You can't |
| --- | --- |
| Read, build and run the code | Sell it, or sell an app built from it |
| Copy it, change it and share your changes | Offer it, or a version of it, as a paid product or service |
| Use it for learning, research, personal projects and non-profit work | Remove the credit, or suggest that we endorse what you made |
| Quote it in articles, tutorials and videos | Use the Glid name or logo for your own version: a fork needs its own |

When you share the code or a change to it, credit Glid, link to the licence and say what you changed. The full terms are in
[`LICENSE`](LICENSE). Third-party parts keep their own licences ([`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md)). The name
and logo are covered separately in [`TRADEMARK.md`](TRADEMARK.md).

### Commercial licensing

Want to use Glid's code in something you sell, or run it as part of a paid service? That needs a separate licence, and we are
open to talking about it. Email **hello@stud.house** with a few lines on what you have in mind and we will get back to you.
