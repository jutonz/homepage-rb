# typed: strict

class UserGroupDetailsComponent < ApplicationComponent
  erb_template <<~ERB
    <div class="bg-surface rounded-lg border border-line p-6">
      <h3 class="text-lg font-semibold mb-4">Group Details</h3>

      <div class="space-y-3">
        <div>
          <span class="font-medium text-fg-secondary">Name:</span>
          <span class="ml-2"><%= @user_group.name %></span>
        </div>

        <div>
          <span class="font-medium text-fg-secondary">Owner:</span>
          <span class="ml-2"><%= @user_group.owner.email %></span>
        </div>

        <div>
          <span class="font-medium text-fg-secondary">Created:</span>
          <span class="ml-2"><%= @user_group.created_at.strftime("%B %d, %Y") %></span>
        </div>

        <div>
          <span class="font-medium text-fg-secondary">Members:</span>
          <span class="ml-2"><%= @user_group.users_count %></span>
        </div>
      </div>
    </div>
  ERB

  sig { params(user_group: UserGroup).void }
  def initialize(user_group:)
    @user_group = user_group
  end
end
