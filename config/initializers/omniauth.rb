if ENV["OIDC_ISSUER"].present?
  Rails.application.config.middleware.use OmniAuth::Builder do
    provider :openid_connect, {
      issuer: ENV.fetch("OIDC_ISSUER"),
      discovery: true,
      scope: %i[openid profile],
      response_type: :code,
      pkce: true,
      client_options: {
        identifier: ENV.fetch("OIDC_CLIENT_ID"),
        secret: ENV.fetch("OIDC_CLIENT_SECRET"),
        redirect_uri: ENV.fetch("OIDC_REDIRECT_URI")
      }
    }
  end
end
