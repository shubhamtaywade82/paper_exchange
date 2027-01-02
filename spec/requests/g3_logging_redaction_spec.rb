require "rails_helper"

# G3 SEC-05 regression coverage: the application's HTTP parameter filter must
# redact authorization credentials and common secret fields before logging.
RSpec.describe "G3 logging redaction", type: :request do
  before { Ledger::MarginLedger } # ensure the rescue-clause exception constant is loaded

  let(:filter) { ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters) }

  it "redacts authorization and nested secret values from request parameters" do
    payload = {
      "authorization" => "Bearer G3_SENTINEL_AUTHORIZATION",
      "password" => "G3_SENTINEL_PASSWORD",
      "nested" => {
        "api_key" => "G3_SENTINEL_API_KEY",
        "token" => "G3_SENTINEL_TOKEN"
      }
    }

    filtered = filter.filter(payload)

    expect(filtered["authorization"]).to eq("[FILTERED]")
    expect(filtered["password"]).to eq("[FILTERED]")
    expect(filtered["nested"]["api_key"]).to eq("[FILTERED]")
    expect(filtered["nested"]["token"]).to eq("[FILTERED]")
  end

  it "does not echo the supplied API key in an authentication error response" do
    get "/api/orders", headers: { "X-API-Key" => "G3_SENTINEL_BAD_API_KEY" }

    expect(response).to have_http_status(:unauthorized)
    expect(response.body).not_to include("G3_SENTINEL_BAD_API_KEY")
  end

  it "redacts sentinel secrets from custom exception logging while preserving diagnostics" do
    create(:account, account_id: "ACC-G3-LOG", simulated: true, margin: 10_000.0, available_balance: 10_000.0)
    allow_any_instance_of(Exchange::PaperExchange)
      .to receive(:submit_order)
      .and_raise(RuntimeError, "boom api_key=G3_SENTINEL_LOG_KEY password: G3_SENTINEL_LOG_PASSWORD Authorization: Bearer G3_SENTINEL_LOG_BEARER")

    logged = []
    allow(Rails.logger).to receive(:error) { |message| logged << message.to_s }

    post "/api/v1/orders",
         params: { symbol: "BTCUSDT", side: "buy", quantity: 0.01 },
         headers: { "X-API-Key" => ENV.fetch("PAPER_EXCHANGE_API_KEY"), "X-Account-Id" => "ACC-G3-LOG" },
         as: :json

    expect(response).to have_http_status(:internal_server_error)
    message = logged.join("\n")
    expect(message).to include("RuntimeError")
    expect(message).to include("[FILTERED]")
    expect(message).not_to include("G3_SENTINEL_LOG_KEY")
    expect(message).not_to include("G3_SENTINEL_LOG_PASSWORD")
    expect(message).not_to include("G3_SENTINEL_LOG_BEARER")
  end
end
