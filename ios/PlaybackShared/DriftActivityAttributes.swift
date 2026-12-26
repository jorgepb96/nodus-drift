// SPDX-License-Identifier: MIT
import ActivityKit
import Foundation

struct DriftActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let title: String
        let playing: Bool
        let sleepDeadline: Date?
    }
}
