# DRAFT cask. Not for use yet: it needs a published release first.
#
# Before it is used, a maintainer must:
#   1. Publish the release (docs/RELEASING.md), so the URL below exists.
#   2. Replace REPLACE_AFTER_RELEASE with the hash in MacWindowHopper-<version>.dmg.sha256 from that release.
#   3. Check the version and the URL, then test with `brew install --cask` on a Mac you control.
# The DMG is not signed or notarized, so the first launch needs the steps in the README (Install).
cask "macwindowhopper" do
  version "0.2.0"
  sha256 "b21160bd769dcc0c67c6d9fde2856b975fa7ae0ad3d1b3032e50ded20ccca730"

  url "https://github.com/jovylle/macwindowhopper/releases/download/v#{version}/MacWindowHopper-#{version}.dmg"
  name "MacWindowHopper"
  desc "Window switcher for the windows on the current screen"
  homepage "https://github.com/jovylle/macwindowhopper"

  depends_on macos: ">= :ventura"

  app "MacWindowHopper.app"

  zap trash: "~/Library/Preferences/com.jovylle.macwindowhopper.plist"
end
