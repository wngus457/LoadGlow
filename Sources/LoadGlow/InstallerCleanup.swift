import AppKit

/// A disk image that LoadGlow was installed from and that is still open.
struct Installer: Equatable {
    let image: URL
    let volume: URL
}

/// Reads `hdiutil info -plist`. Goes by names only, because looking inside the disk could make macOS ask for permission.
func openInstallers(in info: Data) -> [Installer] {
    struct Info: Decodable {
        struct Image: Decodable {
            let path: String
            let entities: [Entity]?
            enum CodingKeys: String, CodingKey { case path = "image-path", entities = "system-entities" }
        }
        struct Entity: Decodable {
            let mountPoint: String?
            enum CodingKeys: String, CodingKey { case mountPoint = "mount-point" }
        }
        let images: [Image]
    }
    guard let images = try? PropertyListDecoder().decode(Info.self, from: info).images else { return [] }
    return images.compactMap { image in
        let file = URL(fileURLWithPath: image.path)
        // A second download is "LoadGlow (1).dmg", and a second open disk is "/Volumes/LoadGlow 1".
        guard file.lastPathComponent.wholeMatch(of: #/LoadGlow( ?\(?\d+\)?)?\.dmg/#) != nil,
              let volume = image.entities?.compactMap(\.mountPoint).first(where: { $0.wholeMatch(of: #//Volumes/LoadGlow( \d+)?/#) != nil })
        else { return nil }
        return Installer(image: file, volume: URL(fileURLWithPath: volume))
    }
}

/// After the app was dragged to the Applications folder, offers to throw away what it came in. Asks once per version.
@MainActor
func offerToRemoveInstaller() async {
    let applications = FileManager.default.urls(for: .applicationDirectory, in: [.localDomainMask, .userDomainMask]).map(\.path)
    guard applications.contains(Bundle.main.bundleURL.deletingLastPathComponent().path),
          let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
          UserDefaults.standard.string(forKey: "installerAskedVersion") != version else { return }
    let installers = await Task.detached {
        openInstallers(in: diskImageInfo()).filter { FileManager.default.fileExists(atPath: $0.image.path) }
    }.value
    guard !installers.isEmpty else { return }
    // Not from inside this task: an open alert would hold up everything else on the main actor, such as the menu bar.
    RunLoop.main.perform {
        MainActor.assumeIsolated {
            UserDefaults.standard.set(version, forKey: "installerAskedVersion")
            let alert = NSAlert()
            alert.messageText = localized("Move the installer to the Trash?")
            alert.informativeText = localized("LoadGlow is installed, so you no longer need the file you downloaded.")
                + "\n\n" + installers.map(\.image.lastPathComponent).joined(separator: "\n")
            alert.addButton(withTitle: localized("Move to Trash"))
            alert.addButton(withTitle: localized("Keep"))
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            do {
                for installer in installers { try remove(installer) }
            } catch {
                let failure = NSAlert(error: error)
                failure.messageText = localized("Could not move the installer to the Trash.")
                failure.informativeText = error.localizedDescription
                failure.runModal()
            }
        }
    }
}

func remove(_ installer: Installer) throws {
    try NSWorkspace.shared.unmountAndEjectDevice(at: installer.volume)
    try FileManager.default.trashItem(at: installer.image, resultingItemURL: nil)
}

private func diskImageInfo() -> Data {
    let process = Process(), output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
    process.arguments = ["info", "-plist"]
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return Data() }
    return output.fileHandleForReading.readDataToEndOfFile()
}
