# Run inside the monitored application with bin/rails runner.
require "json"
require "net/http"
require "uri"

queues = ENV.fetch("READOUT_SOLID_QUEUES").split(",").map(&:strip).reject(&:empty?).uniq
abort "Set READOUT_SOLID_QUEUES to between 1 and 32 queue names" unless (1..32).cover?(queues.size)

endpoint = URI.parse(ENV.fetch("OTEL_EXPORTER_OTLP_METRICS_ENDPOINT"))
abort "Use an HTTPS Collector or a loopback HTTP endpoint" unless endpoint.scheme == "https" ||
  (endpoint.scheme == "http" && %w[localhost 127.0.0.1].include?(endpoint.host))

ready = SolidQueue::ReadyExecution.where(queue_name: queues).group(:queue_name)
depth = ready.count
oldest = ready.minimum(:created_at)
failed = SolidQueue::FailedExecution.joins(:job)
  .where(solid_queue_jobs: { queue_name: queues }).group("solid_queue_jobs.queue_name").count
now = Time.now
timestamp = now.to_i * 1_000_000_000 + now.nsec

def attribute(key, value)
  { key: key, value: { stringValue: value } }
end

def gauge(name, unit, queues, timestamp)
  points = queues.map do |queue|
    {
      attributes: [ attribute("messaging.destination.name", queue) ],
      timeUnixNano: timestamp.to_s,
      asDouble: yield(queue).to_f
    }
  end
  { name: name, unit: unit, gauge: { dataPoints: points } }
end

metrics = [
  gauge("solid_queue.queue.ready", "{job}", queues, timestamp) { |queue| depth.fetch(queue, 0) },
  gauge("solid_queue.queue.oldest_ready_age", "s", queues, timestamp) do |queue|
    oldest[queue] ? [ now - oldest.fetch(queue), 0 ].max : 0
  end,
  gauge("solid_queue.queue.failed", "{job}", queues, timestamp) { |queue| failed.fetch(queue, 0) }
]
resource = {
  "service.name" => ENV.fetch("OTEL_SERVICE_NAME"),
  "service.version" => ENV["READOUT_SERVICE_VERSION"]
}.compact.map { |key, value| attribute(key, value) }

request = Net::HTTP::Post.new(endpoint)
request["Content-Type"] = "application/json"
token = ENV["READOUT_COLLECTOR_TOKEN"]
request["Authorization"] = "Bearer #{token}" if token && !token.empty?
request.body = JSON.generate(resourceMetrics: [ {
  resource: { attributes: resource },
  scopeMetrics: [ { scope: { name: "readout.solid_queue" }, metrics: metrics } ]
} ])
response = Net::HTTP.start(endpoint.host, endpoint.port, use_ssl: endpoint.scheme == "https",
  open_timeout: 5, read_timeout: 8) { |http| http.request(request) }
abort "Collector returned HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
partial = response.body.to_s.empty? ? {} : JSON.parse(response.body).fetch("partialSuccess", {})
abort "Collector rejected Solid Queue data points" if partial.fetch("rejectedDataPoints", 0).to_i.positive?
