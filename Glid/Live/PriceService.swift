//
//  PriceService.swift
//  Glid
//

import Foundation

/// The price of a bitcoin in each currency `Currency.supportedCodes` lists, from mempool.space (the same service as the chain
/// data, so no other one sees the user), and from the community mempool server that is the chain data's third if mempool.space can't
/// be reached: it gives the same prices. The last prices fetched are kept, so there are some to show offline.
nonisolated enum PriceService {
    private static let cacheKey = "lastBTCPrices"
    /// Asked in this order. Always the Bitcoin network's servers: the prices are the real ones on every network.
    static let servers = ["https://mempool.space/api", "https://mempool.emzy.de/api"]

    /// The prices now, by currency code. Throws when no service can be reached, answers with something else, or has no
    /// dollar price (the others are worked out from it).
    static func fetchPrices() async throws -> [String: Decimal] {
        try await firstAnswer { try await fetchPrices(from: $0) }
    }

    /// Tries each server in turn and gives the first answer; the last error when none gives one. A cancelled request isn't tried again.
    private static func firstAnswer<T>(_ ask: (String) async throws -> T) async throws -> T {
        var lastError: Error = URLError(.cannotConnectToHost)
        for server in servers {
            do {
                return try await ask(server)
            } catch {
                if (error as? URLError)?.code == .cancelled || error is CancellationError { throw error }
                lastError = error
            }
        }
        throw lastError
    }

    private static func fetchPrices(from server: String) async throws -> [String: Decimal] {
        let url = URL(string: server + "/v1/prices")!
        let (data, _) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8))
        guard let answer = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.badServerResponse)
        }
        let prices = supportedPrices(in: answer)
        guard prices["USD"] != nil else { throw URLError(.badServerResponse) }
        UserDefaults.standard.set(prices.mapValues { NSDecimalNumber(decimal: $0).doubleValue }, forKey: cacheKey)
        return prices
    }

    /// The price of a bitcoin in each supported currency at `date`, the nearest hour before it. Throws when the service can't be
    /// reached or has none for then.
    ///
    /// TODO: Read these from a server of our own: a request per transaction to a public server doesn't hold up with many users,
    /// and it tells that server when a person's payments happened. See `docs/KEY-HANDLING.md` (Network).
    static func prices(at date: Date) async throws -> [String: Decimal] {
        try await firstAnswer { try await prices(at: date, from: $0) }
    }

    private static func prices(at date: Date, from server: String) async throws -> [String: Decimal] {
        // Always the Bitcoin network's prices: the service has none for a test network, and a signet coin has no value of its own
        // (the current price is the real one too).
        var components = URLComponents(string: server + "/v1/historical-price")!
        components.queryItems = [URLQueryItem(name: "timestamp", value: String(Int(date.timeIntervalSince1970)))]
        let (data, _) = try await URLSession.shared.data(for: URLRequest(url: components.url!, timeoutInterval: 8))
        guard let answer = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nearest = (answer["prices"] as? [[String: Any]])?.first else {
            throw URLError(.badServerResponse)
        }
        let prices = supportedPrices(in: nearest)
        guard prices["USD"] != nil else { throw URLError(.badServerResponse) }
        return prices
    }

    /// The prices for the supported currencies in a service's answer, which also has other things (the time).
    private static func supportedPrices(in answer: [String: Any]) -> [String: Decimal] {
        var prices: [String: Decimal] = [:]
        for code in Currency.supportedCodes {
            if let value = answer[code] as? NSNumber, value.doubleValue > 0 { prices[code] = Decimal(value.doubleValue) }
        }
        return prices
    }

    /// The last prices fetched, or nil if there never were any.
    static var lastKnownPrices: [String: Decimal]? {
        if let stored = UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Double], stored["USD"] != nil {
            return stored.mapValues { Decimal($0) }
        }
        // Before there were several, only the dollar price was kept.
        let dollars = UserDefaults.standard.double(forKey: "lastUSDPerBTC")
        return dollars > 0 ? ["USD": Decimal(dollars)] : nil
    }
}
