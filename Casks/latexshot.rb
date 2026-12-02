cask "latexshot" do
  version "1.0.2"
  sha256 "eadebbe219d855e91556c62d2f253c882a7245a3dce3b9b017ddb6461a494f9f"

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
