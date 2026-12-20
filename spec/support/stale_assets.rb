require "open3"

class StaleAssets
  def initialize(root:, environment:)
    @root = Pathname.new(root)
    @environment = environment
  end

  def reasons
    [tailwind_reason, manifest_reason].compact
  end

  def refresh!
    found = reasons
    return false if found.empty?

    puts("Precompiling stale assets: #{found.join("; ")}")
    precompile!
    true
  end

  private

  attr_reader :root, :environment

  def tailwind_build = root.join("app/assets/builds/tailwind.css")

  def precompile!
    output, status = Open3.capture2e(
      root.join("bin/rails").to_s, "assets:precompile", chdir: root.to_s
    )
    raise("assets:precompile failed:\n#{output}") unless status.success?

    # tailwindcss leaves the build file alone when its output is unchanged, so
    # a touched source with no new class would otherwise look stale forever.
    FileUtils.touch(tailwind_build)
  end

  def tailwind_reason
    return "Tailwind build missing" unless tailwind_build.file?

    built_at = tailwind_build.mtime
    "Tailwind build older than app/" if app_sources.any? { it.mtime > built_at }
  end

  def app_sources
    builds_dir = "#{tailwind_build.dirname}/"
    Pathname.glob(root.join("app/**/*")).select do |path|
      path.file? && !path.to_s.start_with?(builds_dir)
    end
  end

  def manifest_reason
    manifest = root.glob("public/assets/.sprockets-manifest*.json").first
    return "asset manifest missing" unless manifest

    stale = stale_entry_count(JSON.parse(manifest.read).fetch("assets", {}))
    "#{stale} manifest #{"entry".pluralize(stale)} out of date" if stale > 0
  end

  def stale_entry_count(entries)
    entries.count do |logical, built|
      source = environment.find_asset(logical)
      source && source.digest_path != built
    end
  end
end

RSpec.configure do |config|
  config.before(:suite) do
    world = RSpec.world
    browser_run = world.example_groups.flat_map(&:descendants).any? do |group|
      world.filtered_examples[group].any? { it.metadata[:js] }
    end
    app = Rails.application
    stale = StaleAssets.new(root: app.root, environment: app.assets)

    if browser_run && stale.refresh!
      # sprockets-rails reads the manifest once at boot and hands that object
      # to ActionView, so new digests reach the pages only through a new one.
      app.assets_manifest = Sprockets::Railtie.build_manifest(app)
      ActionView::Base.assets_manifest = app.assets_manifest
    end
  end
end
