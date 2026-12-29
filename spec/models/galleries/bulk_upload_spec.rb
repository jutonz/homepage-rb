require "rails_helper"

RSpec.describe Galleries::BulkUpload do
  describe "#save" do
    it "saves multiple images" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(
        gallery:,
        files: [audiosurf_jpg, audiosurf_jpg]
      )

      expect(bulk_upload.save).to be(true)
      expect(gallery.images.count).to eql(2)
    end

    it "ignores blank files" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(
        gallery:,
        files: ["", audiosurf_jpg]
      )

      expect(bulk_upload.save).to be(true)
      expect(gallery.images.count).to eql(1)
    end

    it "saves an image and a video with the selected tag" do
      gallery = create(:gallery)
      tag = create(:galleries_tag, gallery:)
      bulk_upload = described_class.new(
        gallery:,
        files: [audiosurf_jpg, uploaded_file("video/mp4", filename: "v.mp4")],
        tag_ids: [tag.id.to_s]
      )

      result = bulk_upload.save

      expect(result).to be(true)
      expect(gallery.images.count).to eql(2)
      gallery.images.each { expect(it.tags).to include(tag) }
    end

    it "names a refused file and saves nothing" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(
        gallery:,
        files: [uploaded_file("image/svg+xml", filename: "party.svg")]
      )

      result = bulk_upload.save

      expect(result).to be(false)
      expect(bulk_upload.errors[:base]).to eq([
        "party.svg: File has a type that is not allowed (image/svg+xml)"
      ])
      expect(gallery.images.count).to eql(0)
      expect(Galleries::ImageProcessingJob).not_to have_been_enqueued
    end

    it "rolls back an allowed file that came before a refused file" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(
        gallery:,
        files: [
          audiosurf_jpg,
          uploaded_file("image/svg+xml", filename: "party.svg")
        ]
      )

      result = bulk_upload.save

      expect(result).to be(false)
      expect(Galleries::Image.where(gallery:).count).to eql(0)
      expect(Galleries::ImageProcessingJob).not_to have_been_enqueued
    end

    it "names a file that is too large" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(
        gallery:,
        files: [
          uploaded_file(
            "image/png",
            filename: "big.png",
            bytes: "0" * 52_428_801
          )
        ]
      )

      result = bulk_upload.save

      expect(result).to be(false)
      expect(bulk_upload.errors[:base])
        .to eq(["big.png: File is larger than 50 MB"])
      expect(gallery.images.count).to eql(0)
    end

    it "names a refused file that came as a direct upload" do
      gallery = create(:gallery)
      signed_id = direct_upload_signed_id(
        "image/png",
        filename: "sneaky.png",
        bytes: UploadHelpers::SVG_BYTES
      )
      bulk_upload = described_class.new(gallery:, files: [signed_id])

      result = bulk_upload.save

      expect(result).to be(false)
      expect(bulk_upload.errors[:base]).to eq([
        "sneaky.png: File has a type that is not allowed (image/svg+xml)"
      ])
    end

    it "is false if there are no files" do
      gallery = build_stubbed(:gallery)
      bulk_upload = described_class.new(gallery:, files: [])

      expect(bulk_upload.save).to be(false)
      expect(bulk_upload.errors[:files]).to include("can't be blank")
    end

    it "adds a 'tagging needed' tag" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(gallery:, files: [audiosurf_jpg])

      result = bulk_upload.save

      expect(result).to be(true)
      image = gallery.images.first
      expect(image.tags.pluck(:name)).to eql(["tagging needed"])
    end

    it "enqueues image processing jobs" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(
        gallery:, files: [audiosurf_jpg]
      )

      result = bulk_upload.save

      expect(result).to be(true)
      image = gallery.images.first
      expect(Galleries::ImageProcessingJob)
        .to have_been_enqueued.with(image)
    end

    it "ignores tags from a different gallery" do
      gallery = create(:gallery)
      other_gallery = create(:gallery)
      other_tag = create(
        :galleries_tag, gallery: other_gallery
      )
      bulk_upload = described_class.new(
        gallery:,
        files: [audiosurf_jpg],
        tag_ids: [other_tag.id.to_s]
      )

      result = bulk_upload.save

      expect(result).to be(true)
      image = gallery.images.first
      expect(image.tags.pluck(:name)).to eql(
        ["tagging needed"]
      )
    end

    it "works when tag_ids is nil" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(
        gallery:,
        files: [audiosurf_jpg],
        tag_ids: nil
      )

      result = bulk_upload.save

      expect(result).to be(true)
      expect(gallery.images.count).to eql(1)
    end

    it "enqueues processing for each image" do
      gallery = create(:gallery)
      bulk_upload = described_class.new(
        gallery:,
        files: [audiosurf_jpg, audiosurf_jpg]
      )

      result = bulk_upload.save

      expect(result).to be(true)
      gallery.images.each do |image|
        expect(Galleries::ImageProcessingJob)
          .to have_been_enqueued.with(image)
      end
    end
  end

  private

  def audiosurf_jpg = fixture_file_upload("audiosurf.jpg", "image/jpeg")
end
