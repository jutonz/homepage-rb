# typed: strict

# == Schema Information
#
# Table name: plants_plant_images
# Database name: primary
#
#  id         :bigint           not null, primary key
#  taken_at   :datetime         not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  plant_id   :bigint           not null
#
# Indexes
#
#  index_plants_plant_images_on_plant_id  (plant_id)
#
# Foreign Keys
#
#  fk_rails_...  (plant_id => plants_plants.id)
#
module Plants
  class PlantImage < ApplicationRecord
    THUMB_SIZE = [200, 200].freeze

    has_one_attached(:file) do |file|
      file.variant(:thumb, resize_to_limit: THUMB_SIZE)
    end
    has_rich_text(:notes)

    belongs_to(:plant)

    validates(:file, presence: true)
    validates(
      :file,
      attachment: {max_sizes: AllowedFileTypes::IMAGE_MAX_SIZES}
    )
    validates(:taken_at, presence: true)
  end
end
