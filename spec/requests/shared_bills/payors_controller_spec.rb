require "rails_helper"

RSpec.describe SharedBills::PayorsController do
  describe "#new" do
    it "shows new payor form" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      login_as(user)

      get(new_shared_bill_payor_path(shared_bill))

      expect(response).to be_successful
      expect(page).to have_link("Home", href: home_path)
      expect(page).to have_link("Shared Bills", href: shared_bills_path)
      expect(page).to have_link(
        shared_bill.name,
        href: shared_bill_path(shared_bill)
      )
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      other_user = create(:user)
      login_as(other_user)

      get(new_shared_bill_payor_path(shared_bill))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)

      get(new_shared_bill_payor_path(shared_bill))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#edit" do
    it "shows edit payor form" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      login_as(user)

      get(edit_shared_bill_payor_path(shared_bill, payor))

      expect(response).to be_successful
      expect(page).to have_link("Home", href: home_path)
      expect(page).to have_link("Shared Bills", href: shared_bills_path)
      expect(page).to have_link(
        shared_bill.name,
        href: shared_bill_path(shared_bill)
      )
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      payor = create(:shared_bills_payor, shared_bill:)
      other_user = create(:user)
      login_as(other_user)

      get(edit_shared_bill_payor_path(shared_bill, payor))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)
      payor = create(:shared_bills_payor, shared_bill:)

      get(edit_shared_bill_payor_path(shared_bill, payor))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#create" do
    it "creates a payor and redirects to shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      params = {payor: {name: "Payor"}}
      login_as(user)

      post(shared_bill_payors_path(shared_bill), params:)

      expect(response).to have_http_status(:found)
      payor = SharedBills::Payor.last
      expect(payor.name).to eql("Payor")
      expect(payor.shared_bill).to eql(shared_bill)
      expect(response).to redirect_to(shared_bill_path(shared_bill))
      expect(flash[:notice]).to eql("Payor Payor was added.")
    end

    it "renders validation errors" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      params = {payor: {name: ""}}
      login_as(user)

      post(shared_bill_payors_path(shared_bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.text).to include("can't be blank")
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      other_user = create(:user)
      params = {payor: {name: "Payor"}}
      login_as(other_user)

      post(shared_bill_payors_path(shared_bill), params:)

      expect(response).to have_http_status(:not_found)
      expect(shared_bill.payors.count).to eql(0)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)
      params = {payor: {name: "Payor"}}

      post(shared_bill_payors_path(shared_bill), params:)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#update" do
    it "updates a payor and redirects to shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:, name: "before")
      params = {payor: {name: "after"}}
      login_as(user)

      put(shared_bill_payor_path(shared_bill, payor), params:)

      expect(response).to redirect_to(shared_bill_path(shared_bill))
      expect(payor.reload.name).to eql("after")
      expect(flash[:notice]).to eql("Payor after was updated.")
    end

    it "renders validation errors" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:, name: "before")
      params = {payor: {name: ""}}
      login_as(user)

      put(shared_bill_payor_path(shared_bill, payor), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(payor.reload.name).to eql("before")
      expect(page.text).to include("can't be blank")
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      payor = create(:shared_bills_payor, shared_bill:, name: "before")
      other_user = create(:user)
      params = {payor: {name: "updated"}}
      login_as(other_user)

      put(shared_bill_payor_path(shared_bill, payor), params:)

      expect(response).to have_http_status(:not_found)
      expect(payor.reload.name).to eql("before")
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)
      payor = create(:shared_bills_payor, shared_bill:)
      params = {payor: {name: "updated"}}

      put(shared_bill_payor_path(shared_bill, payor), params:)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#destroy" do
    it "destroys a payor and redirects to shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:, name: "Justin")
      login_as(user)

      delete(shared_bill_payor_path(shared_bill, payor))

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(shared_bill_path(shared_bill))
      expect(SharedBills::Payor.exists?(payor.id)).to be(false)
      expect(flash[:notice]).to eql("Payor Justin was removed.")
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      payor = create(:shared_bills_payor, shared_bill:)
      other_user = create(:user)
      login_as(other_user)

      delete(shared_bill_payor_path(shared_bill, payor))

      expect(response).to have_http_status(:not_found)
      expect(SharedBills::Payor.exists?(payor.id)).to be(true)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)
      payor = create(:shared_bills_payor, shared_bill:)

      delete(shared_bill_payor_path(shared_bill, payor))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "old paths" do
    it "returns 404 for the old new path" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      login_as(user)

      get("/shared_bills/#{shared_bill.id}/payees/new")

      expect(response).to have_http_status(:not_found)
    end

    it "returns 404 for the old edit path" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      login_as(user)

      get("/shared_bills/#{shared_bill.id}/payees/#{payor.id}/edit")

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "payor form" do
    it "posts its fields under the payor param key" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      login_as(user)

      get(new_shared_bill_payor_path(shared_bill))

      expect(page).to have_field("payor[name]")
      expect(page).to have_content("New Payor")
    end

    it "titles the edit page Edit Payor" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      login_as(user)

      get(edit_shared_bill_payor_path(shared_bill, payor))

      expect(page).to have_content("Edit Payor")
      expect(page).to have_field("payor[name]", with: payor.name)
    end
  end
end
