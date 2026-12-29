import Foundation

struct Commitment: Codable, Equatable, Sendable {
    var goal: String
    var exceptions: String
}

struct Frame: Sendable {
    let timestamp: Date
    let jpeg: Data
    // Small grayscale sample for local scene-change checks. Never transmitted.
    let thumbnail: [UInt8]
}

struct SessionEvent: Encodable, Sendable {
    enum Kind: String, Encodable, Sendable {
        case delivered, notificationRequested, dismissed, reply
    }
    let kind: Kind
    let text: String
}

struct Review: Sendable {
    let commitment: Commitment
    let frames: [Frame]
    let events: [SessionEvent]
}

struct Proposal: Sendable, Equatable {
    enum Assessment: String, Sendable {
        case onGoal = "on_goal"
        case offGoal = "off_goal"
        case uncertain
    }
    enum Action: String, Sendable {
        case staySilent = "stay_silent"
        case ask, remind
    }
    let assessment: Assessment
    let action: Action
    let message: String?
}
