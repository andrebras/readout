require_relative "boot"
require "rails"
require "active_model/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_view/railtie"

Bundler.require(*Rails.groups)

module Readout
  class Application < Rails::Application
    config.load_defaults 8.0
    config.filter_parameters += %i[authorization token password secret code state text body]
    config.session_store :cookie_store, key: "_readout", same_site: :lax, httponly: true
    config.active_record.schema_format = :ruby
    config.hosts << "readout" if Rails.env.development?
    config.hosts << ENV["READOUT_HOST"] if ENV["READOUT_HOST"].present?
  end
end
