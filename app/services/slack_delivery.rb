require "net/http"

class SlackDelivery
  def initialize(webhook: ENV["READOUT_SLACK_WEBHOOK"])
    @webhook = URI.parse(webhook) if webhook.present?
    return unless @webhook

    @project_id = Integer(ENV.fetch("READOUT_SLACK_PROJECT_ID", ""), exception: false)
    raise ArgumentError, "Set READOUT_SLACK_PROJECT_ID to the project authorized for this Slack destination" unless @project_id&.positive?

    unless @webhook.scheme == "https" && @webhook.host == "hooks.slack.com" &&
        @webhook.port == 443 && @webhook.userinfo.nil? &&
        @webhook.path.match?(%r{\A/services/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+\z}) &&
        @webhook.query.nil? && @webhook.fragment.nil?
      raise ArgumentError, "Configure an HTTPS Slack incoming webhook"
    end
  end

  def run
    return unless @webhook

    AlertTransition.joins(:alert_rule).where(alert_rules: { project_id: @project_id }, delivered_at: nil)
      .where("alert_transitions.attempts < 5").where("alert_transitions.created_at > ?", 24.hours.ago)
      .limit(100).find_each do |event|
      event.with_lock do
        next if event.delivered_at || event.attempts >= 5
        next unless event.alert_rule.enabled?

        event.update!(attempts: event.attempts + 1)
        event.update!(delivered_at: Time.current) if deliver(event)
      end
    end
  end

  private

  def deliver(event)
    rule = event.alert_rule
    base = ENV["READOUT_PUBLIC_URL"].to_s.delete_suffix("/")
    filters = rule.definition.fetch("filters").merge("project" => rule.project_id, "view" => "logs",
      "from" => (event.created_at - (rule.definition.fetch("window") + 1).minutes).iso8601,
      "to" => event.created_at.iso8601)
    link = base.present? ? "\n#{base}/?#{URI.encode_www_form(filters)}" : ""
    status = event.status == "firing" ? "Firing" : "Recovered"
    text = "#{status} · #{escape(rule.name)}\n#{escape(event.group_name)} · #{event.value} events#{link}"
    request = Net::HTTP::Post.new(@webhook)
    request["Content-Type"] = "application/json"
    request.body = { text: text, mrkdwn: false, unfurl_links: false }.to_json
    response = Net::HTTP.start(@webhook.host, 443, use_ssl: true, open_timeout: 3, read_timeout: 5, write_timeout: 3) do |client|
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
