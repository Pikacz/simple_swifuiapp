// Random utilities that are quite small and there is no point of creating separate file
// for each of them.
// * WeakReference - self explanatory
// * DataValidity - helper structure for adding delay between server calls

import Foundation


nonisolated private func isMainThread() -> Bool {
    return Thread.isMainThread
}

nonisolated func performOnBackground<T>(work: @Sendable @escaping () async -> T) async -> T {
    guard isMainThread() else {
        return await work()
    }
    
    return await withUnsafeContinuation {
        (continuation: UnsafeContinuation<T, Never>) in
        DispatchQueue.global().async {
            Task {
                continuation.resume(returning: await work())
            }
        }
    }
}

nonisolated func performOnBackground<T>(work: @Sendable @escaping () -> T) async -> T {
    guard isMainThread() else {
        return work()
    }
    
    return await withUnsafeContinuation {
        (continuation: UnsafeContinuation<T, Never>) in
        DispatchQueue.global().async {
            Task {
                continuation.resume(returning: work())
            }
        }
    }
}

nonisolated struct WeakReference<T: AnyObject> {
    weak var value: T?
    
    nonisolated init(value: T?) {
        self.value = value
    }
}

private let nullObject = NSObject()

extension ObjectIdentifier {
    init(_ x: AnyObject?) {
        self.init(x ?? nullObject)
    }
}

extension TimeInterval {
    @inline(__always)
    static func days(_ days: Double) -> TimeInterval {
        return days * 24.0 * 60.0 * 60.0
    }
    
    @inline(__always)
    static func hours(_ hours: Double) -> TimeInterval {
        return hours * 60.0 * 60.0
    }
    
    @inline(__always)
    static func minutes(_ minutes: Double) -> TimeInterval {
        return minutes * 60.0
    }
}


// Since we commonly use pattern
// while true {
//     downloadIfNeeded()
//     sleep(1)
// }
// We need to add sensible delays between failed downloads so we would not DDoS server
// This struct implements that delay
struct DataValidity {
    let minimalCacheAge: TimeInterval
    private var errorsCount: Int = 0
    private(set) var validUntil: TimeInterval = 0.0
    
    nonisolated init(minimalCacheAge: TimeInterval = 0.0) {
        self.minimalCacheAge = minimalCacheAge
    }
    
    mutating func markSuccess(referenceTime: TimeInterval, cacheAge: TimeInterval) {
        errorsCount = 0
        validUntil = referenceTime + max(cacheAge, minimalCacheAge)
    }
    
    mutating func markConnectionError(referenceTime: TimeInterval) {
        errorsCount += 1
        validUntil = referenceTime + Self.delayForErrors(errors: errorsCount)
    }
    
    mutating func markServerError(referenceTime: TimeInterval) {
        errorsCount = max(errorsCount + 1, 5)
        validUntil = referenceTime + Self.delayForErrors(errors: errorsCount)
    }
    
    mutating func reset() {
        errorsCount = 0
        validUntil = 0
    }
    
    private static func delayForErrors(errors: Int) -> TimeInterval {
        let baseDelay = switch (errors) {
        case  1:       1.0
        case  2:       2.0
        case  3:       5.0
        case  4:      15.0
        case  5:      30.0
        case  6:      60.0
        case  7:  2 * 60.0
        case  8:  5 * 60.0
        case  9: 15 * 60.0
        case 10: 30 * 60.0
        default: 60 * 60.0
        }
        return (baseDelay + Double.random(in: 0.0 ... baseDelay)) / 2.0
    }
}
