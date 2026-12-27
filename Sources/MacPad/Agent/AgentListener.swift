import Foundation
import Darwin

// One newline-delimited JSON exchange per same-user Unix socket connection.
// The listener serializes requests off the main thread. Only the model operation
// runs on the main thread, so a slow client cannot block the editor.
final class AgentListener {
    private let source: DispatchSourceRead

    init(directory: URL, model: Model) throws {
        let path = directory.appendingPathComponent("margin.sock").path
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        var info = stat()
        guard lstat(directory.path, &info) == 0, info.st_uid == geteuid(),
              info.st_mode & S_IFMT == S_IFDIR, chmod(directory.path, 0o700) == 0
        else { throw POSIXError(.EACCES) }
        let lock = open(directory.appendingPathComponent("listener.lock").path,
                        O_CREAT | O_RDWR | O_NOFOLLOW | O_NONBLOCK | O_EXLOCK, 0o600)
        guard lock >= 0 else { throw POSIXError(.EADDRINUSE) }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        var ready = false
        defer { if !ready { close(lock); if fd >= 0 { close(fd) } } }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8) + [UInt8(0)]
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { throw POSIXError(.ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        if lstat(path, &info) == 0 {
            guard info.st_mode & S_IFMT == S_IFSOCK, info.st_uid == geteuid(), unlink(path) == 0
            else { throw POSIXError(.EEXIST) }
        }
        let size = socklen_t(address.sun_len)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, size) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 12) == 0,
              fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw POSIXError(.EIO) }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        _ = fcntl(lock, F_SETFD, FD_CLOEXEC)
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: DispatchQueue(label: "Margin.IPC"))
        source.setEventHandler { [weak model] in
            let peer = accept(fd, nil, nil)
            guard peer >= 0 else { return }
            defer { close(peer) }
            var uid: uid_t = 0, gid: gid_t = 0
            guard getpeereid(peer, &uid, &gid) == 0, uid == geteuid() else { return }
            guard let data = Self.readRequest(peer) else { return }
            let reply: Data = DispatchQueue.main.sync {
                model?.agentResponse(data) ?? Data()
            }
            Self.send(reply + Data([10]), peer)
        }
        source.setCancelHandler { close(fd); unlink(path); close(lock) }
        ready = true
        source.resume()
    }

    deinit { source.cancel() }

    private static func readRequest(_ fd: Int32) -> Data? {
        var yes: Int32 = 1
        guard fcntl(fd, F_SETFL, 0) == 0,
              setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, 4) == 0 else { return nil }
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        let size = socklen_t(MemoryLayout<timeval>.size)
        guard setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, size) == 0,
              setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &timeout, size) == 0 else { return nil }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        let deadline = ProcessInfo.processInfo.systemUptime + 3
        while ProcessInfo.processInfo.systemUptime < deadline {
            let count = read(fd, &buffer, buffer.count)
            guard count > 0, data.count + count <= 262144 else { return nil }
            let part = buffer.prefix(count)
            if let end = part.firstIndex(of: 10) { data.append(contentsOf: part[..<end]); return data }
            data.append(contentsOf: part)
        }
        return nil
    }

    private static func send(_ data: Data, _ fd: Int32) {
        data.withUnsafeBytes { bytes in
            guard let base = bytes.baseAddress else { return }
            var offset = 0
            while offset < bytes.count {
                let n = write(fd, base.advanced(by: offset), bytes.count - offset)
                if n <= 0 { return }
                offset += n
            }
        }
    }
}
