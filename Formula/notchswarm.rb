class Notchswarm < Formula
  desc "Shows your Claude Code and Codex sessions on the MacBook notch"
  homepage "https://github.com/tajioui/notchswarm"
  url "https://github.com/tajioui/notchswarm/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "REPLACE_WITH_SHA256_FROM_RELEASE_SH"
  license "MIT"
  head "https://github.com/tajioui/notchswarm.git", branch: "main"

  depends_on xcode: ["16.0", :build]
  depends_on macos: :sonoma

  def install
    ENV["SWIFT_BUILD_FLAGS"] = "--disable-sandbox"
    system "scripts/bundle.sh"
    prefix.install "build/Swarm.app"
  end

  def caveats
    <<~EOS
      Open Swarm (it lives on the notch, no Dock icon):
        open #{opt_prefix}/Swarm.app

      To keep it with your other apps instead:
        cp -R #{opt_prefix}/Swarm.app ~/Applications/
    EOS
  end

  test do
    hook = prefix/"Swarm.app/Contents/MacOS/swarm-hook"
    assert_predicate hook, :executable?
    ENV["SWARM_STATE_DIR"] = testpath/"sessions"
    pipe_output("#{hook} --agent claude", "garbage", 0)
    pipe_output("#{hook} --agent claude", '{"session_id":"t","hook_event_name":"UserPromptSubmit","cwd":"/tmp/x"}', 0)
    assert_match "thinking", (testpath/"sessions/claude-t.json").read
  end
end
