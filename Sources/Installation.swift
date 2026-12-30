import CryptoKit
import Darwin
import Foundation

struct Components: Decodable {
    struct Archive: Decodable {
        let url: URL
        let sha256: String
    }

    struct Runtime: Decodable {
        let version: String
        let directory: String
        let engine: Archive
        let libraries: Archive
        let librariesDirectory: String
    }

    struct Installer: Decodable {
        let version: String
        let url: URL
        let sha256: String
    }

    let runtime: Runtime
    let installers: [Installer]

    static func load(from bundle: Bundle) throws -> Self {
        guard let url = bundle.url(forResource: "Components", withExtension: "json") else {
            throw Failure("The launcher is missing its component manifest.")
        }
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}

struct Failure: LocalizedError {
    let message: String

    init(_ message: String) { self.message = message }

    var errorDescription: String? { message }
}

final class Installation {
    static let openingMessage = "Opening TRASSIR Client…"
    private let fm = FileManager.default
    let components: Components
    let root: URL
    private let cachedDownloads: URL?
    private let bundledIcon: URL?
    private var extractedIcon: URL { root.appendingPathComponent("TRASSIR.icns") }
    var finderIcon: URL? {
        bundledIcon == nil && fm.isReadableFile(atPath: extractedIcon.path) ? extractedIcon : nil
    }
    private let clientBundleIdentifier: String
    private let clientBundleName: String
    private var lockFD: Int32 = -1

    private var home: URL { root.appendingPathComponent("home", isDirectory: true) }
    private var temp: URL { root.appendingPathComponent("tmp", isDirectory: true) }
    private var prefix: URL { root.appendingPathComponent("prefix", isDirectory: true) }
    private var runtime: URL {
        root.appendingPathComponent("wine-\(components.runtime.version)", isDirectory: true)
    }
    private var frameworks: URL { runtime.appendingPathComponent("Frameworks", isDirectory: true) }
    private var wineDirectory: URL { runtime.appendingPathComponent(components.runtime.directory, isDirectory: true) }
    private var wine: URL { wineDirectory.appendingPathComponent("bin/wine") }
    private var clientBundle: URL { runtime.appendingPathComponent("\(clientBundleName).app", isDirectory: true) }
    private var clientLoader: URL { clientBundle.appendingPathComponent("Contents/MacOS/wine") }
    private var clientDirectory: URL { prefix.appendingPathComponent("drive_c/TRASSIR", isDirectory: true) }
    private var client: URL { clientDirectory.appendingPathComponent("t1client-vc142e.exe") }
    private var installedMarker: URL { root.appendingPathComponent("installed") }
    private var log: URL { root.appendingPathComponent("launcher.log") }
    var isInstalled: Bool { fm.isReadableFile(atPath: client.path) && fm.fileExists(atPath: installedMarker.path) }

    init(bundle: Bundle) throws {
        components = try Components.load(from: bundle)
        bundledIcon = bundle.url(forResource: "TRASSIR", withExtension: "icns")
        clientBundleIdentifier = (bundle.bundleIdentifier ?? "io.github.fenixssa.trassirmac") + ".client"
        if bundle.object(forInfoDictionaryKey: "TrassirDisposableProfile") as? Bool == true {
            clientBundleName = (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "TRASSIR QA") + " Client"
        } else {
            clientBundleName = "TRASSIR"
        }
        if bundle.object(forInfoDictionaryKey: "TrassirDisposableProfile") as? Bool == true {
            let parent = bundle.bundleURL.deletingLastPathComponent()
            root = parent.appendingPathComponent("Test Data", isDirectory: true)
            cachedDownloads = parent.deletingLastPathComponent().appendingPathComponent("downloads", isDirectory: true)
        } else {
            cachedDownloads = nil
            root = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                              appropriateFor: nil, create: false)
                .appendingPathComponent("TrassirMac", isDirectory: true)
        }
        for directory in [root, home, temp] {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
        }
        let fd = root.appendingPathComponent(".lock").path.withCString {
            Darwin.open($0, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        }
        guard fd >= 0 else { throw Failure("The launcher could not open its data folder lock.") }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            Darwin.close(fd)
            throw Failure("TRASSIR on Mac is already open for this profile.")
        }
        lockFD = fd
    }

    deinit { if lockFD >= 0 { Darwin.close(lockFD) } }

    private var environment: [String: String] {
        [
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": home.path,
            "CFFIXED_USER_HOME": home.path,
            "TMPDIR": temp.path + "/",
            "LC_CTYPE": "UTF-8",
            "WINEPREFIX": prefix.path,
            "WINEDEBUG": "-all",
            "WINEDLLOVERRIDES": "mscoree,mshtml,winemenubuilder.exe=",
            "DYLD_FALLBACK_LIBRARY_PATH": frameworks.path + ":" +
                frameworks.appendingPathComponent("GStreamer.framework/Versions/1.0/lib").path
        ]
    }

