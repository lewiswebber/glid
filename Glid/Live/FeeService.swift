//
//  FeeService.swift
//  Glid
//

import Foundation

/// How soon a payment should arrive, which decides what it pays the network. The person never picks: it is set in the
/// developer settings for now.
nonisolated enum FeeSpeed {
    /// Likely in the next few blocks, about half an hour.
    case normal
    /// Likely in the next block, about ten minutes.
    case fast
}

/// What the network asks for a payment to be picked up in time. mempool.space and Blockstream are both asked, and the lower rate is used.
nonisolated enum FeeService {
    private struct MempoolRates: Decodable {
        let fastestFee: Double
        let halfHourFee: Double
    }

    private static let timeout: TimeInterval = 6

    /// The fee rate for `speed` on `network`, in satoshis per virtual byte, never less than 1. Every server is asked at once and the
    /// lowest answer is used, so one server asking for far too much (Blockstream's signet estimate did) can't make a payment cost more
    /// than it needs to; the ceiling still applies to what is left. Throws only when no server can be reached.
    static func satsPerVByte(speed: FeeSpeed, network: BitcoinNetwork) async throws -> UInt64 {
        let servers = feeServers(for: network)
        let answers = await withTaskGroup(of: Result<Double, Error>.self) { group in
            for server in servers {
                group.addTask {
                    do {
                        return .success(server.contains("mempool.space")
                            ? try await mempoolRate(server: server, speed: speed)
                            : try await blockstreamRate(server: server, speed: speed))
                    } catch {
                        return .failure(error)
                    }
                }
            }
            var all: [Result<Double, Error>] = []
            for await answer in group { all.append(answer) }
            return all
        }

        let rates = answers.compactMap { try? $0.get() }
        guard let rate = combined(rates, network: network) else {
            let failure = answers.compactMap { answer -> Error? in
                if case .failure(let error) = answer { error } else { nil }
            }.first
            throw failure ?? URLError(.cannotConnectToHost)
        }
        return rate
    }

    /// The rate to use from what the servers answered: the lowest one that makes sense (a rate that isn't a positive number is left
    /// out), rounded up to a whole satoshi per byte, at least 1 and at most the ceiling. Nil when none makes sense.
    static func combined(_ rates: [Double], network: BitcoinNetwork) -> UInt64? {
        guard let lowest = rates.filter({ $0.isFinite && $0 > 0 }).min() else { return nil }
        // Beyond what a UInt64 holds the ceiling is what is meant, and a conversion of it would trap.
        guard lowest < Double(ceiling(for: network)) else { return ceiling(for: network) }
        return max(UInt64(lowest.rounded(.up)), 1)
    }

    /// The highest rate ever used, whatever a server asks for: a bad estimate (Blockstream's signet one asked for fifty times what was
    /// needed) must not be able to take a wallet's money as fees. Real congestion has peaked at a few hundred sats per byte for hours,
    /// and a payment held back at the ceiling is only slow, and can be sped up. The test network never needs more.
    static func ceiling(for network: BitcoinNetwork) -> UInt64 {
        network == .bitcoin ? 500 : 100
    }

    /// The most a payment's fee may come to, in dollars, whatever the rate asks for. A fast fee is usually well under it; in a rush the rate is
    /// lowered so the payment costs this and no more, and waits a little longer, which is better than a fee of ten dollars. It is the app's
    /// to hold, not the person's, as a payment can't be sped up yet (that is for later).
    static let maxFeeUSD: Decimal = 1

    /// `maxFeeUSD` in satoshis at the price of a bitcoin in dollars, or nil when there is no price to go by (the ceiling still holds).
    static func maxFeeSats(usdPerBTC: Decimal) -> UInt64? {
        guard usdPerBTC > 0 else { return nil }
        let sats = NSDecimalNumber(decimal: maxFeeUSD / usdPerBTC * 100_000_000).doubleValue
        return sats.isFinite && sats >= 1 ? UInt64(sats) : 1
    }

    /// The rate to pay for a payment of `vbytes`: `rate`, or lower so the fee stays within `maxFeeSats`, but never below 1.
    static func cappedRate(_ rate: UInt64, vbytes: Double, maxFeeSats: UInt64?) -> UInt64 {
        guard let maxFeeSats, vbytes > 0, Double(rate) * vbytes > Double(maxFeeSats) else { return rate }
        return min(rate, max(1, UInt64(Double(maxFeeSats) / vbytes)))
    }

    /// The servers to ask, mempool.space first on every network (the order only matters for which error is reported). The chain data
    /// on signet is read from Blockstream first (it is faster there), but its signet fee estimates are not to be trusted: it asked for
    /// about 50 sats per byte when mempool.space and the blocks themselves asked for 1, which made a payment cost many times what it
    /// needed to. Asking both and taking the lower is what keeps that from costing money.
    private static func feeServers(for network: BitcoinNetwork) -> [String] {
        let urls = network.esploraURLs
        return urls.filter { $0.contains("mempool.space") } + urls.filter { !$0.contains("mempool.space") }
    }

    private static func mempoolRate(server: String, speed: FeeSpeed) async throws -> Double {
        let rates = try JSONDecoder().decode(MempoolRates.self, from: try await fetch(server + "/v1/fees/recommended"))
        return speed == .fast ? rates.fastestFee : rates.halfHourFee
    }

    /// Blockstream answers with the rate for each number of blocks a payment may wait: 1 for the next block, 3 for about half
    /// an hour.
    private static func blockstreamRate(server: String, speed: FeeSpeed) async throws -> Double {
        let rates = try JSONDecoder().decode([String: Double].self, from: try await fetch(server + "/fee-estimates"))
        guard let rate = rates[speed == .fast ? "1" : "3"] else { throw URLError(.badServerResponse) }
        return rate
    }

    private static func fetch(_ address: String) async throws -> Data {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: timeout))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// What a payment would pay in fees, worked out from the coins it would spend: each one it takes adds to its size, and so to the
