require "openssl"

module Parity
  module Certs
    def self.issue(dir)
      ca_key = OpenSSL::PKey::EC.generate("prime256v1")
      ca = certificate("CN=hprb parity CA", ca_key, nil, ca_key, true)
      leaf_key = OpenSSL::PKey::EC.generate("prime256v1")
      leaf = certificate("CN=127.0.0.1", leaf_key, ca, ca_key, false)
      File.write(File.join(dir, "ca.pem"), ca.to_pem)
      write_hashed_dir(File.join(dir, "certs"), ca)
      context = OpenSSL::SSL::SSLContext.new
      context.cert = leaf
      context.key = leaf_key
      context
    end

    def self.write_hashed_dir(dir, ca)
      Dir.mkdir(dir)
      name = ca.subject.hash.to_s(16).rjust(8, "0")
      File.write(File.join(dir, "#{name}.0"), ca.to_pem)
    end

    def self.certificate(subject, key, issuer, issuer_key, ca)
      cert = OpenSSL::X509::Certificate.new
      cert.version = 2
      cert.serial = rand(1 << 64)
      cert.subject = OpenSSL::X509::Name.parse(subject)
      cert.issuer = issuer ? issuer.subject : cert.subject
      cert.public_key = key
      cert.not_before = Time.now - 60
      cert.not_after = Time.now + 3600
      ext = OpenSSL::X509::ExtensionFactory.new
      ext.subject_certificate = cert
      ext.issuer_certificate = issuer || cert
      if ca
        cert.add_extension(ext.create_extension("basicConstraints",
          "CA:TRUE", true))
        cert.add_extension(ext.create_extension("keyUsage",
          "keyCertSign,cRLSign", true))
      else
        cert.add_extension(ext.create_extension("subjectAltName",
          "IP:127.0.0.1", false))
      end
      cert.sign(issuer_key, OpenSSL::Digest.new("SHA256"))
      cert
    end
  end
end
