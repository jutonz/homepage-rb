# == Schema Information
#
# Table name: plants_plant_images
# Database name: primary
#
#  id         :bigint           not null, primary key
#  taken_at   :datetime         not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  plant_id   :bigint           not null
#
# Indexes
#
#  index_plants_plant_images_on_plant_id  (plant_id)
#
# Foreign Keys
#
#  fk_rails_...  (plant_id => plants_plants.id)
#
require "rails_helper"

RSpec.describe Plants::PlantImage do
  it { is_expected.to(belong_to(:plant)) }
  it { is_expected.to(have_rich_text(:notes)) }

  it { is_expected.to(validate_presence_of(:file)) }
  it { is_expected.to(validate_presence_of(:taken_at)) }

  it "accepts an allowed image type" do
    record = build(:plants_plant_image, file: attachable("image/jpeg"))

    expect(record).to(be_valid)
  end

  %w[video/mp4 image/svg+xml].each do |type|
    it "refuses #{type}" do
      record = build(
        :plants_plant_image,
        file: attachable(type, filename: "x.bin")
      )

      expect(record).not_to(be_valid)
      expect(record.errors[:file])
        .to(eq(["has a type that is not allowed (#{type})"]))
    end
  end

  it "accepts an image of exactly 50 MB" do
    record = build(:plants_plant_image, file: attachable("image/png"))
    record.file.blob.byte_size = 52_428_800

    expect(record).to(be_valid)
  end

  it "refuses an image of 50 MB plus one byte" do
    record = build(:plants_plant_image, file: attachable("image/png"))
    record.file.blob.byte_size = 52_428_801

    expect(record).not_to(be_valid)
    expect(record.errors[:file]).to(eq(["is larger than 50 MB"]))
  end

  it "still saves a legacy file of a type that is not allowed" do
    record = create(
      :plants_plant_image,
      :legacy,
      file: attachable("image/tiff", bytes: UploadHelpers::TIFF_BYTES)
    )

    result = record.update(taken_at: 1.day.ago)

    expect(result).to(be(true))
  end

  it "has a valid factory" do
    expect(build(:plants_plant_image)).to(be_valid)
  end

  it "defines a :thumb variant on the file attachment" do
    variants =
      described_class.attachment_reflections["file"].named_variants

    expect(variants).to(have_key(:thumb))
  end
end
