require "open3"

RSpec.describe "bin/spec-shard" do
  def run_script(*args)
    script = File.expand_path("../../bin/spec-shard", __dir__)
    Bundler.with_original_env { Open3.capture3("ruby", script, *args) }
  end

  it "prints the spec files of the shard, one per line" do
    out, _err, status = run_script("system", "1", "1")

    expect(status.exitstatus).to eq(0)
    expect(out.lines.map(&:chomp))
      .to include("spec/system/issues/board_spec.rb")
  end

  it "exits 2 with a message for an invalid index" do
    out, err, status = run_script("unit", "0", "2")

    expect(status.exitstatus).to eq(2)
    expect(out).to eq("")
    expect(err).to include("spec-shard: index must be at least 1")
  end

  it "exits 2 with the usage for a wrong number of arguments" do
    out, err, status = run_script("unit", "1")

    expect(status.exitstatus).to eq(2)
    expect(out).to eq("")
    expect(err).to include("Usage: bin/spec-shard system|unit INDEX TOTAL")
  end
end
