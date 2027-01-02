require "rails_helper"
require "tmpdir"
require "fileutils"
require "pathname"

# G3 SEC-02 regression coverage: the documentation controller resolves files
# from a fixed directory and must never follow a symlink that escapes it.
RSpec.describe ApiDocsController, type: :controller do
  routes { Rails.application.routes }

  before do
    @tmpdir = Dir.mktmpdir("paper-exchange-g3-docs")
    @root = Pathname.new(@tmpdir)
    @docs_dir = @root.join("config/api-docs")
    FileUtils.mkdir_p(@docs_dir)
    File.write(@docs_dir.join("index.html"), "<html>safe documentation</html>")
    File.write(@docs_dir.join("openapi.yaml"), "openapi: 3.1.0\npaths: {}\n")
    @outside_html = @root.join("outside.html")
    @outside_yaml = @root.join("outside.yaml")
    File.write(@outside_html, "<html>OUTSIDE_SECRET</html>")
    File.write(@outside_yaml, "openapi: 3.1.0\npaths:\n  /outside-secret: {}\n")
    allow(Rails).to receive(:root).and_return(@root)
  end

  after do
    FileUtils.remove_entry(@tmpdir) if @tmpdir && File.directory?(@tmpdir)
  end

  it "rejects a symlinked OpenAPI YAML file escaping the docs directory" do
    FileUtils.rm_f(@docs_dir.join("openapi.yaml"))
    File.symlink(@outside_yaml, @docs_dir.join("openapi.yaml"))

    get :openapi_yaml

    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include("outside-secret")
  end

  it "rejects a symlinked OpenAPI JSON file escaping the docs directory" do
    FileUtils.rm_f(@docs_dir.join("openapi.yaml"))
    File.symlink(@outside_yaml, @docs_dir.join("openapi.yaml"))

    get :openapi_json

    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include("outside-secret")
  end

  it "rejects a symlinked Swagger HTML file escaping the docs directory" do
    FileUtils.rm_f(@docs_dir.join("index.html"))
    File.symlink(@outside_html, @docs_dir.join("index.html"))

    get :index

    expect(response).to have_http_status(:not_found)
    expect(response.body).not_to include("OUTSIDE_SECRET")
  end
end
