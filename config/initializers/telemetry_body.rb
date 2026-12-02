# Rails otherwise attempts to instrument and parse the raw telemetry as UI form
# parameters before the OTLP endpoint can enforce its own decoding and limits.
class TelemetryBody
  PATHS = %w[/v1/logs /v1/metrics /v1/traces].freeze

  def initialize(app)
    @app = app
  end

  def call(env)
    if env["REQUEST_METHOD"] == "POST" && PATHS.include?(env["PATH_INFO"])
      env["action_dispatch.request.request_parameters"] = {}
    end
    @app.call(env)
  end
end

Rails.application.config.middleware.insert_before 0, TelemetryBody
