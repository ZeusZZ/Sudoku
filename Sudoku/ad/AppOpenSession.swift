import Foundation

/// A foreground visit owns one opportunity. A network response only fills the cache.
struct AppOpenSession<Ad> {
    static var launchLimit: TimeInterval { 3 }
    private enum Phase {
        case initial, launching(until: TimeInterval), foreground, background(skip: Bool)
    }

    private var phase: Phase = .initial
    private var lastClick: TimeInterval?
    private var cache: (ad: Ad, loaded: TimeInterval)?
    private(set) var isLoading = false

    enum Visit { case cold, resume, skip }

    mutating func activate(at now: TimeInterval) -> Visit? {
        switch phase {
        case .initial:
            phase = .launching(until: now + Self.launchLimit)
            return .cold
        case .background(let skip):
            phase = .foreground
            return skip ? .skip : .resume
        case .launching, .foreground:
            return nil
        }
    }

    @discardableResult
    mutating func background(blocked: Bool, at now: TimeInterval) -> Bool {
        // A background launch has not had its first active scene yet.
        switch phase {
        case .initial, .background: return false
        case .launching, .foreground: break
        }
        let clicked = lastClick.map { now - $0 <= 5 } ?? false
        phase = .background(skip: blocked || clicked)
        lastClick = nil
        return true
    }

    mutating func recordClick(at now: TimeInterval) {
        if case .background = phase {
            phase = .background(skip: true)
        } else {
            lastClick = now
        }
    }

    /// Finishes the cold visit even on timeout, consent UI or a failed load.
    mutating func endLaunch(at now: TimeInterval) -> Bool {
        guard case .launching(let deadline) = phase else { return false }
        phase = .foreground
        return now < deadline
    }

    mutating func beginLoad(at now: TimeInterval) -> Bool {
        expire(at: now)
        guard cache == nil, !isLoading else { return false }
        isLoading = true
        return true
    }

    mutating func finishLoad(_ ad: Ad?, at now: TimeInterval) {
        isLoading = false
        cache = ad.map { ($0, now) }
    }

    mutating func take(at now: TimeInterval) -> Ad? {
        expire(at: now)
        defer { cache = nil }
        return cache?.ad
    }

    private mutating func expire(at now: TimeInterval) {
        if let loaded = cache?.loaded, now < loaded || now - loaded >= 4 * 3600 {
            cache = nil
        }
    }
}
