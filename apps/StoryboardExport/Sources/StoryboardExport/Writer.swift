import Foundation

/// The most Runciter reads of either file.
public let largestFile = 1 << 20

/// Reads one plain file. A link is refused, since it can lead somewhere else by the next read.
public func readFile(_ url: URL, upTo limit: Int = largestFile) throws -> Data {
    let descriptor = url.isFileURL ? open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC) : -1
    guard descriptor >= 0 else {
        if errno == ELOOP { throw Problem("notAFile", "\(url.lastPathComponent) is a link. Use the file it leads to.") }
        let code = [ENOENT: CocoaError.fileReadNoSuchFile, EACCES: .fileReadNoPermission][errno] ?? .fileReadUnknown
        throw CocoaError(code, userInfo: [NSFilePathErrorKey: url.path])
    }
    let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    var info = stat()
    guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
        throw Problem("notAFile", "\(url.lastPathComponent) must be a plain file.")
    }
    let data = try file.read(upToCount: limit + 1) ?? Data()
    guard data.count <= limit else { throw Problem("tooLarge", "\(url.lastPathComponent) is over \(limit >> 20) MB.") }
    return data
}

public func write(plan: URL, preview: URL, review: URL, confirm: String, out: URL) throws -> Report {
    // JSON can take six bytes to write one.
    let staged = try readFile(preview, upTo: 8 * largestFile)
    return try write(plan: plan, preview: try? Preview(json: staged), review: readFile(review), confirm: confirm, out: out)
}

/// Reads the plan again and writes both files to a new folder at `out`, or neither. `confirm` is the
/// `reviewSHA256` of the report a person agreed to.
public func write(plan: URL, preview: Preview?, review: Data, confirm: String, out: URL) throws -> Report {
    let source = try readFile(plan)
    var report = check(plan: source, preview: preview, review: review)
    if confirm != report.reviewSHA256 {
        report.problems.append(Problem("confirmation", "The review isn't the one that was confirmed. Look it over again."))
    }
    guard report.problems.isEmpty else { return report }
    do {
        try publishPair(plan: source, review: review, out: out)
    } catch let problem as Problem {
        report.problems.append(problem)
    }
    return report
}

private func save(_ data: Data, to url: URL) throws {
    try data.write(to: url, options: .withoutOverwriting)
    let file = try FileHandle(forWritingTo: url)
    try file.synchronize()
    try file.close()
}

/// Names the checkout by its folder's name alone, since it can be a whole home folder, and a person needs to know which
/// one to choose outside of. The rest of its path stays out of the message.
func insideCheckout(_ checkout: URL, chosen: URL) -> Problem {
    let name = "\"\(checkout.lastPathComponent)\""
    let found = checkout.standardizedFileURL.path == chosen.standardizedFileURL.path
        ? "\(name) is a Git checkout."
        : "The folder you chose is inside \(name), which is a Git checkout."
    return Problem("insideCheckout", "\(found) Choose a folder outside \(name), so the export can't be committed along with it.")
}

func publishPair(plan: Data, review: Data, out: URL, save: (Data, URL) throws -> Void = save) throws {
    let fm = FileManager.default
    // The real folder, so the one that's checked is the one that's written to.
    let parent = out.deletingLastPathComponent().resolvingSymlinksInPath()
    let out = parent.appending(path: out.lastPathComponent)
    let above = sequence(first: parent) { $0.path == "/" ? nil : $0.deletingLastPathComponent() }
    // A worktree and a submodule hold a file named .git.
    if let checkout = above.first(where: { fm.fileExists(atPath: $0.appending(path: ".git").path) }) {
        throw insideCheckout(checkout, chosen: parent)
    }
    // On the same disk and outside the chosen folder, so a crash between the files leaves nothing there.
    let staging = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: parent, create: true)
    defer { try? fm.removeItem(at: staging) }
    for (name, data) in [("keyframes.md", plan), ("storyboard.json", review)] {
        let file = staging.appending(path: name)
        try save(data, file)
        guard try readFile(file) == data else { throw Problem("notSaved", "\(name) didn't save as it was confirmed. Try again.") }
    }
    // An ordinary rename can replace an empty directory created during staging.
    guard renamex_np(staging.path, out.path, UInt32(RENAME_EXCL)) == 0 else {
        switch errno {
        case EEXIST: throw Problem("outputExists", "There's already something named \(out.lastPathComponent) there, and nothing is written over. Choose another place.")
        case ENOTSUP: throw Problem("unsupportedDisk", "That disk can't save both files in one step. Choose a folder on this Mac.")
        case let code: throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }
}
