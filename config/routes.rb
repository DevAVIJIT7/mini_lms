
Rails.application.routes.draw do
  root "courses#index"

  # Health check
  get "/up", to: "rails/health#show", as: :rails_health_check

  # Mini-AMS OIDC authentication
  get "/auth/mini_ams/callback", to: "sessions#mini_ams"
  get "/auth/failure", to: "sessions#failure"
  post "/logout", to: "sessions#destroy"

  # Courses
  resources :courses, only: %i[index show]

  # Shopping cart
  resource :cart, only: :show
  resources :cart_items, only: %i[create destroy]

  # Checkout
  resource :checkout, only: %i[show create]

  # Orders and payments
  resources :orders, only: :show do
    resource :payment,
             only: %i[show create],
             controller: "order_payments"
  end

  # Stripe webhooks
  post "/webhooks/stripe",
      to: "stripe_webhooks#create",
      as: :stripe_webhook
end
