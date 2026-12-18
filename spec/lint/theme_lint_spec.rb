require "rails_helper"

RSpec.describe ThemeLint do
  def scan(files)
    Dir.mktmpdir do |dir|
      base = Pathname.new(dir)
      files.each do |path, body|
        base.join(path).dirname.mkpath
        base.join(path).write(body)
      end
      described_class.violations(base:)
    end
  end

  it "reports a plain hit with file and line" do
    result = scan("app/views/a.html.erb" => "<p>\n<i class=\"bg-white\">")

    expect(result).to eq(["app/views/a.html.erb:2: bg-white"])
  end

  it "reports a prefixed hit with its whole prefix chain" do
    result = scan(
      "app/views/a.html.erb" =>
        "<i class=\"hover:bg-gray-50 dark:text-gray-100\">"
    )

    expect(result).to eq(
      [
        "app/views/a.html.erb:1: hover:bg-gray-50",
        "app/views/a.html.erb:1: dark:text-gray-100"
      ]
    )
  end

  it "reports a hit behind a chain of variant prefixes" do
    result = scan("app/views/a.html.erb" => "<i class=\"md:hover:bg-gray-50\">")

    expect(result).to eq(["app/views/a.html.erb:1: md:hover:bg-gray-50"])
  end

  it "reports a hit in a nested directory" do
    result = scan("app/views/todo/rooms/a.html.erb" => "bg-white")

    expect(result).to eq(["app/views/todo/rooms/a.html.erb:1: bg-white"])
  end

  it "reports an opacity hit" do
    result = scan("app/views/a.html.erb" => "<i class=\"bg-white/50\">")

    expect(result).to eq(["app/views/a.html.erb:1: bg-white/50"])
  end

  it "reports hits in rb, erb and js files" do
    result = scan(
      "app/components/c.rb" => "\"text-gray-500\"",
      "app/views/v.html.erb" => "border-gray-200",
      "app/javascript/j.js" => "\"bg-gray-200\""
    )

    expect(result).to eq(
      [
        "app/components/c.rb:1: text-gray-500",
        "app/javascript/j.js:1: bg-gray-200",
        "app/views/v.html.erb:1: border-gray-200"
      ]
    )
  end

  it "reports two hits as two path:line entries" do
    result = scan(
      "app/views/a.html.erb" => "bg-white\nok\ntext-gray-900"
    )

    expect(result).to eq(
      [
        "app/views/a.html.erb:1: bg-white",
        "app/views/a.html.erb:3: text-gray-900"
      ]
    )
  end

  it "skips a line with the opt-out marker and reports the next line" do
    result = scan(
      "app/views/a.html.erb" =>
        "bg-gray-600 <%# theme-lint:allow same in both Themes %>\nbg-white"
    )

    expect(result).to eq(["app/views/a.html.erb:2: bg-white"])
  end

  it "passes token utilities and look-alike names" do
    result = scan(
      "app/views/a.html.erb" =>
        "bg-surface text-fg-muted bg-white-ish xbg-white text-gray-ish"
    )

    expect(result).to eq([])
  end

  it "scans nothing outside its roots" do
    result = scan("app/models/m.rb" => "bg-white")

    expect(result).to eq([])
  end

  it "finds no raw neutral utility in the real tree" do
    expect(described_class.violations).to eq([])
  end
end
