import Darwin
import Foundation

/// Runs one program to its end, with text on stdin and each line of stderr as it comes.
///
/// It starts the program in a process group of its own, so stopping reaches whatever the program started too. The one
/// thing out of its reach is a model's own command, which the planner starts in another group. The planner ends that on
/// its way out, so a program is asked to stop, and killed only when it hasn't after a while.
struct Command: Sendable {
    let executable: URL
    let arguments: [String]
    let environment: [String: String]
    var folder = Command.elsewhere

    /// Where a program starts unless it's told otherwise: an empty folder of the app's own. A version manager picks its
    /// `node` by the folder it's started in, and a project can ask for any, so nothing is ever started in the project.
    static let elsewhere = FileManager.default.temporaryDirectory.appending(path: "storyboard-studio", directoryHint: .isDirectory)

    struct Output: Sendable {
        let status: Int32
        let stdout: Data
        let stderr: String
    }

    func run(input: String = "", onLine: @escaping @Sendable (String) -> Void = { _ in }) async throws -> Output {
        let running = Running()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Result { try self.runToEnd(running, input: input, onLine: onLine) })
                }
            }
        } onCancel: {
            running.stop()
        }
    }

    private func runToEnd(_ running: Running, input: String, onLine: @escaping @Sendable (String) -> Void) throws -> Output {
        let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
        let ends = [stdin.fileHandleForReading, stdout.fileHandleForWriting, stderr.fileHandleForWriting]
        let pid = try spawn(ends.map(\.fileDescriptor))
        for end in ends { try? end.close() }
        running.started(pid)

        // Written on its own thread, so a program that prints before it reads can't lock up with us.
        DispatchQueue.global(qos: .userInitiated).async {
            let handle = stdin.fileHandleForWriting
            _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
            try? handle.write(contentsOf: Data(input.utf8))
            try? handle.close()
        }
        let lines = DispatchGroup()
        let errors = Lines(onLine)
        lines.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            while case let data = stderr.fileHandleForReading.availableData, !data.isEmpty { errors.take(data) }
            errors.finish()
            lines.leave()
        }
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        lines.wait()

        // It's over, but its id is still its own until it's reaped, and so is its group's.
        var over = siginfo_t(), status: Int32 = 0
        while waitid(P_PID, id_t(pid), &over, WEXITED | WNOWAIT) < 0, errno == EINTR {}
        let wasStopped = running.ended()
        while waitpid(pid, &status, 0) < 0, errno == EINTR {}
        if wasStopped { throw PlannerProblem.stopped }
        let code = status & 0x7f == 0 ? (status >> 8) & 0xff : 128 + (status & 0x7f)
        return Output(status: code, stdout: output, stderr: errors.text)
    }

    private func spawn(_ streams: [Int32]) throws -> pid_t {
        // macOS clears old temporary folders away, even while the app is open.
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        for (target, stream) in streams.enumerated() { posix_spawn_file_actions_adddup2(&actions, stream, Int32(target)) }
        posix_spawn_file_actions_addchdir(&actions, folder.path)

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF))
        posix_spawnattr_setpgroup(&attributes, 0)
        // It would be born with this thread's blocked signals and this app's ignored ones, and a program that never
        // hears it's been asked to stop never tidies up.
        var none = sigset_t(), every = sigset_t()
        sigemptyset(&none)
        sigfillset(&every)
        posix_spawnattr_setsigmask(&attributes, &none)
        posix_spawnattr_setsigdefault(&attributes, &every)

        let argv = ([executable.path] + arguments).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0)=\($1)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        let result = posix_spawn(&pid, executable.path, &actions, &attributes, argv, envp)
        guard result == 0 else { throw PlannerProblem.couldNotRun(String(cString: strerror(result))) }
        return pid
    }
}

/// A started program, which can be asked to stop from any thread, even before it has started.
private final class Running: @unchecked Sendable {
    private let lock = NSLock()
    private var pid: pid_t?
    private var isStopping = false
    private var hasEnded = false

    func started(_ pid: pid_t) {
        lock.withLock { self.pid = pid }
        if lock.withLock({ isStopping }) { signal() }
    }

    func stop() {
        lock.withLock { isStopping = true }
        signal()
    }

    /// Marks it over, so its id is never signalled once something else could have it. Says whether it was stopped, and
    /// then takes whatever it left running with it.
    func ended() -> Bool {
        lock.withLock {
            hasEnded = true
            if isStopping, let pid { killpg(pid, SIGKILL) }
            return isStopping
        }
    }

    private func signal() {
        send(SIGTERM)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { self.send(SIGKILL) }
    }

    private func send(_ signal: Int32) {
        lock.withLock {
            if let pid, !hasEnded { killpg(pid, signal) }
        }
    }
}

/// Collects stderr and hands over each whole line.
private final class Lines: @unchecked Sendable {
    private let lock = NSLock()
    private var all = Data()
    private var rest = Data()
    private let onLine: @Sendable (String) -> Void

    init(_ onLine: @escaping @Sendable (String) -> Void) { self.onLine = onLine }

    var text: String { lock.withLock { String(decoding: all, as: UTF8.self) } }

    func take(_ data: Data) {
        let whole: [String] = lock.withLock {
            all.append(data)
            rest.append(data)
            var found: [String] = []
            while let end = rest.firstIndex(of: 10) {
                found.append(String(decoding: rest[rest.startIndex..<end], as: UTF8.self))
                rest = Data(rest[rest.index(after: end)...])
            }
            return found
        }
        whole.forEach(onLine)
    }

    func finish() {
        let last = lock.withLock { String(decoding: rest, as: UTF8.self) }
        if !last.isEmpty { onLine(last) }
    }
}
