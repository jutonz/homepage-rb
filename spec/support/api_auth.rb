module ApiAuth
  def api_headers_for(user, name: nil)
    token = create(:api_token, **{user:, name:}.compact)
    {"Authorization" => "Bearer #{token.token}"}
  end
end
