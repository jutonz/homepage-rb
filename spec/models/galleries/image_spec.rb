# == Schema Information
#
# Table name: galleries_images
# Database name: primary
#
#  id              :bigint           not null, primary key
#  perceptual_hash :vector(64)
#  processed_at    :datetime
#  source_url      :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  gallery_id      :bigint           not null
#
# Indexes
#
#  index_galleries_images_on_gallery_id  (gallery_id)
#
# Foreign Keys
#
#  fk_rails_...  (gallery_id => galleries.id)
#
require "rails_helper"

RSpec.describe Galleries::Image do
  it { is_expected.to belong_to(:gallery) }
  it { is_expected.to validate_presence_of(:file) }
  it { is_expected.to have_many(:image_tags).dependent(:destroy) }
  it { is_expected.to have_many(:tags) }
  it { is_expected.to have_many(:book_images).dependent(:destroy) }
  it { is_expected.to have_many(:books).through(:book_images) }

  it do
    is_expected.to have_db_column(:processed_at)
      .of_type(:datetime)
  end

  it { is_expected.to allow_value("http://example.com/post").for(:source_url) }
  it { is_expected.to allow_value("https://example.com/?a=b").for(:source_url) }
  it { is_expected.to allow_value(nil).for(:source_url) }
  it { is_expected.not_to allow_value("javascript:alert(1)").for(:source_url) }
  it { is_expected.not_to allow_value("ftp://example.com/x").for(:source_url) }
  it { is_expected.not_to allow_value("/relative/path").for(:source_url) }
  it { is_expected.not_to allow_value("https://").for(:source_url) }
  it { is_expected.not_to allow_value("https://a b.com").for(:source_url) }

  it "treats a blank source_url as nil" do
    image = build(:galleries_image, source_url: "   ")

    expect(image.source_url).to be_nil
  end

  it "strips whitespace around source_url" do
    image = build(:galleries_image, source_url: " https://example.com/p \n")

    expect(image.source_url).to eq("https://example.com/p")
  end

  it "has a valid factory" do
    expect(create(:galleries_image)).to be_valid
  end

  describe "file type" do
    %w[
      image/jpeg image/png image/gif image/webp image/heic image/heif
      image/avif video/mp4 video/webm video/quicktime
    ].each do |type|
      it "accepts #{type}" do
        image = build(:galleries_image, file: attachable(type))

        expect(image).to be_valid
      end
    end

    {
      "image/svg+xml" => ["image/svg+xml", "party.svg", "<svg/>"],
      "application/xml" => [
        "image/png",
        "x.msl",
        "<?xml version=\"1.0\"?><image/>"
      ],
      "text/plain" => ["text/plain", "x.txt", "hello"],
      "image/tiff" =>
        ["image/tiff", "x.tif", UploadHelpers::TIFF_BYTES],
      "application/pdf" =>
        ["application/pdf", "x.pdf", UploadHelpers::PDF_BYTES],
      "video/x-matroska" => ["video/x-matroska", "x.mkv", "fake"],
      "application/octet-stream" => [
        "application/octet-stream",
        "x.mvg",
        "viewbox 0 0 1 1\n"
      ]
    }.each do |detected, (declared, filename, bytes)|
      it "refuses a file detected as #{detected}" do
        image = build(
          :galleries_image,
          file: attachable(declared, filename:, bytes:)
        )

        expect(image).not_to be_valid
        expect(image.errors[:file]).to eq(
          ["has a type that is not allowed (#{detected})"]
        )
      end
    end

    it "refuses SVG bytes named .png and declared image/png" do
      image = build(
        :galleries_image,
        file: attachable(
          "image/png",
          filename: "x.png",
          bytes: UploadHelpers::SVG_BYTES
        )
      )

      expect(image).not_to be_valid
      expect(image.errors[:file])
        .to eq(["has a type that is not allowed (image/svg+xml)"])
    end

    it "refuses SVG bytes in a direct upload declared image/png" do
      signed_id = direct_upload_signed_id(
        "image/png",
        filename: "x.png",
        bytes: UploadHelpers::SVG_BYTES
      )

      image = build(:galleries_image, file: signed_id)

      expect(image).not_to be_valid
      expect(image.errors[:file])
        .to eq(["has a type that is not allowed (image/svg+xml)"])
    end
  end

  describe "file size" do
    it "accepts an image of exactly 50 MB" do
      image = build(:galleries_image, file: attachable("image/png"))
      image.file.blob.byte_size = 52_428_800

      expect(image).to be_valid
    end

    it "refuses an image of 50 MB plus one byte" do
      image = build(:galleries_image, file: attachable("image/png"))
      image.file.blob.byte_size = 52_428_801

      expect(image).not_to be_valid
      expect(image.errors[:file]).to eq(["is larger than 50 MB"])
    end

    it "refuses an image of 50 GB, since the video limit is for videos" do
      image = build(:galleries_image, file: attachable("image/png"))
      image.file.blob.byte_size = 53_687_091_200

      expect(image).not_to be_valid
      expect(image.errors[:file]).to eq(["is larger than 50 MB"])
    end

    it "accepts a video of exactly 50 GB" do
      image = build(:galleries_image, file: attachable("video/mp4"))
      image.file.blob.byte_size = 53_687_091_200

      expect(image).to be_valid
    end

    it "refuses a video of 50 GB plus one byte" do
      image = build(:galleries_image, file: attachable("video/mp4"))
      image.file.blob.byte_size = 53_687_091_201

      expect(image).not_to be_valid
      expect(image.errors[:file]).to eq(["is larger than 50 GB"])
    end
  end

  describe "an image whose stored file has a type that is not allowed" do
    it "still saves when a tag is added" do
      image = create(:galleries_image, :legacy_pdf)
      tag = create(:galleries_tag, gallery: image.gallery)

      image.add_tag(tag)

      expect(image.reload.tag_ids).to eq([tag.id])
    end

    it "still saves when a tag is removed" do
      image = create(:galleries_image, :legacy_pdf)
      tag = create(:galleries_tag, gallery: image.gallery)
      image.add_tag(tag)

      image.remove_tag(tag)

      expect(image.reload.tag_ids).to be_empty
    end

    it "still saves when only the source url changes" do
      image = create(:galleries_image, :legacy_pdf)

      result = image.update(source_url: "https://example.com/p")

      expect(result).to be(true)
      expect(image.reload.source_url).to eq("https://example.com/p")
    end

    it "refuses a new file of a type that is not allowed" do
      image = create(:galleries_image, :legacy_pdf)

      image.file = attachable("image/svg+xml", filename: "x.svg")

      expect(image).not_to be_valid
      expect(image.errors[:file])
        .to eq(["has a type that is not allowed (image/svg+xml)"])
    end
  end

  describe ".unprocessed" do
    it "returns images without a processed_at" do
      gallery = create(:gallery)
      unprocessed = create(
        :galleries_image,
        :unprocessed,
        gallery:
      )
      create(:galleries_image, gallery:)

      result = described_class.unprocessed

      expect(result).to eq([unprocessed])
    end
  end

  describe ".processed" do
    it "returns images with a processed_at" do
      gallery = create(:gallery)
      create(
        :galleries_image,
        :unprocessed,
        gallery:
      )
      processed = create(:galleries_image, gallery:)

      result = described_class.processed

      expect(result).to eq([processed])
    end
  end

  describe ".by_tags" do
    it "includes only images with the given tag" do
      image1, image2 = create_pair(:galleries_image)
      tag1, tag2 = create_pair(:galleries_tag)
      image1.add_tag(tag1)
      image2.add_tag(tag2)

      result = described_class.by_tags(tag1).pluck(:id)

      expect(result).to eql([image1.id])
    end

    it "if given multiple tags, returns images which have all of the tags" do
      has_both_tags, has_one_tag = create_pair(:galleries_image)
      tag1, tag2 = create_pair(:galleries_tag)
      has_both_tags.add_tag(tag1)
      has_both_tags.add_tag(tag2)
      has_one_tag.add_tag(tag1)

      result = described_class.by_tags([tag1, tag2]).pluck(:id)

      expect(result).to eql([has_both_tags.id])
    end
  end

  describe "#add_tags" do
    it "adds every tag in the array to the image" do
      image = create(:galleries_image)
      tag1, tag2 = create_pair(:galleries_tag, gallery: image.gallery)

      image.add_tags([tag1, tag2])

      expect(image.reload.tag_ids).to contain_exactly(tag1.id, tag2.id)
    end
  end

  describe "#add_tag" do
    it "adds a tag to the image" do
      image = create(:galleries_image)
      tag = create(:galleries_tag, gallery: image.gallery)

      image.add_tag(tag)

      expect(image.reload.tag_ids).to eql([tag.id])
    end

    it "can add multiple tags at once" do
      image = create(:galleries_image)
      tag1, tag2 = create_pair(:galleries_tag, gallery: image.gallery)

      image.add_tag(tag1, tag2)

      expect(image.reload.tag_ids).to contain_exactly(tag1.id, tag2.id)
    end

    it "creates social links" do
      image = create(:galleries_image)
      gallery = image.gallery
      tag = create(:galleries_tag, gallery:, name: "IG:testin")
      expect(Galleries::SocialLinksCreator).to receive(:call).with(tag)

      image.add_tag(tag)
    end

    it "classifies a TT: tag as subject" do
      image = create(:galleries_image)
      tag = create(:galleries_tag, gallery: image.gallery, name: "TT:alice")

      image.add_tag(tag)

      expect(tag.reload.classification).to eq("subject")
    end

    it "classifies an RD: tag as subject" do
      image = create(:galleries_image)
      tag = create(:galleries_tag, gallery: image.gallery, name: "RD:alice")

      image.add_tag(tag)

      expect(tag.reload.classification).to eq("subject")
    end

    it "classifies a TT: tag reached through an auto-add rule" do
      image = create(:galleries_image)
      gallery = image.gallery
      main_tag = create(:galleries_tag, gallery:)
      auto_tag = create(:galleries_tag, gallery:, name: "TT:alice")
      create(:galleries_auto_add_tag, tag: main_tag, auto_add_tag: auto_tag)

      image.add_tag(main_tag)

      expect(image.reload.tag_ids).to include(auto_tag.id)
      expect(auto_tag.reload.classification).to eq("subject")
    end

    it "keeps a system RD: tag as system" do
      image = create(:galleries_image)
      tag = create(
        :galleries_tag,
        gallery: image.gallery,
        name: "RD:alice",
        classification: "system"
      )

      image.add_tag(tag)

      expect(image.reload.tag_ids).to include(tag.id)
      expect(tag.reload.classification).to eq("system")
    end

    it "keeps an artist IG: tag as artist" do
      image = create(:galleries_image)
      tag = create(
        :galleries_tag,
        gallery: image.gallery,
        name: "IG:alice",
        classification: "artist"
      )

      image.add_tag(tag)

      expect(image.reload.tag_ids).to include(tag.id)
      expect(tag.reload.classification).to eq("artist")
    end

    it "keeps one link and one subject when a tag is added again" do
      gallery = create(:gallery)
      image1, image2 = create_pair(:galleries_image, gallery:)
      tag = create(:galleries_tag, gallery:, name: "RD:alice")
      image1.add_tag(tag)

      image2.add_tag(tag)

      expect(image2.reload.tag_ids).to include(tag.id)
      expect(tag.reload.classification).to eq("subject")
      expect(tag.social_media_links.count).to eq(1)
    end

    it "automatically adds auto_add_tags when adding a tag" do
      image = create(:galleries_image)
      gallery = image.gallery
      main_tag = create(:galleries_tag, gallery:)
      auto_tag1 = create(:galleries_tag, gallery:)
      auto_tag2 = create(:galleries_tag, gallery:)

      create(:galleries_auto_add_tag, tag: main_tag, auto_add_tag: auto_tag1)
      create(:galleries_auto_add_tag, tag: main_tag, auto_add_tag: auto_tag2)

      image.add_tag(main_tag)

      expect(image.reload.tag_ids).to contain_exactly(main_tag.id, auto_tag1.id, auto_tag2.id)
    end

    it "does not duplicate tags when auto-adding" do
      image = create(:galleries_image)
      gallery = image.gallery
      main_tag = create(:galleries_tag, gallery:)
      auto_tag = create(:galleries_tag, gallery:)

      create(:galleries_auto_add_tag, tag: main_tag, auto_add_tag: auto_tag)
      image.add_tag(auto_tag) # Add the auto_tag first

      image.add_tag(main_tag) # This should not duplicate auto_tag

      expect(image.reload.tag_ids).to contain_exactly(main_tag.id, auto_tag.id)
    end
  end

  describe "#remove_tag" do
    it "removes a tag from the image" do
      image = create(:galleries_image)
      tag = create(:galleries_tag)
      create(:galleries_image_tag, image:, tag:)

      image.remove_tag(tag)

      expect(image.reload.tag_ids).to be_blank
    end
  end

  describe "#video?" do
    it "is true if the content_type starts with 'video/'" do
      image = create(:galleries_image)
      expect(image.file).to receive(:content_type).and_return("video/webm")

      expect(image.video?).to be(true)
    end

    it "is false if the content type does not start with 'video/'" do
      image = create(:galleries_image)
      expect(image.file).to receive(:content_type).and_return("image/png")

      expect(image.video?).to be(false)
    end

    it "is false if the content type is nil" do
      image = create(:galleries_image)
      expect(image.file).to receive(:content_type).and_return(nil)

      expect(image.video?).to be(false)
    end
  end

  describe "#poster" do
    it "returns a 200x200-limited Active Storage preview of the video" do
      image = create(:galleries_image, :webm)

      poster = image.poster

      expect(poster).to be_a(ActiveStorage::Preview)
      expect(poster.variation.transformations).to eq(
        resize_to_limit: [200, 200]
      )
    end

    it "extracts a real non-empty video frame when processed" do
      image = create(:galleries_image, :webm)

      processed = image.poster.processed

      expect(processed.image.attached?).to be(true)
      expect(processed.image.blob.byte_size).to be > 0
    end
  end

  describe "#poster_processed?" do
    it "is false before the poster is generated" do
      image = create(:galleries_image, :webm)

      result = image.poster_processed?

      expect(result).to be(false)
    end

    it "is true after the poster is generated" do
      image = create(:galleries_image, :webm)
      image.poster.processed

      result = image.reload.poster_processed?

      expect(result).to be(true)
    end
  end

  describe "#calculate_perceptual_hash!" do
    it "calculates and saves a perceptual_hash" do
      image = create(:galleries_image, :with_real_file, perceptual_hash: nil)

      image.calculate_perceptual_hash!

      expect(image.perceptual_hash).to be_present
    end

    it "does nothing if the image is a video" do
      image = create(:galleries_image, :webm, perceptual_hash: nil)

      image.calculate_perceptual_hash!

      expect(image.perceptual_hash).to be_blank
    end

    it "does nothing if Active Storage cannot transform the file" do
      image = create(
        :galleries_image,
        :legacy_pdf,
        perceptual_hash: nil
      )

      image.calculate_perceptual_hash!

      expect(image.perceptual_hash).to be_blank
    end
  end

  describe "#simlar_by_phash" do
    it "is empty if the image has no perceptual_hash" do
      image = build(:galleries_image, perceptual_hash: nil)
      expect(image.similar_by_phash).to be_empty
    end

    it "returns similar images" do
      gallery = create(:gallery)
      image1, image2 = create_pair(
        :galleries_image,
        :with_perceptual_hash,
        gallery:
      )
      expect(image1.similar_by_phash.pluck(:id)).to eql([image2.id])
    end

    it "only returns images for the same gallery" do
      image1, _image2 = create_pair(
        :galleries_image,
        :with_perceptual_hash
      )
      expect(image1.similar_by_phash).to be_empty
    end
  end

  describe "#hash_to_vector" do
    it "turns the binary hash into an array" do
      image = build(:galleries_image)

      vector = image.hash_to_vector("001")

      expect(vector).to eql([0, 0, 1])
    end
  end
end
