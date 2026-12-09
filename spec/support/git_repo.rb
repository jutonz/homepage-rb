require "fileutils"
require "open3"
require "tmpdir"

module GitRepo
  def git(root, *args)
    _out, err, status = Open3.capture3("git", *args, chdir: root)
    raise("git #{args.join(" ")} failed: #{err}") unless status.success?
  end

  def write(root, path, content = "# #{path}\n")
    full = File.join(root, path)
    FileUtils.mkdir_p(File.dirname(full))
    File.write(full, content)
  end

  def with_git_repo(base_files: ["README.md"])
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      git(root, "init", "-q", "-b", "main")
      git(root, "config", "user.email", "spec@example.com")
      git(root, "config", "user.name", "Spec")
      git(root, "config", "commit.gpgsign", "false")
      base_files.each { |path| write(root, path) }
      git(root, "add", "-A")
      git(root, "commit", "-q", "-m", "base")
      git(root, "switch", "-q", "-c", "feature")
      yield(root)
    end
  end
end
