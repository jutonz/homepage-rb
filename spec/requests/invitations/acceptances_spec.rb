require "rails_helper"

RSpec.describe Invitations::AcceptancesController, type: :request do
  describe "create" do
    it "accepts valid invitation when user exists" do
      user = create(:user)
      invitation = create(:user_group_invitation, email: user.email)
      login_as(user)

      post(invitation_acceptance_path(invitation.token))

      expect(response).to redirect_to(
        user_group_path(invitation.user_group)
      )
      expect(invitation.reload.accepted_at).to be_present
      expect(flash[:notice]).to include("Welcome to #{invitation.user_group.name}")
      membership = invitation.user_group.user_group_memberships.last
      expect(membership.user).to eq(user)

      follow_redirect!

      expect(response).to have_http_status(:ok)
      expect(page).to have_text(invitation.user_group.name)
      expect(page).to have_text("Welcome to #{invitation.user_group.name}!")
    end

    it "handles expired invitations" do
      user = create(:user)
      invitation = create(:user_group_invitation, :expired, email: user.email)
      login_as(user)

      post(invitation_acceptance_path(invitation.token))

      expect(response).to redirect_to(invitation_path(invitation.token))
      expect(invitation.reload.accepted_at).to be_nil
      expect(flash[:alert]).to include("expired")
    end

    it "handles already accepted invitations" do
      invitation = create(:user_group_invitation, :accepted)
      user = create(:user, email: invitation.email)
      create(
        :user_group_membership,
        user:,
        user_group: invitation.user_group
      )
      login_as(user)

      post(invitation_acceptance_path(invitation.token))

      expect(response).to redirect_to(
        user_group_path(invitation.user_group)
      )
      expect(flash[:notice]).to include("already a member")

      follow_redirect!

      expect(response).to have_http_status(:ok)
      expect(page).to have_text("You're already a member of this group.")
    end

    it "refuses a user whose email does not match" do
      invitation = create(:user_group_invitation)
      invitee = create(:user, email: invitation.email)
      different_user = create(:user, email: "different@example.com")
      login_as(different_user)

      post(invitation_acceptance_path(invitation.token))

      expect(response).to redirect_to(invitation_path(invitation.token))
      expect(invitation.reload.accepted_at).to be_nil
      expect(flash[:alert]).to include("different email address")
      expect(flash[:alert]).not_to include(invitation.email)
      expect(invitee.user_group_memberships).to be_empty
      expect(different_user.user_group_memberships).to be_empty
    end

    it "refuses a mismatched user for an expired invitation" do
      invitation = create(:user_group_invitation, :expired)
      login_as(create(:user))

      post(invitation_acceptance_path(invitation.token))

      expect(flash[:alert]).to include("different email address")
    end

    it "refuses a mismatched user for an accepted invitation" do
      invitation = create(:user_group_invitation, :accepted)
      user = create(:user)
      login_as(user)

      post(invitation_acceptance_path(invitation.token))

      expect(flash[:alert]).to include("different email address")
      expect(flash[:notice]).to be_nil
      expect(user.user_group_memberships).to be_empty
    end

    it "accepts when the user email differs only in letter case" do
      invitation = create(:user_group_invitation)
      user = create(:user, email: invitation.email.upcase)
      login_as(user)

      post(invitation_acceptance_path(invitation.token))

      expect(invitation.reload.accepted_at).to be_present
      expect(user.user_group_memberships.count).to eq(1)
    end

    it "requires authentication" do
      invitation = create(:user_group_invitation)

      post(invitation_acceptance_path(invitation.token))

      expect(response).to redirect_to(new_session_path)
    end

    it "returns 404 for invalid token" do
      user = create(:user)
      login_as(user)

      post(invitation_acceptance_path("invalid-token"))

      expect(response).to have_http_status(:not_found)
    end
  end
end
