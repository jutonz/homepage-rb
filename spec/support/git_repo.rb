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

  TEMPLATES = Hash.new do |templates, base_files|
    templates[base_files] = GitRepo.build_template(base_files)
  end

  def self.build_template(base_files)
    dir = Dir.mktmpdir
    at_exit { FileUtils.remove_entry(dir) }
    root = File.realpath(dir)
    helper = Object.new.extend(GitRepo)
    helper.git(root, "init", "-q", "--template=", "-b", "main")
    helper.git(root, "config", "user.email", "spec@example.com")
    helper.git(root, "config", "user.name", "Spec")
    helper.git(root, "config", "commit.gpgsign", "false")
    base_files.each { |path| helper.write(root, path) }
    helper.git(root, "add", "-A")
    helper.git(root, "commit", "-q", "-m", "base")
    helper.git(root, "switch", "-q", "-c", "feature")
    root
  end

  def with_git_repo(base_files: ["README.md"])
    template = TEMPLATES[base_files.dup.freeze]
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      FileUtils.cp_r("#{template}/.", root)
      yield(root)
    end
  end
end
