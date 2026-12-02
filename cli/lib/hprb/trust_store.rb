module Hprb
  module TrustStore
    SYSTEM_BUNDLE = "/etc/ssl/cert.pem"

    # OpenSSL reads SSL_CERT_FILE each time it loads its default verify
    # paths. Without it, a static build trusts only the Homebrew path
    # compiled into libcrypto.
    def self.prepare(env, bundle = SYSTEM_BUNDLE)
      return unless unset?(env, "SSL_CERT_FILE")
      return unless unset?(env, "SSL_CERT_DIR")
      return unless File.file?(bundle)
      env["SSL_CERT_FILE"] = bundle
    end

    def self.unset?(env, name)
      value = env[name]
      value.nil? || value.empty?
    end
  end
end
