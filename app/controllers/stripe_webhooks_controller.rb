class StripeWebhooksController < ApplicationController
  skip_forgery_protection

  def create
    event = Stripe::Webhook.construct_event(
      request.raw_post,
      request.headers["Stripe-Signature"],
      webhook_secret
    )

    process_event(event)

    head :ok
  rescue Stripe::SignatureVerificationError,
         JSON::ParserError => e
    Rails.logger.warn("Invalid Stripe webhook: #{e.message}")

    head :bad_request
  rescue StandardError => e
    Rails.logger.error(
      "Stripe webhook processing failed: #{e.class}: #{e.message}"
    )

    Rails.logger.error(e.backtrace.join("\n")) if e.backtrace

    head :internal_server_error
  end

  private

  def process_event(event)
    StripeWebhookEvent.transaction do
      webhook_event = StripeWebhookEvent.create_or_find_by!(
        stripe_event_id: event.id
      ) do |record|
        record.event_type = event.type
      end

      webhook_event.with_lock do
        return if webhook_event.processed_at.present?

        case event.type
        when "payment_intent.succeeded"
          PaymentSuccessService.new(
            payment_intent: event.data.object
          ).call
        end

        webhook_event.update!(processed_at: Time.current)
      end
    end
  end

  def webhook_secret
    ENV.fetch("STRIPE_WEBHOOK_SECRET")
  end
end
