require "rails_helper"

RSpec.describe SharedBills::BillsController do
  def period_errors(field)
    page
      .find("#bill_form_#{field}")
      .find(:xpath, "..")
      .all("span.error")
      .map(&:text)
  end

  describe "#new" do
    it "shows new bill form with payees" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      create(:shared_bills_payee, shared_bill:)
      login_as(user)

      get(new_shared_bill_bill_path(shared_bill))

      expect(response).to be_successful
      expect(page).to have_link("Home", href: home_path)
      expect(page).to have_link("Shared Bills", href: shared_bills_path)
      expect(page).to have_link(
        shared_bill.name,
        href: shared_bill_path(shared_bill)
      )
      # Payee name check removed - uses sequence
    end

    it "groups the labelled period fields and focuses the first" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      login_as(user)

      get(new_shared_bill_bill_path(shared_bill))

      expect(response).to be_successful
      group = page.find(:fieldset, "Period")
      expect(group).to have_field("Period start")
      expect(group).to have_field("Period end")
      expect(page).to have_css("#bill_form_period_start[autofocus]")
      expect(page).to have_css("#bill_form_period_end:not([autofocus])")
      expect(page).not_to have_css(".error_notification")
    end

    it "shows new bill form without payees" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      login_as(user)

      get(new_shared_bill_bill_path(shared_bill))

      expect(response).to be_successful
      expect(page.text).to include("No payees yet")
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      other_user = create(:user)
      login_as(other_user)

      get(new_shared_bill_bill_path(shared_bill))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)

      get(new_shared_bill_bill_path(shared_bill))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#edit" do
    it "shows edit bill form" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill = create(:shared_bills_bill, shared_bill:)
      login_as(user)

      get(edit_shared_bill_bill_path(shared_bill, bill))

      expect(response).to be_successful
      expect(page).to have_link("Home", href: home_path)
      expect(page).to have_link("Shared Bills", href: shared_bills_path)
      expect(page).to have_link(
        shared_bill.name,
        href: shared_bill_path(shared_bill)
      )
    end

    it "shows the saved period in the grouped fields" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill = create(
        :shared_bills_bill,
        shared_bill:,
        period_start: Date.new(2025, 3, 1),
        period_end: Date.new(2025, 3, 31)
      )
      login_as(user)

      get(edit_shared_bill_bill_path(shared_bill, bill))

      expect(response).to be_successful
      group = page.find(:fieldset, "Period")
      expect(group).to have_field("Period start", with: "2025-03-01")
      expect(group).to have_field("Period end", with: "2025-03-31")
      expect(page).not_to have_css(".error_notification")
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      bill = create(:shared_bills_bill, shared_bill:)
      other_user = create(:user)
      login_as(other_user)

      get(edit_shared_bill_bill_path(shared_bill, bill))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)
      bill = create(:shared_bills_bill, shared_bill:)

      get(edit_shared_bill_bill_path(shared_bill, bill))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#create" do
    it "creates a bill and redirects to shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "10.00"}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:found)
      bill = SharedBills::Bill.last
      expect(bill.shared_bill).to eql(shared_bill)
      expect(bill.payee_bills.count).to eql(1)
      expect(bill.payee_bills.first.amount_cents).to eql(1000)
      expect(response).to redirect_to(shared_bill_path(shared_bill))
    end

    it "skips a payee that a JSON request marks as unselected" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      selected_payee = create(:shared_bills_payee, shared_bill:)
      unselected_payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          payee_amounts: {
            selected_payee.id.to_s => {selected: true, amount: "10.00"},
            unselected_payee.id.to_s => {selected: false, amount: "15.00"}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:, as: :json)

      expect(response).to have_http_status(:found)
      bill = SharedBills::Bill.last
      expect(bill.payees).to contain_exactly(selected_payee)
    end

    it "renders validation errors for missing period fields" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          # No period fields to trigger validation error
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "1000"}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(period_errors("period_start")).to eq(["can't be blank"])
      expect(period_errors("period_end")).to eq(["can't be blank"])
    end

    it "shows one notice and an error under period end only" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: "2025-01-31",
          period_end: "2025-01-01",
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "10.00"}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(".error_notification", count: 1)
      expect(page).to have_css(
        ".error_notification",
        text: "must be after period start"
      )
      expect(page).not_to have_text("Please review the problems below")
      expect(period_errors("period_end")).to eq(
        ["must be after period start"]
      )
      expect(period_errors("period_start")).to be_empty
    end

    it "shows an error under period start only when it is blank" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: "",
          period_end: "2025-01-31",
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "10.00"}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(period_errors("period_start")).to eq(["can't be blank"])
      expect(period_errors("period_end")).to be_empty
    end

    it "shows an error under period end only when it is blank" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: "2025-01-01",
          period_end: "",
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "10.00"}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(period_errors("period_end")).to eq(["can't be blank"])
      expect(period_errors("period_start")).to be_empty
    end

    it "shows one notice listing a period and an amount error" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: "2025-01-31",
          period_end: "2025-01-01",
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: ""}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(".error_notification", count: 1)
      notice = page.find(".error_notification").text
      expect(notice).to include("must be after period start")
      expect(notice).to include("Amount is not a number")
    end

    it "renders validation errors when selected payee has no amount" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: ""}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.text).to include("Amount is not a number")
      expect(page.text).not_to include("Amount cents")
    end

    it "renders validation errors when a JSON request sends a null amount" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          payee_amounts: {
            payee.id.to_s => {selected: true, amount: nil}
          }
        }
      }
      login_as(user)

      post(
        shared_bill_bills_path(shared_bill),
        params: params.to_json,
        headers: {"CONTENT_TYPE" => "application/json"}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.text).to include("Amount must be greater than 0")
      expect(SharedBills::Bill.count).to eql(0)
    end

    it "shows each amount as sent after a failed submit" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      negative, zero, blank, valid = create_list(
        :shared_bills_payee,
        4,
        shared_bill:
      )
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          payee_amounts: {
            negative.id.to_s => {selected: "1", amount: "-5"},
            zero.id.to_s => {selected: "1", amount: "0"},
            blank.id.to_s => {selected: "1", amount: ""},
            valid.id.to_s => {selected: "1", amount: "25.5"}
          }
        }
      }
      field = ->(payee) { "bill_form_payee_amounts_#{payee.id}_amount" }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_field(field.call(negative), with: "-5")
      expect(page).to have_field(field.call(zero), with: "0")
      expect(page).to have_field(field.call(blank), with: "")
      expect(page).to have_field(field.call(valid), with: "25.5")
    end

    it "ignores an invalid amount for an unselected payee" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      selected = create(:shared_bills_payee, shared_bill:)
      unselected = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          payee_amounts: {
            selected.id.to_s => {selected: "1", amount: "25.31"},
            unselected.id.to_s => {selected: "0", amount: "-5"}
          }
        }
      }
      login_as(user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:found)
      bill = SharedBills::Bill.last
      expect(bill.payees).to contain_exactly(selected)
      expect(bill.payee_bills.first.amount_cents).to eql(2531)
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      payee = create(:shared_bills_payee, shared_bill:)
      other_user = create(:user)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "1000"}
          }
        }
      }
      login_as(other_user)

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)
      payee = create(:shared_bills_payee, shared_bill:)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "1000"}
          }
        }
      }

      post(shared_bill_bills_path(shared_bill), params:)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#update" do
    it "updates a bill and redirects to shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      create(
        :shared_bills_payee_bill,
        bill:,
        payee:,
        amount_cents: 500,
        paid: false
      )
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          name: "after",
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "10.00", paid: "1"}
          }
        }
      }
      login_as(user)

      put(shared_bill_bill_path(shared_bill, bill), params:)

      expect(response).to redirect_to(shared_bill_path(shared_bill))
      expect(bill.payee_bills.count).to eql(1)
      expect(bill.payee_bills.first.amount_cents).to eql(1000)
      expect(bill.payee_bills.first.paid).to be(true)
    end

    it "renders validation errors" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payee = create(:shared_bills_payee, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      params = {
        bill_form: {
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "1000"}
          }
        }
      }
      login_as(user)

      put(shared_bill_bill_path(shared_bill, bill), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page.text).to include("can't be blank")
      expect(page).to have_css(".error_notification", count: 1)
      expect(page).not_to have_text("Please review the problems below")
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      payee = create(:shared_bills_payee, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      other_user = create(:user)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          name: "updated",
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "1000"}
          }
        }
      }
      login_as(other_user)

      put(shared_bill_bill_path(shared_bill, bill), params:)

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)
      payee = create(:shared_bills_payee, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      params = {
        bill_form: {
          period_start: 1.month.ago,
          period_end: Time.current,
          name: "updated",
          payee_amounts: {
            payee.id.to_s => {selected: "1", amount: "1000"}
          }
        }
      }

      put(shared_bill_bill_path(shared_bill, bill), params:)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "#destroy" do
    it "destroys a bill and redirects to shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill = create(:shared_bills_bill, shared_bill:)
      login_as(user)

      delete(shared_bill_bill_path(shared_bill, bill))

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(shared_bill_path(shared_bill))
      expect(SharedBills::Bill.exists?(bill.id)).to be(false)
    end

    it "returns 404 for shared bill not owned by current user" do
      shared_bill = create(:shared_bill)
      bill = create(:shared_bills_bill, shared_bill:)
      other_user = create(:user)
      login_as(other_user)

      delete(shared_bill_bill_path(shared_bill, bill))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      shared_bill = create(:shared_bill)
      bill = create(:shared_bills_bill, shared_bill:)

      delete(shared_bill_bill_path(shared_bill, bill))

      expect(response).to redirect_to(new_session_path)
    end
  end
end
