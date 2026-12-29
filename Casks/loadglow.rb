# release.sh updates version and sha256.
cask "loadglow" do
  version "1.0.0"
  sha256 "b25d13a647d878a764b2480a21f28690e4b7e6a30761a688dd01cce3224877b0"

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
