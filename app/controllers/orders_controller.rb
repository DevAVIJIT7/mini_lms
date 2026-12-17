class OrdersController < ApplicationController
  before_action :require_login

  def show
    @order = current_user.orders
                         .includes(
                           :order_items,
                           :payments,
                           order_items: :enrollment
                         )
                         .find(params[:id])

    @payment = @order.payments
                   .where.not(stripe_payment_intent_id: nil)
                   .order(created_at: :desc)
                   .first

    @payment_succeeded = false

    return unless @payment

    intent = Stripe::PaymentIntent.retrieve(
      @payment.stripe_payment_intent_id
    )

    if intent.status == "succeeded"
      # Verify the amount and currency before updating local records.
      unless intent.amount == @payment.amount_cents &&
            intent.currency == @payment.currency.downcase
        Rails.logger.error(
          "Payment verification mismatch for order #{@order.id}"
        )
        flash.now[:alert] = "Unable to verify your payment."
        return
      end

      ActiveRecord::Base.transaction do
        @payment.with_lock do
          @payment.update!(status: :succeeded) unless @payment.succeeded?
        end

        @order.with_lock do
          @order.update!(status: :paid) unless @order.paid?
        end
      end

      @payment_succeeded = true
    else
      @client_secret = intent.client_secret
    end

  rescue Stripe::StripeError => e
    Rails.logger.error(
      "Stripe PaymentIntent retrieval failed: #{e.message}"
    )

    flash.now[:alert] =
      "Unable to verify your payment status. Please try again."
  end
end
