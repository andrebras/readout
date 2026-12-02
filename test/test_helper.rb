ENV["RAILS_ENV"] ||= "test"

require "simplecov"
SimpleCov.start do
  enable_coverage :branch
  cover "app/**/*.rb"
  minimum_coverage line: 70, branch: 45
end

require_relative "../config/environment"
require "rails/test_help"
require "minitest/autorun"
