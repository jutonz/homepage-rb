# typed: strict

require "open3"
require "sorbet-runtime"

class SigilFloor
  extend T::Sig

  SOURCE = "app"
  LIST = "sorbet/legacy_typed_true.txt"
  STRICT = T.let(%w[strict strong].freeze, T::Array[String])
  SIGIL = /\A#\s*typed:\s*(\w+)/

  class BaseUnavailable < StandardError; end

  sig { params(root: String, base: T.nilable(String)).void }
  def initialize(root:, base: nil)
    @root = root
    @base = base
  end

  sig { returns(T::Array[String]) }
  def violations
    [
      *duplicate_entries,
      *source_violations,
      *stale_entries,
      *expanded_entries
    ]
  end

  private

  sig { returns(String) }
  attr_reader :root

  sig { returns(T.nilable(String)) }
  attr_reader :base

  sig { returns(T::Array[String]) }
  def legacy_entries
    @legacy_entries ||= T.let(
      parse_list(File.read(File.join(root, LIST))),
      T.nilable(T::Array[String])
    )
  end

  sig { params(text: String).returns(T::Array[String]) }
  def parse_list(text)
    text.lines.map(&:strip).reject { |line| line.empty? }
  end

  sig { returns(T::Array[String]) }
  def duplicate_entries
    repeated = legacy_entries.tally.select { |_path, count| count > 1 }
    repeated.keys.map do |path|
      "#{path}: listed more than once in #{LIST}"
    end
  end

  sig { returns(T::Array[String]) }
  def source_violations
    source_paths.flat_map do |path|
      sigil = sigil_of(path)
      if legacy_entries.include?(path)
        legacy_violation(path, sigil)
      else
        floor_violation(path, sigil)
      end
    end
  end

  sig do
    params(path: String, sigil: T.nilable(String))
      .returns(T::Array[String])
  end
  def legacy_violation(path, sigil)
    return [] if sigil == "true"
    if STRICT.include?(sigil)
      ["#{path}: already typed: #{sigil}, so remove it from #{LIST}"]
    else
      ["#{path}: legacy entries must be typed: true, found " \
        "#{sigil || "no sigil"}"]
    end
  end

  sig do
    params(path: String, sigil: T.nilable(String))
      .returns(T::Array[String])
  end
  def floor_violation(path, sigil)
    return [] if STRICT.include?(sigil)
    ["#{path}: must be typed: strict or strong, found " \
      "#{sigil || "no sigil"}"]
  end

  sig { returns(T::Array[String]) }
  def stale_entries
    missing = legacy_entries.uniq - source_paths
    missing.map do |path|
      "#{path}: listed in #{LIST} but no such file exists under #{SOURCE}/"
    end
  end

  sig { returns(T::Array[String]) }
  def source_paths
    @source_paths ||= T.let(
      Dir.glob("#{SOURCE}/**/*.rb", base: root).sort,
      T.nilable(T::Array[String])
    )
  end

  sig { params(path: String).returns(T.nilable(String)) }
  def sigil_of(path)
    File.foreach(File.join(root, path)) do |line|
      stripped = line.strip
      next if stripped.empty?
      break unless stripped.start_with?("#")
      match = SIGIL.match(stripped)
      return match[1] if match
    end
    nil
  end

  sig { returns(T::Array[String]) }
  def expanded_entries
    return [] unless base && list_at_base?
    allowed = base_entries + renamed_from_base_entries
    (legacy_entries.uniq - allowed).map do |path|
      "#{path}: added to #{LIST} after #{base}; new exceptions are not " \
        "allowed"
    end
  end

  sig { returns(T::Boolean) }
  def list_at_base?
    _out, _err, status = git("cat-file", "-e", "#{merge_base}:#{LIST}")
    status.success? == true
  end

  sig { returns(T::Array[String]) }
  def base_entries
    out, err, status = git("show", "#{merge_base}:#{LIST}")
    unless status.success?
      raise(BaseUnavailable, "cannot read #{LIST} at base: #{err}")
    end
    parse_list(out)
  end

  sig { returns(T::Array[String]) }
  def renamed_from_base_entries
    out, err, status = git("diff", "-M", "--name-status",
      "--diff-filter=R", merge_base)
    unless status.success?
      raise(BaseUnavailable, "cannot diff against base: #{err}")
    end
    base_list = base_entries
    out.lines.filter_map do |line|
      _status, old_path, new_path = line.chomp.split("\t")
      new_path if base_list.include?(old_path)
    end
  end

  sig { returns(String) }
  def merge_base
    @merge_base ||= T.let(resolve_merge_base, T.nilable(String))
  end

  sig { returns(String) }
  def resolve_merge_base
    out, err, status = git("merge-base", T.must(base), "HEAD")
    unless status.success?
      raise(BaseUnavailable, "cannot find merge-base with #{base}: #{err}")
    end
    out.strip
  end

  sig { params(args: String).returns([String, String, Process::Status]) }
  def git(*args)
    Open3.capture3(*T.unsafe(["git", *args]), chdir: root)
  end
end
