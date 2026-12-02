# How Glid handles keys, money and data

This document describes how Glid treats your keys, your money and your data, and the reasoning behind each choice. For what
could go wrong and who could do what, see [`SECURITY.md`](SECURITY.md).

## Principles

1. **Simple and jargon-free, while staying very secure.**
2. **Non-custodial.** The keys are on the device. Glid has no accounts and no server that holds anything.
3. **Auditable.** How the app handles money can be checked by anyone. Nothing in the code relies on being secret.

## Wallet

| Topic | How it works |
| --- | --- |
| Library | [BDK](https://bitcoindevkit.org) (Bitcoin Dev Kit) through `bdk-swift`. It is the only place in the app that talks to BDK for a wallet (`WalletEngine`). |
| Seeds | One seed per wallet. Wallets are independent of each other. |
| New wallets | 12 words, native SegWit (BIP84, `bc1q…`). The keys are made on the phone. |
| Import | 12 or 24 words, with the BIP39 checksum checked. Glid looks at all four usual address types (BIP44, 49, 84 and 86) and uses the one that has funds, so nobody restores to a zero balance. |
| Passphrase | A BIP39 passphrase is supported under an "Advanced" option when importing. |
| Receive address | A new address is shown only after the current one has been paid, not every time the screen opens. Old addresses keep working. |
| Removing a wallet | The app offers a backup first, with a stronger warning when there is a balance, then asks for Face ID, Touch ID or the PIN. Then everything on the device is deleted: keys, record, chain data and saved prices. An iCloud backup is never deleted by this. |
| Watch-only wallets | Not supported. |

## Security

| Topic | How it works |
| --- | --- |
| Where the keys live | In the iOS Keychain, `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`: never synced, never in a device backup. |
| Keys in memory | A wallet is open with its **public keys only**, which are kept in the Keychain beside the phrase. The phrase is read only to sign a payment (after approval), or to show or back it up. It is used in a wallet that lives for that alone, then let go. Swift can't erase a string, so it is released, not wiped, and never kept. |
| Keychain access control | Not used. It would ask for Face ID at every read. Instead the app asks for Face ID, Touch ID or the PIN itself before a payment and before showing the phrase. |
| PIN, Face ID and Touch ID | They come first, right after Create or Import and before anything is typed in, and are asked once. The PIN is always the other way in. |
| What the lock does | It opens the app at launch and after the time away chosen in the security settings (five minutes by default), and it approves each payment before it is sent. It is not what protects the keys: those stay in the Keychain. |
| Where the PIN is kept | In the Keychain, as a salted PBKDF2 hash (100,000 rounds), never the PIN itself. A fresh install clears a PIN an earlier install left behind. |
| Wrong PINs | Two wrong PINs in a row are free. At the third there is a wait of 30 seconds, doubling with each wrong PIN after that, up to 15 minutes. The wait counts down on the lock screen and survives quitting the app. Nothing is wiped. |
| Forgotten PIN | Not recoverable, except through the recovery phrase. |
| App switcher | The screen is hidden in the app switcher snapshot, and while the app is locked, inactive or asking for Face ID. |
| Screenshots | Allowed, never blocked: it is the person's wallet. A screenshot of the recovery phrase brings up a warning, because anyone with the picture can take the money. |
| Not done | Jailbreak and debugger detection. |

## Network

| Topic | How it works |
| --- | --- |
| Chain data | Public [Esplora](https://github.com/Blockstream/esplora) servers: mempool.space first on mainnet, with Blockstream as the fallback. Every request is time-limited, and a server that is slow or down is tried last for a few minutes. |
| Limits | Public servers cap use per IP address. A first sync is about 40 requests and a refresh a handful per wallet, so the app only refreshes the wallet on screen. A server that answers "too many requests" is treated as busy, and the app says so. |
| Fees | Estimates come from both servers, and the lower is used. Payments use the fast rate, which costs only a little more than normal. The fee is capped (never more than about a dollar) and a payment whose fee would exceed what it sends is refused. |
| Balance | What can be spent now: confirmed coins, and the change from a payment you sent that is still pending. A payment on its way in doesn't count until it is in a block. A payment on its way out is taken off at once. |
| Prices | From mempool.space, in USD, EUR, GBP, CAD, CHF, AUD and JPY. The last price is kept for offline use. A payment in the history is shown at what it was worth at the time, for the last 6 months. |
| Offline | The last known balance is shown with an "Offline" pill. Anything that needs a connection says so on a toast. |
| Very small amounts | Bitcoin rejects tiny payments ("dust"). The app says "This amount is too small to send". |
| Tor, push notifications | Not supported. Notifying about incoming payments needs a server that watches addresses, which is a privacy cost. |

## Backup

| Topic | How it works |
| --- | --- |
| Recovery phrase | Shown at creation, with an "I have backed up my recovery phrase" checkbox, and at any time later in the wallet manager, behind Face ID, Touch ID or the PIN. |
| iCloud backup | The phrase is encrypted **on the phone first**, so iCloud only holds ciphertext. The key comes from a password only you know, through **Argon2id** (libsodium, 256 MiB, above OWASP's minimum), and the cipher is **ChaCha20-Poly1305**. The settings are stored in an authenticated header, so they can be raised later. |
| Where it is stored | CloudKit's private database in the container `iCloud.cash.glid.ios`, one record per backup: the encrypted phrase and header, a date, a random id, and the wallet's name and look in the clear so the restore list can show them. |
| Password rule | At least 8 characters, not a very common password, and not weak. A Weak, Okay or Strong indicator shows the strength. Strength comes from length and a mix of kinds of characters. |
| Forgotten backup password | Not recoverable, by design. The wording says so. |
| The wallet's look | A backup keeps the wallet's theme and variant ids in the clear beside its name. They aren't secret, and they follow a changed theme without needing the password. |
| Reminder | A wallet with no iCloud backup gets a reminder sheet when money arrives in it, at most once a day, until it is backed up or the person ticks "Don't remind me again". It is never a block. |
| Wallets from before | The Keychain outlives the app, so a fresh install can find keys it has no record of. It offers them on Get Started and never restores silently. Bringing them back asks the phone's owner to confirm with Face ID, Touch ID or the phone's passcode. "Start fresh" only closes the sheet: the keys are kept, because deleting them could lose funds that aren't backed up. |
| New phone | The iCloud backup or the recovery phrase. Keychain items don't move between devices. |

## Architecture

- **Data behind protocols,** each with a live and a mock implementation: wallet records, chain access, key store. The mock
  serves made-up wallets so screens can be designed without funds.
- **Mock or live:** the mock can only be chosen in debug builds, and a release build is always on mainnet. The mock's
  shortcuts (any recovery phrase, any backup password) only apply to made-up data, so they can't touch a real wallet.
- **Storage:** wallet records (id, name, order, theme and variant ids, a reference to the keys) are a Codable file in
  Application Support with file protection on, left out of the phone's backups. The chain state is BDK's own persistence.
  Preferences are in `UserDefaults`. Saved files carry a `schemaVersion`.
- **Sync:** one wallet sync at a time, a full scan the first time and incremental after. It runs when the app opens, on
  pull to refresh and after a send. Errors reach the screen as a short message, never a stack trace.
- **No background refresh, push notifications or analytics.** Crash reports are Apple's only, and never carry addresses
  or amounts.

## Testing

`GlidTests` (Swift Testing, offline) checks the money and safety code against published vectors where they exist:

- the BIP39 phrase rules and the first address of each address type;
- the backup encryption, against OpenSSL's Argon2id and an independent ChaCha20-Poly1305 written from RFC 8439;
- send edge cases (whole balance, dust, fee over the amount, unconfirmed change, wrong-network addresses), the fee limits,
  the wrong-PIN wait and the 6-month history.

## Licence

The code is under [Creative Commons Attribution-NonCommercial 4.0](../LICENSE): anyone can read it and check how the app
handles their money, but it can't be used commercially. The name and logo are not licensed
([`TRADEMARK.md`](../TRADEMARK.md)). Third-party licences are in [`THIRD_PARTY_LICENSES.md`](../THIRD_PARTY_LICENSES.md).
Never commit secrets, API keys, signing files, or real seeds and addresses.
