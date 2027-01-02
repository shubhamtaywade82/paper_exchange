require "rails_helper"

# G3 SEC-11 / input boundary regression coverage: the MCP tool-call proxy only
# forwards JSON-object arguments with bounded depth/size to the bridge.
RSpec.describe "G3 MCP tool call argument validation", type: :request do
  let(:headers) { { "X-API-Key" => ENV.fetch("PAPER_EXCHANGE_API_KEY") } }
  let(:bridge) { instance_double(MCP::OllamaBridge) }

  before do
    allow(MCP::OllamaBridge).to receive(:new).and_return(bridge)
  end

  it "forwards a valid nested JSON object to the MCP bridge" do
    expect(bridge).to receive(:call_tool)
      .with("get_account_summary", { "symbol" => "BTCUSDT", "options" => { "limit" => 5 } })
      .and_return('{"equity":"10000.0"}')

    post "/api/v1/mcp/tools/get_account_summary/calls",
         params: { arguments: { symbol: "BTCUSDT", options: { limit: 5 } } },
         headers: headers, as: :json

    expect(response).to have_http_status(:created)
    expect(response.parsed_body["result"]).to eq({ "equity" => "10000.0" })
  end

  it "rejects non-object arguments with 422 and does not call the bridge" do
    expect(bridge).not_to receive(:call_tool)

    post "/api/v1/mcp/tools/get_account_summary/calls",
         params: { arguments: "not-an-object" },
         headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to match(/arguments/i)
  end

  it "rejects excessively deep arguments with 422 and does not call the bridge" do
    expect(bridge).not_to receive(:call_tool)
    deep = { "a" => { "b" => { "c" => { "d" => { "e" => { "f" => { "g" => { "h" => { "i" => { "j" => 1 } } } } } } } } } }

    post "/api/v1/mcp/tools/get_account_summary/calls",
         params: { arguments: deep },
         headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to match(/arguments/i)
  end

  it "rejects oversized arguments with 422 and does not call the bridge" do
    expect(bridge).not_to receive(:call_tool)

    post "/api/v1/mcp/tools/get_account_summary/calls",
         params: { arguments: { "blob" => "x" * 70_000 } },
         headers: headers, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to match(/arguments/i)
  end
end