    private func run(_ executable: URL, _ arguments: [String], directory: URL? = nil) throws -> Int32 {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if executable == clientLoader {
            var clientEnvironment = environment
            clientEnvironment["WINEDLLPATH"] = wineDirectory.appendingPathComponent("lib/wine").path
            clientEnvironment["WINESERVER"] = wineDirectory.appendingPathComponent("bin/wineserver").path
            clientEnvironment["WINELOADER"] = wine.path
            // TRASSIR's embedded Qt browser needs software drawing in this Wine setup.
            clientEnvironment["WINEDLLOVERRIDES"] = "opengl32=n,b;winemenubuilder.exe=d"
            clientEnvironment["GALLIUM_DRIVER"] = "llvmpipe"
            clientEnvironment["LIBGL_ALWAYS_SOFTWARE"] = "true"
            clientEnvironment["QTWEBENGINE_CHROMIUM_FLAGS"] = "--disable-gpu --disable-gpu-compositing"
            clientEnvironment["MVK_CONFIG_LOG_LEVEL"] = "1"
            process.environment = clientEnvironment
        } else if executable == wine {
            process.environment = environment
        } else {
            process.environment = environment.filter { !$0.key.hasPrefix("WINE") && !$0.key.hasPrefix("DYLD_") }
        }
        process.currentDirectoryURL = directory ?? root
        process.standardInput = FileHandle.nullDevice
        if !fm.fileExists(atPath: log.path) {
            _ = fm.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        let output = try FileHandle(forWritingTo: log)
        defer { try? output.close() }
        try output.seekToEnd()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    private func sha256(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let bytes = try file.read(upToCount: 1_048_576), !bytes.isEmpty {
            hash.update(data: bytes)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func prepareRuntime(status: (String) -> Void) throws {
        let arch = URL(fileURLWithPath: "/usr/bin/arch")
        guard (try? run(arch, ["-x86_64", "/usr/bin/true"])) == 0 else {
            throw Failure("Wine requires Apple Rosetta on this Mac. Install Rosetta through macOS and try again.")
        }
        guard !fm.isExecutableFile(atPath: wine.path) else { return }

        let staging = try makeStagingDirectory()
        defer { try? fm.removeItem(at: staging) }
        let files = staging.appendingPathComponent("runtime", isDirectory: true)
        try fm.createDirectory(at: files, withIntermediateDirectories: false)

        let manifest = components.runtime
        status("Preparing Sikarugir Wine \(manifest.version)…")
        let engine = try verifiedArchive(manifest.engine, in: staging)
        let libraries = try verifiedArchive(manifest.libraries, in: staging)

        status("Unpacking Wine and its libraries…")
        let tar = URL(fileURLWithPath: "/usr/bin/tar")
        guard try run(tar, ["-xf", engine.path, "-C", files.path]) == 0,
              fm.isExecutableFile(atPath: files.appendingPathComponent("\(manifest.directory)/bin/wine").path)
        else { throw Failure("The Wine engine could not be unpacked.") }

        // Extract shared libraries only. In particular, the template's app,
        // launcher, Sikarugir SDK and any Windows prefix are never installed.
        let libraryPath = manifest.librariesDirectory
        guard try run(tar, [
            "-xf", libraries.path, "-C", staging.path,
            "--include", libraryPath + "/lib*.dylib", "--include", libraryPath + "/p11-kit-proxy.dylib",
            "--include", libraryPath + "/GStreamer.framework", "--include", libraryPath + "/GStreamer.framework/*"
        ]) == 0 else { throw Failure("The Wine shared libraries could not be unpacked.") }

        let extracted = staging.appendingPathComponent(libraryPath, isDirectory: true)
        guard fm.isReadableFile(atPath: extracted.appendingPathComponent("libinotify.0.dylib").path) else {
            throw Failure("The Wine shared libraries are incomplete.")
        }
        try fm.moveItem(at: extracted, to: files.appendingPathComponent("Frameworks", isDirectory: true))
        try fm.moveItem(at: files, to: runtime)
    }

    private func verifiedArchive(_ source: Components.Archive, in staging: URL) throws -> URL {
        let name = source.url.lastPathComponent
        let archive = staging.appendingPathComponent(name)
        if let cached = cachedDownloads?.appendingPathComponent(name), fm.isReadableFile(atPath: cached.path) {
            try fm.copyItem(at: cached, to: archive)
        } else {
            let result = try run(URL(fileURLWithPath: "/usr/bin/curl"), [
                "--fail", "--location", "--proto", "=https", "--proto-redir", "=https",
                "--silent", "--show-error", "--retry", "2", "--connect-timeout", "20",
                "--max-time", "1800", "--output", archive.path, source.url.absoluteString
            ])
            guard result == 0 else { throw Failure("The Wine download failed. Check your connection and try again.") }
        }
        guard try sha256(archive) == source.sha256 else {
            throw Failure("The Wine download failed its SHA-256 check.")
        }
        return archive
    }

    func install(from source: URL, standardOptions: Bool, status: (String) -> Void) throws {
        let staging = try makeStagingDirectory()
        defer { try? fm.removeItem(at: staging) }
        let installer = staging.appendingPathComponent("TRASSIR Client Setup.exe")

        status("Verifying the client installer…")
        try fm.copyItem(at: source.resolvingSymlinksInPath(), to: installer)
        let digest = try sha256(installer)
        guard let known = components.installers.first(where: { $0.sha256 == digest }) else {
            throw Failure("Choose a listed, unmodified TRASSIR-Client x64 installer from DSSL or TRASSIR. The selected file did not match a supported SHA-256.")
        }
        try prepareRuntime(status: status)

        status("Installing TRASSIR \(known.version). Keep C:\\TRASSIR as the destination.")
        // Inno Setup's unattended flags are available only after explicit
        // confirmation from someone who has accepted the vendor's terms.
        var arguments = [installer.path, "/NORESTART", "/NOICONS", #"/TASKS="""#,
                         #"/DIR=C:\TRASSIR"#, #"/LOG=C:\trassir-install.log"#]
        if standardOptions { arguments += ["/VERYSILENT", "/SUPPRESSMSGBOXES"] }
        let result = try run(wine, arguments)
        guard result == 0, fm.isReadableFile(atPath: client.path) else {
            throw Failure("Setup did not complete in C:\\TRASSIR (exit code \(result)). Choose the installer to try again. See prefix/drive_c/trassir-install.log in the data folder for details.")
        }
        try hideWineTray()
        prepareOfficialIcon()
        try Data().write(to: installedMarker, options: .atomic)
    }

    func launchClient(status: (String) -> Void) throws {
        // Replacing the small launcher log avoids accumulating data across sessions.
        try Data().write(to: log)
        try prepareRuntime(status: status)
        guard isInstalled else { throw Failure("The client is missing. Run the Windows installer again.") }
        prepareOfficialIcon()
        try prepareClientBundle()
        try hideWineTray()
        status(Self.openingMessage)
        guard try run(clientLoader, [#"C:\TRASSIR\t1client-vc142e.exe"#], directory: clientDirectory) == 0 else {
            throw Failure("TRASSIR Client exited with an error. See launcher.log in the data folder.")
        }
    }

    private func prepareOfficialIcon() {
        guard bundledIcon == nil, !fm.isReadableFile(atPath: extractedIcon.path),
              let icon = try? ClientIcon.extract(from: client) else { return }
        try? icon.write(to: extractedIcon, options: .atomic)
    }

    private func prepareClientBundle() throws {
        let clientIcon = bundledIcon ?? finderIcon
        let bundleIcon = clientBundle.appendingPathComponent("Contents/Resources/TRASSIR.icns")
        if fm.isExecutableFile(atPath: clientLoader.path),
           clientIcon.map({ fm.contentsEqual(atPath: $0.path, andPath: bundleIcon.path) }) ?? true {
            return
        }
        let staging = try makeStagingDirectory()
        defer { try? fm.removeItem(at: staging) }
        let bundle = staging.appendingPathComponent(clientBundle.lastPathComponent, isDirectory: true)
        let contents = bundle.appendingPathComponent("Contents", isDirectory: true)
        let macOS = contents.appendingPathComponent("MacOS", isDirectory: true)
        try fm.createDirectory(at: macOS, withIntermediateDirectories: true)
        // Use the upstream Wine loader with its x86_64 address reservation.
        // An explicit macOS bundle gives the client window its own app identity.
        try fm.copyItem(at: wine, to: macOS.appendingPathComponent("wine"))
        var info = [
            "CFBundleExecutable": "wine",
            "CFBundleIdentifier": clientBundleIdentifier,
            "CFBundleName": clientBundleName,
            "CFBundleDisplayName": clientBundleName,
            "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1"
        ]
        if let clientIcon {
            let resources = contents.appendingPathComponent("Resources", isDirectory: true)
            try fm.createDirectory(at: resources, withIntermediateDirectories: false)
            try fm.copyItem(at: clientIcon, to: resources.appendingPathComponent("TRASSIR.icns"))
            info["CFBundleIconFile"] = "TRASSIR.icns"
        }
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
        guard try run(URL(fileURLWithPath: "/usr/bin/codesign"), ["--force", "--sign", "-", bundle.path]) == 0 else {
            throw Failure("The local Wine client bundle could not be signed.")
        }
        if fm.fileExists(atPath: clientBundle.path) {
            _ = try fm.replaceItemAt(clientBundle, withItemAt: bundle)
        } else {
            try fm.moveItem(at: bundle, to: clientBundle)
        }
        let legacy = runtime.appendingPathComponent("Client Window.app", isDirectory: true)
        if fm.fileExists(atPath: legacy.path) { try? fm.removeItem(at: legacy) }
    }

    private func hideWineTray() throws {
        let key = #"HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"#
        guard try run(wine, ["reg", "add", key, "/v", "NoTrayItemsDisplay", "/t", "REG_DWORD", "/d", "1", "/f"]) == 0 else {
            throw Failure("The launcher could not set the Wine tray preference in this profile.")
        }
    }

    private func makeStagingDirectory() throws -> URL {
        let staging = temp.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false,
                               attributes: [.posixPermissions: 0o700])
        return staging
    }
}
