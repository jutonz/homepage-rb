require "rails_helper"

RSpec.describe "script/import_phone_bills.rb" do
  it "exits and names USER_ID when it is blank" do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("USER_ID").and_return("")

    expect {
      load(Rails.root.join("script/import_phone_bills.rb"))
    }.to raise_error(SystemExit) { |error| expect(error.status).to eql(1) }
      .and output(/USER_ID/).to_stdout
  ensure
    Object.send(:remove_const, :PhoneBillImporter)
  end

  it "creates the payors and a payor bill for each on each bill" do
    user = create(:user)
    csv = Tempfile.new(["bills", ".csv"])
    csv.write(<<~CSV)
      Period start,Period end,Carolyn amount,Justin amount,Paid
      2021 May 7,2021 Jun 6,$49.17,$12.50,yes
      2021 Jun 7,2021 Jul 6,$50.00,$13.00,no
    CSV
    csv.flush
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with("USER_ID").and_return(user.id.to_s)
    allow(File).to receive(:exist?).and_call_original
    allow(File).to receive(:exist?).with("/tmp/bills.csv").and_return(true)
    allow(CSV).to receive(:foreach).and_wrap_original do |orig, _, **opts, &blk|
      orig.call(csv.path, **opts, &blk)
    end

    expect {
      expect {
        load(Rails.root.join("script/import_phone_bills.rb"))
      }.not_to raise_error
    }.to output(/Created Payor: Carolyn.*Created 2 payors/m).to_stdout

    shared_bill = user.shared_bills.find_by!(name: "Phone Bill")
    expect(shared_bill.payors.pluck(:name)).to match_array(
      ["Carolyn", "Justin"]
    )
    expect(shared_bill.bills.count).to eql(2)
    shared_bill.bills.each do |bill|
      expect(bill.payor_bills.map { it.payor.name }).to match_array(
        ["Carolyn", "Justin"]
      )
    end
  ensure
    csv&.close!
    Object.send(:remove_const, :PhoneBillImporter)
  end
end