/// fee. A wallet made of many small coins pays more than one with a single big one, and the screen says so before the payment is
/// built. The real fee is the built payment's.
nonisolated struct FeeEstimator: Sendable {
    /// The rate, in satoshis per virtual byte.
    let satsPerVByte: UInt64
    /// What each coin the wallet can spend holds, in satoshis, the largest first, as the payment would pick them.
    let coins: [UInt64]
    /// The most the fee may come to (`FeeService.maxFeeSats`), which lowers the rate of a big payment. Nil for no limit but the ceiling.
    var maxFeeSats: UInt64?

    /// The fee for a payment of `vbytes`, at the rate or lower if the fee would pass `maxFeeSats`.
    private func cappedFee(vbytes: UInt64) -> UInt64 {
        vbytes * FeeService.cappedRate(satsPerVByte, vbytes: Double(vbytes), maxFeeSats: maxFeeSats)
    }

    /// The sizes in virtual bytes of the parts of a payment from native SegWit coins: what is there whatever it spends, each coin it
    /// spends, and each output (the payment, and the change if there is any). One coin, the payment and the change come to 141.
    private static let overheadVBytes: UInt64 = 11
    private static let inputVBytes: UInt64 = 68
    private static let outputVBytes: UInt64 = 31

    /// The fee in BTC for sending `amountBTC`: the fewest coins that cover it and their fee. For everything the wallet has (`amountBTC`
    /// nil) it is every coin, and no change.
    func feeBTC(forAmountBTC amountBTC: Decimal?) -> Decimal {
        Decimal(feeSats(forAmountBTC: amountBTC)) / 100_000_000
    }

    private func feeSats(forAmountBTC amountBTC: Decimal?) -> UInt64 {
        guard let amountBTC else {
            let inputs = UInt64(max(coins.count, 1))
            return cappedFee(vbytes: Self.overheadVBytes + inputs * Self.inputVBytes + Self.outputVBytes)
        }
        let target = UInt64(truncating: NSDecimalNumber(decimal: max(amountBTC, 0) * 100_000_000))
        var inputs = 1
        while true {
            let fee = cappedFee(vbytes: Self.overheadVBytes + UInt64(inputs) * Self.inputVBytes + 2 * Self.outputVBytes)
            if inputs >= coins.count || coins.prefix(inputs).reduce(0, +) >= target + fee { return fee }
            inputs += 1
        }
    }
}
