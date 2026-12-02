# Glid

How the code is organised and the conventions it follows. Read this before changing or adding a screen.

## Project structure

Under `Glid/` (Xcode folders are synchronised, so a file moved on disk is moved in the project):

- `Components/`: views and modifiers used by more than one screen, never tied to one flow.
  - `Buttons`: `PillButton` (+ `PillIcon`), `CloseButton`, `BackButton`, `TextButton`, `CheckboxToggle`,
    `PasswordVisibilityButton`, `SlideToSend`.
  - `Inputs`: `ClearableTextField`, `PasswordTextField`, `PhrasePill`, `Keypad` (with `KeypadTiming` and `stepKey`),
    `KeyboardHeight` (`tracksKeyboard`).
  - `Icons`: `AppIcon` (and `iconsAreDark`).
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
  - `Loading`: `LoadingProgressView` (the wait: a line, the percentage, a message; no background), `LoadingProgress` (what the work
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
  fetched once), `KeyStore` (the recovery phrase, in the Keychain only), `BackupCrypto` (encrypts and opens an iCloud backup: Argon2id from libsodium, `Clibsodium`, then ChaCha20-Poly1305; a header with the settings that is authenticated; slow on purpose, so off the main thread), `CloudKitBackupStore` (keeps the backups in CloudKit's private database, in a `Backups` record zone, behind `ICloudBackupStore`) and `BackupStoreError` (what goes wrong with iCloud, in words for the person), `WalletRecord` and `LiveStorage` (what is
  saved apart from the keys, in a folder of its own in Application Support, so the mock can't mix with it), `BitcoinNetwork`
  (which network a wallet is on: `DevSettings.network`, from `AppEnvironment`), `ChainServers` (which public server to try first, and `timeLimited`: the chain
  library's requests can't be cancelled, so a slow server is given up on, not waited for). Test servers with the chain library
  itself: a plain URLSession request was fast on a server the library crawled on.
- `NetworkMonitor` (in `Live/`): whether the phone has any connection (`NWPathMonitor`, offline once it has been gone a second).
  `OfflineIndicator` shows the pill from the design while it is offline (turned green and "Online" for two seconds as it comes back), at the top right under the status bar, over the mock as
  well. `WalletView` sets `isLowered` while the open transactions card or the wallet manager is up, which moves it down a little
  (`DevSettings.simulatesOffline` shows it always, to design with).
- `Security/`: the app's lock and privacy cover (`AppLock`, `PINStore`, `PinProblem`, `LockView`, `LockWindow`, `PrivacyCover`,
  `AppSwitcherMarkWindow`; see No wallet, and Add wallet below).
- `Theme/`, `Models/` (`DisplayMoney` among them: amounts shown in the display currency; `BackupService`, `ICloudBackupStore` and the mock store: the iCloud backups' make, open and keep), `Settings/` (`UISettings`, `DevSettings`), `Extensions/`, `MockData/`.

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
- Only when nothing is close, hardcode the number, and say so in the pull request: list each one with its file, line,
  value and the nearest token, so the reviewer can decide whether to add a token.

### Building without a design

- Don't invent sizes. Look for a fitting token first: the same kind of element elsewhere in the app (e.g. what
  the other pill buttons or fields use) is the best guide.
