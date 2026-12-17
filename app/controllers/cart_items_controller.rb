
class CartItemsController < ApplicationController
  before_action :require_login
  before_action :set_course, only: :create
  before_action :set_cart_item, only: :destroy

  def create
    @cart = current_cart

    if current_user.enrollments.active.exists?(course_id: @course.id)
      @message = "You are already enrolled in this course."
      @success = false
    else
      @cart_item = @cart.cart_items.find_or_initialize_by(
        course: @course
      )

      if @cart_item.persisted?
        @message = "Course is already in your cart."
        @success = true
      elsif @cart_item.save
        @message = "Course added to your cart."
        @success = true
        @cart_course_ids = @cart.cart_items.pluck(:course_id)
        @enrolled_course_ids = current_user.enrollments.active.pluck(:course_id)
      else
        @message = @cart_item.errors.full_messages.to_sentence
        @success = false
      end
    end

    @cart_items = @cart.cart_items.includes(:course)

    respond_to do |format|
      format.html do
        if @success
          redirect_to cart_path, notice: @message
        else
          redirect_to courses_path, alert: @message
        end
      end

      format.turbo_stream
    end
  end

  def destroy
    @cart_item.destroy!

    @cart = current_cart
    @cart_items = @cart.cart_items.includes(:course)
    @message = "Course removed from your cart."

    respond_to do |format|
      format.html do
        redirect_to cart_path, notice: @message
      end

      format.turbo_stream
    end
  end

  private

  def set_course
    @course = Course.published.find(params[:course_id])
  end

  def set_cart_item
    @cart_item = current_cart.cart_items.find(params[:id])
  end
end
