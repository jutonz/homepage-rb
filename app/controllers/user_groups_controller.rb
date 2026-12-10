# typed: strict

class UserGroupsController < ApplicationController
  before_action :ensure_authenticated!
  after_action :verify_authorized

  sig { void }
  def index
    authorize(UserGroup)
    @user_groups = T.let(
      UserGroupPolicy.scope_for(current_user).order(:name),
      T.nilable(ActiveRecord::Relation)
    )
  end

  sig { void }
  def show
    user_group = authorize(find_user_group)
    @user_group = T.let(user_group, T.nilable(UserGroup))
    @pending_invitations = T.let(
      user_group
        .user_group_invitations
        .merge(UserGroupInvitation.pending)
        .order(created_at: :desc),
      T.nilable(ActiveRecord::Relation)
    )
  end

  sig { void }
  def new
    @user_group = authorize(current_user.owned_user_groups.new)
  end

  sig { void }
  def edit
    @user_group = authorize(find_user_group)
  end

  sig { void }
  def create
    @user_group =
      UserGroupCreator
        .call(owner: current_user, params: user_group_params)
        .then { authorize(it) }

    if @user_group.persisted?
      redirect_to @user_group, notice: "User group was successfully created."
    else
      render :new, status: :unprocessable_content
    end
  end

  sig { void }
  def update
    @user_group = authorize(find_user_group)

    if @user_group.update(user_group_params)
      redirect_to @user_group, notice: "User group was successfully updated."
    else
      render :edit, status: :unprocessable_content
    end
  end

  sig { void }
  def destroy
    @user_group = authorize(find_user_group)
    @user_group.destroy!

    redirect_to(
      user_groups_path,
      status: :see_other,
      notice: "User group was successfully destroyed."
    )
  end

  private

  sig { returns(UserGroup) }
  def find_user_group
    UserGroupPolicy.scope_for(current_user).find(params[:id])
  end

  sig { returns(ActionController::Parameters) }
  def user_group_params
    params.expect(user_group: [:name])
  end
end
