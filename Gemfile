source "https://rubygems.org"

ruby ">= 3.4.13"
gem "rails", "~> 8.1.0"
gem "pg", "~> 1.5"
gem "puma", "~> 8.1.3"
gem "omniauth_openid_connect", "~> 0.8"
gem "omniauth-rails_csrf_protection", "~> 2.0"
# Keep compatibility with Rails serializers that pass the legacy JSON quirks_mode option.
gem "json", "~> 3.2"

group :development do
  gem "brakeman", require: false
  gem "bundler-audit", require: false
  gem "rubocop-rails-omakase", require: false
end

group :test do
  gem "simplecov", require: false
end
