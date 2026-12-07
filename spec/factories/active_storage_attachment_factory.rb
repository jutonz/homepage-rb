FactoryBot.define do
  factory :active_storage_attachment, class: "ActiveStorage::Attachment" do
    name { "embeds" }
    record_type { "ActionText::RichText" }
    record_id { 1 }
    blob { association(:active_storage_blob) }

    to_create do |attachment|
      attachment.id = ActiveStorage::Attachment.insert!(
        {
          name: attachment.name,
          record_type: attachment.record_type,
          record_id: attachment.record_id,
          blob_id: attachment.blob.id,
          created_at: Time.current
        },
        returning: :id
      ).first["id"]
    end
  end
end
