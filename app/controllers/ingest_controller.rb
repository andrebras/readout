class IngestController < ActionController::API
  MAX_BODY_BYTES = 2.megabytes

  def create
    key = IngestKey.authenticate(request.authorization)
    return render json: { code: 16, message: "Invalid ingestion credential" }, status: :unauthorized unless key
    unless request.media_type == "application/json" && request.headers["Content-Encoding"].to_s.in?([ "", "identity" ])
      return render json: { code: 3, message: "The ingestion gateway accepts uncompressed OTLP/HTTP JSON" }, status: :unsupported_media_type
    end

    input = request.body.read(MAX_BODY_BYTES + 1)
    return render json: { code: 8, message: "Telemetry batch exceeds the request limit" }, status: :content_too_large if input.bytesize > MAX_BODY_BYTES

    batch = OtlpBatch.new(key, params.fetch(:signal), JSON.parse(input, max_nesting: 30))
    Clickhouse.new.insert(batch.rows)
    render json: batch.response
  rescue JSON::ParserError, OtlpBatch::Invalid
    render json: { code: 3, message: "Invalid OTLP request" }, status: :bad_request
  rescue Clickhouse::Unavailable
    render json: { code: 14, message: "Telemetry storage temporarily unavailable" }, status: :service_unavailable
  end
end
