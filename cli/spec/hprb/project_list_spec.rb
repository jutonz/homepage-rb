require_relative "../support/harness"

RSpec.describe Hprb::ProjectList do
  def build(projects)
    described_class.from_response({"projects" => projects}, "http://x")
  end

  it "pads the keys to the widest one in characters" do
    list = build([
      {"key" => "A", "name" => "a"}, {"key" => "Ünï", "name" => "b"},
      {"key" => "ABCD", "name" => "c"}
    ])

    expect(list.lines).to eq(["A     a", "Ünï   b", "ABCD  c"])
  end

  it "says there are no projects for an empty list" do
    list = build([])

    expect([list.lines, list.to_json]).to eq(
      [["No projects."], "{\"projects\":[]}"]
    )
  end

  it "keeps only key and name, in that order" do
    list = build([{"name" => "a", "id" => 1, "key" => "K"}])

    expect(list.to_json).to eq(
      "{\"projects\":[{\"key\":\"K\",\"name\":\"a\"}]}"
    )
  end

  it "rejects each bad shape with the unexpected-response error" do
    bad = [
      {}, {"projects" => nil}, {"projects" => {}}, {"projects" => [1]},
      {"projects" => [{"key" => 1, "name" => "a"}]},
      {"projects" => [{"key" => "k", "name" => nil}]},
      {"projects" => [{"key" => "k", "name" => 1}]},
      {"projects" => [{"key" => "k"}]}, {"projects" => [{"name" => "a"}]},
      {"projects" => [{"key" => "k", "name" => "a"}, nil]}
    ]

    messages = bad.map do |body|
      described_class.from_response(body, "http://x")
    rescue Hprb::Error => error
      [error.message, error.status]
    end

    expect(messages).to eq([["unexpected response from http://x", 1]] * 10)
  end
end
