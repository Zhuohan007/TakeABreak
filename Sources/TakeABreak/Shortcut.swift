import AppKit

enum LockShortcut {
    static let name = "TakeABreak Lock"

    static func installed() async -> Bool {
        guard let listing = await execute(["list"]) else { return false }
        return listing.components(separatedBy: .newlines).contains(name)
    }

    static func run() async -> Bool {
        await execute(["run", name]) != nil
    }

    // Read on a worker thread so even a large Shortcuts library cannot fill the
    // pipe and deadlock the UI. Bound requests when the system asks for input.
    private static func execute(_ arguments: [String]) async -> String? {
        await Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = arguments
            let output = Pipe()
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            do { try process.run() } catch { return nil }
            let timeout = DispatchWorkItem { if process.isRunning { process.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 15, execute: timeout)
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            timeout.cancel()
            return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
        }.value
    }
}
