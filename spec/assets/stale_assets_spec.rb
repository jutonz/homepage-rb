require "rails_helper"

RSpec.describe StaleAssets do
  def with_app_tree
    Dir.mktmpdir do |dir|
      root = Pathname.new(dir)
      %w[app/assets/builds app/views src public/assets].each do
        root.join(it).mkpath
      end
      yield(root)
    end
  end

  def write(root, path, body: "", mtime: Time.utc(2026, 1, 1))
    file = root.join(path)
    file.dirname.mkpath
    file.write(body)
    File.utime(mtime, mtime, file)
  end

  def environment(root)
    env = Sprockets::Environment.new(root.to_s)
    env.append_path(root.join("src").to_s)
    env
  end

  def write_manifest(root, assets)
    root.join("public/assets/.sprockets-manifest-abc.json")
      .write(JSON.generate({files: {}, assets:}))
  end

  def current_manifest(root)
    env = environment(root)
    assets = root.join("src").children.to_h do |source|
      logical = source.basename.to_s
      [logical, env.find_asset(logical).digest_path]
    end
    write_manifest(root, assets)
  end

  def checker(root)
    described_class.new(root:, environment: environment(root))
  end

  def reasons(root) = checker(root).reasons

  def fake_rails(root, script)
    write(root, "bin/rails", body: "#!/bin/sh\n#{script}\n")
    root.join("bin/rails").chmod(0o755)
  end

  it "finds nothing when the build and the manifest are current" do
    with_app_tree do |root|
      write(root, "app/views/a.html.erb", mtime: Time.utc(2026, 1, 1))
      write(root, "app/assets/builds/tailwind.css", mtime: Time.utc(2026, 1, 2))
      write(root, "src/a.js", body: "one")
      current_manifest(root)

      result = reasons(root)

      expect(result).to eq([])
    end
  end

  it "reports a Tailwind build older than a file under app" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css", mtime: Time.utc(2026, 1, 1))
      write(root, "app/views/a.html.erb", mtime: Time.utc(2026, 1, 2))
      current_manifest(root)

      result = reasons(root)

      expect(result).to eq(["Tailwind build older than app/"])
    end
  end

  it "treats a build as new as the newest app file as current" do
    with_app_tree do |root|
      write(root, "app/views/a.html.erb", mtime: Time.utc(2026, 1, 2))
      write(root, "app/assets/builds/tailwind.css", mtime: Time.utc(2026, 1, 2))
      current_manifest(root)

      result = reasons(root)

      expect(result).to eq([])
    end
  end

  it "ignores a newer file among the builds" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css", mtime: Time.utc(2026, 1, 1))
      write(root, "app/assets/builds/other.css", mtime: Time.utc(2026, 1, 2))
      current_manifest(root)

      result = reasons(root)

      expect(result).to eq([])
    end
  end

  it "reports a missing Tailwind build" do
    with_app_tree do |root|
      write(root, "app/views/a.html.erb")
      current_manifest(root)

      result = reasons(root)

      expect(result).to eq(["Tailwind build missing"])
    end
  end

  it "reports a missing manifest" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css")

      result = reasons(root)

      expect(result).to eq(["asset manifest missing"])
    end
  end

  it "counts the manifest entries whose digest differs from the source" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css")
      write(root, "src/a.js", body: "one")
      write(root, "src/b.js", body: "one")
      write(root, "src/c.js", body: "one")
      current_manifest(root)
      write(root, "src/a.js", body: "two")
      write(root, "src/b.js", body: "two")

      result = reasons(root)

      expect(result).to eq(["2 manifest entries out of date"])
    end
  end

  it "names a single stale manifest entry in the singular" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css")
      write(root, "src/a.js", body: "one")
      current_manifest(root)
      write(root, "src/a.js", body: "two")

      result = reasons(root)

      expect(result).to eq(["1 manifest entry out of date"])
    end
  end

  it "ignores a manifest entry whose source no longer exists" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css")
      write_manifest(root, {"gone.js" => "gone-abc.js"})

      result = reasons(root)

      expect(result).to eq([])
    end
  end

  it "reports both layers when both are stale" do
    with_app_tree do |root|
      write(root, "app/views/a.html.erb")

      result = reasons(root)

      expect(result).to eq(
        ["Tailwind build missing", "asset manifest missing"]
      )
    end
  end

  it "neither prints nor precompiles when nothing is stale" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css")
      current_manifest(root)
      fake_rails(root, "touch ran")

      result = nil
      expect { result = checker(root).refresh! }.not_to output.to_stdout

      expect(result).to be(false)
      expect(root.join("ran")).not_to exist
    end
  end

  it "prints the reasons and precompiles when an asset is stale" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css")
      fake_rails(root, "echo \"$1\" > ran")

      result = nil
      expect { result = checker(root).refresh! }.to output(
        "Precompiling stale assets: asset manifest missing\n"
      ).to_stdout

      expect(result).to be(true)
      expect(root.join("ran").read).to eq("assets:precompile\n")
    end
  end

  it "marks an unchanged Tailwind build current after a precompile" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css", mtime: Time.utc(2026, 1, 1))
      write(root, "app/views/a.html.erb", mtime: Time.utc(2026, 1, 2))
      current_manifest(root)
      fake_rails(root, "true")

      expect { checker(root).refresh! }.to output.to_stdout

      expect(reasons(root)).to eq([])
    end
  end

  it "raises with the precompile output when the precompile fails" do
    with_app_tree do |root|
      write(root, "app/assets/builds/tailwind.css")
      fake_rails(root, "echo broken build; exit 1")

      action = -> { checker(root).refresh! }

      expect(&action).to output.to_stdout.and raise_error(
        RuntimeError, "assets:precompile failed:\nbroken build\n"
      )
    end
  end
end
