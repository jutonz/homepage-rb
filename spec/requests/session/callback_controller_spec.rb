require "rails_helper"

RSpec.describe Session::CallbackController do
  describe "show" do
    it "decodes the jwt and creates a user" do
      jwt, attrs = build(:access_token)

      get(session_callback_path(
        access_token: jwt,
        refresh_token: "todo"
      ))

      expect(response.status).to eql(200)
      expect(User.count).to eql(1)
      expect(User.last).to have_attributes(
        theme: "system_default",
        foreign_id: attrs[:id],
        email: attrs[:email],
        access_token: jwt,
        refresh_token: "todo"
      )
    end

    it "enqueues seeds for a new user in development" do
      jwt, _attrs = build(:access_token)
      allow(UserSeedJob).to receive(:perform_later)
      allow(Rails.env).to receive(:development?).and_return(true)

      get(session_callback_path(
        access_token: jwt,
        refresh_token: "todo"
      ))

      expect(response.status).to eql(200)
      expect(UserSeedJob).to have_received(:perform_later)
    end

    it "doesn't enqueue seeds in test env" do
      jwt, _attrs = build(:access_token)
      allow(UserSeedJob).to receive(:perform_later)

      get(session_callback_path(
        access_token: jwt,
        refresh_token: "todo"
      ))

      expect(response.status).to eql(200)
      expect(UserSeedJob).not_to have_received(:perform_later)
    end

    it "logs in an existing user" do
      user = create(:user)
      jwt, _attrs = build(:access_token, user:)

      get(session_callback_path(
        access_token: jwt,
        refresh_token: "todo"
      ))

      expect(response.status).to eql(200)
      expect(User.count).to eql(1)
    end

    it "keeps the saved theme when the user signs in again" do
      user = create(:user, theme: "dark")
      jwt, _attrs = build(:access_token, user:)

      get(session_callback_path(
        access_token: jwt,
        refresh_token: "todo"
      ))

      expect(response.status).to eql(200)
      expect(user.reload.theme).to eq("dark")
    end

    it "redirects if a return_to value is saved" do
      get(home_path) # establish session

      user = create(:user)
      jwt, _attrs = build(:access_token, user:)

      get(session_callback_path(
        access_token: jwt,
        refresh_token: "todo"
      ))

      expect(response).to redirect_to(home_path)
    end

    it "rotates the session id" do
      get(home_path) # establish session
      before_id = session.id.public_id
      user = create(:user)
      jwt, _attrs = build(:access_token, user:)

      get(session_callback_path(
        access_token: jwt,
        refresh_token: "todo"
      ))

      # `reset_session` changes the session id during the request. The
      # Warden renew flag changes the id only at commit time, and only
      # in the cookie. A comparison of cookie ids passes without the
      # reset.
      expect(session.id.public_id).not_to eql(before_id)
    end
  end
end
