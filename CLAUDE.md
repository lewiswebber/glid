# Glid

How the code is organised and the conventions it follows. Read this before changing or adding a screen.

## Project structure

Under `Glid/` (Xcode folders are synchronised, so a file moved on disk is moved in the project):

- `Components/`: views and modifiers used by more than one screen, never tied to one flow.
  - `Buttons`: `CopyConfirmation` (copies and says "Copied" for a moment, with the haptic's count), `PillButton` (+ `PillIcon`), `CloseButton`, `BackButton`, `TextButton`, `CheckboxToggle`,
    `PasswordVisibilityButton`, `SlideToSend`.
  - `Inputs`: `KeyboardHolder` (a hidden field that holds the keyboard up while focus moves between two steps' fields), `AddressEntryButtons` (Scan/Next, Paste and Close under an address field, with the scanner), `ClearableTextField`, `PasswordTextField`, `PhrasePill`, `Keypad` (with `KeypadTiming` and `stepKey`),
    `KeyboardHeight` (`tracksKeyboard`), `SearchBar` (the glass search capsule of the currency and contact lists, with `focusWhenReady`, which brings the keyboard up as their screen comes in).
  - `Icons`: `AppIcon` (and `iconsAreDark`), `WalletThumbnail` (a wallet's `ThemeThumbnail` with the initials of its name, wherever the circle stands for the wallet: the wallet lists, their info sheets, the backups' lists, the import lists; where it stands for a theme (a wallet page's Theme row, the theme switcher) it is the plain `ThemeThumbnail`).
  - `Contacts`: `ContactAvatar`, `ContactNameStep` (the name step shared by adding a contact and by saving the address being sent to), `AddressMenu`, `ContactHistoryRows` (with `ContactPayment`) and `ContactIconButton` (see Contacts).
  - `Surfaces`: `GlassBackground`, `FlatBackground`, `CardBackground`, `ContentSizedSheet`, `RevealOverlay`, `DragHandle`,
    `RowDivider`, `EmptyStateImage`, `CurrencyFlag`.
  - `Toast`: `ToastCenter` (the one place any screen shows a message: `ToastCenter.shared.show(_:kind:position:)`, kind error, warning
    or success, position top or bottom, top by default; one at a time, a new one replaces it; drawn by `ToastHost` in a window of its
    own above everything, so over sheets and the scanner, and above the keyboard; the close button or a swipe toward its edge dismisses
    it) and `ToastView` (comes in and goes out sliding, fading and scaling from `ToastSlide.hiddenScale`; from the design: black, rounded by `cornerRadiusL`, a 1pt white 20% stroke, a drop shadow, a dot in `UISettings.errorColor`,
    `warningColor` or `successColor`). Where it goes: every toast is at the top for now (the default), where the offline pill's top is (`OfflineIndicator.topOffset`), going lower with it while a full-height sheet is open (`isLowered`); one that looks better at the bottom is given `position: .bottom`. Paste with an empty clipboard in Send says "Nothing to paste." on a toast. What stays inline: anything that is a live hint of a
    field (the PIN, the amount "Not enough balance", a word that isn't on the list). `NetworkMonitor.requireConnection(_:position:)`
    says "You're offline..." on a toast when something needs a connection and returns false.
  - `Offline`: `OfflineIndicator` (the pill in a window of its own, above everything, the lock screen included) and `OfflinePill`.
  - `Motion`: `FadingText` / `FadingContent`, `SuccessCheckmark`, `FrameHeartbeat`.
  - `Layout`: `FlowLayout`.
  - `Loading`: `LoadingProgressView` (the wait: a line, the percentage, a message; no background), `LoadingStages` (what a long wait says as it goes on), `LoadingProgress` (what the work
    reports into) and `ProgressLine` (the 1pt line, also `StepHeader`'s).
  - `Steps`: the kit that the creation flow and the send flow are both built from (see Shared pieces).
- `Views/Onboarding/`: wallet creation and import. `Flow` (`OnboardingView`, `OnboardingStep`, `OnboardingTiming`,
  `OnboardingBackground`), `Shared` (screens more than one path uses: `OnboardingChoiceView`, `OnboardingHeadline`,
  `WalletNameView`), then one folder per path: `GetStarted`, `Backup`, `Security` (PIN, Face ID), `Import`.
- `Views/Wallet/`: `Home` (the wallet screen and its overlays), `Manager` (the wallet manager sheet and its pages),
  `Receive`, `Scan`, `Send`, `Transactions`.
- `Live/`: the real wallet's engine. `WalletEngine` (the only place that talks to BDK for a wallet: public keys, signing with a secret read for the moment, the receive
  address, the balance, building and signing a payment), `WalletImporter` and `AddressScheme` (importing from a recovery
  phrase: which of the four address types has funds), `ImportError`, `SendError`, `FeeService` and `PriceService` (fee
  estimates from both servers with a dollar cap, the price of a bitcoin now and at a past time), `PriceHistory` (the price at the time of each transaction, saved so it is
  fetched once), `KeyStore` (the recovery phrase, in the Keychain only), `BackupCrypto` (encrypts and opens an iCloud backup: Argon2id from libsodium, `Clibsodium`, then ChaCha20-Poly1305; a header with the settings that is authenticated; slow on purpose, so off the main thread; and `BackupCrypto.Key`, what a password made, which the phone keeps in the Keychain to update the backup, never the password), `CloudKitBackupStore` (keeps the backup in CloudKit's private database, in a `Backups` record zone, behind `ICloudBackupStore`) and `BackupStoreError` (what goes wrong with iCloud, in words for the person), `WalletRecord` and `LiveStorage` (what is
  saved apart from the keys, in a folder of its own in Application Support, so the mock can't mix with it), `BitcoinNetwork`
  (which network a wallet is on: `DevSettings.network`, from `AppEnvironment`), `ChainServers` (which public server to try first, and `timeLimited`: the chain
  library's requests can't be cancelled, so a slow server is given up on, not waited for). Test servers with the chain library
  itself: a plain URLSession request was fast on a server the library crawled on.
- `NetworkMonitor` (in `Live/`): whether the phone has any connection (`NWPathMonitor`, offline once it has been gone a second).
  `OfflineIndicator` shows the pill from the design while it is offline (turned green and "Online" for two seconds as it comes back), at the top right under the status bar, over the mock as
  well. `WalletView` sets `isLowered` while the open transactions card or the wallet manager is up, which moves it down a little
  (`DevSettings.simulatesOffline` shows it always, to design with). The rest of offline mode is not built.
- `Security/`: the app's lock and privacy cover (`AppLock`, `PINStore`, `PinProblem`, `LockView`, `LockWindow`, `PrivacyCover`,
  `AppSwitcherMarkWindow`; see No wallet, and Add wallet below).
- `Theme/`, `Models/` (`Contact` and `ContactStore` among them; `DisplayMoney`: amounts shown in the display currency; `BackupContents` (what the one iCloud backup holds), `BackupService`, `ICloudBackupStore` and the mock store, and `ICloudBackupManager`, which runs the backup: see The iCloud backup), `Settings/` (`UISettings`, `DevSettings`), `Extensions/`, `MockData/`.

**Where something goes:** if a second flow uses it, it is a component with a neutral name (not `Onboarding…`), and its
timing lives with it. If only the creation flow uses it, it stays in `Views/Onboarding` with its numbers in
`OnboardingTiming`.

## Sizes: use `UISettings`, don't hardcode

All sizes, spacing, font sizes and corner radii live in `Glid/Settings/UISettings.swift`. Read it before writing or
changing any layout, and use its values instead of numbers in the view code.

This covers anything with a size: `padding`, `spacing`, `frame` (width, height, min/max), `offset` used for layout,
corner radii, icon and font sizes, and size constants such as `private let someHeight: CGFloat = …`.

### Applying a Figma design

- Match each measurement to the closest `UISettings` value, even when it is a few points off. Don't copy the
  Figma number.
- Only when nothing is close, hardcode the number, and **tell me afterwards**: list each one with its file, line,
  value and the nearest token, so I can decide whether to add a token.

### Building something I ask for (no design given)

- Don't invent sizes. Look for a fitting token first: the same kind of element elsewhere in the app (e.g. what
  the other pill buttons or fields use) is the best guide.
- If no token fits, hardcode it as a named constant with a short comment, and tell me afterwards in the same way.

### Not covered

These can stay as local numbers or named constants, and need no flag:

- **Scales, opacity, blur, tracking, parallax factors, animation durations** and gesture or animation distances
  (e.g. swipe thresholds): they aren't sizes.
- **1pt lines** (dividers, strokes): 1pt is 1pt.
- **Effects**: the sizes and offsets of glows, ripples and gradients (the wallet background, the refresh ripple)
  are tuned by eye, not part of the layout.
- **One-off designs**: a measurement used once that no other element would share (e.g. the transactions card's
  bottom overhang). Name it as a constant next to where it's used, with a comment on what it is.
- **The icon set**: the SVGs in `Assets.xcassets/Icons` are exported from Figma at 24pt and shown at
  `UISettings.sizeSmall`. Don't resize or redraw them in code; change the SVG.

If unsure whether something is a layout size or one of these, treat it as a layout size.

### Derive, don't repeat

If a size depends on another (a tap area around a smaller icon, a button as wide as a circle), write it as an
expression of the tokens, e.g. `UISettings.sizeXL / 2`, so it follows when a token changes.

## Icons

Icons are SVGs in `Glid/Assets.xcassets/Icons`, one image set each, named as in Figma (`arrow_left`, `chevron_down`,
`plus_s`, …). Most have a `_bold` version (`plus_bold`, `chevron_right_bold`, `checkmark_bold`, …), for where the icon
  needs more weight. They are template-rendered with vector data preserved, so they take the foreground colour.

- Use them through `PillIcon` (`PillButton`, `CloseButton`), or `AppIcon("name")` elsewhere, at `UISettings.sizeSmall`.
  `AppIcon` picks the `_bold` version when the icon is dark, which is on a light surface (light mode, light glass, a flow with
  dark text) and only if the icon has one: a thin dark icon looks faint, a white one on dark doesn't. `iconsAreDark` (set by
  `glassColorScheme` and `stepFlow`) says when the colour scheme isn't what decides. Never draw a set icon with a bare `Image`.
- **Adding or updating one:** export it from Figma as a 24×24 SVG (node frame, not the whole sheet), strip the
  background `rect` the export adds, and remove any `clip-path`/`<defs>` left empty by that, since an empty clip path
  hides the icon. Keep the image set's `template-rendering-intent` as `template`.
- Figma replaces a node's id when it is rebuilt, so check the sheet's node ids again before re-exporting. An export that
  differs from the one in the set only in rounding (the 4th decimal) or in the wrapper `<g>`s isn't worth importing: leave the
  old file, so the change in git is only what changed.
- Not in the set, and so still drawn in code or SF Symbols: the appearance picker's sun, moon and half circle
  (`PillIcon`), the Apple logo, the iCloud cloud, ellipsis and the clear-field X, and the drawn success check (`SuccessCheckmark`, which draws itself). Move them
  into the set when they are designed.

## iOS versions

The deployment target is iOS 26.0. What only iOS 27 has is behind `#available`, with a fallback:

- `lightStatusBarContent()` (`Extensions.swift`): `toolbarColorScheme(.dark, for: .statusBar)` is iOS 27; before it the
  navigation bar's colour scheme is used. Not verified on an iOS 26 device with the navigation bar hidden.
- The display's corner radius (`concentricCornerRadii`, in `WalletView`): iOS 27 only. Before it
  `WalletView.fallbackScreenCornerRadius` (62, an iPhone 16 Pro's) is used, so the zoomed-out theme switcher screen is
  rounded, a little off on other phones.
- The fold (`DuoFold`): iOS 27.1, and none before it.

A new use of a 27-only API fails the build at the 26.0 target: wrap it the same way.

## Accessibility

- **Text size (Dynamic Type):** type is `appFont` (a `@ScaledMetric` on the design's sizes), so it grows with the setting. The screens are fixed layouts in the
  display's height, so how far it grows is capped where a bigger size broke one (checked in the simulator at the largest accessibility size, on a 390pt-wide
  phone, 2026-11-29): the wallet screen at `.accessibility1` (`ContentView`: past it the screen was taller than the display and Receive's buttons went off the
  bottom), every step flow at `.xxLarge` (`StepFlowModifier`: with the keyboard up, the name step's Continue went under it at `.xxxLarge` and the address
  field at `.accessibility1`), every `contentSizedSheet` at `.xxxLarge` (and past the default size it measures its content's own height, `fixedSize`, as the
  half sheet it starts as cut the text short; the transaction details, the tallest, went past the screen at `.accessibility1`), Receive at `.xLarge` (its address is in rows of six groups),
  a pill's title at `.xxxLarge` (the pill has one height), and a step header's title at the default size (it sits between the arrow and the number). The
  manager's pages are inside a step flow, so they see `.xxLarge` at most, never an accessibility size: a row there wraps past the default size
  (`WalletManagerRow`, `dynamicTypeSize > .large`), not at `isAccessibilitySize`. The transactions card lays a row out in a stack at accessibility sizes
  (`TransactionsView.transactionRow`), the transaction details' two buttons stack when they don't fit across (`ViewThatFits`), the wallet manager's wallet rows keep one height (the drag works it out) and cut a long name off with dots, at the same size as every other, the review's value column grows with the text (`ScaledMetric`), a checkbox's label wraps, and a step's title wraps
  (`StepHeading`). A new fixed screen takes a cap like these and is looked at at the largest size.
- **Display text doesn't grow with the setting:** `appFont` caps by the style's text style (`Font.TextStyle.largestDynamicTypeSize`): `.largeTitle` (the balance,
  the amount being sent, the percentage, the onboarding headline: `.xl`, `.amount`, `OnboardingHeadline`) stops at the default size, `.title` and `.title2`
  (`.large`, the cents) at `.xxxLarge`; the text that is read grows all the way. At the default size or under nothing changes. A headline's line height has to
  be measured inside the same cap (`OnboardingHeadline`).
- **A pill and the link under it are the same size** at any setting: both stop at `PillButton.largestTitleSize` (`TextButton` uses it too).
- **The fee-share note** (`SendReviewView`): when the fee is over a tenth of the total (`SendQuote.largeFeeShare`, `feeShare` = fee over amount plus fee, which is the
  Total row), the Network fee row has a line under its bitcoin amount, right-aligned, in the tiny font: a warning icon in the warning colour (sized to the line,
  `UISettings.fontRegular`, not the set's 24) and "N% of total amount". A note, not a block.
- **VoiceOver:** `AppIcon` is hidden from it (left alone, it reads the asset's file name), so a button made of one gives its own `accessibilityLabel`; the
  keypad's Del key says "Delete". Overlays are `accessibilityHidden` while closed (`RevealOverlay`). Not yet tried with VoiceOver itself on a phone.

## Short and wide screens (iPhone Duo)

- `isShortScreen` (environment, set by `readsScreenSpace()` in `ContentView` from the app window's height, which the keyboard doesn't change (a view's height did, and made tall phones look short while it was up), against
  `UISettings.shortScreenHeight`) is true on a folding iPhone's closed display, its open display in landscape and small iPhones.
  The flows read it for their tighter values: `StepLayout.headingGap/fieldGap/keyboardGap/bottomInset(isShort:)`, the keypad's
  keys (`PillSize.keypadKey`, so `SendAmountView.height(isShort:)`), the wallet manager's `contentTop`. A new screen with gaps
  takes them from `StepLayout` instead of its own numbers.
- `flowWidth()` caps a screen at `UISettings.maxFlowWidth` and centres it on the display, edge to edge (not between the safe
  areas), over a fold too; on a narrower display it only keeps clear of the safe area. The launch onboarding and Get Started use
  it; the wallet manager, receive and send get the same through their side insets (`flowLeading`/`flowTrailing` in `WalletView`).
  The home screen's actions fill the right section when the display is split, and the manager hides the split transactions.
- The theme switcher's previews are split like the home screen (`ThemePreviewScreen.splitFold`). The split transactions card's
  top leading corner is concentric with the display's (`TransactionsView.topLeadingRadius`, from
  `TransactionsView.concentricRadius`): worked out from the measured display radius and the card's distance from the edge, not
  read from the environment, so it holds while the screen zooms and as the phone folds. The wallet manager clips its pages to
  its shape, so they slide in from its edges.
- `FlowWidth.margin(displayWidth:)` is the one place the cap's side margin is worked out (`flowWidth()` and `WalletView`).

## Theme backgrounds and motion

Each theme draws its own background in its own folder (`Theme/Solid`, `Gradient`, `Glow`, `Wave`); `ThemeBackground` only picks which.

`Theme.TintOpacity` (light and dark) is how strong the variant's tint is over the theme's glass; each theme passes its own as `tintOpacity` in `Theme.swift`. It is carried by the theme's variants (`ThemeVariant.tintOpacity`, set when the `Theme` is made), so `GlassBackground` reads it from `themeVariant` and the sheets that are only given a variant need nothing more. A variant must therefore come from `theme.variants` / `theme.variant(id:)`, not `ThemeVariant.sky` directly (the no-wallet and onboarding screens use the standard values).

- `Theme.Kind.isAnimated` says whether a theme moves. A static theme (Solid, Gradient) is drawn once. An animated one is drawn by
  `ThemeBackground` from the time of the shared `BackgroundClock` through `MotionTimeline` (30 redraws a second), so a
  theme view (`GlowBackground`, `WaveBackground`) only draws one moment, given `time`. It has no timer, pause or Reduce
  Motion logic of its own. A new animated theme means a new `Kind` case with `isAnimated` true, and a `time` input.
- `BackgroundClock` is one running time for every background, so two backgrounds that cross-fade (new wallet, new variant)
  are always at the same point. It pauses by slowing to a stop (about 1.8s) and resumes the same way. `MotionTimeline`
  stops redrawing once it has stopped.
- Only `WalletView` controls the pause (`pausesBackground`: an overlay is open, or the transactions card is expanded, and
  never in the theme switcher, whose previews run by the same clock). Don't set it anywhere else.
- `animatesBackground` (environment) is separate: a hard off for a background that can't be seen (the previews far from
  the middle one, the real screen once the switcher has zoomed out).
- `Theme.Kind.coveredBlurRadius` is how much a theme's background blurs while an overlay covers the screen (Solid and Gradient 0, so they
  pay for no blur; Glow and Wave 80). `WalletView` reads it for the theme showing (the larger of the two while one fades
  into another), so there is no per-theme condition there. The content's own blur (`overlayBlurRadius`) is separate.
  The blur is on the theme background only (`WalletBackground.blurRadius`), never on the pull glow and ripples above it:
  inside a blur, even one easing back to 0, they are drawn at a low resolution and come out blocky (seen on Glow and Wave
  after closing the overlays).
- **The pull glow** (`WalletBackground.pullGlow`) is a gradient in a layer of fixed size, squashed to an ellipse with a scale, with no
  `.blur`: its stops are sampled from the fade-out the old blurred ellipse had, and they must stay in order (out of order they leave a
  hard-edged disc on a short pull). Don't go back to a blurred ellipse whose frame and blur grow with the pull: over Glow and Wave
  (Metal) it flashed stale bands at the sides of the screen on a fast release.

## Wallet title and the theme switcher

- **The entrance says it is loading:** while the first fetch of the entrance goes on the title says "Loading...", and "Still loading..." after
  `DevSettings.stillLoadingAfter` (`WalletView.entranceIsLoading`), as for a refresh. Not while a wallet is being set up, which has its own words.
- **The title** between the top bar's buttons is one view, `WalletView.walletName`, drawn in front of everything
  and not in `WalletTopBar`. So it never moves, scales or blurs as overlays open or the theme switcher zooms the screen
  out, and a changed text fades out and in (`FadingText`). Its text: the theme switcher's wallet name (or the appearance
  notice), else the open overlay's (`overlayTitle`), else the status text (`title`: "Loading..." while refreshing, and "Still loading..." once that has taken
  `DevSettings.stillLoadingAfter` seconds). A new overlay adds a case to
  `overlayTitle`: a string for its title, `""` for none, which fades the title out (Send).
- **The theme switcher** (long press, or Theme in the wallet manager) zooms the screen out to previews of each wallet, with
  `ThemeEditSheet` up for as long as it is open. The sheet is as tall as its content (`spacingXL` under the variant names), and
  the zoomed-out scale is what fits between the wallet's name and the sheet (`sheetGap`), so a small phone gets a smaller
  screen. A tap on the middle preview, or dragging the sheet down, closes it. The round button at the top left cycles the
  appearance (system, light, dark).
- **The theme hint** (`ThemeHintCard`): on a new wallet (`Wallet.isNew`) a card on the transactions card's glass, "Personalise your wallet" and how to press and hold, hangs above the
  Add money button as an overlay (so the balance doesn't move when it goes). Its cross closes it, and a theme or variant picked in the switcher (`WalletView.applyEdit`) does too: both set
  `ThemeHint.storageKey` (`@AppStorage`, the app's, not a wallet's), and it is never shown again, on any wallet. To see it again, delete the app.
- **`shownVariant` and `shownTheme`** drive everything that changes with a swipe between wallets or a choice: the backdrop
  gradient, the sheet's tint and tabs, the thumbnails' theme and the selected ring. They are set in the same animation, so
  they change together, not after the wallet changes. Every theme has the same variants, so the ring is already in place when
  the sheet moves to the next wallet. Anything new that follows the wallet being edited should read them, not the wallet.
- **The Wallets pill** (`WalletsPill`) is the menu icon, and becomes one dot per wallet while swiping between wallets. Its
  width follows what it shows (the icon's, or the dots'), animated; its padding stays the same.
- While zoomed out the home screen is a skeleton (`isSkeleton`): the profile and stats buttons, the pill text and the scan icon
  fade out (`fadesInSkeleton`) and only the balance keeps its content.

## No wallet, and Add wallet

- **No wallet** (`WalletView.hasNoWallet`: none was made, or the data didn't load): the home screen is only
  `WalletUnavailableView` (an `EmptyStateImage` and an error message) with a "Set up a wallet" button at the bottom, which
  opens the wallet manager, which then shows the sheet to create or import. Everything else (top bar, pill, balance, actions, transactions card, wallet manager) is left out, and
  the entrance skips the glow and the fetch (`playEntrance`). `ContentView` also starts on the onboarding in that case.
- **Add wallet** is a page of the wallet manager (`WalletManagerFlowPage`), reached from the options sheet that Add new wallet
  opens (or, with no wallet, that the manager opens itself). It hosts `OnboardingView(isEmbedded: true, startingAt:)`: the same
  flow and screens as the launch onboarding, minus its gradient and logo, in the sheet's own text colour, opening on the first
  screen of the choice (the name, or where to import from) and skipping the PIN and Face ID steps (`SecuritySetup.alreadySetUp`).
  The back arrow on that first screen goes back to the wallet list (or closes the manager, with no wallet). A swipe down is
  blocked while it is up, which would lose what was typed. It tracks the keyboard itself, because the wallet screen ignores the
  keyboard's safe area, and holds the frame rate while it is on screen. `finishAddWallet` slides the manager away, goes to the
  first wallet's home and plays the entrance.
- **A step flow's colours** depend on what it is on, so they come from the flow: `stepFlow(entrance:foreground:)` sets the text
  colour (white by default, for the launch gradient and the send flow; `OnboardingView` passes the sheet's own in the wallet
  manager) as `.foregroundStyle` and as `stepForeground`. Inside a flow, text uses `.stepText(opacity, isError:)`, never a
  hardcoded white or a bare `.primary`; anything that can't take a style (a text field's placeholder and caret, the UIKit
  password field, a drawing like `SuccessCheckmark`) reads `@Environment(\.stepForeground)`. A bare hierarchical `.primary` in a
  text field's prompt comes out much fainter than the colour it is meant to be.
- **Text inputs** (`ClearableTextField`, `PasswordTextField`) share one look: `UISettings.inputFont`, `inputWeight`, `inputTracking`
  and `placeholderOpacity`. The type scale's `.light` weight isn't used for inputs.
- **PIN and Face ID** (or Touch ID) are the app's own, not a wallet's, so they are only asked for the first time, and they come first:
  the launch onboarding asks for them right after Create or Import, before the name or the phrase (`OnboardingPlan` puts the security
  steps first and numbers them first). Add wallet has none (`SecuritySetup.alreadySetUp`). `SecuritySetup.detect()` looks at what the
  app still needs (no PIN kept yet; a phone with Face ID or Touch ID and the person not asked), and `begin(_:)` in `OnboardingView`
  looks again each time Get Started is left. The screen after the security steps goes back to Get Started, not into the PIN. After
  the PIN is confirmed twice it is saved (`AppLock.setPIN`) and a sheet (`PinNoticeSheet`, opened by `pinReminderSheet`, like Add new wallet's but with a padlock, not draggable away, closed by "I understand") says it can't be recovered.
- **The lock** (`Security/`): `AppLock` (the one state: `isLocked`, the PIN, Face ID or Touch ID, the wrong-PIN timer, `authorize` for a
  payment, `appEnteredBackground`/`appBecameActive` for being away), `PINStore` (a salted PBKDF2 hash in the Keychain, never the PIN),
  `LockView` (the PIN screen, `PinView` with no background of its own) and `LockWindow`, which puts it in front of the app: a window of
  its own, above the app's, with nothing behind the PIN. The app's content is faded out meanwhile (`PrivacyCover`), so the PIN is over
  the background of whichever screen the person is on. It is up when the app is locked and to approve a payment. The window is there at
  once, so the keypad's keys scale in where they can be seen. The onboarding's own PIN steps are another thing, on the onboarding's
  gradient. `PinView` serves the setup and the lock (its `check`). `SendView.send` asks `AppLock.authorize` before sending and puts the
  slide back if it isn't approved. Where Face ID or Touch ID is on, the unlock asks the phone first and shows no keypad unless that fails.
- **Hiding the content for privacy** (`PrivacyCover`): while the app isn't active (the app switcher, a call, Control Center), while Face
  ID or Touch ID is being asked (`AppLock.isAuthenticating`, held a moment after, as the phone's prompt makes the app inactive for a
  moment and the content must not flick), and while the app is locked or a payment waits for the PIN, every screen fades out all of its
  content and everything about it, and is left with only its background: `fadesForPrivacy()` is on the whole wallet home but its
  `WalletBackground` (the content, the cards and their glass, the wallet manager, Receive, Send, the title), on the theme switcher's
  previews, sheet and controls (its own gradient stays), on the onboarding's steps and Get Started (the gradient stays), and inside
  `contentSizedSheet` (the content, the sheet's glass and its indicator: transaction details, Add wallet). A new screen with something
  private on it must add it, and put it on everything but its background. The keyboard and the sheets are
  only dealt with when the PIN keypad comes up (`PrivacyCover.prepareForPIN`, from `LockView` when it shows the keypad): the keyboard
  is put down and does not come back by itself, and the sheets and covers that are open are closed at once (`sheetCloseCount`): a view
  that presents one adds `closesForPrivacy($isPresented)` (or an `onChange` of the count, for an item), and the share sheet, which is
  UIKit's, is dismissed in `PrivacyCover`. The app switcher, Control Center and Face ID leave both as they were. In the app switcher
  (and not when locked, or while Face ID is asked) a mark is shown over the background: `AppSwitcherMark`, the eye with a line through
  it (`AppSwitcherHidden` in the asset catalog, from Figma, 126pt as drawn), at 30%, moved up a little (the offset is set by hand in `AppSwitcherMark`), in a window of its own
  (`AppSwitcherMarkWindow`) so it is in front of any sheet, which a view in the app would be behind. It is only for the system's
  picture: it is taken away a second after the app goes to the background (`markLifetimeInBackground`, with a background task so
  that runs) and at once on `willEnterForeground`, locked or not, so opening the app from the home screen never shows it. The cover has no view of its own: it is a flag, `isFaded`
  (animated, 0.2s out and 0.12s back in, as nobody waits for what is going away) and `isForced` (on top of it, with no animation, set
  when the app is in the background, as that is when the system takes its picture and a fade could be caught half way). Face ID has no
  hold after its answer: the content comes back at once, even while the prompt's island animation still runs, which keeps the app
  inactive for a moment longer than the answer takes (`isInactiveForPrompt`; Trust Wallet does the same). It also looks at the app's own
  state every 25ms while hidden, as the system's
  word that the app is active again was seen to come a second or two late. The lock is decided as the app becomes active, before the
  content can start to fade back in (`AppLock.appBecameActive`, called from `PrivacyCover`), or the unlocked app would flash. Things
  that were tried first and failed, so don't go back to them: SwiftUI's `blur` on the whole view (with or without `opaque`) comes out as
  flat boxes where there is text, and without `opaque` the black behind the wallet's mask bleeds into the edges; a full-screen
  `Material` is solid white in light mode; a `UIVisualEffectView` is drawn a moment after it is set, so the system's snapshot sometimes
  beat it; a blurred picture of the screen in a window of its own worked but cross-dissolved to a copy instead of fading the real
  content, and a picture of the screen can't be taken as the app comes back to the front (it comes out empty).
- **A forgotten PIN:** once the wait after too many wrong PINs starts, `LockView` brings up a `PinNoticeSheet` (a "Dismiss" button, and its handle can drag it away): try again after the timer; a forgotten PIN can't be recovered; with Face ID or Touch ID on, open the app with it and change the PIN in Settings; without, delete Glid and install it again (the wallets still on the phone are offered, or restore from the iCloud backup or with the recovery phrases). Once, not for each wrong PIN after. An underlined "Forgot your PIN?" under the title, there whenever the keypad is, brings the same sheet up at any time, without the line about the timer. It is the one sheet that stays visible over the lock (`staysOverLock`, on `contentSizedSheet` and `fadesForPrivacy`: only the app going away hides it).
- **Only with real wallets** (`AppLock.isEnforced`): the mock never locks or approves, and always shows the PIN screens, so screens can
  be designed. The wrong PIN that starts the wait is in `DevSettings`; the time away is the person's choice (`LockDelay`). The Face ID screen shows the fingerprint (`TouchIDFingerprint`) on a Touch ID phone,
  the Face ID picture otherwise (`DevSettings.simulatesTouchID` shows it on any phone).
- **The entrance holds its ending for the PIN:** at launch the wallet's entrance (`WalletView.playEntrance`) starts at once, so the fetch goes on
  behind the PIN screen; but once the fetch is done it waits (`waitUntilUnlocked`, whatever way the app is opened: Face ID, Touch ID or the PIN after
  either is cancelled or isn't there) before the wallet comes in, which is then seen once the PIN screen has gone, not behind it.
- The full-screen onboarding is only the launch (and the profile photo, for now, as a shortcut): `ContentView` covers the
  wallet with it, and `WalletView` puts itself back to its hidden start behind it so the entrance plays on the way out.

## Wallet manager

- `WalletManagerView` (`Views/Wallet/Manager`) is the sheet the wallets pill opens. It is not a `RevealOverlay`: it covers the
  screen the way the open transactions card does, and the two share `WalletView.coverProgress` (the larger of `cardProgress`
  and `managerProgress`), which fades the content and the title and moves the balance and actions up by the same rise. The
  glass is `CardBackground`, also the card's. It rises from below the screen; only a swipe down closes it (`dragManager`,
  in `cardDrag`, not while a row is being dragged: `managerIsReordering`).
- Its pages slide past each other like the creation flow's steps (`stepFlow`, `stepContent`): `WalletManagerListPage` (the
  wallets, which scroll between the fixed heading and the fixed bottom (the iCloud backup and Settings links in a card like a wallet's page has, and Add new wallet under it, as wide as the card: both 8pt from the sheet's edges), reorderable by hold and
  drag (`HoldAndDragRecognizer`, a UIKit long press behind the list: SwiftUI's own long press and drag gestures on the rows, in any form, kept the list from scrolling), the list scrolling by itself when the held row is at its top or bottom edge, the settings, the iCloud backup and Add new wallet), `WalletManagerDetailPage` (one wallet: inline rename, and the settings), `WalletManagerICloudBackupPage` and `WalletManagerCurrencyPage`.
  Show recovery phrase is a screen of the creation flow (`RecoveryPhraseIntroView` and `RecoveryPhraseView`) as pages of its own
  (`WalletManagerStepPage`), which go back to the wallet when done. The iCloud backup is one for all the wallets (see The iCloud backup below), with a
  row on the list and a page of its own. A wallet's page only says whether it is in it (`Wallet.backupSummary`: "Last backup: <date>" or
  "Not backed up"; a wallet that isn't opens the backup page). The backup's password is two screens, the first step of the creation flow's iCloud
  path and a page of the manager each (`OnboardingStep.backupPassword` and `.backupPasswordConfirm`, `Page.backupPassword(_)` and
  `.backupPasswordConfirm(_)`, for turning the backup on or choosing a new password): `BackupPasswordView` chooses it by the real rule
  (`BackupPassword`: 8 characters, not a very common password, and not weak; okay and strong are accepted) with a Weak, Okay or Strong indicator
  (bars and a word), and `BackupPasswordConfirmView` has it typed again (its strength isn't looked at again) and then shows that the wallets are
  backed up. The flow holds the password (`backupPassword`) between them, so going back finds it filled in, and lets go of it once the two screens
  are left. Once the backup is made (`isBackedUp`, a binding the flow reads as `backupIsDone`) the back arrow is left out: only Continue leads on.
  `RevealablePasswordField` is the field and its eye. "Create backup" turns the backup on (`onCreate`: `ICloudBackupManager.turnOn`, off the main
  thread; a failure is said on a toast and the screen stays, ready to try again). The manager asks `AppLock.authorize` first, as it reads the
  phrases; the creation flow already has it. Whether iCloud can be used (the connection, and the account, which is asked quickly and not waited for
  longer than a second: `ICloudBackups.problem`) is checked and said on a toast before a password is asked for; the connection again when
  "Create backup" is tapped. Show recovery phrase asks
  `AppLock.authorize` (Face ID, Touch ID or the PIN) when "Show my phrase" is tapped, then reads the real phrase through
  `WalletRepository.recoveryPhrase(of:)` (from the Keychain; the mock's is the placeholder) into `WalletManagerView.shownPhrase`, which
  is let go of once its page has slid away. The words are visible at once. The phrase page has no back arrow (`stepPage(back: nil)`:
  the header keeps its space): only the checkbox and Continue lead off it, as a check that it is written down. A swipe down still closes
  the sheet, for an emergency. **A screenshot of the phrase** (`RecoveryPhraseView`, so the creation flow too) brings up a
  `PinNoticeSheet` (a warning SF Symbol, "Screenshot taken", "I understand"), every time one is taken: it is detected
  (`userDidTakeScreenshotNotification`), never blocked. Your address copies the address. Rows are
  `WalletManagerRow`. A tap on a wallet's circle opens the theme switcher on it; anywhere else on the row opens its page.
  Theme opens the theme switcher (a wallet's theme and variant are saved as they are picked, `WalletStore.saveAppearance`, in
  its record; the mock keeps them in memory); Remove wallet is a sheet (see Remove wallet below). A rename and the order of the wallets are saved too (`WalletStore.saveName`, `reorder`).
- `blocksSwipeDown` (a binding into `WalletView.managerBlocksSwipeDown`) is set by a page while it needs a swipe down for itself
  (a wallet being dragged, the wallets or the currency list scrolled away from their top), so it doesn't close the sheet. The Add wallet flow page sets it too, and the
  sheet's drag handle fades out while it is up. Every other page, the iCloud password and the recovery phrase included, can be swiped
  away; the sheet then opens on the list again.
- **Add new wallet** opens an iOS sheet (`AddWalletSheet`, sized to its content like the transaction details): Create a new
  wallet or Import wallet. The choice closes the sheet at once and the manager slides to that flow's page
  (`.addWallet`, see Add wallet above).
- **Settings** (`WalletManagerSettingsPage`, from the row in the manager's links card, a gear SF Symbol in a `FlatBackground` circle,
  `WalletManagerSymbol`, as all its rows have; "Security, currency, contacts" under it; its title is in the header) is three cards of rows, 8pt from the sheet's edges,
  with no headings, scrolling if the screen is short (it sets `blocksSwipeDown`): **Contacts** ("Manage your contacts": a placeholder that opens nothing yet) and the display currency (its flag and
  name, opening the currency page, whose back goes here, by itself a moment after a currency is picked, once its tick has been seen); then the security rows; then **Wallets on this phone** (see below). With the mock, "Log out" goes to Get Started, to design it with (real wallets have none): fixed at the bottom centre while the cards fit above it, under the last card (scrolling with them) when they don't. The security rows:
  - **Change PIN** first asks `AppLock.authorize` (Face ID or Touch ID if on, else the old PIN on the lock window), then
    `WalletManagerChangePinPage`: `PinView(isChangingPin:)` twice, the "Remember your PIN" sheet (`pinReminderSheet`, as the
    onboarding's), `AppLock.setPIN`, back to the settings with a green "PIN changed" toast.
  - **Face ID or Touch ID**, with the system's switch (`AppLock.enableBiometrics` asks the phone once, a failure leaves it off with a
    toast; `disableBiometrics`).
  - **App Lock** (`AppLock.lockDelay`, `LockDelay`; `lock.open` icon): a flat capsule button at the end of the row shows the choice
    (`shortTitle`) and opens a system menu of immediately, 1, 5, 10 or 30 minutes (`title`). 5 minutes until chosen (it was 1 until 2026-11-29), kept in
    `UserDefaults`, nothing asked to change it.

  The mock asks nothing and keeps nothing for the PIN and the switch (they hold for the launch).
- **The iCloud backup page** (`WalletManagerICloudBackupPage`, from the "iCloud backup" row of the list, a cloud SF Symbol in a `WalletManagerSymbol`,
  its line "Last backup: 11 Nov at 14:48" / "Not backed up" (`statusText`, on two lines where it doesn't fit); one layout for both states, `page(content:bottom:)`): off, a cloud in a circle, "Not backed up", one short
  line on what the backup is, and "Turn on iCloud backup" at the bottom (the password pages); if a backup is in iCloud that this phone doesn't keep up (made before, or on another phone), a card in the page, under the Older backups row,
  says so (the faded, centred text "There's already a backup in your iCloud, from <date>.") and holds the button (so the bottom has none) and, under it, a red link that deletes it (starting again when its password is forgotten). On (as designed): a cloud in a circle, the status ("Last backup: 6 Dec, 14:48", `statusText`, with the time), a line that the backup updates automatically, a card of two rows that open a page each, "Change password" (no old password: the approval is the person's, and the backup is made again from the wallets on the phone), which goes straight back to this page with a green toast (no success screen) and "Wallets in iCloud", then "Older backups" if there are any (in a card of its own, in both states); at the bottom "Back up now" and, under it, a red link with no shape, "Turn off iCloud" (`RemovalSheet`, `AppLock.authorize`, `ICloudBackupManager.turnOff`: it deletes the backup, which the sheet says).
  Off, the page has no note about the password: the password screens say that the wallets are locked before they go to iCloud, that Glid never sees or saves it, and that only a code made
  from it stays on the phone so the backup can update itself. **A password changed on another phone** (`ICloudBackupManager.checkBackup`, run when the page opens: the key this phone keeps no longer opens the backup, `needsNewPassword`) takes the person to `BackupPasswordEntryView` in place of the page (the manager's `.newBackupPassword`): "Enter your new backup password", the password typed, `resumeBackup(password:)` (the key is made with the salt in the backup, so both phones hold the same key and both can update it), then back to the iCloud page with a toast. "I forgot the password" goes to choosing a new one (the backup then starts again from this phone's wallets). A new password chosen by "Change password" makes a key with a new salt, so the other phone is asked in turn. **Turning it on when a backup is in iCloud already** (made before, or on another phone; the card on the off page) asks for that backup's password on the same screen (`BackupPasswordEntryView`, the manager's `.existingBackupPassword`: "Enter your backup password"; `startBackupPassword(.turnOn)` sends it there, so the reminder's button does too), not for a new one: the phone is approved, `turnOn(password:)` continues the backup with it and adds this phone's wallets, and a wrong one says so under the field. A password it doesn't have is forgotten by deleting that backup (the red link in the card). The creation flow's iCloud path does the same (`OnboardingView.continuesExistingBackup`, set by `chooseBackup` when a backup is in iCloud and this phone's is off): its password step is `BackupPasswordEntryView` ("Enter your backup password", "... to add this wallet to it"), which turns the backup on with the password, then `BackupAddedView` puts the wallet in it, and Continue makes the wallet (no confirm step, and no "Write down recovery phrase" there). Failures are toasts. The mock plays all of it in memory.
- **Wallets in iCloud** (`WalletManagerBackupWalletsPage`, from the iCloud backup page): the wallets saved in the backup (names and looks read with the kept key), in two groups, each a
  heading over a rounded card and left out when it has none (`WalletManagerSection`, `WalletManagerCardList`): "Active wallets" (here, and in Glid), then "Other wallets in iCloud":
  "Not on this phone" for ones only another phone has, "Removed 20 Nov 2026" with a bin for the ones removed here, which delete them from the backup after `RemovalSheet` and
  `AppLock.authorize` (only the bin does); a tap anywhere else on a row shows the wallet's details in a sheet (`WalletInfoSheet`: its look in the circle, its name as the title, a short paragraph (70% solid) on what its status means (never suggesting to delete), then a list like the transaction details', names at the left and values at the right: Status (Active, Not on this phone, Removed), Last backup and, for a removed wallet, Removed on). The list is in a rounded card, wider than the paragraph above it.
- **Older backups** (`WalletManagerBackupsPage`, from the iCloud backup page, only shown when a real iCloud has some): the backups made before there was one for all the
  wallets, one for each, listed in a rounded card (`WalletManagerCardList`) with the name and look kept beside each, each with a bin (`RemovalSheet`, `AppLock.authorize`, `store.delete`), and a red "Delete all older backups" link under the card
  (`WalletManagerRedLink`; one sheet and one approval, then each is deleted in turn: a failure stops there, says so on a toast, and the list shows what is left). They still open when a wallet is brought back.
- **Wallets on this phone** (the row under the "Kept on this phone" heading of Settings, `WalletManagerKeptWalletsPage`; it opens with a short paragraph
  (`WalletManagerParagraph`: black at 80% in light mode, the faint white as before in dark), then a list of rows in a rounded card (as wide as the other pages' cards), the ones left from before with a bin, `WalletManagerRow.Accessory.remove`; a plain note
  in the list's place when it has nothing). Built on `WalletManagerInfoPage` (header, paragraph, a scroll view that sets `blocksSwipeDown`), with `WalletManagerNote` for an empty or waiting list.
  It lists two groups, each a heading over a rounded card and left out when it has none: "Active wallets" (the ones in Glid, their address in their line, no bin: they are removed from their own page), then "Other wallets on this phone", what
  `WalletStore.foundWallets()` finds: keys the phone holds with no record (a reinstall leaves them), the same ones "Wallets from before" offers. A tap on a row shows the wallet's details in a sheet (`WalletInfoSheet`: a short paragraph, then a list of when it was added, its address and the iCloud backup's date; for a leftover one, that it isn't active in Glid, with Status, Added when known (`FoundWallet.createdAt`: only when what was kept with its keys has a name) and the address; the address has a copy button, as in a transaction's details); a tap on the bin of one of those opens
  `RemovalSheet` ("Remove <name> from this phone"), then `AppLock.authorize`, then `WalletStore.removeFoundWallet` (`KeyStore.delete`, and every copy of the wallet that has no
  record, so a copy isn't offered in its place). The mock deletes nothing. Only from Settings, on purpose: Get Started (the found-wallets sheet, the iCloud import list) has no way in, as a fresh install can make or import a wallet first.
- **Display currency** is `Currency.storageKey` in `@AppStorage` (a code, "USD" by default). Wallets and transactions keep their
  amounts in dollars, and `DisplayMoney` (built in a view from the stored code) shows them in the chosen currency at today's
  prices: the same bitcoin is worth the same in each, so `amount(fromUSD:)` is the dollar amount times the currency's price over
  the dollar price. The prices are `PriceService`'s, from mempool.space, kept in `WalletStore.prices` (the mock's are
  `SendQuote.mockPrices`). Only the currencies mempool.space prices are offered (`Currency.supportedCodes`: USD, EUR, GBP, CAD,
  CHF, AUD, JPY); `Currency.all` is every currency there is a flag for, kept for when another source is added, and the list
  and the search show `Currency.supported`. A stored code that isn't supported, or has no price yet, shows dollars
  (`WalletStore.displayCurrency`). The yen has no decimals (`Currency.fractionDigits`), so there are no cents on the balance and
  no point on the keypad. The send flow types in the chosen currency or bitcoin (`SendCurrency.fiat`, `SendQuote.fiat`). The
  search bar is our own capsule, filtering as it is typed in, kept above the keyboard with `tracksKeyboard`.
- **Flags** are the SVGs of github.com/HatScripts/circle-flags (MIT, see `THIRD_PARTY_LICENSES.md`), in
  `Assets.xcassets/Flags` as `flag_xx` (vector). The originals draw their circle with an SVG `mask`, which is taken out of
  each (`CurrencyFlag` crops to a circle itself), so a flag added later needs that too. Only the countries a currency uses
  are in. To add one, copy its SVG into a new image set and add the currency to `Currency.flags`.

## Surfaces: glass or flat

- `GlassBackground` is the frosted glass (material, with the wallet theme's tint), for a surface over content, where the
  blur is the point: the home screen's cards, pills and buttons, the receive screen (sheet and buttons), and the
  scanner's Close button over the camera.
- `FlatBackground` is a plain fill (black at 20% in dark mode, white at 20% in light mode, `FlatBackground.opacity`), for a
  screen with nothing behind it, such as the gradient the onboarding screens are on, or an overlay that is blurred already.
  It is used by the onboarding screens (`PhrasePill`, the PIN `Keypad`) and the send flow (Paste, Close, the amount
  `Keypad`, `SlideToSend`).
- A `PillButton` or `CloseButton` takes `style: .flat` for the flat look. A `Keypad` takes `isFlat: true`.
- The material is too bright in light mode and greyish in dark mode, which is why the flat fill is preferred wherever the
  blur isn't needed.

## Transactions

- `WalletTransaction` has a `kind` (sent or received) and a `status`: `pending` (not yet in a block), `completed` (the
  default when the JSON has no status) or `failed` (rejected, dropped or replaced; only sent ones). Pending and failed rows
  are faded, and a failed amount is struck through. The label ("Sent:", "Sending...", "Failed:") comes from both.
- Amounts show the `plus_s` or `minus_s` icon, not a sign.
- **The amount at the time:** a real transaction is shown at what it was worth when it happened, in the display currency
  (`WalletTransaction.pricesAtTime`, the price of a bitcoin in each supported currency; `DisplayMoney.amount(of:)`, `feeAmount(of:)`).
  The prices come from mempool.space's historical prices (`PriceService.prices(at:)`, one request per hour of transactions, newest
  first, three at a time, from `LiveWalletRepository.fetchMissingPrices` after a sync) and are saved by transaction id
  (`PriceHistory`, a file of its own in the live folder), so each is fetched once. A pending transaction is priced as first seen
  and keeps it. **A payment sent from the app is kept at the prices the person saw** (`WalletRepository.send(_:from:prices:)` saves
  `WalletStore.prices` under its txid, which `WalletEngine.signAndBroadcast` returns), not the hour's: the hourly price can be a few percent off the
  one the amount was typed at, and the history must read what was typed. A price already saved is never replaced by a fetched one. Only the last 6 months are priced (`PriceHistory.cutoff`); until a price arrives, or when it can't be had, the
  amount is at today's price, and the details sheet shows a faded "Updating..." under the amount (`isAwaitingPrice`). The mock's
  transactions have no price at the time and stay at today's. 
- A transaction is with a saved contact (`counterparty`, a name) or with an address that isn't saved (`address`); the JSON
  has one of the two. The history shows the name, or the address shortened.
- **Opening the card:** a tap anywhere on the closed card opens it (`TransactionsView.onOpen`, `WalletView.openCard`), a row
  included. Once it is open, a tap on a row opens that transaction's details (`onSelect`).
- **The details sheet** (`TransactionDetailView`) is a system sheet whose height follows its content (`contentSizedSheet`, shared with `AddWalletSheet`). Its glass background doesn't get the wallet's variant from the environment, so the variant is
  passed in and set on the background. The other side of the payment is the contact's name (softer, as it will open the
  contact), or the shortened address with a copy button. A payment sent has a Total row (the amount and the fee, each rounded as shown: `DisplayMoney.totalAmount(of:)`) under the network fee, left out when it failed. The button at the bottom opens mempool.space. The BTC amount, the
  fee and the transaction id there are mocks with the mock data (`WalletTransaction`, "Details (temporary: mock)").
- **The open card fades its rows away at the top** (a mask of `WalletManagerLayout.headerGap` over the scroll view, on only while `showsMonths`), not a hard cut under the "Transactions" title: the first month's header starts further in, so nothing is faded at rest. No fade at the bottom.
- The open card (`TransactionsView.isExpanded`) groups rows by month and shows a footnote; closed, it is a flat list so the
  latest rows read at a glance. In light mode the open card has a light grey layer over the glass.
- Finishing the send flow (see `WalletView.sendCompleted`) animates the new transaction in as the send screen closes. With
  real wallets it is the payment that was broadcast (`WalletStore.showLatest(of:)`), pending until it is in a block; with the
  mock data `Wallet.add` adds a pending one that never settles and the balance is untouched.
- **The last 6 months only:** a real wallet's history is cut at `PriceHistory.cutoff` where it is loaded
  (`LiveWalletRepository.pricedTransactions`), a pending transaction always kept; the mock's isn't. The footnote's "blockchain
  explorer" is an underlined link to the wallet's address on mempool.space (`BlockExplorer`, which also builds the details sheet's
  link, and is on signet's pages for signet wallets), with the offline toast; it can't be tapped while the card is closed.
- A real payment received has no `address` (the chain doesn't say who sent it): `displayName` is empty and the details leave out the "From" row (and its line), except when it came from one of the
  person's own other wallets: that wallet's history has the same transaction as sent, so it reads "From: My wallet: <name>" (`WalletStore.wallet(sending:)`, through `ContactStore.contact(for:)`).
  Naming a payment from a contact is not possible: the chain doesn't say.
- **Paging:** the card builds `TransactionsView.pageSize` (15) rows, adds a page when the list is scrolled near its end (watched with
  `onScrollGeometryChange`: an `onAppear` in a plain stack fires when built, not when scrolled to), and goes back
  to one page when it closes: a row for every transaction of a 500-long history made the swipe to the wallet and opening and closing the
  card heavy. What follows was written before it, and is kept for the ideas.
- **To revisit with the real data (not built yet):** swiping to a wallet with a long history (Business, 46 rows) felt
  heavy once, but has not in later testing (the lists may not have been long enough), so check it again with a real long history: because the collapsed card is the same scrollable card and builds every row (two `Date.formatted` calls each, and
  `months` runs `Calendar` over all of them) when `selectedIndex` changes. `LazyVStack` for the rows was tried and made
  the swipe-up jittery (rows built during the open animation), so it was reverted. Ideas left: cache the grouping and the
  formatted dates, or build only the latest rows while collapsed. Decide with the data lifecycle (paging, what is cached,
  when a wallet's history loads), not before.

## Remove wallet

- The red button on a wallet's page (`WalletManagerDetailPage.onRemove`) opens `RemoveWalletSheet` (a `PinNoticeSheet` with the warning icon, the
  title "Remove wallet: <name>", what removing means and how to get the wallet back (and that the iCloud backup keeps it, when it is in it), the iCloud backup and recovery phrase rows as on the page, and "Remove Wallet" with a
  tight bottom). A row closes the sheet and, once it has gone, opens that step in the manager (`removalNext`, `removalSheetClosed`); back goes to
  the wallet's page (or the list, from the iCloud backup page), and the sheet is not reopened by itself.
- The button asks in an alert ("Remove "<name>"?", Cancel and Remove Wallet; a wallet that holds money and has no iCloud backup says so first),
  then `AppLock.authorize` (Face ID, Touch ID or the PIN), then `WalletStore.removeWallet`: the keys, the saved record, BDK's files and the saved
  prices of its transactions (`WalletRepository.removeWallet`). The keys go first and are put back if the record can't be written; a failure is
  a toast and the wallet stays; a success is a green toast, "Wallet removed: <name>". **The wallet stays in the iCloud backup, marked as removed** (`ICloudBackupManager.noteRemoved`), until the person deletes it from the backup page. The mock only takes it out of memory.
- `WalletView.walletRemoved` lets go of it: the screen stays on the wallet it was on, or on the one that took its place (the entrance plays again).
  With none left, `ContentView` shows Get Started (the PIN and Face ID are kept, so they aren't asked again), and the manager closes. In the mock, adding
  a wallet after removing every one brings the samples back.

## Backup reminder

- When money arrives in a wallet that has no iCloud backup (`Wallet.backupDate` nil) and the backup isn't on at all (`ICloudBackupManager.isOn`: once it is on, a wallet
  goes into it by itself), `WalletView` brings up a sheet (`PinNoticeSheet` with the iCloud symbol, a checkbox and a button): "Back up your wallets", a message that names
  the wallet that had the money, "Don't remind me again", "Back up to iCloud". **Only for the wallet on screen**: a wallet that isn't keeps its note (`hasUnseenReceipt`) until the person
  swipes to it, and the message says how long ago by `unseenReceiptSince` ("is receiving", "just received" within ten minutes, "has received"). Never a block. Only live: the
  mock receives nothing (`MockWalletRepository.update` does nothing).
- **What counts as arriving:** `Wallet.setTransactions` notes (`hasUnseenReceipt`) a received transaction whose id wasn't known, and only once the
  wallet has synced before (the first sync finds a whole history). `WalletView.considerBackupReminder` deals with it once the screen is calm
  (`isCalm`: no entrance, refresh, overlay, card, manager, theme switcher or sheet, and the app in use), and clears the note on every wallet
  it looked at.
- **When it is due** (`Wallet.isDueBackupReminder`): no backup, `remindsToBackUp` on, and a day since `lastBackupReminder`
  (`Wallet.backupReminderGap`). Both are saved in the wallet's record (`WalletRecord`, `saveBackupReminder`). The checkbox turns
  `remindsToBackUp` off for that wallet at once.
- **The button** closes the sheet and, once it has gone, sets `WalletView.backupRequest`, which `WalletManagerView` takes and clears
  (`startBackupPassword(.turnOn)`): it opens on the iCloud backup's password page, and back goes to the iCloud backup page and then the list. A problem with
  iCloud is said on a toast as it is when the backup is turned on.

## Send flow

- `SendView` draws the amount (`SendAmountDisplay`) once, above the amount and review steps, so it doesn't move or animate
  between them. Both steps are as tall as `SendAmountView.height` (the keypad and Review button), and the amount is centred
  in the room between the header and them. Only the swap button fades out on the review.
- Switching currency rolls the big amount (`numericText`) and fades the equivalent under it (`FadingContent`, keyed on the
  currency, so typing doesn't fade). The header has a centre title (`StepHeader.title`, a `StepTitle`): the address, then "Review". It changes with a `FadingContent` fade.
- **Real payments** (`DevSettings.dataSource == .live`): the quote uses the price in the display currency (`PriceService`) and the fee estimate
  (`FeeService`, fast by default; the presets are in `DevSettings`). Max sends the whole spendable balance. The balance is only what
  can be spent (confirmed money and the wallet's own change). `WalletEngine.prepareSend` builds the payment, and `SendView.send` asks
  `AppLock.authorize` (Face ID, Touch ID or the PIN) before it is signed and broadcast; the slide goes back if it isn't approved
  (`slideResets`). A failure is a `SendError` with words for the person, shown on a toast. Nothing is broadcast with the mock data.
- **The result screen** (`SendResultView`, `SendStep.result`) follows the slide, once `AppLock.authorize` has approved it (the review is
  not shown again), with the same layout as the confirmation: `SuccessCheckmark(isLoading:)` is a spinner (an arc that turns and
  swells) with "Sending your payment" under it and no Done. When the payment has gone (`isSent`) the same circle closes into the
  check with the confetti, the words change (`FadingContent`) and Done comes in. `SendView.onSendingChange` tells `WalletView` to
  show the glow and the ripples going out behind it (`sendGlow`, `setSendWaiting`), and the ring comes back in and the glow settles
  as it is confirmed, like a refresh. It can't be closed while it waits. A real payment waits at least `minimumSendDuration`; the mock
  waits `DevSettings.mockSendDuration`, with no approval. A payment that fails goes back to the amount, with a toast saying why.
- **The dollar cap on a fee:** the fee of a payment never passes `FeeService.maxFeeUSD` (1 dollar, in satoshis at today's price: `maxFeeSats`). A payment
  over it is built again at a lower rate (`WalletEngine.prepareSend(maxFeeSats:)`, the size being known only once the coins are chosen), never under 1 sat
  per byte; the fee shown while typing holds it too (`FeeEstimator.maxFeeSats`). No price known, no dollar cap (the ceiling still holds). The rate comes from
  both fee servers at once, the lower used (`FeeService.combined`).
- **Fees:** the rate is capped (`FeeService.ceiling`), a payment that would cost more in fees than it sends is turned back
  (`SendError.feeTooHigh`, in `WalletEngine.prepareSend`), and the fee shown while typing comes from `FeeEstimator`, which counts the
  coins the payment would spend (`WalletRepository.feeEstimator`, nil with the mock, which keeps a fixed fee).
- **Scanning** (`ScanView`, from the home screen's scan button and Send's): it checks each QR code itself (`BitcoinAddress.isValid`)
  and gives its `onAddress` only an address, with a payment link's prefix and query removed. A code that isn't one shows a toast, "Not a valid
  Bitcoin address", and the camera keeps looking. On the home screen a scanned
  address closes the scanner and opens Send with the field filled (`SendView.scannedAddress`, the keyboard stays down and Next is
  ready), or shows a toast, "Not enough balance to send", when the wallet has nothing to send, as the Send button does. Inside Send it fills the
  field and the scanner closes on Next.
- **Receive's warning** ends in an underlined "Learn more" that opens a "Your address" sheet (`PinNoticeSheet` with `icon: .qrCode`, an
  SF Symbol for now): the address changes once paid (a refresh finds it: `LiveWalletRepository.apply` sets `Wallet.address` to the engine's next unused one), old ones keep working forever, anything but Bitcoin sent to it is lost.
- `SendReviewShade` darkens the lower part of the screen from the review on, in light mode only, so the white text reads.
- `RevealOverlay.revealStyle` is how an overlay's content comes in: `.rise` (the receive screen) or
  `.blur` (the send flow, like the creation flow's screens). Both fade and scale in; the style adds the slide or the blur.

## Loading screens

- `LoadingProgressView(progress:message:stage:)` has no background and no insets: the screen places it (its line sits where a
  `StepHeader`'s does) and it takes the step flow's colour. A wait that can be long never sits on one line: its words come from
  `LoadingStages` (`lookingForWallet`, `settingUpWallet`), which change at set times (10, 30, 60 and 100 seconds: still going, why it
  is slow, how long it can take, what happens next) and fade (`stage` is what a change is keyed on); `advance` is run in a `.task` by the
  screen, which holds the `stage`. The first change is late on purpose, as nobody worries in the first seconds. Every message after the first ends in three dots that appear one by one (none, one, two, three, then a pause: `DotsText`), so the line is seen to be alive. The digits always roll (`numericText`), so the progress should come in
  jumps: work that reports finely is grouped with `LoadingProgress(step:)` (the setup's is 0.1), not shown as a steady count. The
  work reports into a `LoadingProgress` (`reporter` from any thread; it only moves forward). The progress is what is done, never a
  word about what is being done.
- **Looking for your wallet** (import): `OnboardingView.importPhrase` puts the wait over the phrase screen (kept underneath, so a
  failure finds the words still there). Before the network is asked, the phrase's first address in each of the four ways is made on the phone
  (`WalletImporter.firstAddresses`) and a phrase that is a wallet here already says so at once (`ImportError.alreadyImported`): it needs no
  server, so it works with none answering, and uses none of their allowed requests. Real progress is how many of the four address types have been looked at
  (`WalletImporter.findMatch`), so it is stepped (25, 50, 75, 100). **The address type is found with one small request per address**
  (`AddressUsage`: Esplora's `/address/<address>`, what it holds and whether it was ever used, four at a time, the receiving addresses only,
  until 10 unused follow the last used one), not with the library's full scan, which also fetched every transaction one at a time and never
  finished for a wallet of about 95 transactions on the public servers (the addresses took 8 seconds, then over a minute of nothing,
  2026-12-13). A type that has funds is chosen; the history then comes from the wallet's first sync (86 seconds for that wallet), which is the setup wait below. A server's 429 or
  503 is a busy server (`HTTPStatusError`), and the next is tried.
- **Setting up your wallet** (a wallet just made, created or imported): `WalletStore.addWallet` sets `setup` and starts the first
  sync at once; `WalletView.playEntrance` shows the wait over the glow (`setup`), waits for the sync (at most `WalletView.setupWaitLimit`, 150 seconds, as a first scan may be given: at 30 a wallet of 94 transactions, which took 83, came in empty), holds 100% for
  `LoadingProgressView.doneHold`, then `endSetup()` fades it away. Its words follow `LoadingStages.settingUpWallet`. The screen always lands on the wallet being set up (`finishAddWallet` looks it up by `setup.walletID`), not the first. The first 10% is the prices; the rest is the first scan
  (`WalletEngine.sync(progress:)`, counting the addresses looked at). That reports in many small steps, so the setup's
  `LoadingProgress(step: 0.1)` shows it in jumps of 10% and the digits roll like the import's.
- The mock makes both up (`MockWalletRepository`: four looks of different lengths, then a 3 second steady climb), and a mock
  `addWallet` sets up the first wallet in its place. `DevSettings.previewLongWaits` makes both last the real 150 seconds, to design the
  stages' words with, and `previewImportFails` ends the import with its error toast instead of a wallet.
- **Restoring from the iCloud backup** plays the same two screens (`OnboardingView.restoreWallets`): looking for the wallets, then setting up the first one
  (`WalletStore.addWallets(from:schemes:)`). Each wallet picked is looked for like any imported one (`findMatch`), but the backup keeps each one's address type, so
  there is nothing to look for: no wait and no network, only the check that the wallet is not here already (one that is is left out, with a toast). An older backup
  (one wallet, made before the address type was kept) may have no type, and waits as the phrase import does: the same percentage and the same words
  (`LoadingStages.lookingForWallet`). The mock plays the same waits.

## The iCloud backup

- **One backup for all the wallets:** the words of every wallet, its name, its look and the display currency, in one encrypted record (`BackupContents`,
  sealed by `BackupService.seal` with `BackupCrypto`: Argon2id from the password, then ChaCha20-Poly1305). iCloud holds ciphertext and a date: not even the
  names are readable. The one password chosen when it was made protects all of it. `ICloudBackupManager` (`.shared`) runs it: `turnOn(password:extra:)` (a
  backup already in iCloud is continued if the password opens it, and never written over if it doesn't: `BackupStoreError.otherPassword`), `backUpNow`,
  `changePassword(to:)` (no old password: the wallets are on the phone), `turnOff`, `deleteFromBackup`, `open(password:)` (for a restore) and `continueBackup(with:)`.
- **It keeps itself up to date:** a new wallet, a rename, a new look, a new order, the currency or a removal calls `noteChange()` / `noteRemoved(walletID:)`, and the backup is
  saved at once if the app is unlocked (`BackupSource.isApproved`: Face ID, Touch ID or the PIN got the person in), the phone has a connection and nothing
  else is being saved; if not, `hasUnsavedChanges` (kept in `UserDefaults`) waits, and `saveIfPossible()` is called at the next unlock (`AppLock.opened`), refresh and
  reconnection. An update is made from what is in iCloud (a wallet only another phone has is kept), and refused if iCloud changed meanwhile
  (`WalletsBackup.revision`, `BackupStoreError.conflict`), then made again from the new one. If the backup got another password on another phone, the update stops with
  `BackupStoreError.passwordChanged`, said on the backup page, and a new password (Change password) replaces it.
- **Turned off on another phone:** turning it off deletes the backup from iCloud. A phone that still thinks it keeps one finds the backup gone when it next saves or when the iCloud page opens (`ICloudBackupManager.checkBackup`, `update`), and stops keeping one too (`forgetBackup`: its key, dates and waiting changes are let go of; `BackupStoreError.deletedElsewhere`, said on a toast only for "Back up now"). It never makes the backup again from its own wallets: that would undo what the person chose.
- **The key, not the password:** to update without asking, the phone keeps `BackupCrypto.Key` (what Argon2id made, its salt and settings) in the Keychain
  (`KeyStore.saveBackupKey`: the same service as the wallets' secrets, one for each network, `ThisDeviceOnly`, readable while the phone is unlocked, not synced, not in phone
  backups). **The password is never kept**, so nothing can show it, and the key can't be turned back into it; the key opens that one backup. It is used only once the
  person has been approved, never logged or shown, deleted when the backup is turned off, and a fresh install that still finds it goes on with the backup. Each
  save has a new random nonce. The mock keeps the key in memory (`MemoryBackupKeyKeeper`).
- **A removed wallet stays in the backup**, marked `removedAt`, until the person deletes it from the backup page: removing a wallet never takes its way back with it.
  Bringing it back clears the mark. A wallet in the backup that this phone doesn't have and didn't remove (another phone's) is shown as "Not on this phone".
- **`Wallet.backupDate`** is when the wallet was last put in the backup (`WalletStore.noteBackedUp`, set after each save, nil when it is turned off), which is what a
  wallet's page, the remove sheet's wording and the reminder read.
- **The store** (`ICloudBackupStore`, `ICloudBackups.store`): `CloudKitBackupStore` with real wallets (CloudKit's private database, container `iCloud.cash.glid.ios`, a `Backups`
  record zone; the one record `all-wallets-<network>`, `formatVersion` 2), `MockICloudBackupStore` with the mock (it starts with the sample backup, in memory;
  `DevSettings.iCloudHasBackups` off starts it with none, for the empty state). A real iCloud may also hold **older backups**, one record for each wallet, which are no longer
  made (`ICloudBackup`, `store.backups()`, `BackupService.open(_:password:)`) but still restore, and can be deleted (Older backups).
- **The mock** mirrors all of it: it starts with the backup on (made on the sample's date, `BackupContents.samples`: Personal, Business, Savings and Family, and Holiday, removed
  from the phone), the key made cheap (`KeySettings.light`) and kept in memory, nothing kept between launches. Any password opens the sample (`DevSettings.acceptsAnyBackupPassword`).
- **The restore** (the import path from iCloud, Get Started or Add wallet): the list (`ImportBackupsView.Found`, looked for when its step is entered, `OnboardingView.loadBackups`: a wait
  "Looking in your iCloud", "Backup of all your wallets" and, under "Older backups", the older ones, "No backup found", or why iCloud couldn't be asked and Try again; with only the one backup of all the wallets and no older ones there is nothing to pick, so the list is skipped and the flow goes straight to its password, `Found.onlyChoice`, and back from there goes to the choice of where to import from; the names and the count can't be shown before the password, as not even they are readable in iCloud), the password
  (`ImportBackupPasswordView`, which is `BackupPasswordEntryView` with the backup's date, or an older one's wallet, under the heading and "Open backup" on its button: "Opening backup...", the wrong password and a damaged backup can't be told apart: "That isn't the password of this backup.", a backup made by a
  newer Glid says so on a toast), then, for the backup of all the wallets, `ImportWalletsView` (the wallets to bring back, the ones on the phone already shown as such and not
  pickable, every other one picked to begin with; whether a wallet was removed before isn't said). A wallet is brought back with the id, name and look it has in the backup, and the phone goes on keeping the backup up to
  date (`continueBackup`).
- **When a wallet is made while the backup is on** (the creation flow's backup step, in Add wallet): `BackupAddedView` puts it in the backup ("Adding to your iCloud backup", then "Added to your iCloud backup"),
  with Continue and, under it, "Write down recovery phrase" (whose screens go back to this one, shown as added, with nothing drawn or added again). The first backup holds the wallet being made, under the id it will keep (`OnboardingView.newWalletID`), as it is made before the wallet is.
- **What the person is told** is short and plain: the password screen says the wallets are locked before they go to iCloud, that Glid never sees or saves the password, and that only a
  code made from it stays on the phone, to keep the backup up to date. A line on the backup page says it again.

**Test bypasses** (both in `DevSettings`, neither is turned off for a release): `acceptsAnyRecoveryPhrase` (any 12 words from the list import, with no
checksum check, in `ImportPhraseView`, and in `BackupService.open` for the mock's design phrase) only applies to the mock data, so it can't
touch a real wallet. `acceptsAnyBackupPassword` (any backup password) only applies to the sample iCloud backup, which is fake, and
`ICloudBackupManager.open(password:)` ignores it whenever the data is real, so it can't reach `.live`. Neither is turned off.

## Shared pieces

- **Step flows** (`Components/Steps`): `StepHeader` (progress line, `BackButton`, step number, optional `StepTitle` that fades on change),
  `StepHeading` (a `geometryGroup`, so its wrapped paragraph can't slide on its own as a page comes in), `StepLayout` (insets,
  gaps, paragraph tracking), `StepEntrance` (`stepContent()` for what slides in,
  `stepFlow(entrance:foreground:)` on the flow itself, which also measures the width and sets the text colour), `StepForeground`
  (`stepText`) and `StepTiming` (damping, step slide, blur, button fade). `OnboardingView` and `SendView` both use them. A flow's own numbers stay beside it (`OnboardingTiming`),
  and the keypad's (`KeypadTiming`, `stepKey`) are in `Keypad.swift`.
- `contentSizedSheet(variant:)`: a system sheet as tall as its content, with the drag indicator and the variant's glass. **Its content is in the sheet's own text colour**: `contentSizedSheet` sets `stepForeground` to `.primary`, as a sheet is not part of the step flow that opened it and the default is white (the manager's rows read it; before this, Add new wallet's, the wallet info and the remove sheets' descriptions came out white in light mode, 2026-12-09, after `WalletManagerRow`'s subtitle was changed to `stepText` for the send flow's list). **Keep it clear of the top of the
  screen:** a sheet that reaches it (a tall list in it) is turned opaque white by the system once it is fully open, and its glass is lost, seen as a
  sheet that opens translucent and then goes pure white (`FoundWalletsSheet` shows 3.5 rows, 2.5 on a short screen, and scrolls the rest). The
  transaction details and `AddWalletSheet` use it. `tracksKeyboard(height:)`: how far the keyboard rises, for a view that keeps
  clear of it itself (Add wallet, the currency search). `CardBackground`: the glass of a card over the wallet screen (the open
  transactions card, the wallet manager).
- `FrameHeartbeat` (`holdsFrameRate`): a do-nothing display link that keeps the display from idling over a static screen.
  `holdsFrameRate(_:)` runs for as long as a flag is true (the theme switcher's swipe). `holdsFrameRate(whenChanged:for:isEnabled:)`
  runs for a set time after a change, for an animation (`WalletView` uses it when an overlay opens or closes), and not over
  an animated theme (`backgroundRedrawsEveryFrame`), whose redraws already pace the display. It costs power, so don't leave
  it on.
- `String.abbreviated(prefix:suffix:)`: an address or id shortened with dots, "bc1q...hzp6" (4 and 4), the only way one is
  shortened. The dots keep the digits apart, so it is easy to check against the full one.
- `managerCard()` (`WalletManagerRow.swift`): a group of rows in a rounded card, as on a wallet's page (20pt padding, `FlatBackground`, `cornerRadiusM`); `widerThanText` makes the card reach out to `WalletManagerLayout.cardInset` from the sheet's edges, its rows still lining up with the page's text. Used by the manager's pages and the iCloud import screens. `WalletManagerLayout.destructiveColor` is the red of what can't be undone.
- `WalletManagerRedLink` (`WalletManagerInfoPage.swift`): a line of red text as tall as a pill, with no shape, for what can't be undone (Turn off iCloud, Delete the backup in iCloud, Delete all older backups). `BackupPasswordEntryView` (`Views/Onboarding/Backup`): typing the password of the backup that is in iCloud already, in one screen for the restore (`ImportBackupPasswordView`), the manager (its new one, or the one to turn the backup on with) and the creation flow; the eye shows once something is typed (`RevealablePasswordField`).
- **Any scroll view whose content would be cut by something** (a header above it, a bar over it) fades at that edge with `fadesAtScrollEdges()`, in any flow, never a hard cut: the content starts and ends `headerGap` in from the edges, so nothing is faded at rest. The manager's pages, the contact lists, the contact page's panel and the send flow's contact list do.
- `blocksSwipeDownWhenScrolled($flag)` (`WalletManagerRow.swift`): what a manager page's scroll view uses to set `blocksSwipeDown` while it is scrolled away from its top. `WalletManagerLayout.headerGap`: the room under a page's header where its content scrolls, so it is cut off a little below the header (the page's top padding is `spacingXL` less it). `fadesAtScrollEdges()` (same file): the scroll views of the manager's pages fade their content away over `headerGap` at the top and bottom edges instead of a hard cut, the fade added to the clear room (nothing shows at the very edge); the content must start and end at least `headerGap` in from the edges, as the pages' padding does (the wallet list's hit test for a lift takes it off).
- `RowDivider`: the 1pt line between rows (transactions, iCloud backups, the send review).
- `FadingContent` / `FadingText`: content that fades out before the new fades in, for a change of `key`.
- `walletInfoSheet(_:variant:)` (`WalletInfoSheet.swift`): shows a wallet's details sheet in the manager's wallet lists. A wallet tapped while the sheet before it is still going away waits for it to be gone (`onDismiss`, with a one second limit): presented in the middle of that, a `contentSizedSheet` came up full height instead of as tall as its content. A removal sheet (`RemovalSheet`, the bins) isn't queued like this yet.
- `revealsWhenAppearing()` (`RevealOverlay.swift`, built on `reveal` with the `.blur` style): comes out of a blur, fading and scaling in from 0.9, as the view is first drawn. For what is only shown once something is fetched (the iCloud backup page's Older backups row, the Older backups and Wallets in iCloud lists), so it doesn't pop in after its page.
- `PasswordVisibilityButton`: the eye of a `PasswordTextField`.
- `UISettings.placeholderOpacity`: every text field's placeholder. `ColorScheme.amountDigitsOpacity` and
  `amountSymbolOpacity`: the balance and the amount being sent.

## Data and storage

Glid is **non-custodial** and works **without a login** for now: the app holds the keys on the device. `DevSettings.environment` (`AppEnvironment`: `.mock`,
`.signet` or `.mainnet`; change `debugEnvironment` in Xcode and rebuild, **never on the phone**; a release build is always `.mainnet`, tested) gives `DevSettings.dataSource` (`.mock` or `.live`) and `DevSettings.network`, and `dataSource` picks the `WalletRepository` that `WalletStore` loads from:
`MockWalletRepository` (wallets from `MockData/wallets.json`, edits in memory only) or `LiveWalletRepository` (real wallets: keys in
the Keychain, records in Application Support). `docs/KEY-HANDLING.md` has the reasoning for the data decisions; follow them.

### The mock must keep working

**Everything built for the real wallets must leave `DevSettings.dataSource = .mock` working**: it is how screens are designed
and tested without funds. Whenever a change touches wallets, balances, transactions, sending, importing, the lock or the
onboarding, check it for the mock too:

- Go through `WalletRepository` (`WalletStore` is the one place that chooses). Anything new on the protocol needs a
  `MockWalletRepository` version, even if it does nothing.
- Code that only makes sense with real wallets is behind `DevSettings.dataSource == .live` (or `AppLock.isEnforced`), and the
  mock path still gives the screen something to show (the made-up price, the placeholder phrase, a transaction added in memory).
- Don't let a view use `Live/` types (`WalletEngine`, `KeyStore`, `PriceService`, `FeeService`, `PriceHistory`) directly: through the
  repository.
- Before finishing such a change, build with `debugEnvironment` set to `.mock` and back, and say in the summary what the mock
  does for it. Last swept 2026-11-28: builds, and every `.live` branch has a mock path.

### One environment, and each network's data kept apart

- **The three:** `AppEnvironment` is the mock (sample data, for design), signet (test coins, for testing real wallets) or mainnet (real money). Debug builds run the one chosen in `DevSettings.debugEnvironment` (signet by
  default); a release build is always mainnet, so neither the mock nor signet can ship. The mock keeps signet's network (its made-up addresses and the checks on them).
- **Apart per network:** the Keychain service (`KeyStore.serviceName(for:)`) and the storage folder (`LiveStorage.directoryName(for:)`, which holds the records, BDK's files and the saved prices) have the network in
  their names, from `BitcoinNetwork.storageSuffix`: signet keeps the names it had (so wallets made before are found), mainnet's end in `mainnet`. A build never reads or writes the other network's keys or
  records. The PIN, Face ID and App Lock are the app's, and shared.
- **Backups know their network:** a backup's CloudKit record has a `network` field (`CloudKitBackupStore.network(of:)`), and a store lists and makes only its own network's: a phrase is the same on every network, so a signet
  backup restored in a mainnet build would make an empty wallet that looks restored. A record with none (made before) counts as signet.

### Chain servers and the request limit

- The public servers allow only so many requests (Blockstream's signet and mainnet: 700 an hour and 500,000 a month from one address, answered
  with HTTP 429, so testing on one connection can hit it; mempool.space's signet is slow, 13 seconds for a trivial request). So a refresh doesn't
  look at every wallet: `WalletStore.walletsToRefresh` is the wallet on screen (`focus(on:)`, set by `WalletView` from the wallet shown) and the one
  being set up. A wallet never synced (one of ten brought back at once) shows a note in place of its balance ("Your balance will show up soon. Pull down to refresh.") and is scanned when it is on screen. A wallet that comes on screen by a swipe, with its last refresh over a minute old, is refreshed quietly
  (`refreshQuietly`). The others show what they had (the wallet manager's list too) until they are on screen. **Money arriving in another wallet
  is therefore only noticed when it is on screen** (which is also when the backup reminder can come up for it).
- **What a wallet costs the servers:** a first scan (a restored or imported wallet) is dozens of requests (20 unused addresses in a row end
  it, on each of the two chains, so 40 at least, and more with history); a phrase import that has to look for its address type adds about 12 light requests for each of the three types with no history, and about 40 for one with
  (four types in all, one request per address); a later sync is one request or so per address the wallet has used. A wallet **just made** skips the
  scan (`WalletEngine.isNewWallet`: it is known to be empty, so its first sync only looks at its first address). A restore from a backup that
  holds the address type has no search over the four, but still the first scan: money may be on later addresses. The gap isn't lowered, as
  money safety comes before requests.
- A server that says too many requests is **busy**, which is told apart from a slow one (`ChainServers.isBusy`, `isBusyNow`, for two minutes):
  the refresh toasts, `SendError.unreachable` and `ImportError.unreachable` then say the network is busy, to wait. A busy server in a broadcast
  is not a no to the payment: the next server is tried (before, it ended as "The network didn't accept this payment").

### Wallets found from before

- **A switch:** `DevSettings.showsKeychainWalletsInSettings` (on) shows the "Wallets on this phone" link in Settings. Off, the link is gone, but the keys are kept as usual and the sheet on Get Started still offers the wallets found.

- **Why:** the Keychain outlives the app, so a fresh install (records and chain files gone, PIN cleared) can find keys it has no record of.
  `LiveWalletRepository.foundWallets` lists them (`KeyStore.walletIDs` minus the records' ids; only the build's own network; one with no secret is
  left out). A copy of every record is kept in the Keychain beside the keys (`KeyStore.saveRecord`, made again at each launch and each write), so a
  wallet comes back with its name and look; one from before that was kept has a name made from its address ("Wallet hzp6"), its address type
  read from its public keys (`WalletPublicKeys.scheme`).
- **Copies are offered once:** the same recovery phrase imported again after a reinstall leaves a second copy of its keys under another id, so
  wallets of the same first address are one (`FoundWallet.unique`: the one with a name the person gave stays; a made-up name, "Wallet hzp6", which is
  saved with the record when a wallet is brought back, doesn't count as one: `FoundWallet.generatedName`).
- **The sheet** (`FoundWalletsSheet`, a `PinNoticeSheet` with the plus icon, on Get Started once it is up, at launch only, from
  `OnboardingView.offerFoundWallets`): the wallets with a tick each (all ticked to begin with, scrolling when there are many), "Import selected"
  (dimmed with none ticked) and "Start fresh", which only closes it: **the keys stay**, so the wallets are offered again whenever Get Started is up
  and the phone still has them (and a dragged-away sheet is the same).
- **Bringing them back** is a path of its own (`OnboardingBranch.restoreFound`): the security steps a fresh install lacks (PIN, Face ID) come
  first, as for any path, and then the wallets are made (`WalletStore.restoreFoundWallets`: the records are written again, the wallets opened with their
  public keys, the first one set up, which the home screen waits for). A wallet of them is looked for on the chain like an import, as there is no
  chain file: a first scan each. The mock offers made-up ones while `DevSettings.mockFoundWallets` is on, and makes none.

### Keys and memory

- **A wallet is open with public keys only** (`WalletEngine.init(publicKeys:)`): addresses, balance, history and building a payment need no secret.
  `LiveWalletRepository.loadWallets` reads the public keys from the Keychain (`KeyStore.publicKeys`), not the phrase. A wallet made before they
  were kept has them made from its phrase once, at the first launch after, and kept.
- **The phrase is read to sign, and let go:** `LiveWalletRepository.send` reads it after the person has been approved and hands it to
  `WalletEngine.signAndBroadcast(_:secret:)`, which signs in a wallet made from it for that alone (`signingWallet`, in memory only, checked to
  be the same wallet by its first address) and drops it. Swift can't wipe a string, so it is let go of, not erased; it is not kept anywhere.
  It is also read to show it (`recoverySecret(of:)`) or to back it up, as before.
- **Files:** `LiveStorage.prepareDirectory` keeps the folder out of the phone's backups (the keys never leave the phone, so a restored backup
  would hold records for wallets with no keys) and sets its files (the chain files, which hold the public keys' history) to
  `completeUnlessOpen`.

### Where each kind of data goes

- **Preferences** (e.g. the light/dark `AppAppearance`): `@AppStorage` / `UserDefaults`. Small and not sensitive.
- **Wallet records** (id, name, order, theme id, variant id, and a reference to the wallet's keys): a local Codable
  file in Application Support with Data Protection on, not `UserDefaults`. Themes and variants are saved by their ids,
  as `Wallet` already decodes them. `WalletStore` is the one place that chooses where wallets come from.
- **Secrets** (the seed phrase, private keys, and xpubs, which reveal every address of a wallet): **Keychain only**,
  with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` (`KeyStore`: the phrase and, apart, the wallet's public keys, `WalletPublicKeys`). The
  Keychain isn't asked for Face ID on each read (that would be a prompt at every one): the app asks itself (`AppLock.authorize`) before it
  reads the phrase for a payment or to show it. Gate spending with Face ID (Keychain access control, or a
  Secure Enclave key that wraps the seed). Never put them in `UserDefaults`, the records file, SwiftData, logs, or
  anything that syncs to iCloud as it is.
- **Balances and transactions**: a cache of what the chain says. Cache for a fast first draw, but the network is the
  source of truth. Keep them apart from the persisted wallet record when `Wallet` is split.

### Backup and recovery

- With no login there is no account recovery: a lost phone is lost funds unless the user has a backup. Creating or
  importing a wallet therefore includes the **recovery phrase backup flow**.
- The menu gets an **iCloud backup**: one for all the wallets (see The iCloud backup). The Apple ID is the account, so no login screen is needed. What goes
  to iCloud is every wallet's words, name and look **encrypted on the device first**, with a key from a user-chosen password, so that iCloud (and anyone who
  gets into the Apple ID) only ever holds ciphertext. Don't rely on iCloud's own encryption for the seed. The phone keeps a key made from the password (never the
  password) in the Keychain, this device only, so the backup can be kept up to date once the person is approved.
  The backup is kept in **CloudKit's private database**, in the container `iCloud.cash.glid.ios` (`Glid/Glid.entitlements`: CloudKit
  only, not iCloud Documents or key-value storage, and no push notifications).
- Keychain items usually survive deleting the app. Decide on purpose what a fresh install does with wallets left
  from before (find them again, or wipe them), and handle it.

## Licence and themes

- **Licence:** Creative Commons Attribution-NonCommercial 4.0 (`LICENSE`). The "Glid" name and logo are not covered (`TRADEMARK.md`).
- **Themes:** wallets store a theme by its id, and an unknown id decodes as the first theme; a theme whose id changes lists the old one in `Theme.legacyIDs`. Keep each theme
  self-contained in its own folder (animated themes share the `BackgroundClock` and `MotionTimeline`, not views).
- Everything that handles keys, backup, sending and receiving is in this repository so it can be audited. Never commit secrets, API keys, signing files, or real seeds and addresses.

## Contacts

A contact is a name saved against a public bitcoin address: it holds no key and needs no account. One address per contact.

- **Model and store** (`Models/Contact.swift`, `Models/ContactStore.swift`): `Contact` (id, name, address) has `initials` (the first letters of the first and last
  words of the name, one letter for a single word, two characters of the address when there is no name) and `matches(_:)` (each word typed starts a word of the name, accents
  and capitals ignored, or the address starts with it). The name is one field: words are told apart by spaces. `ContactStore.shared` keeps them in alphabetical order, behind
  `ContactRepository`: `LiveContactRepository` (`contacts.json` in the network's folder, `LiveStorage`, complete file protection) or `MockContactRepository` (in memory, loaded from
  `MockData/contacts.json`: the people in the mock history under made-up addresses, which the sample transactions that name them take as their `address` when they are decoded, so the history follows
  a contact through a rename, as with real wallets). Adding checks the address with `BitcoinAddress.isValid`, and an address another contact has is refused naming that
  contact (`ContactError`); two contacts may have the same name. `contact(for: transaction)` finds the contact by the transaction's address; `displayName(of:)` is what the history shows.
- **Screens:** Settings > Contacts opens `WalletManagerContactsPage` (the wallets list's rows with `ContactAvatar` as the circle, `EmptyStateImage` when there are none, a black + button
  at the bottom right, close to the corner) and a tap opens `WalletManagerContactPage` (like a wallet's page: the avatar, the name edited in place with the Edit button or a tap on it, a card with the
  address (title and address at the left, small round flat buttons to edit and copy) and, under it, a panel as tall as its payments, up to the rest of the page down to the screen's edge, with the payments
  scrolling inside it once they are more and opening the transaction details; only at that full height are the panel's bottom corners concentric with the display's (`TransactionsView.concentricRadius`, from
  `screenCornerRadius`, passed down from `WalletView`), shorter it has the same corner radius all round. The header's ellipsis menu removes the contact after an alert).
  `WalletManagerPageHeader` takes a trailing view for that menu. `EmptyStateImage` draws in `stepForeground`, so it reads on the manager's light glass.
- **Add contact** is a page of the wallet manager laid out like the send flow (`WalletManagerAddContactPage`, `Page.addContact`): two steps under a `StepHeader`, the address (a field and `AddressEntryButtons`: Scan, which becomes Next once the field holds an address, Paste and Close, shared with the send flow, as is `syncsAddressReady`) and the name (limited to `Contact.maxNameLength`, ending in Done). The keyboard stays up between the steps: focus rests on a hidden field while one step's field is swapped for the other's. An address that a contact or one of the person's wallets has is refused on Next, naming it. From the contacts list (+) Done goes back to it, with a toast, and the new row animates in (`revealing`) and scrolls into view. From a transaction's details, "Add to contacts" in the address's `AddressMenu` (`onAddContact`) closes the details and the manager rises on the same page with the address in and Scan already Next (`ContactRequest.add`); Close and Done then close the manager, to the transactions. `AddressMenu(address:)` is, with `onAddContact` (a transaction's details), an ellipsis whose menu adds the address to the contacts or copies it (and owns the copy haptic), and without it (the send review's "To": the address is saved while it is typed, in the send flow) only a button that copies it. "Add to contacts" is left out of the menu once a contact has the address.
- **Own wallets as recipients:** `Contact(ownWallet:)` (id `wallet:<id>`, named "My wallet: <name>", at the wallet's address, never saved) and `ContactStore.recipient(forAddress:)` (one of the wallets, by any address of it, else a saved contact: a wallet wins, and a saved contact with a wallet's address (made on another phone, brought by the iCloud backup) is hidden from the lists, `ContactStore.listed`, but kept, and shows again without the wallet: `WalletStore.wallet(owning:)`, `WalletRepository.ownsAddress`, which asks BDK `isMine` on the phone from the public keys, so an earlier receiving address is still recognised; the mock knows only the wallet's one). The send picker lists the other wallets first, with the wallet's `ThemeThumbnail` and the initials of its name (`ContactAvatar`); an address typed, pasted or scanned that is one of them (or a contact) names the pill (which blurs the name in, `.blurReplace`), the header and the review. `AddressMenu` offers no "Add to contacts" for them. They are also first in Settings > Contacts (`ContactStore.ownWalletContacts`, `contact(id:)` finds them), where their page (`Contact.isOwnWallet`) has no menu, no Edit and no pencil: only the address (copy) and the payments sent to the wallet. A transaction's other side, the history and `checkedAddress` use `recipient(forAddress:)`, so a payment between the person's wallets reads "My wallet: Personal" and a contact can't be given a wallet's address. Names are cut off at `Wallet.maxNameLength` (20, also when renaming) and `Contact.maxNameLength` (30), and shown on one line with dots (`StepHeader` keeps its title clear of the arrow and the step number).
- **Saving the address in the send flow:** the pill under the address field has three looks (`PillKind`), which blur into each other: "Choose a contact", the name when the address is a contact's or one of the wallets', and, once the address is valid and nobody's, "Save to contacts" with no pill: a box (`CheckboxBox`, unticked to begin with, a tap ticks it) and the words at 50%. Ticked (`savesContact`), the flow has a step more: Next on the address goes to the name (`ContactNameStep`, header "FOR: <address>", the keyboard kept from the address with `KeyboardHolder`), then the amount (the header's "01 / 04" counts it: `SendStep.number(savesContact:)`). An address edited so it is not valid, or made a contact's, unticks it. The contact is saved only once the payment has gone (`confirmSent`, `saveNewContact`; a payment that fails saves nothing), so until then the amount header and the review say the address, not the name; the history shows the name after.
- **Send:** a flat pill under the address field ("Choose a contact", or the name when the address is a saved contact's: derived from the address, so editing it puts the pill back) opens
  the `.contacts` step ("Choose a contact", `SendContactsView`, built like the display currency page, with `SearchBar` focused as it comes in); the amount step's header says "TO: <name>" for a contact; a tap goes back to the address at once, with it
  filled and the keyboard down. The review shows a contact's name with its address shortened under it; the flow ignores the keyboard on steps with nothing to type.
- **History:** the history rows and the details show the contact's name; in the details it is tappable (`TransactionDetailView.onOpenContact`, nil where the details are opened from that contact's own page): the details sheet closes, and once it has gone (`WalletView.detailsClosed`) the wallet manager rises on that contact's page (`contactRequest`, taken by `WalletManagerView`, which enters the page like any other), the same screen as in Settings, so the contact can be edited there. Back from it closes the manager (`contactBackCloses`), to the transactions, not to the list of contacts.
- **Contacts in the iCloud backup** (`ContactsBackup`, `ICloudBackupManager.syncContacts`): with the backup on, the contacts are merged with iCloud's, silently, never replaced: one record of its own (`contacts-<network>`, same zone, same key, sealed like the wallets', so iCloud holds ciphertext and a date), read and merged at launch/unlock/refresh (at most every 30 seconds), when the contacts page opens and after each change (`ContactStore.onChange`, `noteContactsChanged`, `hasUnsyncedContacts` kept for a change made offline). No push: another phone's change comes in the next time this one looks. `ContactsBackup.merged` is the same on both phones: a contact on either side is kept, the later `Contact.updatedAt` wins, a deleted one (`ContactRemoval`, kept 90 days, in `contacts-removed.json`) stays deleted unless changed after, two contacts with one address are one (the lower id). The record is only made or changed while the wallets' backup is there (one gone was turned off on another phone: this phone stops keeping a backup, and doesn't make the contacts again); a changed password seals it again (`resealContacts`), a record left under an old key is replaced; Turn off iCloud deletes it. The own wallets are not in it (they are made from the wallets). There is nothing in the screens for it except the words "wallets and contacts". The mock keeps it in memory.

## Tests

`GlidTests` (Swift Testing, `RunAllTests` or ⌘U) checks the wallet maths against the standards' published vectors: the phrase rules
(`RecoveryPhrase.isValid`) and the first address of each `AddressScheme` from the "abandon … about" phrase (through `WalletEngine`, in a
temporary folder). They are offline and touch no real wallet. A change to phrases, address derivation or `AddressScheme` runs them
before finishing; new wallet maths gets a test with a published vector where one exists.

`FeeServiceTests` (which rate is used from the servers' answers, the ceiling), `HistoryLimitTests` (`WalletTransaction.inHistory`),
`WrongPinWaitTests` (`AppLock.waitAfter`), `BitcoinAddressTests` and `CurrencyConversionTests` (`WalletStore` and `DisplayMoney` with the mock's prices) check the
rest of the money and lock rules.

`SendEdgeCaseTests` builds payments with no network: `WalletEngine.applyUnconfirmed` tells a wallet of coins by hand (paid to its change
addresses, which may be spent before they confirm), and `prepareSend` is run on it for the whole balance, dust, a fee over the amount, money still
arriving and wrong-network addresses. A change to `prepareSend`, `SendError` or `FeeEstimator` runs them first.

`BackupCryptoTests`, `BackupPasswordTests`, `BackupServiceTests`, `ICloudBackupStoreTests` (the errors, the records, the mock store) and `ICloudBackupManagerTests` (the backup made, kept up to date, a removed wallet kept, another phone's wallets kept, the password changed, turned off) cover the iCloud backup. The key is checked against OpenSSL's own Argon2id (`openssl kdf ... ARGON2ID`,
for the cheap settings and the real ones), and the pinned whole backup was made by a separate ChaCha20-Poly1305 written from RFC 8439 (checked against
the RFC's vector), so neither is only a copy of this code's own output. A change to `BackupCrypto`, its format or its settings runs them first.
