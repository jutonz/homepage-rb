require_relative "../lib/hprb/error"
require_relative "../lib/hprb/client"
require_relative "../lib/hprb/trust_store"

url, bundle, mode = ARGV
Hprb::TrustStore.prepare(ENV, bundle) if mode == "prepare"
begin
  user = Hprb::Client.new(url, "good-token").get("/api/current_user")
  puts("ok #{user["email"]} SSL_CERT_FILE=#{ENV["SSL_CERT_FILE"]}")
rescue Hprb::Error => error
  puts("error #{error.message} SSL_CERT_FILE=#{ENV["SSL_CERT_FILE"]}")
end
