# release.sh updates version and sha256.
cask "loadglow" do
  version "1.0.1"
  sha256 "ae4f22c7d1a90e32aa8ec643d3ccf38f590f40421a39fe0661ea4b94d447835e"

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
