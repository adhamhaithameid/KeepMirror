#!/usr/bin/env bash
# Writes Casks/keepmirror.rb for a release. Usage: update_cask.sh <version> <universal.zip>
set -euo pipefail

VERSION="${1:?version}"
ZIP="${2:?path to universal zip}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHA="$(shasum -a 256 "$ZIP" | awk '{ print $1 }')"

cat >"$ROOT_DIR/Casks/keepmirror.rb" <<CASK
cask "keepmirror" do
  version "$VERSION"
  sha256 "$SHA"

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
CASK
