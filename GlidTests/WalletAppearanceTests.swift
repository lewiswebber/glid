//
//  WalletAppearanceTests.swift
//  GlidTests
//

import Foundation
import Testing
@testable import Glid

/// The wallet's look kept with its iCloud backup, by ids: how they are read back.
@MainActor
struct WalletAppearanceTests {
    @Test func theIdsOfAThemeAndVariantComeBackAsThem() throws {
        for theme in Theme.all {
            for variant in theme.variants {
                let look = WalletAppearance(themeID: theme.id, variantID: variant.id).resolved
                #expect(look.theme.id == theme.id && look.variant.id == variant.id)
            }
        }
    }

    @Test func anIdThisVersionDoesNotKnowGivesTheUsualLook() {
        let unknownTheme = WalletAppearance(themeID: "a-theme-from-the-future", variantID: "ember").resolved
        #expect(unknownTheme.theme.id == WalletAppearance.newWallet.themeID)
        #expect(unknownTheme.variant.id == WalletAppearance.newWallet.variantID)

        // A known theme with a variant it doesn't have gets its first.
        let theme = Theme.all[0]
        let unknownVariant = WalletAppearance(themeID: theme.id, variantID: "a-variant-from-the-future").resolved
        #expect(unknownVariant.theme.id == theme.id && unknownVariant.variant.id == theme.variants[0].id)
    }

    @Test func aRenamedThemeIsFoundUnderItsOldId() {
        let renamed = Theme(id: "new", name: "New", kind: .solid, variants: Theme.solid.variants, legacyIDs: ["old", "older"])
        let themes = [Theme.glow, renamed]
        #expect(Theme.matching(id: "new", in: themes)?.id == "new")
        #expect(Theme.matching(id: "old", in: themes)?.id == "new")
        #expect(Theme.matching(id: "older", in: themes)?.id == "new")
        #expect(Theme.matching(id: "glow", in: themes)?.id == "glow")
        #expect(Theme.matching(id: "unknown", in: themes) == nil)
    }

    @Test func noIdIsUsedByTwoThemes() {
        let ids = Theme.all.flatMap { [$0.id] + $0.legacyIDs }
        #expect(Set(ids).count == ids.count)
    }

    @Test func aNewWalletLooksTheWayANewWalletDoes() {
        let look = WalletAppearance.newWallet.resolved
        #expect(look.theme.id == Theme.solid.id && look.variant.id == ThemeVariant.sky.id)
    }
}
