import Foundation
import SwarmCore

/// Reads token counts and in-memory session context from transcripts on a background queue,
/// and runs process scans off the main thread.
final class TokenWorker: @unchecked Sendable {
    struct Saved: Codable {
        var ledger: TokenLedger
        var reader: TokenReader.State
    }

    private struct ContextStamp: Equatable {
        var path: String
        var size: UInt64
        var mtime: TimeInterval
    }

    private let queue = DispatchQueue(label: "org.tajioui.swarm.tokens", qos: .utility)
    private let scanQueue = DispatchQueue(label: "org.tajioui.swarm.scan", qos: .utility)
    private let reader = TokenReader()
    private var contextCache: [String: (stamp: ContextStamp, context: SessionContext?)] = [:]
    private var busy = false
    private var scanBusy = false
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

    /// Reads what the sessions' transcripts gained (tokens + in-memory context); skipped while the previous read runs.
    func read(_ records: [SessionRecord], done: @escaping @MainActor ([TokenEntry], [String: SessionContext]) -> Void) {
        guard !busy else { return }
        busy = true
        queue.async { [self] in
            let entries = records.flatMap { reader.read($0) }
            var contexts: [String: SessionContext] = [:]
            let liveKeys = Set(records.map(\.key))
            contextCache = contextCache.filter { liveKeys.contains($0.key) }

            for r in records {
                guard let path = r.transcriptPath,
                      let attrs = try? FileManager.default.attributesOfItem(atPath: path),
                      let size = (attrs[.size] as? NSNumber)?.uint64Value,
                      let mtime = (attrs[.modificationDate] as? Date)?.timeIntervalSince1970 else { continue }
                let stamp = ContextStamp(path: path, size: size, mtime: mtime)
                if let cached = contextCache[r.key], cached.stamp == stamp {
                    if let ctx = cached.context { contexts[r.key] = ctx }
                } else {
                    let ctx = SessionContext.read(from: r)
                    contextCache[r.key] = (stamp, ctx)
                    if let ctx { contexts[r.key] = ctx }
                }
            }

            DispatchQueue.main.async {
                self.busy = false
                MainActor.assumeIsolated { done(entries, contexts) }
            }
        }
    }

    /// Runs process scanning on a background queue so `proc_listallpids` never stalls the UI.
    func scanAgents(done: @escaping @MainActor ([AgentProcess]) -> Void) {
        guard !scanBusy else { return }
        scanBusy = true
        scanQueue.async {
            let found = ProcessScan.agents()
            DispatchQueue.main.async {
                self.scanBusy = false
                MainActor.assumeIsolated { done(found) }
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
