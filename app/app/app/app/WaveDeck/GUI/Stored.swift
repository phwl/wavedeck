// GUI LAYER
//
// Settings and small records kept between launches, in UserDefaults.
// Simple values (Bool, Int, Double, String) are stored directly; records are stored as JSON.

import Foundation

enum Stored {

    /// The saved value for `key`, or `fallback` if nothing of that type is saved.
    static func value<T>(_ key: String, default fallback: T) -> T {
        UserDefaults.standard.object(forKey: key) as? T ?? fallback
    }

    static func set(_ value: Any?, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
    }

    /// A record saved with `encode`, or nil if there is none (or it no longer decodes).
    static func decoded<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func encode<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

/// A value shared between the main thread and an audio thread.
final class Locked<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value

    init(_ value: Value) { stored = value }

    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }

    /// Changes the value in place, under the lock.
    func update(_ change: (inout Value) -> Void) {
        lock.lock(); change(&stored); lock.unlock()
    }
}
