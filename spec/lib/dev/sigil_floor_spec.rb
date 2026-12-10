require "open3"
require_relative "../../../lib/dev/sigil_floor"
require_relative "../../support/git_repo"

RSpec.describe SigilFloor do
  include GitRepo

  def source(sigil)
    sigil ? "# typed: #{sigil}\n\nclass Thing; end\n" : "class Thing; end\n"
  end

  def baseline(repo, strict: [], legacy: [], list: legacy)
    git(repo, "switch", "-q", "main")
    strict.each { |path| write(repo, path, source("strict")) }
    legacy.each { |path| write(repo, path, source("true")) }
    write(repo, SigilFloor::LIST, list.map { |path| "#{path}\n" }.join)
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", "baseline")
    git(repo, "switch", "-q", "-c", "work")
  end

  def commit(repo)
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", "change")
  end

  def violations(repo, base: "main")
    SigilFloor.new(root: repo, base:).violations
  end

  it "accepts a baseline of strict files and listed typed: true files" do
    with_git_repo do |repo|
      baseline(repo, strict: ["app/a.rb"], legacy: ["app/b.rb"])

      result = violations(repo)

      expect(result).to eq([])
    end
  end

  it "accepts a strong file outside the list" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb"])
      write(repo, "app/c.rb", source("strong"))
      commit(repo)

      result = violations(repo)

      expect(result).to eq([])
    end
  end

  it "rejects a new file below strict" do
    with_git_repo do |repo|
      baseline(repo, strict: ["app/a.rb"])
      write(repo, "app/new.rb", source("true"))
      commit(repo)

      result = violations(repo)

      expect(result).to eq(
        ["app/new.rb: must be typed: strict or strong, found true"]
      )
    end
  end

  it "rejects a migrated file that drops back to typed: true" do
    with_git_repo do |repo|
      baseline(repo, strict: ["app/a.rb"])
      write(repo, "app/a.rb", source("true"))
      write(repo, SigilFloor::LIST, "app/a.rb\n")
      commit(repo)

      result = violations(repo)

      expect(result).to eq([
        "app/a.rb: added to #{SigilFloor::LIST} after main; " \
          "new exceptions are not allowed"
      ])
    end
  end

  it "rejects a file with no sigil outside the list" do
    with_git_repo do |repo|
      baseline(repo, strict: ["app/a.rb"])
      write(repo, "app/new.rb", source(nil))
      commit(repo)

      result = violations(repo)

      expect(result).to eq(
        ["app/new.rb: must be typed: strict or strong, found no sigil"]
      )
    end
  end

  it "rejects a listed file whose sigil is missing" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb"])
      write(repo, "app/b.rb", source(nil))

      result = violations(repo)

      expect(result).to eq(
        ["app/b.rb: legacy entries must be typed: true, found no sigil"]
      )
    end
  end

  it "rejects a listed file downgraded to false or ignore" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb", "app/c.rb"])
      write(repo, "app/b.rb", source("false"))
      write(repo, "app/c.rb", source("ignore"))

      result = violations(repo)

      expect(result).to eq([
        "app/b.rb: legacy entries must be typed: true, found false",
        "app/c.rb: legacy entries must be typed: true, found ignore"
      ])
    end
  end

  it "rejects a stale entry for a file that no longer exists" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb"])
      FileUtils.rm(File.join(repo, "app/b.rb"))

      result = violations(repo)

      expect(result).to eq([
        "app/b.rb: listed in #{SigilFloor::LIST} but no such file " \
          "exists under app/"
      ])
    end
  end

  it "rejects an entry for a file that already migrated" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb"])
      write(repo, "app/b.rb", source("strict"))

      result = violations(repo)

      expect(result).to eq([
        "app/b.rb: already typed: strict, so remove it from " \
          "#{SigilFloor::LIST}"
      ])
    end
  end

  it "rejects a duplicate entry" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb"], list: ["app/b.rb", "app/b.rb"])

      result = violations(repo)

      expect(result).to eq(
        ["app/b.rb: listed more than once in #{SigilFloor::LIST}"]
      )
    end
  end

  it "rejects a new exception for an existing file" do
    with_git_repo do |repo|
      baseline(repo, strict: ["app/a.rb"], legacy: ["app/b.rb"])
      write(repo, "app/c.rb", source("true"))
      write(repo, SigilFloor::LIST, "app/b.rb\napp/c.rb\n")
      commit(repo)

      result = violations(repo)

      expect(result).to eq([
        "app/c.rb: added to #{SigilFloor::LIST} after main; " \
          "new exceptions are not allowed"
      ])
    end
  end

  it "accepts a shrinking list" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb", "app/c.rb"])
      write(repo, "app/b.rb", source("strict"))
      write(repo, SigilFloor::LIST, "app/c.rb\n")
      commit(repo)

      result = violations(repo)

      expect(result).to eq([])
    end
  end

  it "accepts a genuine rename of a listed file" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/old.rb"])
      git(repo, "mv", "app/old.rb", "app/new.rb")
      write(repo, SigilFloor::LIST, "app/new.rb\n")
      commit(repo)

      result = violations(repo)

      expect(result).to eq([])
    end
  end

  it "rejects an entry added next to an unrelated rename" do
    with_git_repo do |repo|
      baseline(repo, strict: ["app/a.rb"], legacy: ["app/old.rb"])
      git(repo, "mv", "app/a.rb", "app/z.rb")
      write(repo, "app/z.rb", source("true"))
      write(repo, SigilFloor::LIST, "app/old.rb\napp/z.rb\n")
      commit(repo)

      result = violations(repo)

      expect(result).to eq([
        "app/z.rb: added to #{SigilFloor::LIST} after main; " \
          "new exceptions are not allowed"
      ])
    end
  end

  it "skips the expansion check when the base has no list" do
    with_git_repo do |repo|
      write(repo, "app/b.rb", source("true"))
      write(repo, SigilFloor::LIST, "app/b.rb\n")
      commit(repo)

      result = violations(repo, base: "main")

      expect(result).to eq([])
    end
  end

  it "skips the expansion check when no base is given" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb"])
      write(repo, "app/c.rb", source("true"))
      write(repo, SigilFloor::LIST, "app/b.rb\napp/c.rb\n")

      result = violations(repo, base: nil)

      expect(result).to eq([])
    end
  end

  it "raises when the base ref does not exist" do
    with_git_repo do |repo|
      baseline(repo, legacy: ["app/b.rb"])

      expect { violations(repo, base: "origin/missing") }
        .to raise_error(SigilFloor::BaseUnavailable, /merge-base/)
    end
  end

  it "reads the sigil from a comment above the first line of code" do
    with_git_repo do |repo|
      baseline(repo)
      write(repo, "app/a.rb",
        "# frozen_string_literal: true\n# typed: strict\n")

      result = violations(repo)

      expect(result).to eq([])
    end
  end
