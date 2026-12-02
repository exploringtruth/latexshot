cask "latexshot" do
  version "1.0.1"
  sha256 "aecd74dce254d15472a63aedd047d02b62c65c5229b9f024424e10de22fa3278"

  url "https://github.com/exploringtruth/latexshot/releases/download/v#{version}/LaTeXShot.dmg"
  name "LaTeXShot"
  desc "Capture printed equations and copy them as LaTeX"
  homepage "https://exploringtruth.github.io/latexshot/"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "LaTeXShot.app"

  caveats <<~EOS
    LaTeXShot v#{version} is ad-hoc signed and unnotarized.
    See the first-launch instructions if macOS blocks the app.
    https://github.com/exploringtruth/latexshot#if-macos-blocks-the-app
  EOS
end
