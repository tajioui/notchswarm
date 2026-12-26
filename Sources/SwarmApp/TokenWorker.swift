import Foundation
import SwarmCore

/// Reads token counts from transcripts on a background queue and saves the ledger with the reader's positions.
final class TokenWorker: @unchecked Sendable {
    struct Saved: Codable {
        var ledger: TokenLedger
        var reader: TokenReader.State
    }

    private let queue = DispatchQueue(label: "org.tajioui.swarm.tokens", qos: .utility)
    private let reader = TokenReader()
    private var busy = false
    let file: URL

    init(file: URL) {
        self.file = file
    }

    /// The saved ledger; also restores where the reader stopped so nothing is counted twice.
    func load() -> TokenLedger {
        guard let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(Saved.self, from: data) else {
            return TokenLedger()
        }
        queue.sync { reader.state = saved.reader }
        return saved.ledger
    }

    /// Reads what the sessions' transcripts gained; skipped while the previous read is still running.
    func read(_ records: [SessionRecord], done: @escaping @MainActor ([TokenEntry]) -> Void) {
        guard !busy else { return }
        busy = true
        queue.async { [self] in
            let entries = records.flatMap { reader.read($0) }
            DispatchQueue.main.async {
                self.busy = false
                MainActor.assumeIsolated { done(entries) }
            }
        }
    }

    func save(_ ledger: TokenLedger, keeping records: [SessionRecord]) {
        queue.async { [self] in
            reader.forget(except: records)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            guard let data = try? encoder.encode(Saved(ledger: ledger, reader: reader.state)) else { return }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
    }

    /// Blocks until queued work (a final save) is written.
    func flush() { queue.sync {} }
}
