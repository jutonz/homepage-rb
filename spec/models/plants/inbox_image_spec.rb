# == Schema Information
#
# Table name: plants_inbox_images
# Database name: primary
#
#  id         :bigint           not null, primary key
#  taken_at   :datetime         not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_plants_inbox_images_on_user_id  (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#
require "rails_helper"

RSpec.describe Plants::InboxImage do
  it { is_expected.to(belong_to(:user)) }

  it { is_expected.to(validate_presence_of(:file)) }
  it { is_expected.to(validate_presence_of(:taken_at)) }

  it "accepts an allowed image type" do
    record = build(:plants_inbox_image, file: attachable("image/jpeg"))

    expect(record).to(be_valid)
  end

  %w[video/mp4 image/svg+xml].each do |type|
    it "refuses #{type}" do
      record = build(
        :plants_inbox_image,
        file: attachable(type, filename: "x.bin")
      )

      expect(record).not_to(be_valid)
      expect(record.errors[:file])
        .to(eq(["has a type that is not allowed (#{type})"]))
    end
  end

  it "accepts an image of exactly 50 MB" do
    record = build(:plants_inbox_image, file: attachable("image/png"))
    record.file.blob.byte_size = 52_428_800

    expect(record).to(be_valid)
  end

  it "refuses an image of 50 MB plus one byte" do
    record = build(:plants_inbox_image, file: attachable("image/png"))
    record.file.blob.byte_size = 52_428_801

    expect(record).not_to(be_valid)
    expect(record.errors[:file]).to(eq(["is larger than 50 MB"]))
  end

  it "has a valid factory" do
    expect(build(:plants_inbox_image)).to(be_valid)
  end
end
