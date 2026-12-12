import Foundation

/// Spawns the Python backend (`murmur-server`) as a child process so the user
/// doesn't need a separate terminal. The process is tied to the app's lifecycle —
/// quitting murmur terminates uvicorn, so there are no orphaned servers.
///
/// Python and mlx-whisper are NOT bundled inside the .app. Instead we expect the
/// venv to exist on disk at a known location. Override with env var
/// `MURMUR_BACKEND_DIR` if the repo lives elsewhere.
final class BackendProcess {
    private var task: Process?
    private let backendDir: String
    private var restartAttempts = 0
    private var lastStart = Date.distantPast

    init() {
        let envDir = ProcessInfo.processInfo.environment["MURMUR_BACKEND_DIR"]
        let defaultDir = NSString("~/Projects/murmur/backend").expandingTildeInPath
        self.backendDir = envDir ?? defaultDir
    }

    func start() {
        guard task == nil || task?.isRunning == false else { return }
        task = nil

        // Kill any orphaned murmur-server processes from previous crashes
        // before spawning a new one. Prevents mic accumulation across restarts.
        // Use SIGKILL (-9) since SIGTERM is sometimes ignored by uvicorn workers.
        let killer = Process()
        killer.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        killer.arguments = ["-9", "-f", "murmur-server"]
        try? killer.run()
        killer.waitUntilExit()

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
        // -lc: login shell so PATH/rc files load, then run our command.
        // `source .venv/bin/activate && exec murmur-server` replaces zsh with
        // uvicorn so signals (SIGTERM on app quit) reach the Python process.
        proc.arguments = [
            "-lc",
            "cd \(shellEscape(backendDir)) && source .venv/bin/activate && exec murmur-server"
        ]

        // The backend only accepts requests carrying this launch's token.
        var env = ProcessInfo.processInfo.environment
        env["MURMUR_TOKEN"] = BackendAuth.token
        proc.environment = env

        // Inherit stdout/stderr so backend logs show up when launched from Terminal,
        // and land in Console.app when launched from Finder.
        proc.standardOutput = FileHandle.standardOutput
        proc.standardError = FileHandle.standardError

        // Auto-restart if the process crashes or is killed unexpectedly.
        proc.terminationHandler = { [weak self] _ in
            // Hop to main: this fires on a background thread, and these
            // properties are otherwise touched from the main thread.
            DispatchQueue.main.async {
                guard let self else { return }
                self.task = nil
                // A run that survived 10s was healthy — reset the backoff so a
                // one-off crash still restarts quickly. Without backoff, a
                // broken venv or moved repo means a respawn loop every second,
                // forever.
                if Date().timeIntervalSince(self.lastStart) > 10 {
                    self.restartAttempts = 0
                }
                self.restartAttempts += 1
                let delay = min(30.0, pow(2.0, Double(self.restartAttempts - 1)))
                print("[murmur] backend exited — restarting in \(Int(delay))s (attempt \(self.restartAttempts))")
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    self.start()
                }
            }
        }

        do {
            try proc.run()
            task = proc
            lastStart = Date()
            print("[murmur] backend started (pid \(proc.processIdentifier)) from \(backendDir)")
        } catch {
            print("[murmur] failed to start backend: \(error.localizedDescription)")
        }
    }

    func stop() {
        guard let proc = task, proc.isRunning else { return }
        proc.terminationHandler = nil  // prevent auto-restart on intentional quit
        proc.terminate()  // SIGTERM — gives uvicorn a chance to shut down cleanly

        // Bounded wait. If the backend is mid-transcribe (mlx-whisper running in
        // a worker thread that ignores signals), waitUntilExit() would hang the
        // main UI thread for the full transcribe duration — that's the spinning
        // wheel on quit. Poll for ~1.5s, then SIGKILL. The OS releases the mic
        // when the process dies, and next launch's pkill -9 sweeps any orphans.
        let deadline = Date().addingTimeInterval(1.5)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if proc.isRunning {
            Darwin.kill(proc.processIdentifier, SIGKILL)
        }
        task = nil
    }

    /// Non-blocking SIGKILL. Use from menu actions where the main thread cannot
    /// afford to wait — e.g. when the backend is mid-transcribe and ignoring
    /// SIGTERM. The OS reaps the orphan; next launch's pkill cleans any leftovers.
    func kill() {
        guard let proc = task, proc.isRunning else { return }
        proc.terminationHandler = nil
        Darwin.kill(proc.processIdentifier, SIGKILL)
        task = nil
    }

    private func shellEscape(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
