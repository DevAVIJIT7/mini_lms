class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  helper_method :current_user, :current_cart

  private

  def current_user
    @current_user ||= User.find_by(id: session[:user_id])
  end

  def current_cart
    return unless current_user

    @current_cart ||= ApplicationRecord.connected_to(role: :writing) do
      current_user.carts.find_or_create_by!(
        status: :active
      )
    end
  end

  def require_login
    return if current_user

    redirect_to login_path, alert: "Please log in first."
  end
end
