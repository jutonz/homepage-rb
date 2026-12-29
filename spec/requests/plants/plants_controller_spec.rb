# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Plants::Plants", type: :request do
  describe "GET /index" do
    it "redirects to login when not authenticated" do
      get(plants_path)

      expect(response).to redirect_to(new_session_path)
    end

    it "renders index page when authenticated" do
      user = create(:user)
      login_as(user, scope: :user)

      get(plants_path)

      expect(response).to have_http_status(:ok)
    end

    it "shows only the current user's plants" do
      user = create(:user)
      plant = create(:plant, user:)
      other_plant = create(:plant)
      login_as(user, scope: :user)

      get(plants_path)

      expect(response).to have_http_status(:ok)
      expect(page).to have_content(plant.name)
      expect(page).not_to have_content(other_plant.name)
    end

    it "sorts plants by name" do
      user = create(:user)
      create(:plant, user:, name: "Zebra Plant")
      create(:plant, user:, name: "Aloe Vera")
      create(:plant, user:, name: "Monstera")
      login_as(user, scope: :user)

      get(plants_path)

      body = response.body
      expect(body.index("Aloe Vera")).to be < body.index("Monstera")
      expect(body.index("Monstera")).to be < body.index("Zebra Plant")
    end

    it "renders key image when present" do
      user = create(:user)
      plant = create(:plant, user:)
      plant_image = create(:plants_plant_image, plant:)
      plant.update!(key_image: plant_image)
      login_as(user, scope: :user)

      get(plants_path)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("img")
    end
  end

  describe "GET /new" do
    it "redirects to login when not authenticated" do
      get(new_plant_path)
      expect(response).to redirect_to(new_session_path)
    end

    it "renders new page when authenticated" do
      user = create(:user)
      login_as(user, scope: :user)

      get(new_plant_path)

      expect(response).to have_http_status(:ok)
    end
  end

  describe "POST /create" do
    it "redirects to login when not authenticated" do
      params = {
        plants_plant: {
          name: "Fiddle Leaf Fig",
          purchased_from: "Home Depot",
          purchased_at: "2023-01-01 10:00:00"
        }
      }

      post(plants_path, params:)

      expect(response).to redirect_to(new_session_path)
    end

    it "creates a new plant and redirects when authenticated" do
      user = create(:user)
      login_as(user, scope: :user)
      params = {
        plants_plant: {
          name: "Fiddle Leaf Fig",
          purchased_from: "Home Depot",
          purchased_at: "2023-01-01 10:00:00"
        }
      }

      expect do
        post(plants_path, params:)
      end.to(change { user.plants.count }.by(1))

      created_plant = user.plants.order(:id).last

      expect(response).to redirect_to(plant_path(created_plant))
      expect(flash[:notice]).to eq("Plant was created.")
    end

    it "creates a plant with notes" do
      user = create(:user)
      login_as(user, scope: :user)
      params = {
        plants_plant: {
          name: "Monstera",
          notes: "Likes indirect light."
        }
      }

      post(plants_path, params:)

      plant = user.plants.last
      expect(plant.notes.to_plain_text).to eq(
        "Likes indirect light."
      )
    end

    it "renders new form with errors when validation fails" do
      user = create(:user)
      login_as(user, scope: :user)
      params = {
        plants_plant: {
          name: nil,
          purchased_from: "Home Depot",
          purchased_at: "2023-01-01 10:00:00"
        }
      }

      post(plants_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  describe "GET /show" do
    it "redirects to login when not authenticated" do
      plant = create(:plant)

      get(plant_path(plant))

      expect(response).to redirect_to(new_session_path)
    end

    it "renders show page when authenticated and viewing own plant" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)

      get(plant_path(plant))

      expect(response).to have_http_status(:ok)
      expect(page).to have_content(plant.name)
    end

    it "renders notes when present" do
      user = create(:user)
      plant = create(:plant, user:)
      plant.update!(notes: "Water weekly.")
      login_as(user, scope: :user)

      get(plant_path(plant))

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Water weekly.")
      expect(response.body).to include("Notes")
    end

    it "renders purchase details when present" do
      user = create(:user)
      purchased_at = Time.zone.local(2024, 3, 16, 10, 30, 0)
      plant = create(
        :plant,
        user:,
        purchased_at:,
        purchased_from: "Home Depot"
      )
      login_as(user, scope: :user)

      get(plant_path(plant))

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Purchase")
      expect(response.body).to include("Purchased at:")
      expect(response.body).to include(I18n.l(purchased_at.to_date))
      expect(response.body).not_to include("10:30")
      expect(response.body).to include("Purchased from:")
      expect(response.body).to include("Home Depot")
    end

    it "renders died_at when present" do
      user = create(:user)
      died_at = Time.zone.local(2024, 5, 4, 9, 0, 0)
      plant = create(:plant, user:, died_at:)
      login_as(user, scope: :user)

      get(plant_path(plant))

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Died")
      expect(response.body).to include("Died at:")
      expect(response.body).to include(I18n.l(died_at.to_date))
    end

    it "does not render died section when died_at is blank" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)

      get(plant_path(plant))

      expect(response.body).not_to include("Died at:")
    end

    it "returns 404 when viewing another user's plant" do
      user = create(:user)
      other_plant = create(:plant)
      login_as(user, scope: :user)

      get(plant_path(other_plant))

      expect(response).to have_http_status(:not_found)
      expect(flash[:alert]).to be_nil
    end

    it "returns 404 when the plant does not exist" do
      user = create(:user)
      login_as(user, scope: :user)

      get(plant_path(0))

      expect(response).to have_http_status(:not_found)
      expect(flash[:alert]).to be_nil
    end
  end

  describe "DELETE /destroy" do
    it "redirects to login when not authenticated" do
      plant = create(:plant)

      delete(plant_path(plant))

      expect(response).to redirect_to(new_session_path)
    end

    it "deletes the plant and redirects when authenticated" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)

      expect do
        delete(plant_path(plant))
      end.to(change { Plants::Plant.count }.by(-1))

      expect(response).to redirect_to(plants_path)
      expect(flash[:notice]).to eq("Plant was deleted.")
    end

    it "returns 404 when deleting another user's plant" do
      user = create(:user)
      other_plant = create(:plant)
      login_as(user, scope: :user)

      expect do
        delete(plant_path(other_plant))
      end.not_to(change { Plants::Plant.count })

      expect(response).to have_http_status(:not_found)
      expect(flash[:alert]).to be_nil
      expect(Plants::Plant.exists?(other_plant.id)).to be(true)
    end
  end

  describe "GET /edit" do
    it "redirects to login when not authenticated" do
      plant = create(:plant)

      get(edit_plant_path(plant))

      expect(response).to redirect_to(new_session_path)
    end

    it "renders edit page when authenticated and viewing own plant" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)

      get(edit_plant_path(plant))

      expect(response).to have_http_status(:ok)
    end

    it "returns 404 when editing another user's plant" do
      user = create(:user)
      other_plant = create(:plant)
      login_as(user, scope: :user)

      get(edit_plant_path(other_plant))

      expect(response).to have_http_status(:not_found)
      expect(flash[:alert]).to be_nil
    end
  end

  describe "PATCH /update" do
    it "redirects to login when not authenticated" do
      plant = create(:plant)
      params = {plants_plant: {name: "Updated Name"}}

      patch(plant_path(plant), params:)

      expect(response).to redirect_to(new_session_path)
    end

    it "updates the plant and redirects when authenticated" do
      user = create(:user)
      plant = create(:plant, user:, name: "Old Name")
      login_as(user, scope: :user)
      params = {
        plants_plant: {name: "New Name", died_at: "2024-05-04"}
      }

      patch(plant_path(plant), params:)

      expect(response).to redirect_to(plant_path(plant))
      expect(flash[:notice]).to eq("Plant was updated.")
      plant.reload
      expect(plant.name).to eq("New Name")
      expect(plant.died_at.to_date).to eq(Date.new(2024, 5, 4))
    end

    it "renders edit form with errors when validation fails" do
      user = create(:user)
      plant = create(:plant, user:)
      login_as(user, scope: :user)
      params = {plants_plant: {name: nil}}

      patch(plant_path(plant), params:)

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "returns 404 when updating another user's plant" do
      user = create(:user)
      other_plant = create(:plant, name: "Fern")
      login_as(user, scope: :user)
      params = {plants_plant: {name: "Hacked Name"}}

      patch(plant_path(other_plant), params:)

      expect(response).to have_http_status(:not_found)
      expect(flash[:alert]).to be_nil
      expect(other_plant.reload.name).to eq("Fern")
    end

    it "returns 404 when another user's plant gets invalid params" do
      user = create(:user)
      other_plant = create(:plant, name: "Fern")
      login_as(user, scope: :user)
      params = {plants_plant: {name: ""}}

      patch(plant_path(other_plant), params:)

      expect(response).to have_http_status(:not_found)
      expect(other_plant.reload.name).to eq("Fern")
    end
  end
end
