require "rails_helper"

RSpec.describe SharedBillsController do
  describe "#index" do
    it "if not logged in, redirects" do
      get(shared_bills_path)
      expect(response).to redirect_to(new_session_path)
      expect(session[:return_to]).to eql(shared_bills_path)
    end

    it "shows shared bills when logged in" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      login_as(user)

      get(shared_bills_path)

      expect(response).to be_successful
      expect(response.body).to include(shared_bill.name)
    end

    it "does not show other users' shared bills" do
      user = create(:user)
      other_user = create(:user)
      create(:shared_bill, user: other_user, name: "Other Bill")
      login_as(user)

      get(shared_bills_path)

      expect(response).to be_successful
      expect(response.body).not_to include("Other Bill")
    end
  end

  describe "#show" do
    it "shows the Payors heading and empty state with no payors" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      login_as(user)

      get(shared_bill_path(shared_bill))

      expect(response).to be_successful
      expect(page).to have_content("Payors")
      expect(page).to have_link(
        "New Payor",
        href: new_shared_bill_payor_path(shared_bill)
      )
      expect(page).to have_content("No payors yet")
      expect(page).to have_content("No bills yet")
      expect(page).not_to have_css("[data-role='payor']")
      expect(page.text).not_to match(/payee/i)
    end

    it "lists each payor of the shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      create(:shared_bills_payor, shared_bill:, name: "Bo")
      create(:shared_bills_payor, shared_bill:, name: "Ann")
      login_as(user)

      get(shared_bill_path(shared_bill))

      expect(response).to be_successful
      expect(page).to have_content("Payors")
      expect(page).to have_link("New Payor")
      expect(page).to have_css("[data-role='payor']", count: 2)
      names = page.all("[data-role='payor'] span").map(&:text)
      expect(names).to eql(["Ann", "Bo"])
      expect(page).to have_button("Remove", count: 2)
      expect(page).to have_css("[data-turbo-confirm='Remove Ann?']")
      expect(page).not_to have_content("No payors yet")
      expect(page.text).not_to match(/payee/i)
    end

    it "displays bills with total amounts and unpaid status" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill = create(:shared_bills_bill, shared_bill:)
      create(:shared_bills_payor_bill, :unpaid, bill:, amount_cents: 1000)
      create(:shared_bills_payor_bill, :unpaid, bill:, amount_cents: 500)
      login_as(user)

      get(shared_bill_path(shared_bill))

      expect(response).to be_successful
      expect(page.text).to include("$15.00")
      expect(page.text).to include("Unpaid")
    end

    it "displays paid status when all payors have paid" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill = create(:shared_bills_bill, shared_bill:)
      create(:shared_bills_payor_bill, :paid, bill:)
      create(:shared_bills_payor_bill, :paid, bill:)
      login_as(user)

      get(shared_bill_path(shared_bill))

      expect(response).to be_successful
      expect(page.text).to include("Paid")
    end

    it "displays unpaid status when some payors haven't paid" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill = create(:shared_bills_bill, shared_bill:)
      create(:shared_bills_payor_bill, :paid, bill:)
      create(:shared_bills_payor_bill, :unpaid, bill:)
      login_as(user)

      get(shared_bill_path(shared_bill))

      expect(response).to be_successful
      expect(page.text).to include("Unpaid")
    end

    it "displays $0.00 and unpaid for bills with no payor_bills" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      create(:shared_bills_bill, shared_bill:)
      login_as(user)

      get(shared_bill_path(shared_bill))

      expect(response).to be_successful
      expect(page.text).to include("$0.00")
      expect(page.text).to include("Unpaid")
    end

    it "paginates bills" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill2 = create(
        :shared_bills_bill,
        shared_bill:,
        period_start: 2.months.ago.beginning_of_month,
        period_end: 2.months.ago.end_of_month
      )
      bill1 = create(
        :shared_bills_bill,
        shared_bill:,
        period_start: 1.month.ago.beginning_of_month,
        period_end: 1.month.ago.end_of_month
      )
      login_as(user)
      stub_const("SharedBillsController::PER_PAGE", 1)

      get(shared_bill_path(shared_bill))
      expect(response).to be_successful
      expect(page).to have_css(
        "[data-role=bill]",
        text: bill1.period_start.to_date.to_s
      )
      expect(page).not_to have_css(
        "[data-role=bill]",
        text: bill2.period_start.to_date.to_s
      )

      get(shared_bill_path(shared_bill, page: 2))
      expect(response).to be_successful
      expect(page).not_to have_css(
        "[data-role=bill]",
        text: bill1.period_start.to_date.to_s
      )
      expect(page).to have_css(
        "[data-role=bill]",
        text: bill2.period_start.to_date.to_s
      )
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      other_user = create(:user)
      login_as(other_user)

      get(shared_bill_path(shared_bill))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)

      get(shared_bill_path(shared_bill))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#create" do
    it "creates a shared bill" do
      user = create(:user)
      params = {
        shared_bill: {
          name: "hello"
        }
      }
      login_as(user)

      post(shared_bills_path, params:)

      expect(response).to have_http_status(:found)
      shared_bill = SharedBills::SharedBill.last
      expect(response).to redirect_to(shared_bill_path(shared_bill))
    end

    it "renders validation errors" do
      user = create(:user)
      params = {
        shared_bill: {
          name: ""
        }
      }
      login_as(user)

      post(shared_bills_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.text).to include("can't be blank")
    end
  end
end
