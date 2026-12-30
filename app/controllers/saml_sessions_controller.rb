class SamlSessionsController < ApplicationController
  skip_before_action :verify_authenticity_token,
                     only: :create,
                     raise: false

  def create
    auth = request.env["omniauth.auth"]

    unless auth && auth["provider"] == "saml"
      redirect_to root_path,
                  alert: "SAML authentication failed."
      return
    end

    uid = auth["uid"]
    info = auth["info"]

    email = info["email"].presence
    first_name = info["first_name"]
    last_name = info["last_name"]

    unless uid.present? && email.present?
      redirect_to root_path,
                  alert: "Required SAML user attributes are missing."
      return
    end

    user = User.find_or_initialize_by(
      provider: "saml",
      uid: uid
    )

    user.assign_attributes(
      email: email,
      first_name: first_name,
      last_name: last_name
    )

    user.save!

    reset_session
    session[:user_id] = user.id

    redirect_to root_path,
                notice: "Signed in successfully using SAML."
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error(
      "SAML user authentication failed: #{e.message}"
    )

    redirect_to root_path,
                alert: "Unable to authenticate using SAML."
  end
end