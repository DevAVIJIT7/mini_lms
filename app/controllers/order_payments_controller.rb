class OrderPaymentsController < ApplicationController
  before_action :require_login
  before_action :set_order

  def create
    attributes = billing_params

    current_user.update!(attributes) if attributes.present?

    unless billing_details_present?
      redirect_to order_payment_path(@order),
                  alert: "Please complete your billing details."
      return
    end

    PaymentIntentService.new(order: @order).call

    redirect_to order_payment_path(@order),
                notice: "Continue with your payment."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to order_payment_path(@order),
                alert: e.message,
                status: :see_other
  rescue PaymentIntentService::Error => e
    redirect_to order_payment_path(@order),
                alert: e.message,
                status: :see_other
  end

  def show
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
      @payment_succeeded = true
    else
      @client_secret = intent.client_secret
    end

  rescue Stripe::StripeError => e
    Rails.logger.error(
      "Stripe PaymentIntent retrieval failed: #{e.message}"
    )

    flash.now[:alert] = "Unable to verify your payment status. Please try again."
  end

  private

  def set_order
    @order = current_user.orders.find(params[:order_id])
  end

  def billing_params
    return {} unless params[:billing].present?

    attributes = params.require(:billing).permit(
      :name,
      :address_line1,
      :address_line2,
      :city,
      :state,
      :postal_code,
      :country
    ).to_h.symbolize_keys

    {
      billing_name: attributes[:name],
      billing_address_line1: attributes[:address_line1],
      billing_address_line2: attributes[:address_line2],
      billing_city: attributes[:city],
      billing_state: attributes[:state],
      billing_postal_code: attributes[:postal_code],
      billing_country: attributes[:country]&.upcase
    }
  end

  def billing_details_present?
    current_user.billing_name.present? &&
      current_user.billing_address_line1.present? &&
      current_user.billing_city.present? &&
      current_user.billing_state.present? &&
      current_user.billing_postal_code.present? &&
      current_user.billing_country.present?
  end
end
