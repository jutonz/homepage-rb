FactoryBot.define do
  factory :galleries_tag_search, class: "Galleries::TagSearch" do
    skip_create
    gallery factory: :gallery

    initialize_with { new(gallery:) }

    trait :with_image do
      image { association(:galleries_image, gallery: instance.gallery) }
    end

    trait :for_auto_add do
      auto_add_source {
        association(:galleries_tag, gallery: instance.gallery)
      }
    end
  end
end
