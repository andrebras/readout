require "net/http"

class Clickhouse
  class Unavailable < StandardError; end

  def initialize
    @url = URI(ENV.fetch("CLICKHOUSE_URL", "http://127.0.0.1:8123"))
    @database = ENV.fetch("CLICKHOUSE_DATABASE", Rails.env.test? ? "readout_test" : "readout")
    @user = ENV.fetch("CLICKHOUSE_USER", "default")
    @password = ENV.fetch("CLICKHOUSE_PASSWORD", "")
  end

  def select(sql, bindings = {})
    execute("#{sql} SETTINGS max_execution_time = 5, max_rows_to_read = 10000000 FORMAT JSONEachRow", bindings)
      .each_line.map { |line| JSON.parse(line) }
  rescue JSON::ParserError
    raise Unavailable
  end

  def insert(rows)
    return if rows.empty?

    execute("INSERT INTO telemetry FORMAT JSONEachRow", {}, rows.map(&:to_json).join("\n") + "\n")
  end

  private

  def execute(sql, bindings, data = nil)
    target = @url.dup
    query = bindings.transform_keys { |key| "param_#{key}" }
    query["database"] = @database
    query["query"] = sql if data
    target.query = URI.encode_www_form(query)
    request = Net::HTTP::Post.new(target)
    request.basic_auth(@user, @password)
    request.body = data || sql
    request["Content-Type"] = "text/plain"
    response = Net::HTTP.start(target.hostname, target.port, use_ssl: target.scheme == "https",
      open_timeout: 2, read_timeout: 8, write_timeout: 5) { |http| http.request(request) }
    unless response.is_a?(Net::HTTPSuccess)
      Rails.logger.warn("ClickHouse request failed (HTTP #{response.code}, exception #{response['X-ClickHouse-Exception-Code']})")
      raise Unavailable
    end

    response.body
  rescue IOError, SystemCallError, Timeout::Error, SocketError, OpenSSL::SSL::SSLError
    raise Unavailable
  end
end
