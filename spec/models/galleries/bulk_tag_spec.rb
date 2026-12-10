require "rails_helper"

RSpec.describe Galleries::BulkTag do
  it { is_expected.to validate_presence_of(:gallery) }
  it { is_expected.to validate_presence_of(:tag_id) }
  it { is_expected.to validate_presence_of(:image_ids) }

  describe "#save" do
    it "adds the tag to the selected images" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      image = create(:galleries_image, gallery:)
      bulk_tag = described_class.new(
        gallery:,
        tag_id: tag.id,
        image_ids: [image.id]
      )

      result = bulk_tag.save

      expect(result).to be true
      expect(image.reload.tags).to include(tag)
    end

    it "skips images that belong to another gallery" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      other_image = create(:galleries_image)
      bulk_tag = described_class.new(
        gallery:,
        tag_id: tag.id,
        image_ids: [other_image.id]
      )

      bulk_tag.save

      expect(other_image.reload.tags).to be_empty
    end

    it "returns false when the tag is not in the gallery" do
      gallery = create(:gallery)
      other_tag = create(:galleries_tag)
      image = create(:galleries_image, gallery:)
      bulk_tag = described_class.new(
        gallery:,
        tag_id: other_tag.id,
        image_ids: [image.id]
      )

      expect(bulk_tag.save).to be false
    end

    it "returns false when invalid" do
      bulk_tag = described_class.new(gallery: nil, image_ids: [])

      expect(bulk_tag.save).to be false
    end
  end
end
