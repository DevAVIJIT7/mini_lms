class CheckoutsController < ApplicationController
  before_action :require_login

  def show
    @cart = current_cart
    @cart_items = @cart.cart_items.includes(:course)
  end

  def create
    @order = CheckoutService.new(
      user: current_user,
      cart: current_cart
    ).call

    redirect_to order_path(@order),
                notice: "Your order has been created."
  rescue CheckoutService::Error => e
    redirect_to cart_path, alert: e.message
  end
end
