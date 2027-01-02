# frozen_string_literal: true

module LogRedaction
  FILTERED = "[FILTERED]".freeze

  BEARER_PATTERN = /\b(Bearer\s+)[^\s"',;&]+/i
  KEY_VALUE_PATTERN = /\b((?:authorization|(?:x-)?api[_-]?key|access[_-]?token|refresh[_-]?token|client[_-]?secret|password|passwd|secret|token|credential)[a-z0-9_-]*["']?\s*[:=]\s*)(?:"[^"]*"|'[^']*'|Bearer\s+[^\s,;&]+|[^\s,;&]+)/i
  URL_USERINFO_PATTERN = %r{(?<=://)[^/@\s]+@}.freeze

  # Redact credential-shaped values from free-text log/exception messages while
  # preserving class names, backtraces and other useful diagnostics.
  def self.redact(message)
    return message if message.nil?

    text = message.to_s
    text = text.gsub(BEARER_PATTERN, "\\1#{FILTERED}")
    text = text.gsub(KEY_VALUE_PATTERN, "\\1#{FILTERED}")
    text.gsub(URL_USERINFO_PATTERN, "#{FILTERED}@")
  end
end