end

RSpec.describe "bin/sigil-floor" do
  include GitRepo

  def run_script(repo, *args)
    FileUtils.mkdir_p(File.join(repo, "bin"))
    FileUtils.mkdir_p(File.join(repo, "lib/dev"))
    FileUtils.cp(File.expand_path("../../../bin/sigil-floor", __dir__),
      File.join(repo, "bin/sigil-floor"))
    FileUtils.cp(File.expand_path("../../../lib/dev/sigil_floor.rb", __dir__),
      File.join(repo, "lib/dev/sigil_floor.rb"))
    Open3.capture3(
      {"BUNDLE_GEMFILE" => File.expand_path("../../../Gemfile", __dir__)},
      "ruby", "-rbundler/setup", "bin/sigil-floor", *args, chdir: repo
    )
  end

  it "exits zero and says ok for a clean tree" do
    with_git_repo do |repo|
      write(repo, "app/a.rb", "# typed: strict\n")
      write(repo, SigilFloor::LIST, "")

      out, _err, status = run_script(repo)

      expect([out, status.exitstatus]).to eq(["sigil-floor: ok\n", 0])
    end
  end

  it "exits one and names the offending path" do
    with_git_repo do |repo|
      write(repo, "app/a.rb", "# typed: true\n")
      write(repo, SigilFloor::LIST, "")

      _out, err, status = run_script(repo)

      expect([status.exitstatus, err]).to match(
        [1, /app\/a\.rb: must be typed: strict or strong, found true/]
      )
    end
  end

  it "exits two for an explicit base that does not exist" do
    with_git_repo do |repo|
      write(repo, "app/a.rb", "# typed: strict\n")
      write(repo, SigilFloor::LIST, "")

      _out, err, status = run_script(repo, "--base", "origin/missing")

      expect([status.exitstatus, err]).to match([2, /merge-base/])
    end
  end
end
