import Darwin
import Synchronization

/// Counts what this thread allocates, through the hook the system's own memory tools use.
enum Allocations {
    private typealias Hook = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void

    static func during(_ work: () -> Void) -> Int {
        guard let hook = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger")?.assumingMemoryBound(to: Hook?.self) else { return -1 }
        count.store(0, ordering: .relaxed)
        counted.store(UInt(bitPattern: pthread_self()), ordering: .relaxed)
        // Two is an allocation. Four is a release.
        hook.pointee = { kind, _, _, _, _, _ in
            if kind & 2 != 0, UInt(bitPattern: pthread_self()) == counted.load(ordering: .relaxed) { count.add(1, ordering: .relaxed) }
        }
        defer { hook.pointee = nil }
        work()
        return count.load(ordering: .relaxed)
    }
}

// Out here because a hook is a C function, which can't carry anything in with it.
private let count = Atomic(0)
/// The thread being counted. Other tests go on allocating at the same time.
private let counted = Atomic<UInt>(0)
