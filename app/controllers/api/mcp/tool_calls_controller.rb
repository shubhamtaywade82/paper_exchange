# frozen_string_literal: true

module Api
  module MCP
    class ToolCallsController < BaseController
      # POST /api/mcp/tools/:tool_id/calls
      def create
        raw_arguments = params[:arguments]
        arguments = raw_arguments.is_a?(ActionController::Parameters) ? raw_arguments.to_unsafe_h : {}
        text = bridge.call_tool(params[:tool_id], arguments)
        render json: { name: params[:tool_id], result: parse_json(text) }, status: :created
      rescue *UNREACHABLE_ERRORS, ::MCP::OllamaBridge::Error => e
        render_mcp_error(e)
      end

      private

      def parse_json(text)
        JSON.parse(text)
      rescue JSON::ParserError
        text
      end
    end
  end
end
