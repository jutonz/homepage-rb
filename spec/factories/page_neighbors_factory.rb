FactoryBot.define do
  factory :page_neighbors, class: "Issues::PageNeighborsQuery::Neighbors" do
    previous_id { nil }
    next_id { nil }

    initialize_with { new(**attributes) }
  end
end
