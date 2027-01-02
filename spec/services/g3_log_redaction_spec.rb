require "rails_helper"

# G3 SEC-05 regression coverage for free-text exception/log redaction.
RSpec.describe LogRedaction do
  it "redacts secrets in key/value, JSON, query, header and Bearer formats" do
    text = [
      "RuntimeError: request failed",
      "api_key=G3_SENTINEL_API_KEY",
      "password: G3_SENTINEL_PASSWORD",
      "\"client_secret\":\"G3_SENTINEL_CLIENT_SECRET\"",
      "Authorization: Bearer G3_SENTINEL_BEARER",
      "X-API-Key: G3_SENTINEL_HEADER_KEY",
      "https://user:G3_SENTINEL_URL_PASSWORD@example.test/path"
    ].join(" ")

    redacted = described_class.redact(text)

    %w[
      G3_SENTINEL_API_KEY
      G3_SENTINEL_PASSWORD
      G3_SENTINEL_CLIENT_SECRET
      G3_SENTINEL_BEARER
      G3_SENTINEL_HEADER_KEY
      G3_SENTINEL_URL_PASSWORD
    ].each do |secret|
      expect(redacted).not_to include(secret)
    end
    expect(redacted).to include("RuntimeError: request failed")
    expect(redacted).to include("[FILTERED]")
  end

  it "preserves ordinary diagnostics without secret-shaped key/value pairs" do
    text = "RuntimeError: invalid token scheme while parsing order"

    expect(described_class.redact(text)).to eq(text)
  end
end
