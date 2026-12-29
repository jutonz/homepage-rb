# typed: strict

module Galleries
  class BulkUpload
    include ActiveModel::Model

    Upload = T.type_alias do
      T.any(
        String,
        ActionDispatch::Http::UploadedFile,
        Rack::Test::UploadedFile
      )
    end

    sig { returns(T.nilable(T::Array[Upload])) }
    attr_accessor :files

    sig { returns(T.nilable(Gallery)) }
    attr_accessor :gallery

    sig { returns(T.nilable(T::Array[T.any(String, Integer)])) }
    attr_accessor :tag_ids

    Attributes = T.type_alias do
      T.any(T::Hash[Symbol, T.untyped], ActionController::Parameters)
    end

    sig { params(attributes: Attributes).void }
    def initialize(attributes = {})
      super
      @_selected_tags = T.let(nil, T.nilable(T::Array[Galleries::Tag])) # mutineer:disable-line statement_removal -- declares ivar type
      @_tagging_needed = T.let(nil, T.nilable(Galleries::Tag)) # mutineer:disable-line return_nil -- sig void
    end

    validates :gallery, presence: true
    validates :files, presence: true, length: {minimum: 1}

    sig { returns(T::Boolean) }
    def save
      return false unless valid?

      gallery = T.must(self.gallery) # mutineer:disable-line statement_removal -- accessor gives the same value
      images =
        ActiveRecord::Base.transaction do
          T.must(files).filter_map do |file|
            next if file.blank?
            image = gallery.images.create!(file:)
            all_tags = [tagging_needed, *selected_tags(gallery)]
            image.add_tags(all_tags)
            image
          end
        end

      process_images(images)

      true
    rescue ActiveRecord::RecordInvalid => e
      errors.add(:base, refusal_message(e.record))
      false
    end

    private

    sig { params(image: ActiveRecord::Base).returns(String) }
    def refusal_message(image)
      filename = T.unsafe(image).file.filename
      "#{filename}: #{image.errors.full_messages.to_sentence}"
    end

    sig { params(gallery: Gallery).returns(T::Array[Galleries::Tag]) }
    def selected_tags(gallery)
      @_selected_tags ||=
        if tag_ids.present?
          gallery.tags.where(id: tag_ids).to_a # mutineer:disable-line chain_link -- relation iterates the same
        else
          []
        end
    end

    sig { returns(Galleries::Tag) }
    def tagging_needed
      @_tagging_needed ||= Galleries::Tag.tagging_needed(T.must(gallery))
    end

    sig { params(images: T::Array[Galleries::Image]).void }
    def process_images(images)
      jobs = images.map do |image|
        Galleries::ImageProcessingJob.new(image)
      end
      ActiveJob.perform_all_later(jobs)
    end
  end
end
