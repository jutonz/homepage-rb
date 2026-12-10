# typed: strict

module WardenHelper
  class UnauthenticatedError < StandardError; end

  sig { returns(Warden::Proxy) }
  def warden = T.unsafe(self).request.env["warden"]

  # Unauthenticated requests return nil here. The signature trusts callers
  # behind ensure_authenticated! and skips the runtime check on purpose.
  sig { returns(User).checked(:never) }
  def current_user = warden.user

  sig { void }
  def ensure_authenticated!
    Kernel.raise(UnauthenticatedError) unless warden.user.present?
  end
end
