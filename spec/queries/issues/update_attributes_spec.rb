require "rails_helper"

RSpec.describe Issues::UpdateAttributes, ".call" do
  def call(**values)
    blanks = {title: nil, status: nil, description: nil, pr_url: nil}
    described_class.call(**blanks.merge(values))
  end

  it "builds the attributes from four values" do
    attributes = call(
      title: "Fix", status: "done", description: "d", pr_url: "https://x.y"
    )

    expect(attributes).to eql({
      title: "Fix", status: "done", description: "d", pr_url: "https://x.y"
    })
  end

  it "turns a status that is not a key into an empty string" do
    expect(call(status: "In Progress")).to eql({status: ""})
  end

  it "turns a value that is not a string into an empty string" do
    attributes = call(title: 5, description: ["x"], pr_url: {"a" => 1})

    expect(attributes).to eql({title: "", description: "", pr_url: ""})
  end

  it "keeps an empty pr_url and an empty description" do
    attributes = call(pr_url: "", description: "")

    expect(attributes).to eql({description: "", pr_url: ""})
  end

  it "keeps the text of a description as it is" do
    expect(call(description: "a\r\nb")).to eql({description: "a\r\nb"})
  end
end
