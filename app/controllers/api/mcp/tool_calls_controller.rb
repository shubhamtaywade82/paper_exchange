# frozen_string_literal: true

module Api
  module MCP
    class ToolCallsController < BaseController
      MAX_ARGUMENT_BYTES = 64_000
      MAX_ARGUMENT_DEPTH = 8

      # POST /api/mcp/tools/:tool_id/calls
      def create
        arguments = normalized_arguments
        return render_error(:unprocessable_content, "arguments must be a JSON object within depth/size limits") if arguments.nil?

        text = bridge.call_tool(params[:tool_id], arguments)
        render json: { name: params[:tool_id], result: parse_json(text) }, status: :created
      rescue *UNREACHABLE_ERRORS, ::MCP::OllamaBridge::Error => e
        render_mcp_error(e)
      end

      private

      def normalized_arguments
        raw = params[:arguments]
        return {} if raw.nil?
        raw = raw.to_unsafe_h if raw.respond_to?(:to_unsafe_h)
        return nil unless raw.is_a?(Hash)

        arguments = JSON.parse(raw.to_json)
        return nil unless arguments.is_a?(Hash) && valid_argument_value?(arguments, depth: 0)
        return nil if JSON.generate(arguments).bytesize > MAX_ARGUMENT_BYTES

        arguments
      rescue JSON::GeneratorError, JSON::ParserError, EncodingError
        nil
      end

      def valid_argument_value?(value, depth:)
        return false if depth > MAX_ARGUMENT_DEPTH

        case value
        when Hash
          value.all? { |key, child| key.is_a?(String) && valid_argument_value?(child, depth: depth + 1) }
        when Array
          value.all? { |child| valid_argument_value?(child, depth: depth + 1) }
        when String, Numeric, TrueClass, FalseClass, NilClass
          true
        else
          false
        end
      end

      def parse_json(text)
        JSON.parse(text)
      rescue JSON::ParserError
        text
      end
    end
  end
end
