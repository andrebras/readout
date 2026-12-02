module SessionTestHelper
  private

  def sign_in
    identity = OmniAuth::AuthHash.new(uid: "operator", info: { name: "Operator" })
    get "/auth/openid_connect/callback", env: { "omniauth.auth" => identity }
    assert_response :see_other
  end
end
