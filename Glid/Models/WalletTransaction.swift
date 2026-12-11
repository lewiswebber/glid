//
//  WalletTransaction.swift
//  Glid
//
//  Created by Lewis Webber on 25/10/2026.
//

import Foundation

/// A single entry in the wallet's transaction history.
struct WalletTransaction: Identifiable, Decodable {
    enum Kind: String, Decodable {
        case sent
        case received

        /// The icon shown before the amount, in the asset catalog's `Icons` folder.
        var iconName: String {
            switch self {
            case .sent: "minus_s"
            case .received: "plus_s"
            }
        }

        /// The icon shown before the big amount, in the details.
        var largeIconName: String {
            switch self {
            case .sent: "minus"
            case .received: "plus"
            }
        }
    }

    /// Where the transaction is in its life. A payment is not instant: it is signed and broadcast, then waits in the
    /// network's mempool until a miner includes it in a block.
    enum Status: String, Decodable {
        /// Broadcast (or being broadcast) but not yet in a block: unconfirmed. It can still fail or be replaced.
        case pending
        /// In a block. The normal, settled state.
        case completed
        /// It never went through: the network rejected it (e.g. the fee was too low or the coins were already
        /// spent), it was dropped from the mempool after waiting too long, or it was replaced (RBF). The funds are
        /// still in the wallet. Only sent transactions fail: an incoming one is just pending until it confirms.
        case failed
    }

    let id: String
    let kind: Kind
    /// The name of the saved contact it was with. `nil` when it was with an address that isn't saved: see `address`.
    let counterparty: String?
    /// The bitcoin address it was with, when that isn't a saved contact.
    let address: String?
    let date: Date
    let amountUSD: Decimal
    let status: Status
    /// What the chain says about it, for a real wallet's transaction. `nil` for the mock's, which the details sheet fills
    /// with placeholders.
    let chain: ChainDetails?
    /// The price of a bitcoin in each supported currency when it happened, by code, so the amount is shown at its worth then.
    /// Nil until it has been fetched (a moment after the transaction is first seen), and for the mock's, which are shown at
    /// today's prices.
    var pricesAtTime: [String: Decimal]?

    /// The transactions the history shows: those after `cutoff` (`PriceHistory.cutoff`, the last 6 months), and any that is pending
    /// whatever its date.
    static func inHistory(_ transactions: [WalletTransaction], after cutoff: Date) -> [WalletTransaction] {
        transactions.filter { $0.status == .pending || $0.date > cutoff }
    }

    /// Whether the price at the time is still to come, so the amount shown is at today's price for now. Only for a real
    /// transaction in the part of the history that is priced (`PriceHistory.cutoff`).
    var isAwaitingPrice: Bool {
        chain != nil && pricesAtTime == nil && date > PriceHistory.cutoff
    }

    /// The parts of a real transaction the history itself doesn't show.
    struct ChainDetails {
        let amountBTC: Decimal
        /// What the sender paid the network. Only for a payment sent: the sender pays it.
        let feeBTC: Decimal?
        let feeUSD: Decimal?
        let txid: String
    }

    init(
        id: String,
        kind: Kind,
        counterparty: String? = nil,
        address: String? = nil,
        date: Date,
        amountUSD: Decimal,
        status: Status,
        chain: ChainDetails? = nil
    ) {
        self.id = id
        self.kind = kind
        self.counterparty = counterparty
        self.address = address
        self.date = date
        self.amountUSD = amountUSD
        self.status = status
        self.chain = chain
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, counterparty, address, date, amountUSD, status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        kind = try container.decode(Kind.self, forKey: .kind)
        let name = try container.decodeIfPresent(String.self, forKey: .counterparty)
        let typedAddress = try container.decodeIfPresent(String.self, forKey: .address)
        // Only the mock's sample history is decoded. One that names a mock contact takes its address, so it follows the contact as a real
        // payment does, and keeps its history when the contact is renamed.
        if let name, let known = MockContacts.address(ofName: name) {
            counterparty = nil
            address = known
        } else {
            counterparty = name
            address = typedAddress
        }
        guard counterparty != nil || address != nil else {
            throw DecodingError.dataCorruptedError(
                forKey: .counterparty, in: container, debugDescription: "A transaction needs a counterparty or an address"
            )
        }
        date = try container.decode(Date.self, forKey: .date)
        amountUSD = try container.decode(Decimal.self, forKey: .amountUSD)
        // Transactions without a status are settled ones.
        status = try container.decodeIfPresent(Status.self, forKey: .status) ?? .completed
        chain = nil
    }

    /// Who it was with, for the history: the contact's name, or the address shortened. Empty when it isn't known (a real payment
    /// received doesn't say who sent it).
    var displayName: String {
        counterparty ?? address?.abbreviated(prefix: 4, suffix: 4) ?? ""
    }

    /// The label shown before the counterparty, e.g. "Sent:" or "Sending...".
    var label: String {
        switch (kind, status) {
        case (.sent, .completed): "Sent:"
        case (.sent, .pending): "Sending..."
        case (.sent, .failed): "Failed:"
        case (.received, .completed): "Received:"
        case (.received, .pending): "Receiving..."
        // Not expected (see `Status.failed`), but shown as a failure if it ever happens.
        case (.received, .failed): "Failed:"
        }
    }

    /// What the transaction is, as a heading for the details: "Sent", "Sending...", "Receiving..." or "Failed".
    var headline: String {
        switch (kind, status) {
        case (.sent, .completed): "Sent"
        case (.sent, .pending): "Sending..."
        case (.received, .completed): "Received"
        case (.received, .pending): "Receiving..."
        case (_, .failed): "Failed"
        }
    }

    /// How visible the row and the details are: faded while the transaction hasn't settled, or never did.
    var displayOpacity: Double { status == .completed ? 1 : 0.5 }

    // MARK: - Details (temporary: mock)

    // The history doesn't carry these yet, so the details sheet is given placeholders (the price and the fee are the send
    // flow's mocks). They go when the transactions come from the chain.

    /// What the amount is in bitcoin, at the mock price.
    var amountBTC: Decimal {
        if let chain { return chain.amountBTC }
        return SendQuote.rounded(amountUSD / SendQuote.mockUSDPerBTC, places: 6)
    }

    /// The network fee in bitcoin. Only a payment sent pays one: the sender does.
    var feeBTC: Decimal? {
        if let chain { return chain.feeBTC }
        return kind == .sent ? SendQuote.rounded(SendQuote.networkFeeBTC, places: 6) : nil
    }

    var feeUSD: Decimal? {
        if let chain { return chain.feeUSD }
        return feeBTC.map { SendQuote.rounded($0 * SendQuote.mockUSDPerBTC, places: 2) }
    }

    /// 64 hex digits picked by a hash of `id`, so they don't change between launches.
    var transactionID: String {
        if let chain { return chain.txid }
        let digits = Array("0123456789abcdef")
        var state: UInt64 = 5381
        for byte in id.utf8 { state = state &* 33 &+ UInt64(byte) }
        return String((0..<64).map { _ in
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return digits[Int(state >> 33) % digits.count]
        })
    }
}
