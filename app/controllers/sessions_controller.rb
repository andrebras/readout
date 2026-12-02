class SessionsController < ApplicationController
  def demo
    return head :not_found unless Rails.env.development? && ENV["READOUT_DEMO"] == "1"

    sign_in(User.find_by!(subject: "local-demo"))
  end

  def oidc
    auth = request.env["omniauth.auth"]
    return head :unauthorized if auth.blank? || auth.uid.blank?

    name = auth.info&.name.to_s.first(100).presence || "Readout user"
    user = User.find_or_create_by!(subject: "#{ENV.fetch('OIDC_ISSUER')}|#{auth.uid}") { |record| record.name = name }
    user.update!(name: name) unless user.name == name
    sign_in(user)
  end

  def failure
    render plain: "Sign-in failed.", status: :unauthorized
  end

  def destroy
    reset_session
    redirect_to root_path, status: :see_other
  end

  private

  def sign_in(user)
    reset_session
    session[:user_id] = user.id
    redirect_to root_path, status: :see_other
  end
end
