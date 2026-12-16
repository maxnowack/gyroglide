import Foundation

/// A CAD app on this Mac that Gyroglide has a plugin for.
struct CADPluginTarget: Equatable {
    enum Kind: Equatable {
        case freecad
        case rhino(major: Int)
    }

    let kind: Kind
    let appURL: URL

    var name: String {
        switch kind {
        case .freecad: return "FreeCAD"
        case .rhino(let major): return "Rhino \(major)"
        }
    }

    var bundleIdentifier: String {
        switch kind {
        case .freecad: return "org.freecad.FreeCAD"
        case .rhino(let major): return "com.mcneel.rhinoceros.\(major)"
        }
    }
}

/// Where the plugin of one CAD app stands against the one this Bridge carries.
enum PluginState: Equatable {
    case notInstalled
    case current(String)
    case outdated(installed: String)
    /// FreeCAD keeps its addons per version and makes that folder on its
    /// first start; before it, there is nowhere to install to.
    case needsFirstLaunch
    /// This build of the Bridge carries no plugin for the app (a debug build).
    case notBundled
}

enum PluginInstallError: LocalizedError {
    case notBundled(String)
    case needsFirstLaunch
    case yakMissing(String)
    case yakFailed(String)

    var errorDescription: String? {
        switch self {
        case .notBundled(let app):
            return "This build of Gyroglide Bridge carries no plugin for \(app)."
        case .needsFirstLaunch:
            return "Open FreeCAD once, quit it, then install the plugin."
        case .yakMissing(let app):
            return "\(app)'s package manager was not found. Update \(app) and try again."
        case .yakFailed(let output):
            return "Rhino's package manager could not install the plugin: \(output)"
        }
    }
}

/// Installs and updates the CAD plugins that ship inside the Bridge
/// (plans/done/BRIDGE_INSTALLS_PLUGINS.md, docs/adr/0012).
///
/// FreeCAD gets the addon in `Mod/Gyroglide/` and the macro in `Macro/`
/// of every version folder under `~/Library/Application Support/FreeCAD`.
/// Rhino gets the package through its own package manager, Yak: Rhino
/// deletes a package folder that Yak did not install. The installer writes
/// only below those folders; everything it touches is named here, never
/// taken from a file it read.
struct PluginInstaller {
    static let rhinoMajors = [8, 9]
    static let packageName = "gyroglide"

    let home: URL
    /// `Contents/Resources/Plugins` of the Bridge, or nil when it is missing.
    let bundledPlugins: URL?
    let bundledVersion: String
    let findApp: (String) -> URL?
    /// Runs a program and returns its exit status and combined output.
    let run: (URL, [String]) -> (status: Int32, output: String)
    var fileManager: FileManager = .default

    // MARK: - Finding the CAD apps

    func targets() -> [CADPluginTarget] {
        var found: [CADPluginTarget] = []
        if let url = findApp("org.freecad.FreeCAD") {
            found.append(CADPluginTarget(kind: .freecad, appURL: url))
        }
        for major in Self.rhinoMajors {
            if let url = findApp("com.mcneel.rhinoceros.\(major)") {
                found.append(CADPluginTarget(kind: .rhino(major: major), appURL: url))
            }
        }
        return found
    }

    func state(of target: CADPluginTarget) -> PluginState {
        switch target.kind {
        case .freecad: return freecadState()
        case .rhino(let major): return rhinoState(major: major)
        }
    }

    func install(_ target: CADPluginTarget) throws {
        switch target.kind {
        case .freecad: try installFreeCAD()
        case .rhino(let major): try installRhino(target, major: major)
        }
    }

    // MARK: - FreeCAD

    var freecadRoot: URL {
        home.appendingPathComponent("Library/Application Support/FreeCAD", isDirectory: true)
    }

    var bundledFreeCAD: URL? {
        bundledPlugins?.appendingPathComponent("FreeCAD/Gyroglide", isDirectory: true)
    }

    /// FreeCAD's version folders (`v1-1`, `v26-3`, …); nothing else in that
    /// folder is written to, links included.
    func freecadVersionFolders() -> [URL] {
        guard let names = try? fileManager.contentsOfDirectory(atPath: freecadRoot.path) else {
            return []
        }
        return names.sorted().compactMap { name in
            guard Self.isFreeCADVersionFolder(name) else { return nil }
            let url = freecadRoot.appendingPathComponent(name, isDirectory: true)
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true else { return nil }
            return url
        }
    }

