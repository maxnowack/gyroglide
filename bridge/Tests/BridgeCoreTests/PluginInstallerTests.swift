import XCTest

@testable import BridgeCore

/// The plugin installer against a temporary home folder and a fake bundle;
/// Rhino's package manager is a recorded closure.
final class PluginInstallerTests: XCTestCase {
    private var root: URL!
    private var home: URL!
    private var plugins: URL!
    private var yakCalls: [[String]] = []
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent(
            "gyroglide-installer-\(UUID().uuidString)")
        home = root.appendingPathComponent("home")
        plugins = root.appendingPathComponent("Gyroglide Bridge.app/Contents/Resources/Plugins")
        let freecad = plugins.appendingPathComponent("FreeCAD/Gyroglide")
        try fm.createDirectory(at: freecad, withIntermediateDirectories: true)
        try "__version__ = \"1.1.0\"\n# Gyroglide\n".write(
            to: freecad.appendingPathComponent("gyroglide_freecad.py"), atomically: true,
            encoding: .utf8)
        try "# init\n".write(
            to: freecad.appendingPathComponent("InitGui.py"), atomically: true, encoding: .utf8)
        try "# macro\n".write(
            to: freecad.appendingPathComponent("Gyroglide.FCMacro"), atomically: true,
            encoding: .utf8)
        let rhino = plugins.appendingPathComponent("Rhino")
        try fm.createDirectory(at: rhino, withIntermediateDirectories: true)
        try Data().write(to: rhino.appendingPathComponent("gyroglide-1.1.0-rh8_19-mac.yak"))
        yakCalls = []
    }

    override func tearDownWithError() throws {
        try? fm.removeItem(at: root)
    }

    private func installer(apps: [String: URL] = [:], yakInstalls: Bool = true) -> PluginInstaller {
        PluginInstaller(
            home: home, bundledPlugins: plugins, bundledVersion: "1.1.0",
            findApp: { apps[$0] },
            run: { [unowned self] _, args in
                self.yakCalls.append(args)
                if yakInstalls, args.first == "install" {
                    let manifest = self.home.appendingPathComponent(
                        "Library/Application Support/McNeel/Rhinoceros/packages/9.0/gyroglide/manifest.txt"
                    )
                    try? self.fm.createDirectory(
                        at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? "1.1.0\n".write(to: manifest, atomically: true, encoding: .utf8)
                    return (0, "Successfully installed gyroglide (1.1.0)")
                }
                return (yakInstalls ? 0 : 1, yakInstalls ? "" : "no such package")
            })
    }

    private func freecadFolder(_ name: String) throws -> URL {
        let url = home.appendingPathComponent("Library/Application Support/FreeCAD/\(name)")
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func rhinoApp() throws -> URL {
        let app = root.appendingPathComponent("Rhino 9.app")
        let yak = PluginInstaller.yak(in: app)
        try fm.createDirectory(
            at: yak.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: yak)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: yak.path)
        return app
    }

    // MARK: - Finding

    func testFindsOnlyTheInstalledCADApps() {
        let app = URL(fileURLWithPath: "/Applications/Rhino 9.app")
        let targets = installer(apps: ["com.mcneel.rhinoceros.9": app]).targets()
        XCTAssertEqual(targets, [CADPluginTarget(kind: .rhino(major: 9), appURL: app)])
    }

    func testReadsTheModuleVersion() {
        XCTAssertEqual(PluginInstaller.moduleVersion("x = 1\n__version__ = \"1.0.0\"\n"), "1.0.0")
        XCTAssertNil(PluginInstaller.moduleVersion("no version here"))
    }

    // MARK: - FreeCAD

    func testFreeCADNeedsAFirstLaunchBeforeItHasAFolder() {
        XCTAssertEqual(installer().freecadState(), .needsFirstLaunch)
        XCTAssertThrowsError(
            try installer().install(CADPluginTarget(kind: .freecad, appURL: root)))
    }

    func testInstallsTheAddonAndTheMacroIntoEveryVersionFolder() throws {
        let a = try freecadFolder("v1-1")
        let b = try freecadFolder("v26-3")
        let sut = installer()
        XCTAssertEqual(sut.freecadState(), .notInstalled)

        try sut.install(CADPluginTarget(kind: .freecad, appURL: root))

        for folder in [a, b] {
            XCTAssertTrue(
                fm.fileExists(
                    atPath: folder.appendingPathComponent("Mod/Gyroglide/InitGui.py").path))
            XCTAssertTrue(
                fm.fileExists(atPath: folder.appendingPathComponent("Macro/Gyroglide.FCMacro").path)
            )
        }
        XCTAssertEqual(sut.freecadState(), .current("1.1.0"))
    }

    func testUpdatesAnOlderAddonAndRemovesTheManualInstall() throws {
        let folder = try freecadFolder("v1-1")
        let mod = folder.appendingPathComponent("Mod/Gyroglide")
        try fm.createDirectory(at: mod, withIntermediateDirectories: true)
        try "__version__ = \"1.0.0\"\n".write(
            to: mod.appendingPathComponent("gyroglide_freecad.py"), atomically: true,
            encoding: .utf8)
        let macros = folder.appendingPathComponent("Macro")
        try fm.createDirectory(at: macros, withIntermediateDirectories: true)
        try "__version__ = \"1.0.0\"\n# Gyroglide FreeCAD plugin\n".write(
            to: macros.appendingPathComponent("gyroglide_freecad.py"), atomically: true,
            encoding: .utf8)
        let sut = installer()
        XCTAssertEqual(sut.freecadState(), .outdated(installed: "1.0.0"))

        try sut.install(CADPluginTarget(kind: .freecad, appURL: root))

        XCTAssertEqual(sut.freecadState(), .current("1.1.0"))
        XCTAssertFalse(
            fm.fileExists(atPath: macros.appendingPathComponent("gyroglide_freecad.py").path))
    }

    func testKeepsAForeignFileWithTheModulesName() throws {
        let folder = try freecadFolder("v1-1")
        let macros = folder.appendingPathComponent("Macro")
        try fm.createDirectory(at: macros, withIntermediateDirectories: true)
        let foreign = macros.appendingPathComponent("gyroglide_freecad.py")
        try "print('my own script')\n".write(to: foreign, atomically: true, encoding: .utf8)

        try installer().install(CADPluginTarget(kind: .freecad, appURL: root))

        XCTAssertTrue(fm.fileExists(atPath: foreign.path))
    }

    func testWritesOnlyIntoFreeCADVersionFolders() throws {
        _ = try freecadFolder("v1-1")
        let other = try freecadFolder("Backups")
        let outside = root.appendingPathComponent("elsewhere")
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        try fm.createSymbolicLink(
            at: home.appendingPathComponent("Library/Application Support/FreeCAD/v9-9"),
            withDestinationURL: outside)

        try installer().install(CADPluginTarget(kind: .freecad, appURL: root))

        XCTAssertFalse(fm.fileExists(atPath: other.appendingPathComponent("Mod").path))
        XCTAssertFalse(fm.fileExists(atPath: outside.appendingPathComponent("Mod").path))
        XCTAssertFalse(PluginInstaller.isFreeCADVersionFolder("v1-1/../../x"))
        XCTAssertFalse(PluginInstaller.isFreeCADVersionFolder(".."))
    }

    func testABuildWithoutPluginsSaysSo() {
        let sut = PluginInstaller(
            home: home, bundledPlugins: nil, bundledVersion: "1.1.0", findApp: { _ in nil },
            run: { _, _ in (0, "") })
        XCTAssertEqual(sut.freecadState(), .notBundled)
        XCTAssertEqual(sut.rhinoState(major: 9), .notBundled)
    }

    // MARK: - Rhino

    func testInstallsTheRhinoPackageThroughYak() throws {
        let app = try rhinoApp()
        let sut = installer()
        XCTAssertEqual(sut.rhinoState(major: 9), .notInstalled)

        try sut.install(CADPluginTarget(kind: .rhino(major: 9), appURL: app))

        let call = try XCTUnwrap(yakCalls.first)
        XCTAssertEqual(call.count, 4)
        XCTAssertEqual(call.first, "install")
        XCTAssertTrue(call[1].hasPrefix("--source="))
        XCTAssertFalse(call[1].contains(" "), "Yak splits a source path at its spaces")
        XCTAssertEqual(Array(call.suffix(2)), ["gyroglide", "1.1.0"])
        XCTAssertEqual(sut.rhinoState(major: 9), .current("1.1.0"))
    }

    func testUpdatesAnOlderRhinoPackage() throws {
        let app = try rhinoApp()
        let manifest = home.appendingPathComponent(
            "Library/Application Support/McNeel/Rhinoceros/packages/9.0/gyroglide/manifest.txt")
        try fm.createDirectory(
            at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "1.0.0\n".write(to: manifest, atomically: true, encoding: .utf8)
        let sut = installer()
        XCTAssertEqual(sut.rhinoState(major: 9), .outdated(installed: "1.0.0"))

        try sut.install(CADPluginTarget(kind: .rhino(major: 9), appURL: app))

        XCTAssertEqual(yakCalls.first, ["uninstall", "gyroglide"])
        XCTAssertEqual(sut.rhinoState(major: 9), .current("1.1.0"))
    }

    func testReportsAFailedYakInstall() throws {
        let app = try rhinoApp()
        XCTAssertThrowsError(
            try installer(yakInstalls: false).install(
                CADPluginTarget(kind: .rhino(major: 9), appURL: app)))
    }

    func testReportsAMissingYak() {
        let app = root.appendingPathComponent("Rhino 8.app")
        XCTAssertThrowsError(
            try installer().install(CADPluginTarget(kind: .rhino(major: 8), appURL: app)))
    }

    func testOffersAnInstallOnlyWhereAClickCanDoIt() {
        XCTAssertTrue(PluginInstaller.canInstall(.notInstalled))
        XCTAssertTrue(PluginInstaller.canInstall(.outdated(installed: "1.0.0")))
        XCTAssertFalse(PluginInstaller.canInstall(.current("1.1.0")))
        XCTAssertFalse(PluginInstaller.canInstall(.needsFirstLaunch))
        XCTAssertFalse(PluginInstaller.canInstall(.notBundled))
    }

    func testListsNamesInPlainEnglish() {
        XCTAssertEqual(PluginInstaller.list([]), "")
        XCTAssertEqual(PluginInstaller.list(["FreeCAD"]), "FreeCAD")
        XCTAssertEqual(PluginInstaller.list(["FreeCAD", "Rhino 9"]), "FreeCAD and Rhino 9")
        XCTAssertEqual(
            PluginInstaller.list(["FreeCAD", "Rhino 8", "Rhino 9"]), "FreeCAD, Rhino 8 and Rhino 9")
    }
}
