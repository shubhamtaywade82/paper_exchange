# Serves OpenAPI specification and Swagger UI without requiring ActionView
# or asset pipelines in this API-only application.
class ApiDocsController < ApplicationController
  DOCS_ROOT = "config/api-docs".freeze
  DOCS_FILES = {
    index: "index.html",
    openapi: "openapi.yaml"
  }.freeze

  rescue_from ActionController::RoutingError do
    render plain: "Not Found", status: :not_found
  end

  def index
    render html: swagger_ui_html.html_safe, layout: false
  end

  def openapi_yaml
    send_file safe_doc_path(DOCS_FILES[:openapi]),
              type: "text/yaml",
              disposition: "inline"
  end

  def openapi_json
    spec = YAML.safe_load_file(
      safe_doc_path(DOCS_FILES[:openapi]),
      permitted_classes: [ Date, Time ]
    )
    render json: spec
  end

  private

  def swagger_ui_html
    File.read(safe_doc_path(DOCS_FILES[:index]))
  end

  # Resolve the requested documentation file under the application docs root
  # and refuse symlinks or paths that escape it. The route fixes the filename;
  # this containment check protects against a tampered docs directory.
  def safe_doc_path(filename)
    root = docs_root.realpath
    candidate = root.join(filename).realpath
    raise ActionController::RoutingError, "Not Found" unless candidate.to_s.start_with?("#{root}#{File::SEPARATOR}") && candidate.file?

    candidate
  rescue Errno::ENOENT, Errno::EACCES, Errno::ELOOP
    raise ActionController::RoutingError, "Not Found"
  end

  def docs_root
    Rails.root.join(DOCS_ROOT)
  end
end
