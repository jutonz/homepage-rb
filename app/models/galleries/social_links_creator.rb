# typed: strict

module Galleries
  class SocialLinksCreator
    AUTO_CREATE_SOCIAL_PREFIXES = T.let(
      {
        "IG:" => "instagram",
        "RD:" => "reddit",
        "TT:" => "tiktok"
      }.freeze,
      T::Hash[String, String]
    )

    sig { params(tag: Galleries::Tag).void }
    def self.call(tag)
      prefix, platform = AUTO_CREATE_SOCIAL_PREFIXES.find do |prefix, _|
        tag.name.start_with?(prefix)
      end
      return unless prefix

      username = tag.name.delete_prefix(prefix)
      link = tag.social_media_links.find_or_create_by!(platform:, username:)
      classify_from_link(tag, link)
    end

    sig do
      params(
        tag: Galleries::Tag,
        link: Galleries::SocialMediaLink
      ).void
    end
    def self.classify_from_link(tag, link)
      return unless tag.classification_none?
      return unless AUTO_CREATE_SOCIAL_PREFIXES.value?(link.platform)

      tag.update!(classification: "subject")
    end
  end
end
