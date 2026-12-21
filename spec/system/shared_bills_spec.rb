require "rails_helper"

RSpec.describe "Shared Bills page" do
  it "displays shared bills" do
    user = create(:user)
    shared_bills = create_pair(:shared_bill, user:)
    login_as(user)

    visit(shared_bills_path)

    expect(page).to have_content("Shared Bills")
    expect(page).to have_css(
      "[data-role='shared-bill']",
      count: 2
    )

    shared_bills.each do |shared_bill|
      expect(page).to have_css(
        "[data-role='shared-bill']",
        text: shared_bill.name
      )
    end
  end

  it "shows empty state when no shared bills exist" do
    user = create(:user)
    login_as(user)

    visit(shared_bills_path)

    expect(page).to have_content("No shared bills yet")
    expect(page).to have_content(
      "Create your first shared bill to start tracking"
    )
    expect(page).not_to have_css("[data-role='shared-bill']")
  end

  it "manages a shared bill" do
    user = create(:user)
    login_as(user)

    visit(shared_bills_path)
    click_on("New Shared Bill")

    fill_in("Name", with: "Phone Bill")
    click_on("Create Shared bill")

    expect(page).to have_content(
      "Shared bill was successfully created"
    )
    expect(page).to have_content("Phone Bill")

    click_on("Edit")
    fill_in("Name", with: "Mobile Phone Bill")
    click_on("Update Shared bill")

    expect(page).to have_content(
      "Shared bill was successfully updated"
    )
    expect(page).to have_content("Mobile Phone Bill")

    click_on("Delete")

    expect(page).to have_content(
      "Shared bill was successfully destroyed"
    )
    expect(current_path).to eq(shared_bills_path)
    expect(page).not_to have_content("Mobile Phone Bill")
  end

  it "manages payees" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    login_as(user)

    visit(shared_bill_path(shared_bill))

    expect(page).to have_content("No payees yet")
    click_on("New Payee")

    fill_in("Name", with: "Payee1")
    click_on("Create Payee")

    expect(page).to have_content("Payee Payee1 was added")
    expect(page).to have_css("[data-role='payee']", text: "Payee1")

    click_on("New Payee")
    fill_in("Name", with: "Payee2")
    click_on("Create Payee")

    expect(page).to have_content("Payee Payee2 was added")
    expect(page).to have_css("[data-role='payee']", count: 2)

    within("[data-role='payee']", text: "Payee1") do
      click_on("Edit")
    end

    fill_in("Name", with: "PayeeOne")
    click_on("Update Payee")

    expect(page).to have_content("Payee PayeeOne was updated")
    expect(page).to have_css("[data-role='payee']", text: "PayeeOne")

    within("[data-role='payee']", text: "Payee2") do
      click_on("Remove")
    end

    expect(page).to have_content("Payee Payee2 has been removed")
    expect(page).to have_css("[data-role='payee']", count: 1)
    expect(page).not_to have_css(
      "[data-role='payee']",
      text: "Payee2"
    )
  end

  it "manages bills" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    payee1 = create(:shared_bills_payee, shared_bill:, name: "Payee1")
    payee2 = create(:shared_bills_payee, shared_bill:, name: "Payee2")
    login_as(user)

    visit(shared_bill_path(shared_bill))

    expect(page).to have_content("No bills yet")
    click_on("New Bill")

    fill_in("Period start", with: "2025-01-01")
    fill_in("Period end", with: "2025-01-31")
    fill_in(
      "bill_form_payee_amounts_#{payee1.id}_amount",
      with: "25.31"
    )
    fill_in(
      "bill_form_payee_amounts_#{payee2.id}_amount",
      with: "10.00"
    )
    click_on("Create Bill")

    expect(page).to have_current_path(shared_bill_path(shared_bill))
    expect(page).to have_content("$35.31")

    january_bill = SharedBills::Bill.first
    expect(january_bill).to have_attributes(
      period_start: Date.new(2025, 1, 1),
      period_end: Date.new(2025, 1, 31)
    )
    expect(january_bill.payee_bills.count).to eql(2)
    expect(
      january_bill.payee_bills.find_by(payee: payee1).amount_cents
    ).to eql(2531)
    expect(
      january_bill.payee_bills.find_by(payee: payee2).amount_cents
    ).to eql(1000)

    click_on("New Bill")
    fill_in("Period start", with: "2025-02-01")
    fill_in("Period end", with: "2025-02-28")
    uncheck("bill_form_payee_amounts_#{payee2.id}_selected")
    fill_in(
      "bill_form_payee_amounts_#{payee1.id}_amount",
      with: "20.00"
    )
    click_on("Create Bill")

    expect(page).to have_current_path(shared_bill_path(shared_bill))
    expect(page).to have_css("[data-role='bill']", count: 2)

    february_bill = SharedBills::Bill.last
    expect(february_bill.payee_bills.count).to eql(1)
    expect(february_bill.payee_bills.first.payee).to eql(payee1)

    all("[data-role='bill']").last.click_on("Edit")

    fill_in(
      "bill_form_payee_amounts_#{payee1.id}_amount",
      with: "12.00"
    )
    check("bill_form_payee_amounts_#{payee1.id}_paid")
    click_on("Update Bill")

    expect(page).to have_content("Bill for")
    expect(page).to have_content("was updated")

    january_bill.reload
    expect(january_bill.payee_bills.find_by(payee: payee1)).to have_attributes({
      amount_cents: 1200,
      paid: true
    })

    first("[data-role='bill']").click_on("Remove")

    expect(page).to have_content("has been removed")
    expect(page).to have_css("[data-role='bill']", count: 1)
  end

  it "blocks a submit the browser rejects", js: true do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    payee = create(:shared_bills_payee, shared_bill:)
    amount_id = "bill_form_payee_amounts_#{payee.id}_amount"
    validity = lambda do |attribute|
      page.evaluate_script(
        "document.getElementById('#{amount_id}').validity.#{attribute}"
      )
    end
    login_as(user)
    visit(new_shared_bill_bill_path(shared_bill))
    fill_in("Period start", with: "2025-01-01")
    fill_in("Period end", with: "2025-01-31")
    expect(
      page.evaluate_script(
        "document.getElementById('#{amount_id}').form.noValidate"
      )
    ).to be(false)

    %w[25.31 0.01 30.50].each do |amount|
      fill_in(amount_id, with: amount)

      expect(validity.call("valid")).to be(true)
    end

    fill_in(amount_id, with: "25.315")
    click_on("Create Bill")

    expect(validity.call("stepMismatch")).to be(true)
    expect(page).to have_css("##{amount_id}:invalid")

    %w[0 -5].each do |amount|
      fill_in(amount_id, with: amount)
      click_on("Create Bill")

      expect(validity.call("rangeUnderflow")).to be(true)
      expect(page).to have_css("##{amount_id}:invalid")
    end

    fill_in(amount_id, with: "25.31")
    click_on("Create Bill")

    expect(page).to have_current_path(shared_bill_path(shared_bill))
    expect(SharedBills::Bill.count).to eql(1)
  end
end
