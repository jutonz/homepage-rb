# typed: strict

require "sorbet-runtime"

class SpecShard
  extend T::Sig

  class Selection < T::Struct
    const :patterns, T::Array[String]
    const :excluded_dir, T.nilable(String)
  end

  SYSTEM_DIR = "spec/system"
  SELECTIONS = T.let(
    {
      "system" => Selection.new(patterns: ["#{SYSTEM_DIR}/**/*_spec.rb"]),
      "unit" => Selection.new(
        patterns: ["spec/**/*_spec.rb", "cli/spec/**/*_spec.rb"],
        excluded_dir: "#{SYSTEM_DIR}/"
      )
    }.freeze,
    T::Hash[String, Selection]
  )

  class InvalidArgument < StandardError; end

  sig do
    params(root: String, selection: String, index: String, total: String)
      .void
  end
  def initialize(root:, selection:, index:, total:)
    @root = root
    @selection = T.let(
      SELECTIONS.fetch(selection) do
        raise(InvalidArgument, "unknown selection #{selection.inspect}," \
          " expected one of #{SELECTIONS.keys.join(", ")}")
      end,
      Selection
    )
    @total = T.let(whole_number("total", total), Integer)
    @index = T.let(whole_number("index", index), Integer)
    return if @index.between?(1, @total)

    raise(InvalidArgument, "index must be between 1 and #{@total}," \
      " got #{@index}")
  end

  sig { returns(T::Array[String]) }
  def files
    groups.fetch(index - 1).sort
  end

  private

  sig { returns(String) }
  attr_reader :root

  sig { returns(Selection) }
  attr_reader :selection

  sig { returns(Integer) }
  attr_reader :index

  sig { returns(Integer) }
  attr_reader :total

  sig { params(name: String, value: String).returns(Integer) }
  def whole_number(name, value)
    number = Integer(value, 10)
    raise(InvalidArgument, "#{name} must be at least 1") if number < 1

    number
  rescue ArgumentError
    raise(InvalidArgument, "#{name} must be a whole number," \
      " got #{value.inspect}")
  end

  sig { returns(T::Array[T::Array[String]]) }
  def groups
    groups = Array.new(total) { [] }
    loads = Array.new(total, 0)
    paths_and_line_counts.each do |path, size|
      lightest = loads.each_index.min_by { |group| [loads[group], group] }
      groups.fetch(T.must(lightest)) << path
      loads[T.must(lightest)] += size
    end
    groups
  end

  sig { returns(T::Array[[String, Integer]]) }
  def paths_and_line_counts
    selected_files
      .map { |path| [path, File.foreach(File.join(root, path)).count] }
      .sort_by { |path, size| [-size, path] }
  end

  sig { returns(T::Array[String]) }
  def selected_files
    paths = selection.patterns.flat_map do |pattern|
      Dir.glob(pattern, base: root)
    end
    excluded = selection.excluded_dir
    paths = paths.reject { |path| path.start_with?(excluded) } if excluded
    paths.uniq
  end
end
