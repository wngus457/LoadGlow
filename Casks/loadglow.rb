# release.sh updates version and sha256.
cask "loadglow" do
  version "1.0.2"
  sha256 "c241e1374d57df168602541ba1b02324214c02f4ba61ab69cb21ed15d9bb618b"

  url "https://github.com/wngus457/LoadGlow/releases/download/v#{version}/LoadGlow.dmg"
  name "LoadGlow"
  desc "Menu bar app that shows CPU, memory, and AI usage"
  homepage "https://github.com/wngus457/LoadGlow"

  auto_updates true
  depends_on macos: :ventura

  app "LoadGlow.app"

  uninstall quit: "io.github.wngus457.loadglow"

  zap trash: [
    "~/Library/Application Support/LoadGlow",
    "~/Library/Caches/io.github.wngus457.loadglow",
    "~/Library/Preferences/io.github.wngus457.loadglow.plist",
  ]
end
