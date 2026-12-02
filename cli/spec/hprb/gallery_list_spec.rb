require_relative "../support/harness"

RSpec.describe Hprb::GalleryList do
  def build(galleries)
    described_class.from_response({"galleries" => galleries}, "http://x")
  end

  it "right-aligns the ids to the widest one" do
    list = build([
      {"id" => 7, "name" => "a"}, {"id" => 1234, "name" => "b"},
      {"id" => 56, "name" => "c"}
    ])

    expect(list.lines).to eq(["   7  a", "1234  b", "  56  c"])
  end

  it "says there are no galleries for an empty list" do
    list = build([])

    expect([list.lines, list.to_json]).to eq(
      [["No galleries."], "{\"galleries\":[]}"]
    )
  end

  it "keeps only id and name, in that order" do
    list = build([{"name" => "a", "hidden" => true, "id" => 1}])

    expect(list.to_json).to eq("{\"galleries\":[{\"id\":1,\"name\":\"a\"}]}")
  end

  it "escapes JSON in a name" do
    list = build([{"id" => 1, "name" => "q\"\\\t"}])

    expect(list.to_json).to eq(
      "{\"galleries\":[{\"id\":1,\"name\":\"q\\\"\\\\\\t\"}]}"
    )
  end

  it "rejects each bad shape with the unexpected-response error" do
    bad = [
      {}, {"galleries" => nil}, {"galleries" => {}},
      {"galleries" => [1]}, {"galleries" => [{"id" => "1", "name" => "a"}]},
      {"galleries" => [{"id" => 1.5, "name" => "a"}]},
      {"galleries" => [{"id" => 1, "name" => nil}]},
      {"galleries" => [{"id" => 1, "name" => 5}]},
      {"galleries" => [{"id" => 1}]}, {"galleries" => [{"name" => "a"}]},
      {"galleries" => [{"id" => 1, "name" => "a"}, nil]}
    ]

    messages = bad.map do |body|
      described_class.from_response(body, "http://x")
    rescue Hprb::Error => error
      [error.message, error.status]
    end

    expect(messages).to eq([["unexpected response from http://x", 1]] * 11)
  end
end
