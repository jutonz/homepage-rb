# typed: strict

class InvitationsController < ApplicationController
  after_action :verify_authorized

  sig { void }
  def show
    @invitation = T.let(
      authorize(find_invitation),
      T.nilable(UserGroupInvitation)
    )
  end

  private

  sig { returns(UserGroupInvitation) }
  def find_invitation
    UserGroupInvitation.find_by!(token: params[:token])
  end
end
