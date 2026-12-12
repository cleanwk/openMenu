#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tap=${1:?Pass the path to the private homebrew-private checkout}
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
revision=$(git rev-parse "v$version^{commit}")
mkdir -p "$tap/Formula"
cat > "$tap/Formula/openmenu.rb" <<RUBY
class Openmenu < Formula
  desc "Search and copy personal prompts and bookmarks from the menu bar"
  homepage "https://github.com/cleanwk/openMenu"
  url "ssh://git@github.com/cleanwk/openMenu.git",
      tag:      "v$version",
      revision: "$revision"
  version "$version"

  depends_on xcode: ["16.0", :build]
  depends_on arch: :arm64
  depends_on macos: :sequoia

  def install
    ENV["MACOSX_DEPLOYMENT_TARGET"] = "15.0"
    system "/bin/bash", "scripts/build.sh", "--formula"
    prefix.install "dist/OpenMenu.app"
    (bin/"openmenu").write <<~SH
      #!/bin/bash
      exec /usr/bin/open "#{opt_prefix}/OpenMenu.app"
    SH
  end

  test do
    system "/usr/bin/codesign", "--verify", "--strict", prefix/"OpenMenu.app"
    assert_predicate prefix/"OpenMenu.app/Contents/MacOS/OpenMenu", :executable?
  end
end
RUBY
