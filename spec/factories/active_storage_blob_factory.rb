FactoryBot.define do
  factory :active_storage_blob, class: "ActiveStorage::Blob" do
    transient do
      body { "x" }
    end

    sequence(:filename) { "file-#{it}.txt" }
    content_type { "text/plain" }

    initialize_with do
      ActiveStorage::Blob.create_and_upload!(
        io: StringIO.new(body),
        filename:,
        content_type:
      )
    end

    to_create { |blob| blob }
  end
end
