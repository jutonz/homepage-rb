require_relative "../support/harness"

RSpec.describe "hprb docs" do
  def readme
    File.read(File.expand_path("../../README.md", __dir__))
  end

  def context_doc
    File.read(File.expand_path("../../../CONTEXT.md", __dir__))
  end

  def section(text, heading)
    text[/^#{Regexp.escape(heading)}\n(.*?)(?=^## |\z)/m, 1]
  end

  def command_rows
    table = section(readme, "## Commands")[/^\| Command.*?(?=\n\n)/m]
    rows = table.lines.grep(/\A\| `/)
    rows.map { |row| row.split("|").map(&:strip).values_at(1, 2) }
  end

  it "has one README command row per command, in help order" do
    expected = Hprb::Help::COMMANDS.map { |command| "`#{command.path}`" }

    paths = command_rows.map(&:first)

    expect(paths).to eq(expected)
    expect(expected.size).to eq(16)
  end

  it "uses each summary as the description of the README row" do
    expected = Hprb::Help::COMMANDS.map(&:summary)

    descriptions = command_rows.map(&:last)

    expect(descriptions).to eq(expected)
  end

  it "states the patch-only rule in the Release section" do
    release = section(readme, "## Release").split.join(" ")

    expect(release).to start_with(
      "An hprb change bumps only the patch version, for example 0.13.0 " \
      "to 0.13.1."
    )
  end

  it "tells the reader where help lives in the global options" do
    options = section(readme, "## Commands").split.join(" ")

    expect(options).to include(
      "- `-h` and `--help` print the top-level help. After a group or a " \
      "command, they print the help of that group or command."
    )
  end

  it "defines the three help terms in CONTEXT.md" do
    cli = section(context_doc, "## CLI")

    expect(cli).to include("**Top-level help** — what `hprb --help` prints")
    expect(cli).to include("**Group help** — what `hprb <group> --help`")
    expect(cli).to include("**Command help** — what `hprb <command> --help`")
  end
end
