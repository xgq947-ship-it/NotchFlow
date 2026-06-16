import Foundation

/// App 运行期独占持有的活性锁（flock）。文件描述符随进程生命周期存在：
/// 正常退出 `close` 释放、崩溃/被强杀由内核自动释放——无需 App 主动清理。
/// workflow 侧用非阻塞 flock 试锁：锁不上=App 在跑，可投递；锁得上=App 没跑，直接不投递。
final class LiveLock {
    private var fileDescriptor: Int32 = -1

    @discardableResult
    func acquire(at url: URL) -> Bool {
        if fileDescriptor >= 0 {
            return true
        }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let fd = open(url.path, O_RDWR | O_CREAT, 0o644)
        guard fd >= 0 else {
            return false
        }
        if flock(fd, LOCK_EX | LOCK_NB) != 0 {
            close(fd)
            return false
        }
        fileDescriptor = fd
        return true
    }

    func release() {
        guard fileDescriptor >= 0 else {
            return
        }
        flock(fileDescriptor, LOCK_UN)
        close(fileDescriptor)
        fileDescriptor = -1
    }

    deinit {
        release()
    }
}
