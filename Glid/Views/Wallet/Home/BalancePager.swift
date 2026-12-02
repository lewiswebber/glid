//
//  BalancePager.swift
//  Glid
//
//  Created by Lewis Webber on 26/10/2026.
//

import SwiftUI
import UIKit

/// The balances sit side by side and slide horizontally as the user swipes. The swipe itself is handled
/// by the screen, so it works anywhere. Each wallet is one screen wide, like a page.
struct BalancePager: View {
    let wallets: [Wallet]
    /// The swipe in progress. Only this view reads its distance, so a swipe re-evaluates the pager alone
    /// instead of the whole wallet screen.
    let swipe: WalletSwipe
    let selectedIndex: Int
    /// False while the wallet is entering: the balances are hidden and at zero, then count up when this turns true.
    let isRevealed: Bool
    /// Reports the width of one page, i.e. how far a full swipe travels.
    @Binding var pageWidth: CGFloat

    var body: some View {
        // Where the pager is, in wallet indices: 0 on the first wallet, 0.5 halfway to the second, and so on.
        let position = CGFloat(selectedIndex) - swipe.distance / pageWidth
        ZStack {
            ForEach(Array(wallets.enumerated()), id: \.element.id) { index, wallet in
                let distance = CGFloat(index) - position
                // Every balance stays in the hierarchy, so none is created or removed in the middle of a swipe.
                // Not before the wallet has been synced: its zero would be taken for its balance. Unless it can't be, and says so: then
                // a note is shown in its place, so it reads as not known rather than as empty.
                BalanceView(
                    wallet: wallet,
                    isRevealed: isRevealed && (wallet.hasSynced || wallet.showsBalanceBeforeSync),
                    isUnknown: !wallet.hasSynced
                )
                    .offset(x: distance * pageWidth)
                    // Stays solid for most of the way, so a balance is gone by the time it leaves the screen.
                    .opacity(max(0, 1 - pow(abs(distance), 3)))
                    .accessibilityHidden(index != selectedIndex)
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
    }
}

/// How far the balance has been dragged sideways during a swipe between wallets, in points.
/// It changes on every frame of a swipe, so it lives in its own object: only the views that read `distance`
/// update, not the screen that owns it.
///
/// The settle after release is animated here, frame by frame, rather than with `withAnimation`. That keeps
/// `distance` equal to what is on screen at every moment, so a swipe that starts while the last one is still
/// settling carries on from where the balances actually are, instead of snapping to where they were heading.
@MainActor
@Observable
final class WalletSwipe {
    var distance: CGFloat = 0

    // The settle is a spring like `.spring(duration: 0.4, bounce: 0.1)`.
    @ObservationIgnored private let settleDuration = 0.4
    @ObservationIgnored private let dampingRatio = 0.9

    /// Points per second. Only meaningful while settling.
    @ObservationIgnored private var velocity: CGFloat = 0
    @ObservationIgnored private var displayLink: CADisplayLink?
    @ObservationIgnored private var lastTimestamp: CFTimeInterval = 0

    /// Springs `distance` back to 0, starting at the finger's speed so a flick keeps its momentum.
    func settle(velocity: CGFloat = 0) {
        stop()
        self.velocity = velocity
        let ticker = DisplayLinkTicker { [weak self] link in self?.step(link) }
        let link = CADisplayLink(target: ticker, selector: #selector(DisplayLinkTicker.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    /// Stops a settle in progress, leaving `distance` where it is.
    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = 0
        velocity = 0
    }

    private func step(_ link: CADisplayLink) {
        // Capped, so a dropped frame doesn't make a big jump.
        let dt = lastTimestamp == 0 ? 1.0 / 60 : min(link.timestamp - lastTimestamp, 1.0 / 30)
        lastTimestamp = link.timestamp

        // The exact solution of a damped spring towards 0 over `dt`, which stays stable at any frame rate.
        let omega = 2 * Double.pi / settleDuration
        let zeta = dampingRatio
        let omegaD = omega * (1 - zeta * zeta).squareRoot()
        let x = Double(distance)
        let v = Double(velocity)
        let decay = exp(-zeta * omega * dt)
        let a = x
        let b = (v + zeta * omega * x) / omegaD
        let cosine = cos(omegaD * dt)
        let sine = sin(omegaD * dt)

        let newX = decay * (a * cosine + b * sine)
        let newV = decay * ((-zeta * omega * a + omegaD * b) * cosine + (-zeta * omega * b - omegaD * a) * sine)

        if abs(newX) < 0.2 && abs(newV) < 2 {
            distance = 0
            stop()
        } else {
            distance = CGFloat(newX)
            velocity = CGFloat(newV)
        }
    }
}

/// `CADisplayLink` needs an Objective-C target, and holds it strongly. This is that target, so `WalletSwipe`
/// doesn't have to be one.
private final class DisplayLinkTicker: NSObject {
    private let onTick: (CADisplayLink) -> Void

    init(onTick: @escaping (CADisplayLink) -> Void) {
        self.onTick = onTick
    }

    @objc func tick(_ link: CADisplayLink) {
        onTick(link)
    }
}

/// A wallet's balance in the display currency, with the BTC amount underneath.
struct BalanceView: View {
    let wallet: Wallet
    /// False: hidden, with the figures at zero. Turning it true in an animation fades the balance in and counts it up.
    var isRevealed = true
    /// The wallet couldn't be synced, so what it holds isn't known: a note is shown in place of the amounts.
    var isUnknown = false
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(Currency.storageKey) private var currencyCode = Currency.defaultCode

    private var money: DisplayMoney { DisplayMoney(code: currencyCode) }

    /// How long the digits take to roll to a new balance.
    private let balanceRollDuration = 0.8

    var body: some View {
        // Both are in place, so the note and the balance fade into each other and the balance rolls up from zero once it is known.
        ZStack {
            balance
                .opacity(isUnknown ? 0 : 1)
                .accessibilityHidden(isUnknown)
            unknownNote
                .opacity(isUnknown ? 1 : 0)
                .accessibilityHidden(!isUnknown)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, UISettings.spacingLarge)
        .frame(maxWidth: .infinity, alignment: .center)
        .opacity(isRevealed ? 1 : 0)
        .animation(.smooth(duration: balanceRollDuration), value: isUnknown)
    }

    private var balance: some View {
        VStack(alignment: .center, spacing: 2) {
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text("\(Text(currencySymbol).foregroundStyle(.white.opacity(colorScheme.amountSymbolOpacity)))\(Text(wholeUnits).foregroundStyle(.white.opacity(colorScheme.amountDigitsOpacity)))")
                    .appFont(.xl, weight: .light)
                    .tracking(-3)
                    .contentTransition(.numericText(value: balanceValue))
                // A currency without decimals (the yen) has no cents to show.
                if money.currency.fractionDigits > 0 {
                    Text(cents)
                        .appFont(.large, weight: .medium)
                        .opacity(colorScheme.amountSymbolOpacity)
                        .contentTransition(.numericText(value: balanceValue))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // Whatever changes the balance (a refresh finding a new price or a payment, the currency) rolls the digits to the new
            // amount, as the settle after a refresh does.
            .animation(.smooth(duration: balanceRollDuration), value: balanceValue)

            Text(wallet.formattedBTC)
                .appFont(.medium)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .opacity(0.7)
        }
        .accessibilityElement(children: .combine)
    }

    /// Said in the balance's place while the wallet couldn't be synced: nothing is known of what it holds, so no amount is shown.
    private var unknownNote: some View {
        Text("Your balance will show up soon. Pull down to refresh.")
            .appFont(.regular)
            .lineHeight(.multiple(factor: 1.1))
            .multilineTextAlignment(.center)
            .opacity(0.5)
            .padding(.horizontal, UISettings.sizeMedium)
            .frame(maxWidth: .infinity)
    }

    private var currencySymbol: String {
        money.currency.symbol
    }

    /// The balance as a number for the numeric text transition, which animates between values.
    private var balanceValue: Double {
        isRevealed ? NSDecimalNumber(decimal: money.amount(wallet.balanceUSD)).doubleValue : 0
    }

    /// The whole-unit digits without the currency symbol, e.g. "12,708".
    private var wholeUnits: String {
        let digits = money.wholeAndFraction(wallet.balanceUSD).whole.formatted(.number.locale(.enUS))
        // Hidden, every digit is a zero but there are as many as in the real balance. The balance is centred, so
        // fewer digits would make it grow as they count up, and push the currency symbol to the left.
        return isRevealed ? digits : String(digits.map { $0.isNumber ? "0" : $0 })
    }

    /// The cents portion of the balance, e.g. ".48".
    private var cents: String {
        "." + String(format: "%0\(money.currency.fractionDigits)d", isRevealed ? money.wholeAndFraction(wallet.balanceUSD).fraction : 0)
    }
}
