# frozen_string_literal: true

require "rails_helper"

RSpec.describe MarketData::Providers::BinanceUSDM, type: :service do
  let(:rest_market) { double("BinanceMarket") }
  let(:client) { double("BinanceClient", market: rest_market) }
  let(:provider) { described_class.new(client: client) }

  describe "#fetch_instruments" do
    it "maps exchange symbols into normalized instrument metadata" do
      allow(rest_market).to receive(:exchange_info).and_return(
        "symbols" => [
          {
            "symbol" => "BTCUSDT",
            "contractType" => "PERPETUAL",
            "status" => "TRADING",
            "pricePrecision" => 2,
            "quantityPrecision" => 3
          }
        ]
      )

      expect(provider.fetch_instruments).to eq([
        {
          venue: "binance_usdm",
          symbol: "BTCUSDT",
          contract_type: "PERPETUAL",
          status: "TRADING",
          price_precision: 2,
          quantity_precision: 3
        }
      ])
    end

    it "records last error and returns empty array on failure" do
      allow(rest_market).to receive(:exchange_info).and_raise(StandardError, "network timeout")

      expect(provider.fetch_instruments).to eq([])
      expect(provider.health[:error]).to eq("network timeout")
    end
  end

  describe "#fetch_snapshot" do
    it "normalizes orderbook depth, price ticker, and mark price" do
      allow(rest_market).to receive(:depth).with(symbol: "BTCUSDT", limit: 5).and_return(
        "bids" => [ [ "50000.5", "1.2" ] ],
        "asks" => [ [ "50001.5", "0.8" ] ]
      )
      allow(rest_market).to receive(:prices).with(symbol: "BTCUSDT").and_return("price" => "50001.0")
      allow(rest_market).to receive(:mark_price).with(symbol: "BTCUSDT").and_return("markPrice" => "50000.9")

      snapshot = provider.fetch_snapshot({ symbol: "BTCUSDT" })

      expect(snapshot).to include(
        venue: "binance_usdm",
        instrument_id: "BTCUSDT",
        bid: 50_000.5,
        ask: 50_001.5,
        bid_quantity: 1.2,
        ask_quantity: 0.8,
        ltp: 50_001.0,
        mark_price: 50_000.9
      )
    end

    it "returns nil and records error when REST fetch raises" do
      allow(rest_market).to receive(:depth).and_raise(StandardError, "depth error")

      expect(provider.fetch_snapshot("ETHUSDT")).to be_nil
      expect(provider.health[:error]).to eq("depth error")
    end
  end

  describe "#fetch_mark_price" do
    it "returns float mark price and rescues errors to nil" do
      allow(rest_market).to receive(:mark_price).with(symbol: "SOLUSDT").and_return("markPrice" => "180.25")
      expect(provider.fetch_mark_price("SOLUSDT")).to eq(180.25)

      allow(rest_market).to receive(:mark_price).and_raise(StandardError, "rate limit")
      expect(provider.fetch_mark_price("SOLUSDT")).to be_nil
    end
  end

  describe "#connect and #health" do
    let(:ws_stream) { double("WsMarketClient") }
    let(:ws_client_class) { double("BinanceUsdmMarketClientClass", new: ws_stream) }

    before do
      stub_const("Binance::USDM::WebSocket::MarketClient", ws_client_class)
    end

    it "subscribes to markPrice and trade streams and yields normalized events" do
      events = []
      allow(ws_stream).to receive(:subscribe_mark_price) do |symbols:, &blk|
        expect(symbols).to eq([ "BTCUSDT" ])
        blk.call("s" => "BTCUSDT", "p" => "50010.0", "r" => "0.0001", "T" => 1_700_000_000_000, "E" => 1_700_000_000_500)
      end
      allow(ws_stream).to receive(:subscribe_trade) do |symbols:, &blk|
        expect(symbols).to eq([ "BTCUSDT" ])
        blk.call("s" => "BTCUSDT", "p" => "50012.0", "q" => "0.5", "T" => 1_700_000_001_000)
      end

      provider.connect(instruments: [ { symbol: "BTCUSDT" } ]) { |event| events << event }

      expect(events.size).to eq(2)
      expect(events.first).to include(event_type: "mark_price", instrument_id: "BTCUSDT", mark_price: 50_010.0)
      expect(events.last).to include(event_type: "trade", instrument_id: "BTCUSDT", price: 50_012.0, quantity: 0.5)
      expect(provider.health).to include(venue: "binance_usdm", connected: true, error: nil)
      expect(provider.health[:last_event_at]).to be_present
    end

    it "marks disconnected and re-raises on stream error" do
      allow(ws_stream).to receive(:subscribe_mark_price).and_raise(StandardError, "ws disconnected")

      expect { provider.connect(instruments: [ "BTCUSDT" ]) }.to raise_error(StandardError, "ws disconnected")
      expect(provider.health).to include(connected: false, error: "ws disconnected")
    end
  end
end
