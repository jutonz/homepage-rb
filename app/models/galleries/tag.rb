# typed: strict

# == Schema Information
#
# Table name: galleries_tags
# Database name: primary
#
#  id               :bigint           not null, primary key
#  classification   :enum             default("none"), not null
#  image_tags_count :integer          default(0), not null
#  name             :string           not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  gallery_id       :bigint           not null
#  user_id          :bigint           not null
#
# Indexes
#
#  index_galleries_tags_on_gallery_id           (gallery_id)
#  index_galleries_tags_on_gallery_id_and_name  (gallery_id,name) UNIQUE
#  index_galleries_tags_on_user_id              (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (gallery_id => galleries.id)
#  fk_rails_...  (user_id => users.id)
#

module Galleries
  class Tag < ApplicationRecord
    TAGGING_NEEDED_NAME = "tagging needed"
    VIDEO_NAME = "Video"

    enum :classification,
      {
        artist: "artist",
        none: "none",
        subject: "subject",
        system: "system"
      },
      validate: true,
      prefix: true

    belongs_to :gallery, counter_cache: true
    belongs_to :user
    has_many :image_tags,
      class_name: "Galleries::ImageTag",
      dependent: :destroy
    has_many :images, through: :image_tags
    has_many :social_media_links,
      class_name: "Galleries::SocialMediaLink",
      dependent: :destroy
    has_many :auto_add_tag_associations,
      class_name: "Galleries::AutoAddTag",
      dependent: :destroy
    has_many :auto_add_tags,
      through: :auto_add_tag_associations,
      source: :auto_add_tag

    validates :name,
      presence: true,
      uniqueness: {scope: :gallery_id}

    sig { params(gallery: Gallery).returns(Galleries::Tag) }
    def self.tagging_needed(gallery)
      gallery
        .tags
        .create_with(user: gallery.user)
        .find_or_create_by(name: TAGGING_NEEDED_NAME)
    end

    sig { params(gallery: Gallery).returns(Galleries::Tag) }
    def self.video(gallery)
      gallery
        .tags
        .create_with(user: gallery.user)
        .find_or_create_by(name: VIDEO_NAME)
    end

    sig { returns(String) }
    def display_name
      "#{name} (#{image_tags_count})"
    end

    sig { returns(T::Array[Galleries::RelatedTagsQuery::Result]) }
    def related_tags = RelatedTagsQuery.call(tag: self)

    sig { returns(T::Boolean) }
    def tagging_needed? = name == TAGGING_NEEDED_NAME

    sig { returns(T::Array[Integer]) }
    def unavailable_auto_add_tag_ids = [id] + auto_add_tag_ids
  end
end
