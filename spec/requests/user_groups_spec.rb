require "rails_helper"

RSpec.describe UserGroupsController do
  describe "index" do
    it "lists groups the user owns or belongs to, once each" do
      me = create(:user)
      owned = create(:user_group, owner: me)
      joined = create(:user_group, name: "Joined Group")
      create(:user_group_membership, user: me, user_group: joined)
      stranger_group = create(:user_group, name: "Stranger Group")
      login_as(me)

      get(user_groups_path)

      expect(page).to have_css("[data-role=user_group]", count: 2)
      expect(page).to have_user_group(owned)
      expect(page).to have_user_group(joined)
      expect(page).not_to have_user_group(stranger_group)
    end

    it "shows the empty state for a user with no groups" do
      login_as(create(:user))

      get(user_groups_path)

      expect(page).to have_text("No user groups yet")
      expect(page).not_to have_css("[data-role=user_group]")
    end

    it "requires authentication" do
      get(user_groups_path)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "create" do
    it "redirects" do
      user = create(:user)
      login_as(user)
      params = {user_group: {name: "Test Group"}}

      post(user_groups_path, params:)

      user_group = UserGroup.last
      expect(response).to redirect_to(user_group_path(user_group))
    end

    it "shows error messages" do
      user = create(:user)
      login_as(user)
      params = {user_group: {name: ""}}

      post(user_groups_path, params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_text("can't be blank")
    end

    it "requires authentication" do
      params = {user_group: {name: "Test Group"}}

      post(user_groups_path, params:)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "show" do
    it "has crumbs" do
      user_group = create(:user_group)
      login_as(user_group.owner)

      get(user_group_path(user_group))

      expect(page).to have_link("User Groups", href: user_groups_path)
    end

    it "includes group details" do
      user = create(:user)
      user_group = create(:user_group, owner: user, name: "My Group")
      login_as(user)

      get(user_group_path(user_group))

      expect(page).to have_text("My Group")
      expect(page).to have_text(user.email)
      expect(page).to have_text("1 member")
    end

    it "lists pending invitations with the newest first" do
      user_group = create(:user_group)
      older = create(
        :user_group_invitation,
        user_group:,
        email: "older@example.com",
        created_at: 2.days.ago
      )
      newer = create(
        :user_group_invitation,
        user_group:,
        email: "newer@example.com",
        created_at: 1.day.ago
      )
      create(
        :user_group_invitation,
        :accepted,
        user_group:,
        email: "accepted@example.com"
      )
      login_as(user_group.owner)

      get(user_group_path(user_group))

      emails = page.all("div.font-medium").map(&:text)
      expect(emails).to eq([newer.email, older.email])
    end

    it "shows a member the group without the owner's controls" do
      member = create(:user)
      user_group = create(:user_group, members: [member], name: "Shared Group")
      create(
        :user_group_invitation,
        user_group:,
        email: "pending@example.com"
      )
      login_as(member)

      get(user_group_path(user_group))

      expect(response).to have_http_status(:ok)
      expect(page).to have_text("Shared Group")
      expect(page).to have_text("2 members")
      expect(page).to have_text(user_group.owner.email)
      expect(page).not_to have_link("Edit")
      expect(page).not_to have_button("Delete")
      expect(page).not_to have_text("Manage Invitations")
      expect(page).not_to have_css("[data-role=invitation-form]")
      expect(page).not_to have_text("pending@example.com")
    end

    it "shows the owner every control" do
      user_group = create(:user_group)
      create(
        :user_group_invitation,
        user_group:,
        email: "pending@example.com"
      )
      login_as(user_group.owner)

      get(user_group_path(user_group))

      expect(response).to have_http_status(:ok)
      expect(page).to have_link("Edit", href: edit_user_group_path(user_group))
      expect(page).to have_button("Delete")
      expect(page).to have_text("Manage Invitations")
      expect(page).to have_css("[data-role=invitation-form]")
      expect(page).to have_text("pending@example.com")
    end

    it "returns 404 for groups not owned by current user" do
      user_group = create(:user_group)
      other_user = create(:user)
      login_as(other_user)

      get(user_group_path(user_group))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      user_group = create(:user_group)

      get(user_group_path(user_group))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "new" do
    it "has crumbs" do
      user = create(:user)
      login_as(user)

      get(new_user_group_path)

      expect(page).to have_link("User Groups", href: user_groups_path)
    end

    it "requires authentication" do
      get(new_user_group_path)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "edit" do
    it "has crumbs" do
      user_group = create(:user_group)
      login_as(user_group.owner)

      get(edit_user_group_path(user_group))

      expect(page).to have_link("User Groups", href: user_groups_path)
      expect(page).to have_link(user_group.name, href: user_group_path(user_group))
    end

    it "refuses a member with an alert" do
      member = create(:user)
      user_group = create(:user_group, members: [member])
      login_as(member)

      get(edit_user_group_path(user_group))

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq(
        "You are not authorized to perform this action."
      )
    end

    it "returns 404 when editing group not owned by current user" do
      user_group = create(:user_group)
      other_user = create(:user)
      login_as(other_user)

      get(edit_user_group_path(user_group))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication for edit" do
      user_group = create(:user_group)

      get(edit_user_group_path(user_group))

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "update" do
    it "redirects" do
      user = create(:user)
      user_group = create(:user_group, owner: user)
      login_as(user)
      params = {
        user_group: {
          name: "Updated Group"
        }
      }

      put(user_group_path(user_group), params:)

      expect(response).to redirect_to(user_group_path(user_group))
      expect(user_group.reload).to have_attributes({
        name: "Updated Group"
      })
    end

    it "shows error messages" do
      user = create(:user)
      user_group = create(:user_group, owner: user)
      login_as(user)
      params = {user_group: {name: ""}}

      put(user_group_path(user_group), params:)

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_text("can't be blank")
    end

    it "refuses a member and keeps the name" do
      member = create(:user)
      user_group = create(:user_group, members: [member], name: "Original")
      other_group = create(:user_group, name: "Bystander")
      login_as(member)
      params = {user_group: {name: "Hijacked"}}

      put(user_group_path(user_group), params:)

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq(
        "You are not authorized to perform this action."
      )
      expect(user_group.reload.name).to eq("Original")
      expect(other_group.reload.name).to eq("Bystander")
    end

    it "returns 404 when updating group not owned by current user" do
      user_group = create(:user_group)
      other_user = create(:user)
      login_as(other_user)
      params = {user_group: {name: "updated"}}

      put(user_group_path(user_group), params:)

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication for update" do
      user_group = create(:user_group)
      params = {user_group: {name: "updated"}}

      put(user_group_path(user_group), params:)

      expect(response).to redirect_to(new_session_path)
    end
  end

  describe "destroy" do
    it "destroys the group and redirects" do
      user = create(:user)
      user_group = create(:user_group, owner: user)
      login_as(user)

      delete(user_group_path(user_group))

      expect(response).to redirect_to(user_groups_path)
      expect(UserGroup.exists?(user_group.id)).to eq(false)
    end

    it "refuses a member and keeps the group" do
      member = create(:user)
      user_group = create(:user_group, members: [member])
      login_as(member)

      delete(user_group_path(user_group))

      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq(
        "You are not authorized to perform this action."
      )
      expect(UserGroup.exists?(user_group.id)).to eq(true)
    end

    it "returns 404 when destroying group not owned by current user" do
      user_group = create(:user_group)
      other_user = create(:user)
      login_as(other_user)

      delete(user_group_path(user_group))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication for destroy" do
      user_group = create(:user_group)

      delete(user_group_path(user_group))

      expect(response).to redirect_to(new_session_path)
    end
  end

  def have_user_group(user_group)
    have_css("[data-role=user_group]", text: user_group.name)
  end
end
