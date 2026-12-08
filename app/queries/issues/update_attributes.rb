# typed: strict

module Issues
  class UpdateAttributes
    sig do
      params(
        title: T.untyped,
        status: T.untyped,
        description: T.untyped,
        pr_url: T.untyped
      ).returns(T::Hash[Symbol, String])
    end
    def self.call(title:, status:, description:, pr_url:)
      {
        title: AttributeCoercion.text(title),
        status: AttributeCoercion.status(status),
        description: AttributeCoercion.text(description),
        pr_url: AttributeCoercion.text(pr_url)
      }.compact
    end
  end
end
