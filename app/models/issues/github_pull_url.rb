# typed: strict

module Issues
  module GithubPullUrl
    HOSTS = T.let(%w[github.com www.github.com].freeze, T::Array[String])
    PATH = %r{\A/[^/]+/[^/]+/pull/(\d+)(?:/|\z)}

    sig { params(pr_url: String).returns(T.nilable(String)) }
    def self.number(pr_url)
      uri = URI.parse(pr_url)
      return unless uri.is_a?(URI::HTTP)
      return unless HOSTS.include?(uri.host.to_s.downcase)

      uri.path.to_s[PATH, 1]
    rescue URI::InvalidURIError
      nil
    end
  end
end
