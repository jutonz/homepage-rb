require_relative "../support/harness"

RSpec.describe Hprb::UploadProgress do
  def segment(percent, shown, total)
    "\rUploading a.jpg: #{percent}% (#{shown} / #{total} MB)"
  end

  def drive(sizes, total)
    out = StringIO.new
    progress = described_class.new(out, "a.jpg")
    sent = 0
    sizes.each do |size|
      sent += size
      progress.update(sent, total)
    end
    out.string
  end

  it "shows all eleven steps and the newline for an empty file's body" do
    output = drive([207, 2], 209)

    expect(output).to eq(
      (0..10).map { |k| segment(k * 10, "0.0", "0.0") }.join + "\n"
    )
  end

  it "shows the same eleven steps whatever the chunk sizes are" do
    total = 1_048_790
    big = drive([total], total)
    small = drive([207] + [16_384] * 63 + [total - 207 - 16_384 * 63], total)

    shown = ["0.0", "0.1", "0.2", "0.3", "0.4", "0.5", "0.6", "0.7", "0.8",
      "0.9", "1.0"]
    expected = shown.each_with_index.map { |mb, k|
      segment(k * 10, mb, "1.0")
    }.join + "\n"
    expect([big, small]).to eq([expected, expected])
  end

  it "shows each step once when the sent count does not move" do
    out = StringIO.new
    progress = described_class.new(out, "a.jpg")

    progress.update(5, 100)
    progress.update(5, 100)
    progress.update(9, 100)

    expect(out.string).to eq(segment(0, "0.0", "0.0"))
  end

  it "prints nothing on interrupt when no step was shown" do
    out = StringIO.new

    described_class.new(out, "a.jpg").interrupt

    expect(out.string).to eq("")
  end

  it "ends a started line on interrupt" do
    out = StringIO.new
    progress = described_class.new(out, "a.jpg")
    progress.update(50, 100)

    progress.interrupt

    expect(out.string).to eq(
      (0..5).map { |k| segment(k * 10, "0.0", "0.0") }.join + "\n"
    )
  end

  it "adds no second newline on interrupt after the last step" do
    out = StringIO.new
    progress = described_class.new(out, "a.jpg")
    progress.update(100, 100)

    progress.interrupt

    expect(out.string).to eq(
      (0..10).map { |k| segment(k * 10, "0.0", "0.0") }.join + "\n"
    )
  end
end
