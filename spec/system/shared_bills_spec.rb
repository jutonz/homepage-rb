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

  it "adds a payor" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    login_as(user)

    visit(shared_bill_path(shared_bill))
    click_on("New Payor")
    fill_in("Name", with: "Payor1")
    click_on("Create Payor")

    expect(page).to have_content("Payor Payor1 was added")
    expect(page).to have_css("[data-role='payor']", text: "Payor1")
  end

  it "renames a payor" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    create(:shared_bills_payor, shared_bill:, name: "Payor1")
    login_as(user)

    visit(shared_bill_path(shared_bill))
    within("[data-role='payor']", text: "Payor1") do
      click_on("Edit")
    end
    fill_in("Name", with: "PayorOne")
    click_on("Update Payor")

    expect(page).to have_content("Payor PayorOne was updated")
    expect(page).to have_css("[data-role='payor']", text: "PayorOne")
  end

  it "removes a payor" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    create(:shared_bills_payor, shared_bill:, name: "Payor1")
    create(:shared_bills_payor, shared_bill:, name: "Payor2")
    login_as(user)

    visit(shared_bill_path(shared_bill))
    within("[data-role='payor']", text: "Payor2") do
      click_on("Remove")
    end

    expect(page).to have_content("Payor Payor2 was removed")
    expect(page).to have_css("[data-role='payor']", count: 1)
    expect(page).not_to have_css(
      "[data-role='payor']",
      text: "Payor2"
    )
  end

  it "adds a bill with an amount for each payor" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    payor1 = create(:shared_bills_payor, shared_bill:, name: "Payor1")
    payor2 = create(:shared_bills_payor, shared_bill:, name: "Payor2")
    login_as(user)

    visit(shared_bill_path(shared_bill))
    click_on("New Bill")
    fill_in("Period start", with: "2025-01-01")
    fill_in("Period end", with: "2025-01-31")
    fill_in(
      "bill_form_payor_amounts_#{payor1.id}_amount",
      with: "25.31"
    )
    fill_in(
      "bill_form_payor_amounts_#{payor2.id}_amount",
      with: "10.00"
    )
    click_on("Create Bill")

    expect(page).to have_current_path(shared_bill_path(shared_bill))
    expect(page).to have_content("$35.31")
    bill = SharedBills::Bill.first
    expect(bill).to have_attributes(
      period_start: Date.new(2025, 1, 1),
      period_end: Date.new(2025, 1, 31)
    )
    expect(bill.payor_bills.count).to eql(2)
    expect(
      bill.payor_bills.find_by(payor: payor1).amount_cents
    ).to eql(2531)
    expect(
      bill.payor_bills.find_by(payor: payor2).amount_cents
    ).to eql(1000)
  end

  it "adds a bill for only the payors left selected" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    payor1 = create(:shared_bills_payor, shared_bill:, name: "Payor1")
    payor2 = create(:shared_bills_payor, shared_bill:, name: "Payor2")
    login_as(user)

    visit(new_shared_bill_bill_path(shared_bill))
    fill_in("Period start", with: "2025-02-01")
    fill_in("Period end", with: "2025-02-28")
    uncheck("bill_form_payor_amounts_#{payor2.id}_selected")
    fill_in(
      "bill_form_payor_amounts_#{payor1.id}_amount",
      with: "20.00"
    )
    click_on("Create Bill")

    expect(page).to have_current_path(shared_bill_path(shared_bill))
    expect(page).to have_css("[data-role='bill']", count: 1)
    bill = SharedBills::Bill.last
    expect(bill.payor_bills.count).to eql(1)
    expect(bill.payor_bills.first.payor).to eql(payor1)
  end

  it "edits a bill" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    payor = create(:shared_bills_payor, shared_bill:, name: "Payor1")
    bill = create(:shared_bills_bill, shared_bill:)
    create(
      :shared_bills_payor_bill,
      :unpaid,
      bill:,
      payor:,
      amount_cents: 2000
    )
    login_as(user)

    visit(shared_bill_path(shared_bill))
    first("[data-role='bill']").click_on("Edit")
    fill_in(
      "bill_form_payor_amounts_#{payor.id}_amount",
      with: "12.00"
    )
    check("bill_form_payor_amounts_#{payor.id}_paid")
    click_on("Update Bill")

    expect(page).to have_content("Bill for")
    expect(page).to have_content("was updated")
    expect(bill.payor_bills.find_by(payor:)).to have_attributes({
      amount_cents: 1200,
      paid: true
    })
  end

  it "removes a bill" do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    create_pair(:shared_bills_bill, shared_bill:)
    login_as(user)

    visit(shared_bill_path(shared_bill))
    first("[data-role='bill']").click_on("Remove")

    expect(page).to have_content("has been removed")
    expect(page).to have_css("[data-role='bill']", count: 1)
  end

  it "blocks a submit the browser rejects", js: true do
    user = create(:user)
    shared_bill = create(:shared_bill, user:)
    payor = create(:shared_bills_payor, shared_bill:)
    amount_id = "bill_form_payor_amounts_#{payor.id}_amount"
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
