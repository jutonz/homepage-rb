# typed: true

module Api
  module Issues
    class LabelsController < BaseController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      def index
        authorize(::Issues::Label)
        labels = ::Issues::LabelPolicy.scope_for(current_user).in_name_order
        render(json: {labels: labels.map { |label| entry(label) }})
      end

      def create
        label = authorize(current_user.issues_labels.new(name: name_param))

        if label.save
          render(json: {label: entry(label)}, status: :created)
        else
          render(
            json: {errors: label.errors.full_messages},
            status: :unprocessable_content
          )
        end
      end

      private

      def name_param
        value = params[:name]
        value if value.is_a?(String)
      end

      def entry(label)
        {name: label.name}
      end
    end
  end
end
