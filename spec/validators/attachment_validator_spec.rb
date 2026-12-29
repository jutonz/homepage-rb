require "rails_helper"

RSpec.describe AttachmentValidator do
  def attached(content_type, byte_size)
    blob = Struct.new(:content_type, :byte_size).new(content_type, byte_size)
    Struct.new(:blob).new(blob)
  end

  def holder_class
    Class.new {
      include ActiveModel::Validations

      attr_accessor :file, :changed

      def self.name = "FileHolder"

      validates(
        :file,
        attachment: {max_sizes: {"image/png" => 100, "video/mp4" => 5000}}
      )

      def attachment_changes
        changed ? {"file" => :change} : {}
      end
    }
  end

  def holder(content_type, byte_size, changed: true)
    record = holder_class.new
    record.file = attached(content_type, byte_size)
    record.changed = changed
    record
  end

  it "refuses a type that is not a key and names the type" do
    record = holder("image/svg+xml", 1)

    expect(record).not_to be_valid
    expect(record.errors[:file])
      .to eq(["has a type that is not allowed (image/svg+xml)"])
  end

  it "refuses a file one byte over the limit and names the limit" do
    record = holder("image/png", 101)

    expect(record).not_to be_valid
    expect(record.errors[:file]).to eq(["is larger than 100 Bytes"])
  end

  it "applies the limit of the file's own type" do
    record = holder("video/mp4", 5000)

    expect(record).to be_valid
  end

  it "skips the checks when the attachment did not change" do
    record = holder("image/svg+xml", 10**12, changed: false)

    expect(record).to be_valid
  end

  it "skips the checks when nothing is attached" do
    record = holder_class.new
    record.file = Struct.new(:blob).new(nil)
    record.changed = true

    expect(record).to be_valid
  end
end
