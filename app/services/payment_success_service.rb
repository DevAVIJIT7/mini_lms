class PaymentSuccessService
  class Error < StandardError; end

  def initialize(payment_intent:)
    @payment_intent = payment_intent
  end

  def call
    payment = Payment.find_by!(
      stripe_payment_intent_id: @payment_intent.id
    )

    order = payment.order

    ActiveRecord::Base.transaction do
      order.with_lock do
        payment.reload

        verify_payment!(payment, order)

        unless order.paid?
          raise Error, "Order cannot be paid from its current state." unless order.pending?

          order.update!(status: :paid)
        end

        payment.update!(status: :succeeded) unless payment.succeeded?

        create_enrollments!(order)
        update_cart!(order)
      end
    end

    order
  end

  private

  def verify_payment!(payment, order)
    unless @payment_intent.status == "succeeded"
      raise Error, "Stripe payment has not succeeded."
    end

    unless @payment_intent.amount == payment.amount_cents &&
           @payment_intent.amount == order.amount_cents
      raise Error, "Payment amount does not match the order."
    end

    unless @payment_intent.currency == payment.currency.downcase &&
           @payment_intent.currency == order.currency.downcase
      raise Error, "Payment currency does not match the order."
    end

    metadata_order_id = @payment_intent.metadata["order_id"]

    if metadata_order_id.present? && metadata_order_id != order.id.to_s
      raise Error, "PaymentIntent order does not match."
    end

    if order.cancelled? || order.refunded?
      raise Error, "Cannot complete a cancelled or refunded order."
    end
  end

  def create_enrollments!(order)
    order.order_items.includes(:course).each do |item|
      Enrollment.find_or_create_by!(
        order_item: item
      ) do |enrollment|
        enrollment.user = order.user
        enrollment.course = item.course
        enrollment.status = :active
      end
    end
  end

  def update_cart!(order)
    cart = order.user.carts.lock.find_by(status: :active)

    return unless cart

    purchased_course_ids = order.order_items.pluck(:course_id)

    cart.cart_items
        .where(course_id: purchased_course_ids)
        .destroy_all

    cart.update!(status: :checked_out) unless cart.cart_items.exists?
  end
end
