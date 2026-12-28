class Dialbar < Formula
  desc "Configure the ANTICATER VK-01 volume knob from the macOS menu bar"
  homepage "https://github.com/lincyin/anticater-vk01-macos"
  url "https://github.com/lincyin/anticater-vk01-macos/archive/refs/tags/v1.1.1.tar.gz"
  sha256 "f474192128cb9be1378f489b23c21237475a7d898fa0f810aad21ba00384f34a"
  license "MIT"

  depends_on arch: :arm64
  depends_on macos: :sonoma

  def install
    system "./build.sh", libexec
    (bin/"dialbar").write <<~SH
      #!/bin/sh
      exec /usr/bin/open "#{opt_libexec}/DialBar.app"
    SH
  end

  def caveats
    <<~EOS
      Run dialbar to open the menu bar app.
      Quit any other copy of DialBar before opening this one.
    EOS
  end

  test do
    app = libexec/"DialBar.app"
    assert_path_exists app/"Contents/MacOS/DialBar"
    assert_equal "arm64", shell_output("/usr/bin/lipo -archs '#{app}/Contents/MacOS/DialBar'").strip
    system "/usr/bin/codesign", "--verify", "--strict", app
  end
end
