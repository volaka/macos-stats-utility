class Menustats < Formula
  desc "Menu bar app with live CPU, GPU, memory, disk and network graphs"
  homepage "https://volaka.github.io/macos-stats-utility/"
  url "__URL__"
  sha256 "__SHA256__"
  license "MIT"

  depends_on macos: :tahoe

  def install
    prefix.install "MenuStats.app"
    (bin/"menustats").write <<~SH
      #!/bin/sh
      exec open "#{opt_prefix}/MenuStats.app"
    SH
  end

  service do
    run opt_prefix/"MenuStats.app/Contents/MacOS/MenuStats"
    run_type :immediate
    log_path var/"log/menustats.log"
    error_log_path var/"log/menustats.log"
  end

  def caveats
    <<~EOS
      Start MenuStats now and at every login:
        brew services start volaka/tap/menustats

      Or start it once with:
        menustats

      To also have it in Applications (remove any copy you put there by hand first):
        ln -s #{opt_prefix}/MenuStats.app /Applications/MenuStats.app
    EOS
  end

  test do
    assert_match "MenuStats #{version}", shell_output("#{prefix}/MenuStats.app/Contents/MacOS/MenuStats --version")
  end
end
