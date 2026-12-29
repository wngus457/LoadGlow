import XCTest
@testable import LoadGlow

final class InstallerCleanupTests: XCTestCase {
    /// Whatever this returns is offered for the Trash, so anything that is not surely the installer must stay out.
    func testOnlyOpenLoadGlowImagesAreInstallers() throws {
        func image(_ path: String, _ mountPoints: String?...) -> [String: Any] {
            ["image-path": path, "system-entities": mountPoints.map { $0.map { ["mount-point": $0] } ?? ["dev-entry": "/dev/disk9"] }]
        }
        let info: [String: Any] = ["images": [
            image("/Users/a/Downloads/LoadGlow.dmg", nil, "/Volumes/LoadGlow"),
            image("/Users/a/Downloads/LoadGlow (1).dmg", nil, "/Volumes/LoadGlow 1"),
            image("/Users/a/Downloads/Other.dmg", "/Volumes/LoadGlow 2"),
            image("/Users/a/Downloads/LoadGlow-photos.dmg", "/Volumes/LoadGlow 3"),
            image("/Users/a/Downloads/LoadGlow.dmg", "/Volumes/LoadGlow photos"),
            // How Sparkle opens an update.
            image("/Users/a/Library/Caches/x/LoadGlow.dmg", "/Volumes/2F1C9A"),
            image("/Users/a/Downloads/LoadGlow.dmg", nil),
        ]]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        XCTAssertEqual(openInstallers(in: data).map(\.image.lastPathComponent), ["LoadGlow.dmg", "LoadGlow (1).dmg"])
        XCTAssertEqual(openInstallers(in: data).map(\.volume.path), ["/Volumes/LoadGlow", "/Volumes/LoadGlow 1"])
        XCTAssertEqual(openInstallers(in: Data()), [])
    }
}