    static func isFreeCADVersionFolder(_ name: String) -> Bool {
        name.range(of: #"^v[0-9]+-[0-9]+$"#, options: .regularExpression) != nil
    }

    func freecadState() -> PluginState {
        guard let bundled = bundledFreeCAD, fileManager.fileExists(atPath: bundled.path) else {
            return .notBundled
        }
        let folders = freecadVersionFolders()
        if folders.isEmpty { return .needsFirstLaunch }
        let versions = folders.map { installedFreeCADVersion(in: $0) }
        if versions.allSatisfy({ $0 == nil }) { return .notInstalled }
        if let stale = versions.first(where: { $0 != bundledVersion }) {
            return stale.map { .outdated(installed: $0) } ?? .notInstalled
        }
        return .current(bundledVersion)
    }

    func installedFreeCADVersion(in folder: URL) -> String? {
        let module = folder.appendingPathComponent("Mod/Gyroglide/gyroglide_freecad.py")
        guard let text = try? String(contentsOf: module, encoding: .utf8) else { return nil }
        return Self.moduleVersion(text)
    }

    static func moduleVersion(_ text: String) -> String? {
        guard let match = text.range(of: #"__version__ = "[^"]+""#, options: .regularExpression)
        else { return nil }
        return text[match].split(separator: "\"").dropFirst().first.map(String.init)
    }

    private func installFreeCAD() throws {
        guard let bundled = bundledFreeCAD, fileManager.fileExists(atPath: bundled.path) else {
            throw PluginInstallError.notBundled("FreeCAD")
        }
        let folders = freecadVersionFolders()
        if folders.isEmpty { throw PluginInstallError.needsFirstLaunch }
        for folder in folders {
            let mod = folder.appendingPathComponent("Mod", isDirectory: true)
            try fileManager.createDirectory(at: mod, withIntermediateDirectories: true)
            try replaceItem(
                at: mod.appendingPathComponent("Gyroglide", isDirectory: true), with: bundled)

            let macros = folder.appendingPathComponent("Macro", isDirectory: true)
            try fileManager.createDirectory(at: macros, withIntermediateDirectories: true)
            try replaceItem(
                at: macros.appendingPathComponent("Gyroglide.FCMacro"),
                with: bundled.appendingPathComponent("Gyroglide.FCMacro"))
            removeManualInstall(in: macros)
        }
    }

    /// Gyroglide 1.0.0 was installed by copying the module beside the macro.
    /// The addon now carries the module; a stale copy beside the macro is
    /// removed so no session imports the old one. Only a file that is
    /// Gyroglide's own module is removed.
    private func removeManualInstall(in macros: URL) {
        let module = macros.appendingPathComponent("gyroglide_freecad.py")
        if let text = try? String(contentsOf: module, encoding: .utf8),
            Self.moduleVersion(text) != nil,
            text.contains("Gyroglide")
        {
            try? fileManager.removeItem(at: module)
        }
    }

    private func replaceItem(at destination: URL, with source: URL) throws {
        let staging = destination.deletingLastPathComponent()
            .appendingPathComponent(".gyroglide-staging-\(UUID().uuidString)")
        try fileManager.copyItem(at: source, to: staging)
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: staging)
        } else {
            try fileManager.moveItem(at: staging, to: destination)
        }
    }

    // MARK: - Rhino

    var bundledRhinoFeed: URL? {
        bundledPlugins?.appendingPathComponent("Rhino", isDirectory: true)
    }

    func rhinoPackageManifest(major: Int) -> URL {
        home.appendingPathComponent(
            "Library/Application Support/McNeel/Rhinoceros/packages/\(major).0/\(Self.packageName)/manifest.txt"
        )
    }

    private func hasBundledRhinoPackage() -> Bool {
        guard let feed = bundledRhinoFeed,
            let names = try? fileManager.contentsOfDirectory(atPath: feed.path)
        else { return false }
        return names.contains {
            $0.hasPrefix("\(Self.packageName)-\(bundledVersion)-") && $0.hasSuffix(".yak")
        }
    }

    func rhinoState(major: Int) -> PluginState {
        guard hasBundledRhinoPackage() else { return .notBundled }
        guard
            let text = try? String(contentsOf: rhinoPackageManifest(major: major), encoding: .utf8)
        else {
            return .notInstalled
        }
        let installed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if installed.isEmpty { return .notInstalled }
        return installed == bundledVersion ? .current(installed) : .outdated(installed: installed)
    }

    static func yak(in app: URL) -> URL {
        app.appendingPathComponent("Contents/Resources/bin/yak")
    }

    private func installRhino(_ target: CADPluginTarget, major: Int) throws {
        guard hasBundledRhinoPackage(), let feed = bundledRhinoFeed else {
            throw PluginInstallError.notBundled(target.name)
        }
        let yak = Self.yak(in: target.appURL)
        guard fileManager.isExecutableFile(atPath: yak.path) else {
            throw PluginInstallError.yakMissing(target.name)
        }
        if case .outdated = rhinoState(major: major) {
            _ = run(yak, ["uninstall", Self.packageName])
        }
        // Yak's argument parser splits a source path at its spaces, and the
        // Bridge lives in "Gyroglide Bridge.app"; so the package is handed
        // over from a temporary folder whose path has none.
        let source = fileManager.temporaryDirectory
            .appendingPathComponent("gyroglide-yak-\(UUID().uuidString)", isDirectory: true)
        try fileManager.copyItem(at: feed, to: source)
        defer { try? fileManager.removeItem(at: source) }
        let result = run(yak, ["install", "--source=\(source.path)", Self.packageName, bundledVersion])
        guard result.status == 0, rhinoState(major: major) == .current(bundledVersion) else {
            throw PluginInstallError.yakFailed(
                result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

extension PluginInstaller {
    /// Whether a click can install or update the plugin in this state.
    static func canInstall(_ state: PluginState) -> Bool {
        switch state {
        case .notInstalled, .outdated: return true
        default: return false
        }
    }

    /// "A", "A and B", "A, B and C".
    static func list(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
    }
}
