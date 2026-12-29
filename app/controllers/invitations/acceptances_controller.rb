# typed: strict

module Invitations
  class AcceptancesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def create
      invitation = UserGroupInvitation.find_by!(
        token: params[:invitation_token]
      )
      authorize(invitation, :accept?)

      if invitation.accept!(current_user)
        redirect_to(
          user_group_path(invitation.user_group),
          notice: "Welcome to #{T.must(invitation.user_group).name}!"
        )
      elsif invitation.expired?
        redirect_to(
          invitation_path(invitation.token),
          alert: "This invitation has expired."
        )
      elsif invitation.accepted?
        redirect_to(
          user_group_path(invitation.user_group),
          notice: "You're already a member of this group."
        )
      else
        redirect_to(
          invitation_path(invitation.token),
          alert: "Unable to accept invitation. Please try again."
        )
      end
    end

    rescue_from(Pundit::NotAuthorizedError) do
      T.bind(self, Invitations::AcceptancesController)
      redirect_to(
        invitation_path(params[:invitation_token]),
        alert: "This invitation was sent to a different email address. " \
          "Sign in with that account to accept it."
      )
    end
  end
end
