class SlackDestinations
  NAME = /\A[a-z0-9][a-z0-9_-]{0,62}\z/
  PATH = %r{\A/services/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+\z}

  def initialize
    raw = JSON.parse(ENV.fetch("READOUT_SLACK_DESTINATIONS", "{}"))
    raise ArgumentError, "Configure Slack destinations by project ID" unless raw.is_a?(Hash)

    @projects = raw.each_with_object({}) do |(project_id, entries), projects|
      raise ArgumentError, "Configure Slack destinations by project ID" unless project_id.match?(/\A[1-9]\d*\z/) && entries.is_a?(Hash)

      projects[project_id.to_i] = entries.to_h do |name, url|
        raise ArgumentError, "Invalid Slack destination name" unless name.match?(NAME)

        [ name, webhook(url) ]
      end
    end

    return if ENV["READOUT_SLACK_WEBHOOK"].blank?

    project = Integer(ENV.fetch("READOUT_SLACK_PROJECT_ID", ""), exception: false)
    raise ArgumentError, "Set READOUT_SLACK_PROJECT_ID for the legacy Slack webhook" unless project&.positive?

    @projects[project] ||= {}
    @projects[project]["on-call"] ||= webhook(ENV.fetch("READOUT_SLACK_WEBHOOK"))
  rescue JSON::ParserError
    raise ArgumentError, "Configure Slack destinations as a JSON object"
  end

  def for_project(project)
    @projects.fetch(project, {})
  end

  def project_ids
    @projects.keys
  end

  private

  def webhook(url)
    uri = URI.parse(url.to_s)
    unless uri.scheme == "https" && uri.host == "hooks.slack.com" && uri.port == 443 &&
        uri.userinfo.nil? && uri.path.match?(PATH) && uri.query.nil? && uri.fragment.nil?
      raise ArgumentError, "Configure an HTTPS Slack incoming webhook"
    end
    uri
  rescue URI::InvalidURIError
    raise ArgumentError, "Configure an HTTPS Slack incoming webhook"
  end
end
