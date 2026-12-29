# typed: strict

class AttachmentValidator < ActiveModel::EachValidator
  sig do
    params(
      record: ActiveModel::Validations,
      attribute: Symbol,
      value: T.untyped
    ).void
  end
  def validate_each(record, attribute, value)
    return unless T.unsafe(record).attachment_changes.key?(attribute.to_s)

    blob = value.blob
    return if blob.nil?

    max_size = max_sizes[blob.content_type]
    if max_size.nil?
      record.errors.add(
        attribute,
        "has a type that is not allowed (#{blob.content_type})"
      )
    elsif blob.byte_size > max_size
      record.errors.add(
        attribute,
        "is larger than #{human_size(max_size)}"
      )
    end
  end

  private

  sig { returns(T::Hash[String, Integer]) }
  def max_sizes = options.fetch(:max_sizes)

  sig { params(bytes: Integer).returns(String) }
  def human_size(bytes)
    ActiveSupport::NumberHelper.number_to_human_size(bytes)
  end
end