- If no token fits, hardcode it as a named constant with a short comment, and say so in the pull request in the same way.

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
  phone): the wallet screen at `.accessibility1` (`ContentView`: past it the screen was taller than the display and Receive's buttons went off the
  bottom), every step flow at `.xxLarge` (`StepFlowModifier`: with the keyboard up, the name step's Continue went under it at `.xxxLarge` and the address
  field at `.accessibility1`), every `contentSizedSheet` at `.xxxLarge` (and past the default size it measures its content's own height, `fixedSize`, as the
  half sheet it starts as cut the text short; the transaction details, the tallest, went past the screen at `.accessibility1`), Receive at `.xLarge` (its address is in rows of six groups),
  a pill's title at `.xxxLarge` (the pill has one height), and a step header's title at the default size (it sits between the arrow and the number). The
  manager's pages are inside a step flow, so they see `.xxLarge` at most, never an accessibility size: a row there wraps past the default size
  (`WalletManagerRow`, `dynamicTypeSize > .large`), not at `isAccessibilitySize`. The transactions card lays a row out in a stack at accessibility sizes
  (`TransactionsView.transactionRow`), the transaction details' two buttons stack when they don't fit across (`ViewThatFits`), the wallet manager's wallet rows shrink their
  words a little, as they keep one height (the drag works it out), the review's value column grows with the text (`ScaledMetric`), a checkbox's label wraps, and a step's title wraps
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

