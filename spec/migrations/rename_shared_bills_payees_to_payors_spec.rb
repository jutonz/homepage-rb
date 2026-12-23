require "rails_helper"
require Rails.root.join(
  "db/migrate/20261223181054_rename_shared_bills_payees_to_payors"
)

RSpec.describe RenameSharedBillsPayeesToPayors do
  after do
    SharedBills::Payor.reset_column_information
    SharedBills::PayorBill.reset_column_information
  end

  def connection
    ActiveRecord::Base.connection
  end

  def migrate(direction)
    ActiveRecord::Migration.suppress_messages do
      described_class.new.migrate(direction)
    end
    SharedBills::Payor.reset_column_information
    SharedBills::PayorBill.reset_column_information
  end

  def insert_row(table, columns)
    names = columns.keys.join(", ")
    values = columns.values.map { connection.quote(it) }.join(", ")
    connection.select_value(
      "INSERT INTO #{table} (#{names}, created_at, updated_at) " \
      "VALUES (#{values}, NOW(), NOW()) RETURNING id"
    )
  end

  def rows(table, columns)
    connection.select_rows(
      "SELECT #{columns} FROM #{table} ORDER BY id"
    )
  end

  def index_names(table)
    connection.indexes(table).map(&:name).sort
  end

  def foreign_keys(table)
    connection.foreign_keys(table).map do
      [it.name, it.to_table, it.column]
    end
  end

  def primary_key_index(table)
    connection.select_value(
      "SELECT indexname FROM pg_indexes " \
      "WHERE tablename = #{connection.quote(table)} " \
      "AND indexname LIKE '%_pkey'"
    )
  end

  def sequence(table)
    connection.select_value(
      "SELECT pg_get_serial_sequence(#{connection.quote(table)}, 'id')"
    )
  end

  it "carries every payee row and amount into the payor tables" do
    bill = create(:shared_bills_bill)
    migrate(:down)
    ann = insert_row(
      "shared_bills_payees",
      {name: "Ann", shared_bill_id: bill.shared_bill_id}
    )
    bo = insert_row(
      "shared_bills_payees",
      {name: "Bo", shared_bill_id: bill.shared_bill_id}
    )
    paid = insert_row(
      "shared_bills_payee_bills",
      {bill_id: bill.id, payee_id: ann, amount_cents: 1234, paid: true}
    )
    unpaid = insert_row(
      "shared_bills_payee_bills",
      {bill_id: bill.id, payee_id: bo, amount_cents: 5678, paid: false}
    )

    migrate(:up)

    expect(rows("shared_bills_payors", "id, name, shared_bill_id")).to eql(
      [
        [ann, "Ann", bill.shared_bill_id],
        [bo, "Bo", bill.shared_bill_id]
      ]
    )
    expect(
      rows(
        "shared_bills_payor_bills",
        "id, bill_id, payor_id, amount_cents, paid"
      )
    ).to eql(
      [
        [paid, bill.id, ann, 1234, true],
        [unpaid, bill.id, bo, 5678, false]
      ]
    )
    expect(connection.table_exists?("shared_bills_payees")).to be(false)
    expect(connection.table_exists?("shared_bills_payee_bills")).to be(false)
  end

  it "links each payor to its bills and shared bill by foreign key" do
    migrate(:down)
    migrate(:up)

    expect(foreign_keys("shared_bills_payors")).to eql(
      [["fk_rails_2258f52749", "shared_bills_shared_bills", "shared_bill_id"]]
    )
    expect(foreign_keys("shared_bills_payor_bills")).to match_array(
      [
        ["fk_rails_e3d0883ab5", "shared_bills_bills", "bill_id"],
        ["fk_rails_6000752191", "shared_bills_payors", "payor_id"]
      ]
    )
  end

  it "gives the renamed objects their default names" do
    migrate(:down)
    migrate(:up)

    expect(primary_key_index("shared_bills_payors")).to eql(
      "shared_bills_payors_pkey"
    )
    expect(primary_key_index("shared_bills_payor_bills")).to eql(
      "shared_bills_payor_bills_pkey"
    )
    expect(sequence("shared_bills_payors")).to eql(
      "public.shared_bills_payors_id_seq"
    )
    expect(sequence("shared_bills_payor_bills")).to eql(
      "public.shared_bills_payor_bills_id_seq"
    )
    expect(index_names("shared_bills_payors")).to eql(
      ["index_shared_bills_payors_on_shared_bill_id"]
    )
    expect(index_names("shared_bills_payor_bills")).to eql(
      [
        "index_shared_bills_payor_bills_on_bill_id",
        "index_shared_bills_payor_bills_on_bill_id_and_payor_id",
        "index_shared_bills_payor_bills_on_payor_id"
      ]
    )
    unique = connection.indexes("shared_bills_payor_bills").find do
      it.name.end_with?("on_bill_id_and_payor_id")
    end
    expect(unique.unique).to be(true)
    expect(unique.columns).to eql(["bill_id", "payor_id"])
  end

  it "keeps the sequences so the next id does not collide" do
    bill = create(:shared_bills_bill)
    migrate(:down)
    insert_row(
      "shared_bills_payees",
      {name: "Ann", shared_bill_id: bill.shared_bill_id}
    )
    last = insert_row(
      "shared_bills_payees",
      {name: "Bo", shared_bill_id: bill.shared_bill_id}
    )

    migrate(:up)
    payor = create(:shared_bills_payor, shared_bill: bill.shared_bill)

    expect(payor.id).to be > last
  end

  it "restores the payee tables, names and rows on rollback" do
    payor_bill = create(:shared_bills_payor_bill, :paid, amount_cents: 777)
    payor = payor_bill.payor
    bill = payor_bill.bill
    payor_row = [payor.id, payor.name, payor.shared_bill_id]

    migrate(:down)

    expect(connection.table_exists?("shared_bills_payors")).to be(false)
    expect(connection.table_exists?("shared_bills_payor_bills")).to be(false)
    expect(rows("shared_bills_payees", "id, name, shared_bill_id")).to eql(
      [payor_row]
    )
    expect(
      rows(
        "shared_bills_payee_bills",
        "id, bill_id, payee_id, amount_cents, paid"
      )
    ).to eql([[payor_bill.id, bill.id, payor.id, 777, true]])
    expect(index_names("shared_bills_payee_bills")).to eql(
      [
        "index_shared_bills_payee_bills_on_bill_id",
        "index_shared_bills_payee_bills_on_bill_id_and_payee_id",
        "index_shared_bills_payee_bills_on_payee_id"
      ]
    )
    expect(index_names("shared_bills_payees")).to eql(
      ["index_shared_bills_payees_on_shared_bill_id"]
    )
    expect(foreign_keys("shared_bills_payees")).to eql(
      [["fk_rails_6ad809468d", "shared_bills_shared_bills", "shared_bill_id"]]
    )
    expect(foreign_keys("shared_bills_payee_bills")).to match_array(
      [
        ["fk_rails_8f7b89137b", "shared_bills_bills", "bill_id"],
        ["fk_rails_1f32c2f680", "shared_bills_payees", "payee_id"]
      ]
    )
  end
end
