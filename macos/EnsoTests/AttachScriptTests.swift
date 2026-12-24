import Foundation
import Testing
@testable import Enso

/// The attach script's exit marker deletes the tab and its agent records, so
/// only the user ending the shell may write it.
@MainActor
struct AttachScriptTests {
    @Test(arguments: [
        ("exited", true), ("killed", true),
        ("server_stop", false), ("stopped_by_restart", false), ("host_shutdown", false),
        ("holder_lost", false), ("signaled", false),
    ])
    func onlyAnEndedShellClosesItsTab(reason: String, closes: Bool) async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("EnsoAttachTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        // Stands in for the server: every terminal has finished this way.
        let server = dir.appendingPathComponent("server")
        try """
        #!/bin/sh
        [ "$1" = get ] && echo '{"address":"t1","state":"finished","reason":"\(reason)"}'
        exit 0
        """.write(to: server, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: server.path)

        let marker = dir.appendingPathComponent("exit")
        let script = Process()
        script.executableURL = URL(fileURLWithPath: "/bin/sh")
        script.arguments = [EnsoServer.attachCommand()]
        script.environment = [
            "PATH": "/usr/bin:/bin", "ENSO_ATTACH_SHELL": "/bin/sh",
            EnsoServer.serverKey: server.path, EnsoServer.exitKey: marker.path,
            EnsoServer.nameKey: "enso-000000000000", EnsoServer.cwdKey: "/",
            EnsoServer.homeKey: dir.path, EnsoServer.resourcesKey: "/nonexistent",
            EnsoServer.externalKey: "0",
        ]
        script.standardInput = FileHandle.nullDevice
        script.standardOutput = FileHandle.nullDevice
        // Not waitUntilExit: that holds the main actor, and the tests that
        // run beside this one have deadlines.
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            script.terminationHandler = { _ in done.resume() }
            do { try script.run() } catch { done.resume(throwing: error) }
        }
        #expect(script.terminationStatus == 0)
        #expect(FileManager.default.fileExists(atPath: marker.path) == closes)
    }
}
