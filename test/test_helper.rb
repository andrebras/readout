ENV["RAILS_ENV"] ||= "test"

require "simplecov"
SimpleCov.start do
  enable_coverage :branch
  cover "app/**/*.rb"
  minimum_coverage line: 70, branch: 45
end

require_relative "../config/environment"
require "rails/test_help"
require_relative "test_helpers/workspace_test_helper"
require_relative "test_helpers/session_test_helper"
require_relative "test_helpers/otlp_test_helper"
require_relative "test_helpers/fake_store"

# Tests run in one process: ClickHouse is not rolled back between tests, so each test relies on
# fresh PostgreSQL project IDs, and SimpleCov measures the whole suite in one place.
module ActiveSupport
  class TestCase
    include WorkspaceTestHelper
    include OtlpTestHelper
  end
end

module ActionDispatch
  class IntegrationTest
    include SessionTestHelper
  end
end
