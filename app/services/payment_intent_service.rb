
class PaymentIntentService
  class Error < StandardError; end

  def initialize(order:)
    @order = order
    @user = order.user
  end

  def call
    @order.with_lock do
      raise Error, "Order is not awaiting payment." unless @order.pending?

      description = order_description

      existing_payment = @order.payments
                                .where.not(stripe_payment_intent_id: nil)
                                .order(created_at: :desc)
                                .first

      if existing_payment
        Stripe::PaymentIntent.update(
          existing_payment.stripe_payment_intent_id,
          { description: description }
        )

        return existing_payment
      end

      payment = @order.payments
                      .where(stripe_payment_intent_id: nil)
                      .order(created_at: :desc)
                      .first

      payment ||= @order.payments.create!(
        amount_cents: @order.amount_cents,
        currency: @order.currency,
        status: :pending
      )

      customer = create_or_update_stripe_customer

      intent = Stripe::PaymentIntent.create(
        {
          amount: @order.amount_cents,
          currency: @order.currency.downcase,
          description: description,
          automatic_payment_methods: {
            enabled: true
          },
          metadata: {
            order_id: @order.id,
            user_id: @order.user_id
          },
          customer: customer.id
        },
        {
          idempotency_key: "mini-lms-order-#{@order.id}"
        }
      )

      payment.update!(
        stripe_payment_intent_id: intent.id
      )

      payment
    end
  rescue Stripe::StripeError => e
    Rails.logger.error("Stripe PaymentIntent error: #{e.message}")
    raise Error, "Unable to initialize payment. Please try again."
  end

  private

  def order_description
    course_titles = @order.order_items.pluck(:title)

    "Online educational courses: #{course_titles.join(', ')}"
      .truncate(500)
  end

  def create_or_update_stripe_customer
    attributes = {
      name: @user.billing_name,
      email: @user.email,
      address: {
        line1: @user.billing_address_line1,
        line2: @user.billing_address_line2.presence,
        city: @user.billing_city,
        state: @user.billing_state,
        postal_code: @user.billing_postal_code,
        country: @user.billing_country.upcase
      }
    }

    if @user.stripe_customer_id.present?
      Stripe::Customer.update(
        @user.stripe_customer_id,
        attributes
      )
    else
      customer = Stripe::Customer.create(
        attributes,
        {
          idempotency_key: "mini-lms-user-#{@user.id}-customer"
        }
      )

      @user.update!(stripe_customer_id: customer.id)

      customer
    end
  end
end
