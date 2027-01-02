require "rails_helper"

# G3 SEC-04 regression coverage: every /api and /api/v1 route group must
# authenticate before touching application state; health/docs are explicitly
# outside that boundary and are covered by their own specs.
RSpec.describe "G3 authorization boundaries", type: :request do
  let(:api_key) { ENV.fetch("PAPER_EXCHANGE_API_KEY") }

  it "rejects unauthenticated API reads and writes across route groups" do
    requests = [
      [ :get, "/api/v1/account" ],
      [ :get, "/api/v1/account/lease" ],
      [ :post, "/api/v1/account/lease" ],
      [ :get, "/api/v1/orders" ],
      [ :get, "/api/v1/positions" ],
      [ :get, "/api/v1/ledger" ],
      [ :get, "/api/v1/performance" ],
      [ :get, "/api/v1/risk_events" ],
      [ :get, "/api/v1/exchange/status" ],
      [ :get, "/api/v1/backtest_datasets" ],
      [ :get, "/api/v1/backtest_runs" ],
      [ :get, "/api/v1/market_events" ],
      [ :get, "/api/v1/market_structure" ],
      [ :get, "/api/v1/mcp/tools" ],
      [ :post, "/api/v1/mcp/questions" ],
      [ :post, "/api/v1/mcp/tools/get_account_summary/calls" ]
    ]

    requests.each do |method, path|
      public_send(method, path)
      expect(response).to have_http_status(:unauthorized), "#{method.upcase} #{path} returned #{response.status}"
    end
  end

  it "rejects writes without a named account even with a valid API key" do
    post "/api/v1/orders",
         params: { symbol: "BTCUSDT", side: "buy", quantity: 0.01 },
         headers: { "X-API-Key" => api_key },
         as: :json

    expect(response).to have_http_status(:bad_request)
    expect(response.parsed_body["error"]).to include("account_required")
  end

  it "requires an authenticated API key for MCP tool calls" do
    expect(MCP::OllamaBridge).not_to receive(:new)

    post "/api/v1/mcp/tools/get_account_summary/calls",
         params: { arguments: {} },
         as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
