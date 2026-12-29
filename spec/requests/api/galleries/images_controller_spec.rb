require "rails_helper"

RSpec.describe Api::Galleries::ImagesController do
  describe "create" do
    it "it creates an image" do
      gallery = create(:gallery)
      login_as(gallery.user)
      params = {file: audiosurf_jpg}

      post(api_gallery_images_path(gallery), params:)

      expect(response).to have_http_status(:created)
      image = Galleries::Image.last
      expect(json_response).to include({
        "id" => image.id,
        "gallery_id" => gallery.id
      })
    end

    it "stores and returns the source url" do
      gallery = create(:gallery)
      login_as(gallery.user)
      params = {file: audiosurf_jpg, source_url: "https://example.com/p"}

      post(api_gallery_images_path(gallery), params:)

      expect(response).to have_http_status(:created)
      expect(Galleries::Image.last.source_url).to eq("https://example.com/p")
      expect(json_response).to include(
        "source_url" => "https://example.com/p"
      )
    end

    it "returns a bad request for an invalid source url" do
      gallery = create(:gallery)
      login_as(gallery.user)
      params = {file: audiosurf_jpg, source_url: "javascript:alert(1)"}

      post(api_gallery_images_path(gallery), params:)

      expect(response).to have_http_status(:bad_request)
      expect(json_response).to eql({
        "errors" => ["Source url is not a valid http(s) URL"]
      })
    end

    it "adds a 'tagging needed' tag" do
      gallery = create(:gallery)
      login_as(gallery.user)
      params = {file: audiosurf_jpg}

      post(api_gallery_images_path(gallery), params:)

      expect(response).to have_http_status(:created)
      image = Galleries::Image.last
      tags = image.tags.pluck(:name)
      expect(tags).to eql(["tagging needed"])
    end

    it "returns errors if invalid" do
      gallery = create(:gallery)
      login_as(gallery.user)
      params = {}

      post(api_gallery_images_path(gallery), params:)

      expect(response).to have_http_status(:bad_request)
      expect(json_response).to eql({
        "errors" => ["File can't be blank"]
      })
    end

    it "returns a bad request for a refused type" do
      gallery = create(:gallery)
      login_as(gallery.user)
      params = {file: uploaded_file("image/svg+xml", filename: "x.svg")}

      expect do
        post(api_gallery_images_path(gallery), params:)
      end.not_to(change { Galleries::Image.count })

      expect(response).to have_http_status(:bad_request)
      expect(json_response).to eql({
        "errors" => ["File has a type that is not allowed (image/svg+xml)"]
      })
    end

    it "returns a bad request for a file that is too large" do
      gallery = create(:gallery)
      login_as(gallery.user)
      params = {
        file: uploaded_file(
          "image/png",
          filename: "big.png",
          bytes: "0" * 52_428_801
        )
      }

      expect do
        post(api_gallery_images_path(gallery), params:)
      end.not_to(change { Galleries::Image.count })

      expect(response).to have_http_status(:bad_request)
      expect(json_response).to eql({
        "errors" => ["File is larger than 50 MB"]
      })
    end

    it "enqueues ImageProcessingJob" do
      gallery = create(:gallery)
      login_as(gallery.user)
      params = {file: audiosurf_jpg}
      expect(Galleries::ImageProcessingJob)
        .to receive(:perform_later)

      post(api_gallery_images_path(gallery), params:)

      expect(response).to have_http_status(:created)
    end

    it "returns 404 when creating image in gallery not owned by current user" do
      gallery = create(:gallery)
      other_user = create(:user)
      login_as(other_user)
      params = {file: audiosurf_jpg}

      post(api_gallery_images_path(gallery), params:)

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      gallery = create(:gallery)
      params = {file: audiosurf_jpg}

      post(api_gallery_images_path(gallery), params:)

      expect(response).to have_http_status(:unauthorized)
    end
  end

  def audiosurf_jpg = fixture_file_upload("audiosurf.jpg", "image/jpeg")
end
