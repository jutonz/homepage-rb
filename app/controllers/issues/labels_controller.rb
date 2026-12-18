# typed: strict

module Issues
  class LabelsController < ApplicationController
    layout("issues")
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def index
      authorize(Issues::Label)
      owned = Issues::LabelPolicy.scope_for(current_user)
      @labels = T.let(
        owned.in_name_order,
        T.nilable(T.all(ActiveRecord::Relation, T::Enumerable[Issues::Label]))
      )
      @issue_counts = T.let(
        owned.joins(:issue_labels).group(:id).count,
        T.nilable(T::Hash[Integer, Integer])
      )
    end

    sig { void }
    def new
      @label = T.let(
        authorize(current_user.issues_labels.new),
        T.nilable(Issues::Label)
      )
    end

    sig { void }
    def create
      @label = authorize(
        T.let(current_user.issues_labels.new(label_params), Issues::Label)
      )

      if @label.save
        redirect_to(labels_path, notice: "Label was successfully created.")
      else
        render(:new, status: :unprocessable_content)
      end
    end

    sig { void }
    def edit
      @label = authorize(find_label)
    end

    sig { void }
    def update
      @label = authorize(find_label)

      if @label.update(label_params)
        redirect_to(labels_path, notice: "Label was successfully updated.")
      else
        render(:edit, status: :unprocessable_content)
      end
    end

    sig { void }
    def destroy
      authorize(find_label).destroy!

      redirect_to(
        labels_path,
        status: :see_other,
        notice: "Label was successfully deleted."
      )
    end

    private

    sig { returns(Issues::Label) }
    def find_label
      Issues::LabelPolicy.scope_for(current_user).find(params[:id])
    end

    sig { returns(ActionController::Parameters) }
    def label_params
      attributes = params.expect(label: %i[name color])
      submitted = params[:label]
      attributes[:color] = submitted[:color].to_s if submitted.key?(:color)
      attributes
    end
  end
end
