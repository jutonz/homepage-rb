require "rails_helper"

RSpec.describe Issues::AttributeCoercion do
  describe ".text" do
    it "keeps a string as it is" do
      expect(described_class.text("a\r\n")).to eql("a\r\n")
    end

    it "turns a value that is not a string into an empty string" do
      results = [5, ["x"], {"a" => 1}, true].map do |value|
        described_class.text(value)
      end

      expect(results).to eql([""] * 4)
    end
  end

  describe ".status" do
    it "keeps nil as nil" do
      expect(described_class.status(nil)).to be_nil
    end

    it "keeps an enum key" do
      expect(described_class.status("in_progress")).to eql("in_progress")
    end

    it "turns a name that is not an enum key into an empty string" do
      expect(described_class.status("In Progress")).to eql("")
    end

    it "turns an empty string into an empty string" do
      expect(described_class.status("")).to eql("")
    end
  end
end
