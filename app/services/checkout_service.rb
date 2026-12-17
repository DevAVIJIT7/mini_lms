
class CheckoutService
  class Error < StandardError; end

  def initialize(user:, cart:)
    @user = user
    @cart = cart
  end

  def call
    Order.transaction do
      @cart.with_lock do
        raise Error, "Your cart is no longer active." unless @cart.active?

        items = @cart.cart_items.includes(:course).to_a

        raise Error, "Your cart is empty." if items.empty?

        courses = items.map(&:course)

        unless courses.all?(&:published?)
          raise Error, "One or more courses are no longer available."
        end

        course_ids = courses.map(&:id)

        if @user.enrollments.active.exists?(course_id: course_ids)
          raise Error, "You are already enrolled in one or more courses."
        end

        currencies = courses.map { |course| course.currency.downcase }.uniq

        unless currencies.one?
          raise Error, "All courses must use the same currency."
        end

        currency = currencies.first
        total_cents = courses.sum(&:price_cents)

        order = @user.orders.create!(
          amount_cents: total_cents,
          currency: currency,
          status: :pending
        )

        items.each do |item|
          course = item.course

          order.order_items.create!(
            course: course,
            title: course.title,
            unit_price_cents: course.price_cents,
            currency: currency,
            quantity: 1
          )
        end

        # Keep the cart active until payment succeeds.
        # Do not mark it as checked_out here.

        order
      end
    end
  end
end
