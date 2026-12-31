cask "keepmirror" do
  version "1.1.0"
  sha256 "40ff0b979f5b402a9ec30ae38bef0c26a1cddc9b4915e10c7d746925290fb7c5"

  url "https://github.com/adhamhaithameid/KeepMirror/releases/download/v#{version}/KeepMirror-#{version}-universal.zip"
  name "KeepMirror"
  desc "Menu bar camera mirror"
  homepage "https://github.com/adhamhaithameid/KeepMirror"

  auto_updates true
  depends_on macos: ">= :ventura"

  app "KeepMirror.app"

  uninstall quit: "com.adhamhaithameid.keepmirror"

  zap trash: [
    "~/Library/Caches/com.adhamhaithameid.keepmirror",
    "~/Library/HTTPStorages/com.adhamhaithameid.keepmirror",
    "~/Library/Preferences/com.adhamhaithameid.keepmirror.plist",
  ]

  caveats <<~EOS
    KeepMirror is not notarized by Apple. If macOS blocks the first launch, open
    System Settings > Privacy & Security and click "Open Anyway".
  EOS
end
