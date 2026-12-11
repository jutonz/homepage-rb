require "fileutils"

module ScriptFiles
  def write_file(path, body)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, body)
  end

  def write_script(path, body)
    write_file(path, body)
    File.chmod(0o755, path)
  end
end
