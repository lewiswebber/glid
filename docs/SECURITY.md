# Glid: dependencies and security review

This is our own review, not an independent audit. It says what Glid trusts, what an attacker can and can't do, and what is
still open, in plain words. [`KEY-HANDLING.md`](KEY-HANDLING.md) has the choices behind it; this file is the check of them.
Outside review is welcome: see [Reporting a problem](#reporting-a-problem).

## Reporting a problem

Please report a security problem **privately** to **hello@stud.house**, and don't post it in a public issue. Say what you found, how to reproduce it, and what you think it could
do; you will get an answer, and credit if you want it once it is fixed.

## 1. What Glid depends on

Three packages, all pinned to an exact version in the project (and to a commit in `Package.resolved`, which is in the repository). A newer version
is only taken by changing the pin by hand and reading what changed.

| Package | Version | What it is used for | Where it comes from | Licence |
| --- | --- | --- | --- | --- |
| `bdk-swift` (Bitcoin Dev Kit) | 3.1.1 | The wallet itself: addresses, balance, history, building and signing a payment, talking to the chain servers | A prebuilt Rust library (`bdkFFI.xcframework.zip`) from the package's GitHub release; SwiftPM checks its SHA-256 (`5e7f8ac4…817f`) against `Package.swift` | Apache-2.0 or MIT |
| `swift-sodium`, its `Clibsodium` product only | 0.12.0 | Argon2id, to turn a backup password into a key (the Swift wrapper `Sodium` is not linked) | The `Clibsodium.xcframework` that is in the package's repository at that commit (`19d6edb…`): libsodium 1.0.22. The package says it was built by libsodium's own script from libsodium revision `2d174d5e…`, and that running it gives identical files | ISC |
| `ConfettiSwiftUI` | 3.0.0 | The confetti on the sent screen | Source, 88 lines of SwiftUI shapes, no network, no dependencies | MIT |

Also in the app, not packages: the Geist Mono fonts (OFL 1.1) and the circle-flags images (MIT). Their notices are in `THIRD_PARTY_LICENSES.md`.

What the BDK binary holds inside (read from the library file): `bdk_wallet` 3.1.0, `bdk_chain` 0.23.3, `bdk_esplora` 0.22.2, `esplora-client`
0.12.3, `bitcoin` (rust-bitcoin) 0.32, `miniscript` 12.3.7, and for the connection to the servers `rustls` (0.21.12 and 0.23.43), `webpki` and `ring` 0.17.14. We
can't rebuild it ourselves; we trust that release and its checksum.

**Findings**
- All three are pinned to an exact version (`3.1.1`, `3.0.0` and libsodium's), not "this version or a later one".
- The connection to the chain servers is made by BDK's Rust library with its own list of trusted certificate authorities, not the phone's. So the phone's trust
  settings don't apply to it, and a fixed list inside the library does. It is fine for public servers; it is one more reason to look at the library's updates.
- Nothing here checks for security news on these three by itself, so the release notes of BDK and libsodium are read before each release of Glid.
- libsodium's own code is not audited here. It is widely used and audited elsewhere; Glid only calls `crypto_pwhash` (and `sodium_memzero`), checked against OpenSSL's
  Argon2id in `BackupCryptoTests`.

## 2. What is protected, and how

| What | Where it lives | Protection |
| --- | --- | --- |
| The recovery phrase (and passphrase) | The Keychain, `WhenUnlockedThisDeviceOnly`, not synced, not in a device backup | iOS; the app asks for Face ID, Touch ID or the PIN itself before reading it to sign or to show it (`AppLock.authorize`) |
| The wallet's public keys (xpubs) | The Keychain, same | The wallet is opened with these only; the phrase is read to sign and let go |
| A wallet's record (name, look, order) | A file in Application Support (and a copy in the Keychain) | iOS file protection `completeUnlessOpen`, the folder left out of device backups |
| The chain history of a wallet | BDK's database in the same folder | Same; it holds public information about addresses |
| The PIN | The Keychain: a salted PBKDF2 hash (100,000 rounds), never the PIN | A wrong PIN starts a wait after the third try, doubling to 15 minutes (kept in `UserDefaults`) |
| The iCloud backup (every wallet's words, name and look, the display currency) and the contacts | The person's own iCloud, CloudKit private database | Encrypted on the phone first: Argon2id (3 passes, 256 MiB) from the password, then ChaCha20-Poly1305; the header with the settings is authenticated; a new salt and nonce each time. iCloud holds ciphertext and a date: not even the names are readable |
| The backup key (what Argon2id made from the password, with its salt and settings) | The Keychain, `WhenUnlockedThisDeviceOnly`, not synced, not in a device backup, in the same service as the wallets' secrets | Used only once the person is approved (Face ID, Touch ID or the PIN). It opens that one backup, and can't be turned back into the password |
| Preferences (currency, appearance, lock delay) | `UserDefaults` | Nothing secret |

No secret goes to a log: every `print` is inside `#if DEBUG`. The only things copied to the clipboard are an address and a transaction id; the phrase never is. The
app registers no URL scheme. There are no analytics or advertising libraries and no account. App Transport Security has no exceptions. The only crash reports are Apple's.

## 3. Who could do what

**A thief with a locked phone.** Everything above is behind iOS's own protection and the PIN or Face ID. Four-digit PINs are weak on their own (10,000 combinations):
what holds is the wait after wrong tries, and the phone's lock. *Left open:* the count of wrong tries and the time it waits until are in `UserDefaults`, which someone who can
read the app's files could reset. Reading them means the phone is already compromised below the app.

**Someone with the phone unlocked (they know the phone's passcode, or the owner handed it over).**
- Opening Glid or sending needs the PIN or Face ID. Good.
- **The reinstall path.** Deleting Glid clears its PIN (on purpose: `AppLock.init` removes the earlier install's PIN), but the keys stay in the Keychain, and "Wallets from
  before" on Get Started offers them back after a new PIN is chosen. Without a check, whoever had the unlocked phone could delete Glid, install it again, choose a PIN of
  their own, bring the wallets back and spend them. So "Import selected" first asks iOS to confirm the owner (`AppLock.verifyOwner`: Face ID, Touch ID or the phone's
  passcode); if it isn't confirmed nothing comes back. What remains: someone who knows the phone's passcode can still do it.
- The screenshot of the recovery phrase is allowed on purpose and shows a warning.

**Another app on the phone.** Can't read Glid's Keychain items or files (the sandbox). It can read the clipboard when the person pastes; Glid pastes only when the person
taps Paste, and shows the full address on the review before anything is signed.

**Someone who watches the network, or a chain server that lies.**
- They can't take the money: payments are built and signed on the phone, and the review shows the address and amount that will be signed.
- They can see the phone's address and which addresses and transactions it asks about (mempool.space and Blockstream see them, and the community-run mempool.emzy.de if they fail; so does anyone between). Using a different server
  changes who sees it; it doesn't remove it.
- A server can say something false about the chain: that money has arrived, or hasn't, or that a payment is confirmed. Glid uses the Esplora servers as they are and doesn't
  check the blocks itself. **Someone who sees a payment as received should wait for confirmations before handing over goods.** What can't happen is spending money that isn't
  there: the network rejects it. This is a known limit of this kind of wallet.
- A server can ask for a high fee: capped by the fee ceiling and a dollar limit (`FeeService`), and the lower of two servers' answers is used.
- A server can refuse to answer (the wallet shows a note instead of its balance and says so) or refuse a payment (the next server is tried).

**Someone with the person's Apple ID.** They can download the encrypted backup. They have to guess the password, with Argon2id making each guess cost about a second and
256 MiB. One password protects every wallet in the backup, so it has to be strong. A weak password is refused (`BackupPassword`); an "okay" one of 8 or 9 characters is the weakest accepted. *Open:* a strong password (12 or more characters) is
what makes this safe; the screens already say so. A forgotten password can't be recovered, by design.

**Someone who takes the backup from a computer backup of the phone.** The Keychain items are `ThisDeviceOnly` and not in the backup; the wallet files are excluded. A restored
phone has no keys, and Glid says so ("Wallets from before" finds nothing).

**Someone with the person's unlocked phone and system-level tools.** The backup key is in the Keychain next to the wallets' own secrets, so it adds nothing they couldn't already reach; it can open the backup, and only that.

**A bad update of a dependency.** Blocked by exact pins and the commit in `Package.resolved`; the BDK binary by its checksum.

**Not covered:** a phone that is jailbroken or has malware with system rights; someone forcing the owner to unlock it; a malicious iOS. Memory: the phrase is read for the moment of
signing and let go, but Swift can't wipe a string, so it may stay in memory until the system reuses it.

## 4. Known limitations

1. **The reinstall path** relies on the phone's own Face ID or passcode (see section 3). Asking for the old PIN instead was not chosen: its hash survives a reinstall, and a
   forgotten PIN would then have no way out but the phrase.
2. **Four-digit PIN.** Fine with the wait after wrong tries and Face ID, but only 10,000 combinations on its own.
3. **The wrong-PIN counter** is in `UserDefaults`, not the Keychain, so someone who can already edit the app's files could reset it.
4. **Chain servers are trusted for what they say.** A payment seen as received should have confirmations before it is relied on.
