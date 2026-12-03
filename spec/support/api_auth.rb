module ApiAuth
  def api_headers_for(user)
    token = create(:api_token, user:)
    {"Authorization" => "Bearer #{token.token}"}
  end
end
