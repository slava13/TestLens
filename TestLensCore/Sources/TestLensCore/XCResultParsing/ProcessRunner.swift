import Foundation

public struct ProcessResult: Sendable, Equatable {
    public let standardOutput: Data
    public let standardError: Data
    public let exitCode: Int32

    public init(standardOutput: Data, standardError: Data, exitCode: Int32) {
        self.standardOutput = standardOutput
        self.standardError = standardError
        self.exitCode = exitCode
    }
}

public protocol ProcessRunning: Sendable {
    func run(executableURL: URL, arguments: [String]) async throws -> ProcessResult
}

public struct FoundationProcessRunner: ProcessRunning {
    public init() {}

    public func run(executableURL: URL, arguments: [String]) async throws -> ProcessResult {
        let processState = RunningProcessState()

        return try await withTaskCancellationHandler {
            try Task.checkCancellation()

            return try await withCheckedThrowingContinuation { continuation in
                let process = Process()
                let standardOutput = Pipe()
                let standardError = Pipe()
                let outputBuffer = LockedDataBuffer()
                let errorBuffer = LockedDataBuffer()

                process.executableURL = executableURL
                process.arguments = arguments
                process.standardOutput = standardOutput
                process.standardError = standardError

                standardOutput.fileHandleForReading.readabilityHandler = { handle in
                    outputBuffer.append(handle.availableData)
                }
                standardError.fileHandleForReading.readabilityHandler = { handle in
                    errorBuffer.append(handle.availableData)
                }

                process.terminationHandler = { finishedProcess in
                    standardOutput.fileHandleForReading.readabilityHandler = nil
                    standardError.fileHandleForReading.readabilityHandler = nil
                    outputBuffer.append(standardOutput.fileHandleForReading.readDataToEndOfFile())
                    errorBuffer.append(standardError.fileHandleForReading.readDataToEndOfFile())
                    processState.clear()

                    continuation.resume(
                        returning: ProcessResult(
                            standardOutput: outputBuffer.data,
                            standardError: errorBuffer.data,
                            exitCode: finishedProcess.terminationStatus
                        )
                    )
                }

                processState.attach(process)

                do {
                    try process.run()
                    processState.didStart()
                } catch {
                    standardOutput.fileHandleForReading.readabilityHandler = nil
                    standardError.fileHandleForReading.readabilityHandler = nil
                    processState.clear()
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            processState.cancel()
        }
    }
}

private final class LockedDataBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()

    func append(_ data: Data) {
        guard !data.isEmpty else { return }
        lock.lock()
        storage.append(data)
        lock.unlock()
    }

    var data: Data {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

private final class RunningProcessState: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var started = false
    private var isCancelled = false

    func attach(_ process: Process) {
        lock.lock()
        self.process = process
        lock.unlock()
    }

    func didStart() {
        lock.lock()
        started = true
        let shouldTerminate = isCancelled
        let process = self.process
        lock.unlock()

        if shouldTerminate {
            process?.terminate()
        }
    }

    func cancel() {
        lock.lock()
        isCancelled = true
        let process = started ? self.process : nil
        lock.unlock()
        process?.terminate()
    }

    func clear() {
        lock.lock()
        process = nil
        lock.unlock()
    }
}
