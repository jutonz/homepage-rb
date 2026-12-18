require "bundler"
require "open3"

module UnbundledProcess
  def capture_unbundled(env, *cmd)
    Open3.capture3(child_env(env), *cmd, unsetenv_others: true)
  end

  def popen_unbundled(env, *cmd, &)
    Open3.popen3(child_env(env), *cmd, unsetenv_others: true, &)
  end

  def unbundled_path(prefix_dir)
    "#{prefix_dir}:#{Bundler.unbundled_env.fetch("PATH")}"
  end

  private

  def child_env(env)
    Bundler.unbundled_env.merge("RUBYOPT" => "--disable-gems", **env)
  end
end
