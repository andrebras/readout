Rails.application.config.content_security_policy do |policy|
  policy.default_src :none
  policy.script_src :self
  policy.connect_src :self
  policy.style_src :self, :unsafe_inline
  policy.img_src :self, :data
  policy.font_src :self
  policy.base_uri :none
  policy.frame_ancestors :none
  issuer = URI.parse(ENV.fetch("OIDC_ISSUER", ""))
  if issuer.is_a?(URI::HTTPS)
    policy.form_action :self, issuer.origin
  else
    policy.form_action :self
  end
end
