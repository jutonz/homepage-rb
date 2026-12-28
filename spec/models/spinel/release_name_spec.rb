require "rails_helper"

RSpec.describe Spinel::ReleaseName do
  describe ".parse" do
    it "reads a release name as a date" do
      name = described_class.parse("2026.11.29")

      expect(name.to_s).to eql("2026.11.29")
      expect(name.date).to eql(Date.new(2026, 11, 29))
      expect(name.serial).to eql(0)
    end

    it "reads a same-day release name with a serial" do
      name = described_class.parse("2026.12.22.1")

      expect(name.to_s).to eql("2026.12.22.1")
      expect(name.date).to eql(Date.new(2026, 12, 22))
      expect(name.serial).to eql(1)
    end

    it "raises for a name that is not a YYYY.MM.DD date" do
      malformed = [
        "v2026.12.06", "2026.1.6", "2026.02.30", "2026.11.29x",
        "2026.11.29\n", "", "master", "2026.12.22.", "2026.12.22.0",
        "2026.12.22.01", "2026.12.22.1x", "2026.12.22.1.1"
      ]

      malformed.each do |text|
        expect { described_class.parse(text) }.to raise_error(
          described_class::Malformed,
          "Not a Spinel release name: #{text.inspect}"
        )
      end
    end

    it "raises for nil" do
      expect { described_class.parse(nil) }.to raise_error(
        described_class::Malformed, "Not a Spinel release name: nil"
      )
    end
  end

  describe "#<=>" do
    it "does not compare with anything but a release name" do
      name = described_class.parse("2026.11.29")

      expect(name <=> "2026.11.29").to be_nil
      expect(name).not_to eq("2026.11.29")
      expect { name < "2026.11.30" }.to raise_error(ArgumentError)
    end

    it "orders names as dates across a year boundary" do
      later = described_class.parse("2027.01.03")
      earlier = described_class.parse("2026.12.31")

      expect(later).to be > earlier
      expect(earlier).to be < later
      expect(later).to eq(described_class.parse("2027.01.03"))
    end

    it "orders names across a month boundary" do
      later = described_class.parse("2026.10.01")
      earlier = described_class.parse("2026.09.30")

      expect(later).to be > earlier
    end

    it "orders same-day names by serial" do
      first = described_class.parse("2026.12.22")
      second = described_class.parse("2026.12.22.1")
      third = described_class.parse("2026.12.22.2")
      tenth = described_class.parse("2026.12.22.10")

      expect([tenth, third, first, second].sort)
        .to eql([first, second, third, tenth])
      expect(described_class.parse("2026.12.23")).to be > tenth
      expect(second).to eq(described_class.parse("2026.12.22.1"))
    end
  end
end
