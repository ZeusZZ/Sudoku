//
//  UserDefaults+Extension.swift
//  AIKeyboard
//
//  Created by zZ on 2/5/25.
//

import Foundation

extension UserDefaults {
    class var group: UserDefaults {
        UserDefaults.standard
    }
}

@propertyWrapper
struct UserDefault<T: Codable> {
    let key: String
    let defaultValue: T
    
    init(_ key: String, defaultValue: T) {
        self.key = key
        self.defaultValue = defaultValue
    }
    
    var wrappedValue: T {
        get {
            guard let data = UserDefaults.group.data(forKey: key) else {
                return defaultValue
            }
            
            let decoder = JSONDecoder()
            do {
                let wrapped = try decoder.decode(WrappedCodable<T>.self, from: data)
                return wrapped.value
            } catch {
                NSLog("Error decoding value for key \(key): \(error)")
                return defaultValue
            }
        }
        set {
            let encoder = JSONEncoder()
            do {
                let wrapped = WrappedCodable(value: newValue)
                let data = try encoder.encode(wrapped)
                UserDefaults.group.set(data, forKey: key)
            } catch {
                NSLog("Error encoding value for key \(key): \(error)")
            }
        }
    }
}

// 辅助结构体用于包装 Codable 值
private struct WrappedCodable<T: Codable>: Codable {
    let value: T
}

// 为可选类型提供特殊实现
extension UserDefault where T: ExpressibleByNilLiteral {
    init(_ key: String) {
        self.init(key, defaultValue: nil)
    }
}
