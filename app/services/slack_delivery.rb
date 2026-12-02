require "net/http"

class SlackDelivery
  def initialize(destinations: SlackDestinations.new)
    @destinations = destinations
  end

  def run
    AlertTransition.joins(:alert_rule).where(alert_rules: { project_id: @destinations.project_ids }, delivered_at: nil, cancelled_at: nil)
      .where("alert_transitions.attempts < 5").where("alert_transitions.created_at > ?", 24.hours.ago)
      .limit(100).find_each do |event|
      event.with_lock do
        next if event.delivered_at || event.cancelled_at || event.attempts >= 5

        rule = event.alert_rule
        next unless rule.enabled?

        name = rule.definition.fetch("destination", "on-call")
        target = @destinations.for_project(rule.project_id)[name]
        next unless target

        event.update!(attempts: event.attempts + 1)
        event.update!(delivered_at: Time.current) if deliver(event, target)
      end
    end
  end

  private

  def deliver(event, target)
    rule = event.alert_rule
    base = ENV["READOUT_PUBLIC_URL"].to_s.delete_suffix("/")
    metric = rule.definition["metric"]
    view = metric == "uptime" ? "uptime" : metric ? "overview" : "logs"
    filters = rule.definition.fetch("filters").merge("project" => rule.project_id, "view" => view,
      "from" => (event.created_at - (rule.definition.fetch("window") + 1).minutes).iso8601,
      "to" => event.created_at.iso8601)
    link = base.present? ? "\n#{base}/?#{URI.encode_www_form(filters)}" : ""
    status = event.status == "firing" ? "Firing" : "Recovered"
    unit = { "p95" => "ms", "gauge" => rule.definition["metric_unit"] }.fetch(metric, metric ? "%" : "events")
    value = metric ? event.value.round(3) : event.value.to_i
    text = "#{status} · #{escape(rule.name)}\n#{escape(event.group_name)} · #{value} #{escape(unit)}#{link}"
    request = Net::HTTP::Post.new(target)
    request["Content-Type"] = "application/json"
    request.body = { text: text, mrkdwn: false, unfurl_links: false }.to_json
    response = Net::HTTP.start(target.host, 443, use_ssl: true, open_timeout: 3, read_timeout: 5, write_timeout: 3) do |client|
      client.request(request)
    end
    response.is_a?(Net::HTTPSuccess)
  rescue IOError, SystemCallError, Timeout::Error, SocketError, OpenSSL::SSL::SSLError
    false
  end

  def escape(value)
    value.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
  end
end