- `isShortScreen` (environment, set once by `readsScreenSpace()` in `ContentView` from the whole display's height against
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

Each theme draws its own background in its own folder (`Theme/Color`, `Glow`, `Wave`); `ThemeBackground` only picks which.

- `Theme.Kind.isAnimated` says whether a theme moves. A static theme (Color) is drawn once. An animated one is drawn by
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
- `Theme.Kind.coveredBlurRadius` is how much a theme's background blurs while an overlay covers the screen (Color 0, so it
  pays for no blur; Glow and Wave 80). `WalletView` reads it for the theme showing (the larger of the two while one fades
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
  inactive for a moment longer than the answer takes (`isInactiveForPrompt`). It also looks at the app's own
  state every 25ms while hidden, as the system's
  word that the app is active again was seen to come a second or two late. The lock is decided as the app becomes active, before the
  content can start to fade back in (`AppLock.appBecameActive`, called from `PrivacyCover`), or the unlocked app would flash. Things
  that were tried first and failed, so don't go back to them: SwiftUI's `blur` on the whole view (with or without `opaque`) comes out as
  flat boxes where there is text, and without `opaque` the black behind the wallet's mask bleeds into the edges; a full-screen
  `Material` is solid white in light mode; a `UIVisualEffectView` is drawn a moment after it is set, so the system's snapshot sometimes
  beat it; a blurred picture of the screen in a window of its own worked but cross-dissolved to a copy instead of fading the real
  content, and a picture of the screen can't be taken as the app comes back to the front (it comes out empty).
- **A forgotten PIN:** once the wait after too many wrong PINs starts, `LockView` brings up a `PinNoticeSheet` (a "Dismiss" button, and its handle can drag it away): try again after the timer; a forgotten PIN can't be recovered; with Face ID or Touch ID on, open the app with it and change the PIN in Security settings; without, delete Glid, install it again and import with the recovery phrase. Once, not for each wrong PIN after. An underlined "Forgot your PIN?" under the title, there whenever the keypad is, brings the same sheet up at any time, without the line about the timer. It is the one sheet that stays visible over the lock (`staysOverLock`, on `contentSizedSheet` and `fadesForPrivacy`: only the app going away hides it).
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
  wallets, which scroll between the fixed heading and the fixed bottom (security settings, currency, Add new wallet), reorderable by hold and
  drag (`HoldAndDragRecognizer`, a UIKit long press behind the list: SwiftUI's own long press and drag gestures on the rows, in any form, kept the list from scrolling), the list scrolling by itself when the held row is at its top or bottom edge, the security settings, the display currency, Add new wallet, and Log out, a temporary link to Get
  Started, only with the mock), `WalletManagerDetailPage` (one wallet: inline rename, and the settings) and `WalletManagerCurrencyPage`. iCloud
  Backup and Show Secret Phrase are screens of the creation flow (`BackupPasswordView`, `RecoveryPhraseIntroView` and
  `RecoveryPhraseView`) as pages of their own (`WalletManagerStepPage`), which go back to the wallet when done. iCloud Backup is real (see Importing from iCloud below): its password is two screens, the first step of the creation flow's iCloud path and a page of the manager each (`OnboardingStep.backupPassword`
  and `.backupPasswordConfirm`, `Page.iCloudBackup` and `.iCloudBackupConfirm`): `BackupPasswordView` chooses it by the real rule (`BackupPassword`: 8
  characters, not a very common password, and not weak; okay and strong are accepted) with a Weak, Okay or Strong indicator (bars and a word), and
  `BackupPasswordConfirmView` has it typed again (its strength isn't looked at again) and then shows that the wallet is backed up. The flow holds the
  password (`backupPassword`) between them, so going back finds it filled in, and lets go of it once the two screens are left. Once the
  backup is made (`isBackedUp`, a binding the flow reads as `backupIsDone`) the back arrow is left out: only Continue leads on.
  `RevealablePasswordField` is the field and its eye. "Create backup" makes the backup (`onCreate`: `BackupService.make` encrypts the wallet's
  phrase and passphrase with the password, off the main thread, keeps it with `ICloudBackups.store` and takes the wallet's previous backup away;
  a failure is said on a toast and the screen stays, ready to try again). The manager asks `AppLock.authorize` first, as it reads the phrase; the
  creation flow already has it. Whether iCloud can be used (the connection, and the account, which is asked quickly and not waited for
  longer than a second: `ICloudBackups.problem`) is checked and said on a toast where the backup is chosen (tapping iCloud Backup, choosing
  iCloud while creating), before a password is asked for; the connection again when "Create backup" is tapped. The wallet notes its backup (`Wallet.backupDate`, `backupRecordID`, in its `WalletRecord`: `WalletStore.recordBackup`),
  and the details row says "Last Backup: <date>" or "Not backed up" (the mock's wallets have a made-up date). Show Secret Phrase asks
  `AppLock.authorize` (Face ID, Touch ID or the PIN) when "Show my phrase" is tapped, then reads the real phrase through
  `WalletRepository.recoveryPhrase(of:)` (from the Keychain; the mock's is the placeholder) into `WalletManagerView.shownPhrase`, which
  is let go of once its page has slid away. The words are visible at once. The phrase page has no back arrow (`stepPage(back: nil)`:
  the header keeps its space): only the checkbox and Continue lead off it, as a check that it is written down. A swipe down still closes
  the sheet, for an emergency. **A screenshot of the phrase** (`RecoveryPhraseView`, so the creation flow too) brings up a
  `PinNoticeSheet` (a warning SF Symbol, "Screenshot taken", "I understand"), every time one is taken: it is detected
  (`userDidTakeScreenshotNotification`), never blocked. My BTC Address copies the address. Rows are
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
- **Security settings** (`WalletManagerSecurityPage`, from the row above Display currency, a lock SF Symbol in a `FlatBackground` circle,
  `WalletManagerSymbol`, as all its rows have; its title is in the header, like the currency page's) has three rows at the top, then a "Manage backups" heading and two rows
  under it (see Manage iCloud backups, below):
  - **Change PIN** first asks `AppLock.authorize` (Face ID or Touch ID if on, else the old PIN on the lock window), then
    `WalletManagerChangePinPage`: `PinView(isChangingPin:)` twice, the "Remember your PIN" sheet (`pinReminderSheet`, as the
    onboarding's), `AppLock.setPIN`, back to the settings with a green "PIN changed" toast.
  - **Face ID or Touch ID**, with the system's switch (`AppLock.enableBiometrics` asks the phone once, a failure leaves it off with a
    toast; `disableBiometrics`).
  - **App Lock** (`AppLock.lockDelay`, `LockDelay`; `lock.open` icon): a flat capsule button at the end of the row shows the choice
    (`shortTitle`) and opens a system menu of immediately, 1, 5, 10 or 30 minutes (`title`). 5 minutes until chosen, kept in
    `UserDefaults`, nothing asked to change it.

  The mock asks nothing and keeps nothing for the PIN and the switch (they hold for the launch).
- **Manage iCloud backups, and Wallets on this Phone** (the two rows under the "Manage backups" heading of Security settings, `WalletManagerBackupsPage`,
  `WalletManagerKeptWalletsPage`; both open with a short paragraph (`WalletManagerParagraph`: black at 80% in light mode, the faint white as before in dark) on what they are and what
  removing means, then a list of rows with a bin, `WalletManagerRow.Accessory.remove`; each shows a plain note in the list's place when it has nothing, so the page is always there to find):
  - Both pages are built on `WalletManagerInfoPage` (header, paragraph, a scroll view that sets `blocksSwipeDown`) and show `WalletManagerNote` when a list is empty or waiting.
  - **iCloud backups** lists every backup in the person's iCloud (`ICloudBackups.store.backups()`, its wait, its empty and failed states like the import list's), each with its
    wallet's name and look, "On this iPhone" in its line when a wallet here has it (`Wallet.backupRecordID`). A tap on the bin (only the bin, not the row) opens `RemovalSheet` (warning icon, "Remove <name> from
    iCloud", what it means, plus the balance when the wallet is here and holds money; a tight bottom, Cancel), its button asks `AppLock.authorize`, then `store.delete`. The wallet
    that had it goes back to "Not backed up" (`WalletStore.forgetBackup`), so the reminder can come back for it. A failure is a toast; the backup stays.
  - **Wallets on this Phone** lists the wallets that are in Glid first ("In Glid" in their line, no bin, nothing to tap: they are removed from their own page), then what
    `WalletStore.foundWallets()` finds: keys the phone holds with no record (a reinstall leaves them), the same ones "Wallets from before" offers. A tap on the bin of one of those opens the
    same sheet ("Remove <name> from this phone"), then `AppLock.authorize`, then `WalletStore.removeFoundWallet` (`KeyStore.delete`, and every copy of the wallet that has no
    record, so a copy isn't offered in its place). The mock deletes nothing.
  - Only from Security settings, on purpose: Get Started (the found-wallets sheet, the iCloud import list) has no way in, as a fresh install can make or import a wallet first.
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
  and keeps it. Only the last 6 months are priced (`PriceHistory.cutoff`); until a price arrives, or when it can't be had, the
  amount is at today's price, and the details sheet shows a faded "Updating..." under the amount (`isAwaitingPrice`). The mock's
  transactions have no price at the time and stay at today's. It is fetched from mempool.space, a public server (see `docs/KEY-HANDLING.md`).
- A transaction is with a saved contact (`counterparty`, a name) or with an address that isn't saved (`address`); the JSON
  has one of the two. The history shows the name, or the address shortened.
- **Opening the card:** a tap anywhere on the closed card opens it (`TransactionsView.onOpen`, `WalletView.openCard`), a row
  included. Once it is open, a tap on a row opens that transaction's details (`onSelect`).
- **The details sheet** (`TransactionDetailView`) is a system sheet whose height follows its content (`contentSizedSheet`, shared with `AddWalletSheet`). Its glass background doesn't get the wallet's variant from the environment, so the variant is
  passed in and set on the background. The other side of the payment is the contact's name (softer than an address), or the shortened address with a copy button. The button at the bottom opens mempool.space. The BTC amount, the
  fee and the transaction id there are mocks with the mock data (`WalletTransaction`, "Details (temporary: mock)").
- The open card (`TransactionsView.isExpanded`) groups rows by month and shows a footnote; closed, it is a flat list so the
  latest rows read at a glance. In light mode the open card has a light grey layer over the glass.
- Finishing the send flow (see `WalletView.sendCompleted`) animates the new transaction in as the send screen closes. With
  real wallets it is the payment that was broadcast (`WalletStore.showLatest(of:)`), pending until it is in a block; with the
  mock data `Wallet.add` adds a pending one that never settles and the balance is untouched.
- **The last 6 months only:** a real wallet's history is cut at `PriceHistory.cutoff` where it is loaded
  (`LiveWalletRepository.pricedTransactions`), a pending transaction always kept; the mock's isn't. The footnote's "blockchain
  explorer" is an underlined link to the wallet's address on mempool.space (`BlockExplorer`, which also builds the details sheet's
  link, and is on signet's pages for signet wallets), with the offline toast; it can't be tapped while the card is closed.
- A real payment received has no `address` (the chain doesn't say who sent it): `displayName` is empty and the details leave out the "From" row (and its line). 
- **Paging:** the card builds `TransactionsView.pageSize` (15) rows, adds a page when the list is scrolled near its end (watched with
  `onScrollGeometryChange`: an `onAppear` in a plain stack fires when built, not when scrolled to), and goes back
  to one page when it closes: a row for every transaction of a 500-long history made the swipe to the wallet and opening and closing the
  card heavy. What follows was written before it, and is kept for the ideas.
- **Possible improvement with a real long history:** swiping to a wallet with a long history (Business, 46 rows) felt
  heavy once, but has not in later testing (the lists may not have been long enough), so check it again with a real long history: because the collapsed card is the same scrollable card and builds every row (two `Date.formatted` calls each, and
  `months` runs `Calendar` over all of them) when `selectedIndex` changes. `LazyVStack` for the rows was tried and made
  the swipe-up jittery (rows built during the open animation), so it was reverted. Ideas left: cache the grouping and the
  formatted dates, or build only the latest rows while collapsed.

## Remove wallet

- The red button on a wallet's page (`WalletManagerDetailPage.onRemove`) opens `RemoveWalletSheet` (a `PinNoticeSheet` with the warning icon, the
  title "Remove wallet: <name>", what removing means and how to get the wallet back, the two backup rows as on the page, and "Remove Wallet" with a
  tight bottom). A row closes the sheet and, once it has gone, opens that step in the manager (`removalNext`, `removalSheetClosed`); back goes to
  the wallet's page, and the sheet is not reopened by itself.
- The button asks in an alert ("Remove "<name>"?", Cancel and Remove Wallet; a wallet that holds money and has no iCloud backup says so first),
  then `AppLock.authorize` (Face ID, Touch ID or the PIN), then `WalletStore.removeWallet`: the keys, the saved record, BDK's files and the saved
  prices of its transactions (`WalletRepository.removeWallet`). The keys go first and are put back if the record can't be written; a failure is
  a toast and the wallet stays; a success is a green toast, "Wallet removed: <name>". **The wallet's iCloud backup is never deleted.** The mock only takes it out of memory.
- `WalletView.walletRemoved` lets go of it: the screen stays on the wallet it was on, or on the one that took its place (the entrance plays again).
  With none left, `ContentView` shows Get Started (the PIN and Face ID are kept, so they aren't asked again), and the manager closes. In the mock, adding
  a wallet after removing every one brings the samples back.

## Backup reminder

- When money arrives in a wallet that has no iCloud backup (`Wallet.backupDate` nil), `WalletView` brings up a sheet (`PinNoticeSheet` with the
  iCloud symbol, a checkbox and a button): "Back up <wallet name>" (cut short if long; the message names the wallet in full), "Don't remind me
  again", "Backup with iCloud". **Only for the wallet on screen**: a wallet that isn't keeps its note (`hasUnseenReceipt`) until the person
  swipes to it, and the message says how long ago by `unseenReceiptSince` ("is receiving", "just received" within ten minutes, "has received"). Never a block. Only live: the
  mock receives nothing (`MockWalletRepository.update` does nothing). Its first words follow the money: "You're receiving bitcoin." while every
  payment that arrived is pending (not in a block yet), "You just received bitcoin." otherwise (`Wallet.unseenReceiptIsPending`).
- **What counts as arriving:** `Wallet.setTransactions` notes (`hasUnseenReceipt`) a received transaction whose id wasn't known, and only once the
  wallet has synced before (the first sync finds a whole history). `WalletView.considerBackupReminder` deals with it once the screen is calm
  (`isCalm`: no entrance, refresh, overlay, card, manager, theme switcher or sheet, and the app in use), and clears the note on every wallet
  it looked at.
- **When it is due** (`Wallet.isDueBackupReminder`): no backup, `remindsToBackUp` on, and a day since `lastBackupReminder`
  (`Wallet.backupReminderGap`). Both are saved in the wallet's record (`WalletRecord`, `saveBackupReminder`). The checkbox turns
  `remindsToBackUp` off for that wallet at once.
- **The button** closes the sheet and, once it has gone, sets `WalletView.backupRequest`, which `WalletManagerView` takes and clears
  (`startICloudBackup`): it opens on that wallet's iCloud password page, and back goes to the wallet's page and then the list. A problem with
  iCloud is said on a toast as it is when the row is tapped.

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
  SF Symbol for now): the address changes once paid, old ones keep working forever, anything but Bitcoin sent to it is lost.
- `SendReviewShade` darkens the lower part of the screen from the review on, in light mode only, so the white text reads.
- `RevealOverlay.revealStyle` is how an overlay's content comes in: `.rise` (the receive screen) or
  `.blur` (the send flow, like the creation flow's screens). Both fade and scale in; the style adds the slide or the blur.

## Loading screens

- `LoadingProgressView(progress:message:)` (with an optional `longMessage` and `isTakingLong`, which fades the words to say it is still going
  once a wait has taken `DevSettings.stillLoadingAfter`: the import's) has no background and no insets: the screen places it (its line sits where a
  `StepHeader`'s does) and it takes the step flow's colour. The digits always roll (`numericText`), so the progress should come in
  jumps: work that reports finely is grouped with `LoadingProgress(step:)` (the setup's is 0.1), not shown as a steady count. The
  work reports into a `LoadingProgress` (`reporter` from any thread; it only moves forward). The progress is what is done, never a
  word about what is being done.
- **Looking for your wallet** (import): `OnboardingView.importPhrase` puts the wait over the phrase screen (kept underneath, so a
  failure finds the words still there). Before the network is asked, the phrase's first address in each of the four ways is made on the phone
  (`WalletImporter.firstAddresses`) and a phrase that is a wallet here already says so at once (`ImportError.alreadyImported`): it needs no
  server, so it works with none answering, and uses none of their allowed requests. Real progress is how many of the four address types have been looked at
  (`WalletImporter.findMatch`), so it is stepped (25, 50, 75, 100).
- **Setting up your wallet** (a wallet just made, created or imported): `WalletStore.addWallet` sets `setup` and starts the first
  sync at once; `WalletView.playEntrance` shows the wait over the glow (`setup`), waits for the sync, holds 100% for
  `LoadingProgressView.doneHold`, then `endSetup()` fades it away. Its words say "Still setting up your wallet..." after `DevSettings.stillLoadingAfter`
  (`WalletView.setupIsTakingLong`). The screen always lands on the wallet being set up (`finishAddWallet` looks it up by `setup.walletID`), not the first. The first 10% is the prices; the rest is the first scan
  (`WalletEngine.sync(progress:)`, counting the addresses looked at). That reports in many small steps, so the setup's
  `LoadingProgress(step: 0.1)` shows it in jumps of 10% and the digits roll like the import's.
- The mock makes both up (`MockWalletRepository`: four looks of different lengths, then a 3 second steady climb), and a mock
  `addWallet` sets up the first wallet in its place.
- **Restoring an iCloud backup** plays the same two screens (`OnboardingView.restoreBackup`): looking for the wallet, then setting it up
  (`makeWallet`). A sample of the mock holds nothing, so it only plays them; a backup that holds a wallet is looked for like any imported
  phrase (`findMatch`, so any of the four address types) and made with the backup's name and its own passphrase. A backup made since the wallet's
  address type was kept in it (`RecoverySecret.scheme`) has nothing to look for: no wait and no network, only the check that the wallet is not
  here already. An older one has no type, and waits as the phrase import does: the same percentage, which says "Still looking for your
  wallet..." once it has gone on for `DevSettings.stillLoadingAfter`.

## Importing from iCloud

- **The backups** are kept by an `ICloudBackupStore` (`ICloudBackups.store`): `CloudKitBackupStore` with real wallets (CloudKit's private
  database, container `iCloud.cash.glid.ios`, a `Backups` record zone), `MockICloudBackupStore` with the mock (it starts with the four samples
  and keeps what is saved, in memory; `DevSettings.iCloudHasBackups` off starts it with none, for the empty state). `BackupService` is the
  way in and out: `make` and `open`.
- **The look** (`WalletAppearance`): the wallet's theme and variant ids are kept on the backup's record in the clear, beside its name
  (`ICloudBackup.appearance`; fields `themeID` and `variantID`, not in the encrypted payload), so a restored wallet looks as it did
  (`WalletStore.addWallet(appearance:)`, which only looks the ids up in this version's themes: an unknown one gives the new wallet's look).
  A new backup carries the wallet's look as it is. A changed theme or variant is told to the record without the password
  (`WalletStore.saveAppearance`, `ICloudBackupStore.updateAppearance`), silently; if it can't be done (offline, no iCloud) the wallet is flagged
  (`backupAppearanceIsStale`, kept in its record) and it is done at the next refresh (`syncBackupAppearances`). Theme and variant ids are
  never changed or reused: rename freely, retire by hiding. **The name follows too** (`WalletStore.saveName`, the same path, `ICloudBackupStore.updateDetails`): a rename of a wallet
  that has a backup tells its record the new name, silently, with the same retry; the flag `backupAppearanceIsStale` now means the name or the look.
- **The list** (`ImportBackupsView.Content`) is looked for when its step is entered (`OnboardingView.loadBackups`): a wait ("Looking in your
  iCloud"), the backups (or "No backups found"), or why iCloud couldn't be asked (a `BackupStoreError`'s words, and Try again).
- **The password** (`ImportBackupPasswordView`) opens the backup (`BackupService.open`, a second or two, "Opening backup..."): the wrong
  password and a damaged backup can't be told apart ("That isn't the password of this backup."), a backup made by a newer Glid says so on a
  toast. What was in it goes to `OnboardingView.restoreBackup` (see Loading screens). The wallet then notes that backup as its own, so the
  next backup of it takes its place. A wallet that is here already is said on a toast and the person is back at the list (which is not
  looked for again on the way back).
- **The samples** hold nothing: every one's password is `ICloudBackup.samplePassword` ("pppppppp"), but while
  `DevSettings.acceptsAnyBackupPassword` is on, any password opens one, and only with the mock data (`ICloudBackup.opens(with:)`).

**Test bypasses** (both in `DevSettings`, neither is turned off for release): `acceptsAnyRecoveryPhrase` (any 12 words from the list import, with no
checksum check, in `ImportPhraseView`, and in `BackupService.open` for the mock's design phrase) only applies to the mock data, so it can't
touch a real wallet. `acceptsAnyBackupPassword` (any backup password) only applies to the sample iCloud backups, which are fake, and
`ICloudBackup.opens(with:)` is false whenever the data is real, so it can't reach `.live`. Neither is turned off.

## Shared pieces

- **Step flows** (`Components/Steps`): `StepHeader` (progress line, `BackButton`, step number, optional `StepTitle` that fades on change),
  `StepHeading` (a `geometryGroup`, so its wrapped paragraph can't slide on its own as a page comes in), `StepLayout` (insets,
  gaps, paragraph tracking), `StepEntrance` (`stepContent()` for what slides in,
  `stepFlow(entrance:foreground:)` on the flow itself, which also measures the width and sets the text colour), `StepForeground`
  (`stepText`) and `StepTiming` (damping, step slide, blur, button fade). `OnboardingView` and `SendView` both use them. A flow's own numbers stay beside it (`OnboardingTiming`),
  and the keypad's (`KeypadTiming`, `stepKey`) are in `Keypad.swift`.
- `contentSizedSheet(variant:)`: a system sheet as tall as its content, with the drag indicator and the variant's glass. **Keep it clear of the top of the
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
- `RowDivider`: the 1pt line between rows (transactions, iCloud backups, the send review).
- `FadingContent` / `FadingText`: content that fades out before the new fades in, for a change of `key`.
- `PasswordVisibilityButton`: the eye of a `PasswordTextField`.
- `UISettings.placeholderOpacity`: every text field's placeholder. `ColorScheme.amountDigitsOpacity` and
  `amountSymbolOpacity`: the balance and the amount being sent.

## Data and storage

Glid is **non-custodial** and works **without a login**: the app holds the keys on the device. `DevSettings.environment` (`AppEnvironment`: `.mock`,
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
- Before finishing such a change, build with `debugEnvironment` set to `.mock` and back, and say in the pull request what the mock
  does for it.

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
  it, on each of the two chains, so 40 at least, and more with history); a phrase import that has to look for its address type adds about 40
  (four types, ten addresses each); a later sync is one request or so per address the wallet has used. A wallet **just made** skips the
  scan (`WalletEngine.isNewWallet`: it is known to be empty, so its first sync only looks at its first address). A restore from a backup that
  holds the address type has no search over the four, but still the first scan: money may be on later addresses. The gap isn't lowered, as
  money safety comes before requests.
- A server that says too many requests is **busy**, which is told apart from a slow one (`ChainServers.isBusy`, `isBusyNow`, for two minutes):
  the refresh toasts, `SendError.unreachable` and `ImportError.unreachable` then say the network is busy, to wait. A busy server in a broadcast
  is not a no to the payment: the next server is tried (before, it ended as "The network didn't accept this payment").

### Wallets found from before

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
- The menu gets an **iCloud backup**. The Apple ID is the account, so no login screen is needed. What goes to iCloud is
  the seed **encrypted on the device first**, with a key from a user-chosen passphrase, so that iCloud (and anyone who
  gets into the Apple ID) only ever holds ciphertext. Don't rely on iCloud's own encryption for the seed. Syncing
  wallet names and themes between devices is separate and can use `NSUbiquitousKeyValueStore` or CloudKit.
  Its look (theme and variant ids) is kept readable beside the wallet's name (see Importing from iCloud).
  The backups are kept in **CloudKit's private database**, in the container `iCloud.cash.glid.ios` (`Glid/Glid.entitlements`: CloudKit
  only, not iCloud Documents or key-value storage, and no push notifications).
- Keychain items usually survive deleting the app. Decide on purpose what a fresh install does with wallets left
  from before (find them again, or wipe them), and handle it.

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

`BackupCryptoTests`, `BackupPasswordTests`, `BackupServiceTests` and `ICloudBackupStoreTests` (the errors, the records, the mock store) cover the iCloud backup. The key is checked against OpenSSL's own Argon2id (`openssl kdf ... ARGON2ID`,
for the cheap settings and the real ones), and the pinned whole backup was made by a separate ChaCha20-Poly1305 written from RFC 8439 (checked against
the RFC's vector), so neither is only a copy of this code's own output. A change to `BackupCrypto`, its format or its settings runs them first.

## Licence and themes

- **Licence:** Creative Commons Attribution-NonCommercial 4.0 (`LICENSE`). The "Glid" name and logo are not covered (`TRADEMARK.md`).
- **Themes:** wallets store a theme by its id, and an unknown id decodes as the first theme. Keep each theme self-contained in
  its own folder (animated themes share the `BackgroundClock` and `MotionTimeline`, not views).
- Never commit secrets, API keys, signing files, or real seeds and addresses.
