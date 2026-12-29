# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Plants::PlantImages", type: :request do
  describe "GET /new" do
    it "redirects to login when not authenticated" do
      plant = create(:plant)

      get(new_plant_plant_image_path(plant))

      expect(response).to(redirect_to(new_session_path))
    end

    it "renders new page when authenticated" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)

      get(new_plant_plant_image_path(plant))

      expect(response).to(have_http_status(:ok))
      input = page.find("input[type=file]", visible: :all)
      expect(input[:accept]).to(eq(
        %w[
          image/jpeg image/png image/gif image/webp image/heic image/heif
          image/avif
        ].join(",")
      ))
      expect(input[:multiple]).to(eq("multiple"))
    end

    it "errors when accessing another user's plant" do
      user = create(:user)
      plant = create(:plant)
      login_as(user, scope: :user)

      get(new_plant_plant_image_path(plant))

      expect(response).to(have_http_status(:not_found))
    end
  end

  describe "POST /create" do
    it "redirects to login when not authenticated" do
      plant = create(:plant)
      params = {
        plants_plant_image: {
          file: fixture_file_upload("audiosurf.jpg", "image/jpeg")
        }
      }

      post(plant_plant_images_path(plant), params: params)

      expect(response).to(redirect_to(new_session_path))
    end

    it "creates a plant image when authenticated" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)
      params = {
        plants_plant_image: {
          file: fixture_file_upload("audiosurf.jpg", "image/jpeg"),
          taken_at: "2024-01-02"
        }
      }

      expect do
        post(plant_plant_images_path(plant), params: params)
      end.to(change { Plants::PlantImage.count }.by(1))

      expect(response).to(redirect_to(plant_path(plant)))
      expect(flash[:notice]).to(eq("Images were added."))
    end

    it "creates multiple plant images when authenticated" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)
      params = {
        plants_plant_image: {
          file: [
            fixture_file_upload("audiosurf.jpg", "image/jpeg"),
            fixture_file_upload("audiosurf.jpg", "image/jpeg")
          ],
          taken_at: "2024-01-02"
        }
      }

      expect do
        post(plant_plant_images_path(plant), params: params)
      end.to(change { Plants::PlantImage.count }.by(2))

      expect(response).to(redirect_to(plant_path(plant)))
      expect(flash[:notice]).to(eq("Images were added."))
    end

    it "renders the error and saves nothing for a refused file" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)
      params = {
        plants_plant_image: {
          file: [
            fixture_file_upload("audiosurf.jpg", "image/jpeg"),
            uploaded_file("video/mp4", filename: "x.mp4")
          ],
          taken_at: "2024-01-02"
        }
      }

      expect do
        post(plant_plant_images_path(plant), params: params)
      end.not_to(change { Plants::PlantImage.count })

      expect(response).to(have_http_status(:unprocessable_content))
      expect(flash[:alert]).to(
        include("File has a type that is not allowed (video/mp4)")
      )
    end

    it "renders errors when file is missing" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)
      params = {plants_plant_image: {taken_at: "2024-01-02"}}

      expect do
        post(plant_plant_images_path(plant), params: params)
      end.not_to(change { Plants::PlantImage.count })

      expect(response).to(have_http_status(:unprocessable_content))
    end

    [12345, true].each do |taken_at|
      it "renders errors when taken_at is #{taken_at.inspect}" do
        user = create(:user)
        plant = create(:plant, user:)
        login_as(user, scope: :user)
        body = {plants_plant_image: {taken_at:}}.to_json

        post(
          plant_plant_images_path(plant),
          params: body,
          headers: {"CONTENT_TYPE" => "application/json"}
        )

        expect(response).to(have_http_status(:unprocessable_content))
        expect(flash[:alert]).to(include("Taken at can't be blank"))
      end
    end

    it "redirects when creating for another user's plant" do
      user = create(:user)
      plant = create(:plant)
      login_as(user, scope: :user)
      params = {
        plants_plant_image: {
          file: fixture_file_upload("audiosurf.jpg", "image/jpeg")
        }
      }

      post(plant_plant_images_path(plant), params: params)

      expect(response).to(have_http_status(:not_found))
    end
  end

  describe "GET /show" do
    it "redirects to login when not authenticated" do
      plant_image = create(:plants_plant_image)

      get(plant_plant_image_path(plant_image.plant, plant_image))

      expect(response).to(redirect_to(new_session_path))
    end

    it "renders show page when authenticated" do
      user = create(:user)
      plant = create(:plant, user:)
      plant_image = create(:plants_plant_image, plant:)
      login_as(user, scope: :user)

      get(plant_plant_image_path(plant, plant_image))

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include(
        "Taken #{plant_image.taken_at.to_date.iso8601}"
      ))
      expect(response.body).not_to(include("Notes"))
    end

    it "renders notes on show page when present" do
      user = create(:user)
      plant = create(:plant, user:)
      plant_image = create(
        :plants_plant_image,
        plant:,
        notes: "yellowing on lower leaf"
      )
      login_as(user, scope: :user)

      get(plant_plant_image_path(plant, plant_image))

      expect(response).to(have_http_status(:ok))
      expect(response.body).to(include("yellowing on lower leaf"))
    end

    it "errors when accessing another user's plant image" do
      user = create(:user)
      plant_image = create(:plants_plant_image)
      login_as(user, scope: :user)

      get(plant_plant_image_path(plant_image.plant, plant_image))

      expect(response).to(have_http_status(:not_found))
    end
  end

  describe "GET /edit" do
    it "redirects to login when not authenticated" do
      plant_image = create(:plants_plant_image)

      get(edit_plant_plant_image_path(plant_image.plant, plant_image))

      expect(response).to(redirect_to(new_session_path))
    end

    it "renders edit page when authenticated" do
      user = create(:user)
      plant = create(:plant, user:)
      plant_image = create(:plants_plant_image, plant:)
      login_as(user, scope: :user)

      get(edit_plant_plant_image_path(plant, plant_image))

      expect(response).to(have_http_status(:ok))
    end

    it "errors when accessing another user's plant image" do
      user = create(:user)
      plant_image = create(:plants_plant_image)
      login_as(user, scope: :user)

      get(edit_plant_plant_image_path(plant_image.plant, plant_image))

      expect(response).to(have_http_status(:not_found))
    end
  end

  describe "PATCH /update" do
    it "redirects to login when not authenticated" do
      plant_image = create(:plants_plant_image)
      params = {plants_plant_image: {taken_at: "2024-02-03"}}

      patch(
        plant_plant_image_path(plant_image.plant, plant_image),
        params: params
      )

      expect(response).to(redirect_to(new_session_path))
    end

    it "updates the plant image when authenticated" do
      user = create(:user)
      plant = create(:plant, user:)
      plant_image = create(:plants_plant_image, plant:)
      login_as(user, scope: :user)
      params = {plants_plant_image: {taken_at: "2024-02-03"}}

      patch(plant_plant_image_path(plant, plant_image), params:)

      expect(response).to(
        redirect_to(plant_plant_image_path(plant, plant_image))
      )
      expect(flash[:notice]).to(eq("Image was updated."))
      expect(plant_image.reload.taken_at.to_date).to(eq(Date.new(2024, 2, 3)))
    end

    it "updates the notes" do
      user = create(:user)
      plant = create(:plant, user:)
      plant_image = create(:plants_plant_image, plant:)
      login_as(user, scope: :user)
      params = {
        plants_plant_image: {notes: "new growth visible"}
      }

      patch(plant_plant_image_path(plant, plant_image), params:)

      expect(response).to(
        redirect_to(plant_plant_image_path(plant, plant_image))
      )
      expect(plant_image.reload.notes.to_plain_text).to(
        eq("new growth visible")
      )
    end

    it "renders errors when taken_at is missing" do
      user = create(:user)
      plant = create(:plant, user:)
      plant_image = create(:plants_plant_image, plant:)
      login_as(user, scope: :user)
      params = {plants_plant_image: {taken_at: ""}}

      patch(plant_plant_image_path(plant, plant_image), params: params)

      expect(response).to(have_http_status(:unprocessable_content))
    end

    it "errors when updating another user's plant image" do
      user = create(:user)
      plant_image = create(:plants_plant_image)
      login_as(user, scope: :user)
      params = {plants_plant_image: {taken_at: "2024-02-03"}}

      patch(
        plant_plant_image_path(plant_image.plant, plant_image),
        params: params
      )

      expect(response).to(have_http_status(:not_found))
    end
  end

  describe "DELETE /destroy" do
    it "redirects to login when not authenticated" do
      plant_image = create(:plants_plant_image)

      delete(plant_plant_image_path(plant_image.plant, plant_image))

      expect(response).to(redirect_to(new_session_path))
    end

    it "deletes the plant image when authenticated" do
      user = create(:user)
      plant = create(:plant, user:)
      plant_image = create(:plants_plant_image, plant:)
      login_as(user, scope: :user)

      expect do
        delete(plant_plant_image_path(plant, plant_image))
      end.to(change { Plants::PlantImage.count }.by(-1))

      expect(response).to(redirect_to(plant_path(plant)))
      expect(flash[:notice]).to(eq("Image was deleted."))
    end

    it "redirects when deleting another user's plant image" do
      user = create(:user)
      plant_image = create(:plants_plant_image)
      login_as(user, scope: :user)

      delete(plant_plant_image_path(plant_image.plant, plant_image))

      expect(response).to(have_http_status(:not_found))
    end
  end
end
