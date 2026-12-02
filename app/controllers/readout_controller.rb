class ReadoutController < ApplicationController
  def index
    @signed_in = current_user.present?
    @demo = Rails.env.development? && ENV["READOUT_DEMO"] == "1"
    @oidc = ENV["OIDC_ISSUER"].present?
  end
end
