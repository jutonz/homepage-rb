Rails.application.routes.draw do
  # Define your application routes per the DSL in
  # https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no
  # exceptions, otherwise 500. Can be used by load balancers and uptime
  # monitors to verify that the app is live.
  get "up" => "rails/health#show", :as => :rails_health_check

  namespace :api do
    resource :current_ip, only: :show
    resource :current_user, only: :show
    resources :galleries, only: :index do
      scope module: :galleries do
        resources :images, only: %w[create]
        resources :remote_video_downloads, only: %w[create]
      end
    end
    namespace :issues do
      resources :projects, only: :index
      resources :labels, only: %i[index create]
    end
    resources :issues, only: %i[index show create update destroy],
      param: :identifier,
      constraints: {identifier: %r{[^/]+}} do
      resource :links, only: %i[show create destroy], module: :issues
      # Without the constraint, Rails reads the ".5" in "4.5" as a format.
      resources :comments,
        only: %i[index create update destroy],
        module: :issues,
        constraints: {id: %r{[^/]+}}
    end
    scope module: :plants do
      resources :inbox_images, only: :create
    end

    post "webhooks/todoist", to: "webhooks/todoist#create"
  end

  resource :session, only: %i[new destroy] do
    resource :callback, only: :show, controller: "session/callback"
  end

  resource :todo, only: :show do
    scope module: :todo do
      resources :rooms
      resources :tasks do
        scope module: :tasks do
          resource :occurrence, only: %i[create]
        end
      end
    end
  end

  resources(
    :issues,
    except: %i[index new create],
    constraints: {id: %r{.+}}
  ) do
    resource(:position, only: :update, module: :issues)
    resource(:status, only: :update, module: :issues)
    scope(module: :issues) do
      resources(:links, only: %i[create destroy])
      resources(:comments, only: %i[show create edit update destroy])
      resource(:link_search, only: :show)
      resource(:parent, only: %i[update destroy])
      resource(:parent_search, only: :show)
      resource(:label_set, only: :update)
    end
  end
  scope(module: :issues) do
    resources(:projects, constraints: {id: %r{.+}}) do
      resources(:issues, only: %i[new create], controller: "/issues")
      resources(:board_columns, only: :show, param: :status)
    end
    resources(:labels, except: :show)
    resource(:palette_search, only: :show)
    resource(:open_issue_search, only: :show)
    resource(:open_project_search, only: :show)
    resource(:markdown_preview, only: :create)
  end

  resources :galleries do
    scope module: :galleries do
      resource :processing_images, only: :show
      resources :images, except: %i[new create] do
        resources :tags, only: %i[create destroy], module: :images
        resource :tag_search, only: %i[show], module: :images
        resource :recent_tags, only: %i[show], module: :images
        resources :book_images, only: %i[new create], module: :images
        resources :books, only: %i[create], module: :images
      end
      resource :bulk_upload, only: %i[new create] do
        resources :tags, only: %i[create destroy],
          controller: "bulk_uploads/tags"
      end
      resources :remote_video_downloads,
        only: %i[index new create edit update destroy] do
        resource :retries, only: :create, module: :remote_video_downloads
      end
      resource :bulk_tag, only: %i[create]
      resource :bulk_delete, only: %i[create]
      resources :tags do
        resources :social_media_links, only: %i[new create edit update destroy]
        resources :auto_add_tags, only: %i[new create destroy]
      end
      resource :tag_search, only: %i[show]
      resources :books do
        resource :read, only: :show, module: :books
      end
    end
  end

  scope(module: :plants) do
    resources(:inbox_images, only: %i[index new create show destroy]) do
      resource(:assignments, only: :create, module: :inbox_images)
    end
    resources(:plants) do
      resources(:plant_images, only: %i[new create destroy show edit update])
      resource(:key_image, only: %i[update])
    end
  end

  scope module: :recipes do
    resources :recipe_groups do
      resources :recipes do
        resources :ingredients
      end
    end
  end

  resources :ingredients
  resources :shared_bills do
    scope module: :shared_bills do
      resources :payors, except: :index
      resources :bills, except: %i[index show]
    end
  end
  resources :user_groups do
    resources :invitations, only: %i[create destroy], module: :user_groups
  end

  resources :invitations, only: [:show], param: :token do
    resource :acceptance, only: [:create], module: :invitations
  end

  resource :settings, only: :show

  namespace :settings do
    resource :theme, only: :update
    namespace :api do
      resources :tokens
    end
  end

  resource :home, only: :show

  root to: "homes#show"
end
