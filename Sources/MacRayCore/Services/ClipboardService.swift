import AppKit
import Foundation

public struct PasteboardItemSnapshot: Equatable, Sendable {
    public let representations: [String: Data]

    public init(representations: [String: Data]) {
        self.representations = representations
    }
}

public struct PasteboardSnapshot: Equatable, Sendable {
    public let items: [PasteboardItemSnapshot]
    public let changeCount: Int

    public init(items: [PasteboardItemSnapshot], changeCount: Int) {
        self.items = items
        self.changeCount = changeCount
    }
}

public protocol PasteboardBackend: Sendable {
    func snapshot() async -> PasteboardSnapshot
    func restore(_ snapshot: PasteboardSnapshot) async
    func readPlainText() async -> String?
    func writePlainText(_ text: String) async -> Int
    func currentChangeCount() async -> Int
}

/// Live macOS `NSPasteboard.general` backend preserving ALL pasteboard items and representation types.
public final class SystemPasteboardBackend: PasteboardBackend {
    public init() {}

    @MainActor
    public func snapshot() async -> PasteboardSnapshot {
        let pb = NSPasteboard.general
        let items: [PasteboardItemSnapshot] = (pb.pasteboardItems ?? []).map { item in
            var reps: [String: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    reps[type.rawValue] = data
                }
            }
            return PasteboardItemSnapshot(representations: reps)
        }
        return PasteboardSnapshot(items: items, changeCount: pb.changeCount)
    }

    @MainActor
    public func restore(_ snapshot: PasteboardSnapshot) async {
        let pb = NSPasteboard.general
        pb.clearContents()
        guard !snapshot.items.isEmpty else { return }

        let nsItems: [NSPasteboardItem] = snapshot.items.compactMap { itemSnap in
            guard !itemSnap.representations.isEmpty else { return nil }
            let item = NSPasteboardItem()
            for (rawType, data) in itemSnap.representations {
                item.setData(data, forType: NSPasteboard.PasteboardType(rawType))
            }
            return item
        }
        if !nsItems.isEmpty {
            pb.writeObjects(nsItems)
        }
    }

    @MainActor
    public func readPlainText() async -> String? {
        NSPasteboard.general.string(forType: .string)
    }

    @MainActor
    public func writePlainText(_ text: String) async -> Int {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        return pb.changeCount
    }

    @MainActor
    public func currentChangeCount() async -> Int {
        NSPasteboard.general.changeCount
    }
}

/// Actor-isolated safe clipboard service.
/// Snapshots all pasteboard items before temporary copy/paste operations and restores them cleanly afterward.
public actor ClipboardService {
    private let backend: any PasteboardBackend

    public init(backend: any PasteboardBackend = SystemPasteboardBackend()) {
        self.backend = backend
    }

    public func copyPlainText(_ text: String) async {
        _ = await backend.writePlainText(text)
    }

    /// Executes an operation that temporarily uses the clipboard (e.g. copy selection / paste replacement),
    /// then restores the exact prior clipboard snapshot unless the user modified the clipboard externally.
    public func withPreservedClipboard<T: Sendable>(
        restoreDelayNanoseconds: UInt64 = 90_000_000,
        operation: @Sendable (_ backend: any PasteboardBackend) async throws -> T
    ) async rethrows -> T {
        let originalSnapshot = await backend.snapshot()
        var expectedChangeCountAfterOp: Int?

        do {
            let result = try await operation(backend)
            expectedChangeCountAfterOp = await backend.currentChangeCount()
            if restoreDelayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: restoreDelayNanoseconds)
            }
            let currentNow = await backend.currentChangeCount()
            if expectedChangeCountAfterOp == currentNow {
                await backend.restore(originalSnapshot)
            }
            return result
        } catch {
            await backend.restore(originalSnapshot)
            throw error
        }
    }
}
