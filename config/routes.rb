Rails.application.routes.draw do
  root "readout#index"
  get "up", to: "rails/health#show"
  post "session/demo", to: "sessions#demo"
  post "session/logout", to: "sessions#destroy"
  get "auth/openid_connect/callback", to: "sessions#oidc"
  get "auth/failure", to: "sessions#failure"

  %w[traces logs metrics].each do |signal|
    post "v1/#{signal}", to: "ingest#create", defaults: { signal: signal }
  end

  scope "/api", as: :api do
    get "session", to: "projects#current_session"
    post "workspaces/:workspace_id/projects", to: "projects#create"
    scope "projects/:project_id" do
      get "overview", to: "telemetry#overview"
      get "issues", to: "telemetry#issues"
      get "uptime", to: "telemetry#uptime"
      get "connection", to: "telemetry#connection"
      get "access", to: "projects#access"
      patch "access", to: "projects#update_access"
      put "access/:user_id", to: "projects#update_grant"
      get "logs", to: "telemetry#logs"
      get "traces/:trace_id", to: "telemetry#trace"
      get "regressions", to: "telemetry#regressions"
      get "releases", to: "telemetry#releases"
      get "alert_events", to: "alert_events#index"
      get "alert_events/:id", to: "alert_events#show"
      get "rules", to: "rules#index"
      post "rules/preview", to: "rules#preview"
      post "rules", to: "rules#create"
      patch "rules/:id", to: "rules#update"
      get "ingest_keys", to: "projects#keys"
      post "ingest_keys", to: "projects#create_key"
      delete "ingest_keys/:id", to: "projects#revoke_key"
    end
  end
end
