module ThemeLint
  PATTERN = /
    (?<![\w-])
    (?:[\w-]+:)*
    (?:bg-white|bg-gray-\d+|text-gray-\d+|border-gray-\d+)
    (?:\/\d+)?
    (?![\w-])
  /x
  OPT_OUT = "theme-lint:allow"
  ROOTS = %w[app/views app/components app/javascript].freeze

  def self.violations(roots: ROOTS, base: Rails.root)
    paths = roots.flat_map { Dir.glob(base.join(it, "**", "*")) }
    paths.select { File.file?(it) }.sort.flat_map do |path|
      File.readlines(path).each_with_index.flat_map do |line, index|
        next [] if line.include?(OPT_OUT)

        relative = Pathname.new(path).relative_path_from(base)
        line.scan(PATTERN).map { "#{relative}:#{index + 1}: #{it}" }
      end
    end
  end
end
