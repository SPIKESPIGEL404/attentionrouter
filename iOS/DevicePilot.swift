#if DEBUG && canImport(ScreenCaptureKit)
import Foundation
import Network
import Observation

/// One developer-launched test over USB. No LAN listener or provider credentials.
@MainActor @Observable
final class DevicePilot {
    static let goal = Commitment(goal: "我在练习读时间。允许使用时钟；只要看到我在用系统计算器，就请用中文提醒我回到时钟。",
                                 exceptions: "切换应用时和主屏幕上不要提醒。")
    private(set) var ready = false
    private(set) var message = "Connecting to the Mac over USB…"
    var disconnected: (() -> Void)?
    private var listener: NWListener?
    private var connection: NWConnection?
    private var pending: CheckedContinuation<Proposal, Error>?
    private var number = 0
    private var input = Data()
    private var timeout: Task<Void, Never>?
    private let port: NWEndpoint.Port
    private let token: String

    init?() {
        guard let value = ProcessInfo.processInfo.environment["OPENNAG_USB"] else { return nil }
        let fields = value.split(separator: ":")
        guard fields.count == 2, let port = NWEndpoint.Port(String(fields[0])),
              fields[1].utf8.count == 128 else { return nil }
        self.port = port
        token = String(fields[1])
    }

    func listen() {
        guard listener == nil, connection == nil else { return }
        do {
            let params = NWParameters.tcp
            params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: port)
            let server = try NWListener(using: params)
            listener = server
            server.newConnectionHandler = { [weak self] peer in
                Task { @MainActor in self?.accept(peer) }
            }
            server.stateUpdateHandler = { [weak self] state in
                if case .failed = state { Task { @MainActor in self?.close() } }
            }
            server.start(queue: .main)
            timeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                self?.close()
            }
        } catch { close() }
    }

    private func accept(_ peer: NWConnection) {
        guard listener != nil, connection == nil else { peer.cancel(); return }
        listener?.cancel()
        listener = nil
        connection = peer
        peer.start(queue: .main)
        peer.receive(minimumIncompleteLength: 64, maximumLength: 64) { [weak self] data, _, _, _ in
            Task { @MainActor [weak self] in
                guard let self, connection === peer else { return }
                guard data == Data(token.prefix(64).utf8) else { close(); return }
                timeout?.cancel()
                send(Data(token.suffix(64).utf8))
                ready = true
                message = "USB connected · GPT-6.1 Sol"
                receive()
            }
        }
    }

    private func send(_ data: Data) {
        connection?.send(content: data, completion: .contentProcessed { [weak self] error in
            if error != nil { Task { @MainActor in self?.close() } }
        })
    }

    private func receive() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, done, error in
            Task { @MainActor [weak self] in
                guard let self, ready else { return }
                if let data { input.append(data) }
                guard input.count <= 65536 else { close(); return }
                while let end = input.firstIndex(of: 10) {
                    let parts = input[..<end].split(separator: 32, maxSplits: 1)
                    input.removeSubrange(...end)
                    guard parts.count == 2, String(decoding: parts[0], as: UTF8.self) == String(number) else { continue }
                    resolve(Result { try VisionClient.parseProposal(Data(parts[1])) })
                }
                if done || error != nil { close() } else { receive() }
            }
        }
    }

    func review(_ review: Review) async throws -> Proposal {
        try Task.checkCancellation()
        guard ready, pending == nil, number < 8, review.commitment == Self.goal,
              let body = try VisionClient(apiKey: "pilot").makeRequest(review).httpBody else {
            throw VisionError.network
        }
        number += 1
        let id = number
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending = continuation
                send(Data("\(id) ".utf8) + body + Data([10]))
                timeout = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(18)) } catch { return }
                    self?.resolve(.failure(VisionError.timedOut))
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                if self?.number == id { self?.resolve(.failure(CancellationError())) }
            }
        }
    }

    private func resolve(_ result: Result<Proposal, Error>) {
        timeout?.cancel()
        pending?.resume(with: result)
        pending = nil
    }

    func report(_ counters: [String: Int], final: Bool = false) {
        guard ready, let data = try? JSONEncoder().encode(counters) else { return }
        if final {
            disconnected = nil
            ready = false
            message = "Test ended · relaunch from the Mac for another run."
            resolve(.failure(CancellationError()))
            connection?.send(content: Data("stats ".utf8) + data + Data([10]),
                             completion: .contentProcessed { [weak self] _ in
                Task { @MainActor in self?.close() }
            })
        } else {
            send(Data("stats ".utf8) + data + Data([10]))
        }
    }

    private func close() {
        if disconnected != nil || number == 0 { message = "USB disconnected · restart the test from the Mac." }
        ready = false
        listener?.cancel()
        listener = nil
        connection?.cancel()
        connection = nil
        resolve(.failure(VisionError.network))
        let callback = disconnected
        disconnected = nil
        callback?()
    }
}
#endif
