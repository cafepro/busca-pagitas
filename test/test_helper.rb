ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "minitest/mock"
require "webmock/minitest"

class ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # Disable external HTTP in all tests by default.
  # Use WebMock stubs or VCR cassettes to allow specific calls.
  WebMock.disable_net_connect!(allow_localhost: true)
end
