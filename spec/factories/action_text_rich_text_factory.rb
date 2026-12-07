FactoryBot.define do
  factory :action_text_rich_text, class: "ActionText::RichText" do
    transient do
      attachment { nil }
    end

    name { "description" }
    body do
      if attachment
        "<h1>Head</h1><div>Hello <strong>bold</strong> a &lt; b &amp; c" \
          "<action-text-attachment sgid=\"#{attachment.attachable_sgid}\">" \
          "</action-text-attachment></div>"
      else
        "<div>Body</div>"
      end
    end
    record_type { "Issue" }
    record_id { 1 }

    to_create do |rich_text|
      rich_text.id = ActionText::RichText.insert!(
        {
          name: rich_text.name,
          body: rich_text.read_attribute_before_type_cast("body"),
          record_type: rich_text.record_type,
          record_id: rich_text.record_id
        },
        returning: :id
      ).first["id"]
    end
  end
end
