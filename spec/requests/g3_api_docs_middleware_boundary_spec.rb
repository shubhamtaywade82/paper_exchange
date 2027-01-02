require "rails_helper"
require "tmpdir"
require "fileutils"
require "pathname"

# G3 SEC-02 middleware-boundary regression coverage: documentation assets must
# not live under the public static-file root, and requests must reach the
# controller's containment check through the actual Rack middleware stack.
RSpec.describe "API documentation middleware boundary", type: :request do
  it "does not expose documentation files under the public static root" do
    expect(Rails.root.join("public/api-docs/openapi.yaml")).not_to exist
    expect(Rails.root.join("public/api-docs/index.html")).not_to exist
  end

  describe "with a stubbed application root" do
    before do
      @tmpdir = Dir.mktmpdir("paper-exchange-g3-docs-middleware")
      @root = Pathname.new(@tmpdir)
      @docs_dir = @root.join("config/api-docs")
      FileUtils.mkdir_p(@docs_dir)
      File.write(@docs_dir.join("index.html"), "<html>safe documentation</html>")
      File.write(@docs_dir.join("openapi.yaml"), "openapi: 3.1.0\npaths: {}\n")
      @outside_yaml = @root.join("outside.yaml")
      File.write(@outside_yaml, "openapi: 3.1.0\npaths:\n  /outside-secret: {}\n")
      allow(Rails).to receive(:root).and_return(@root)
    end

    after do
      FileUtils.remove_entry(@tmpdir) if @tmpdir && File.directory?(@tmpdir)
    end

    it "serves regular documentation through the controller request stack" do
      get "/api-docs/openapi.yaml"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("openapi: 3.1.0")
      expect(response.headers["Content-Disposition"].to_s).to include("inline")
    end

    it "rejects a symlink escaping the private documentation root" do
      FileUtils.rm_f(@docs_dir.join("openapi.yaml"))
      File.symlink(@outside_yaml, @docs_dir.join("openapi.yaml"))

      get "/api-docs/openapi.yaml"

      expect(response).to have_http_status(:not_found)
      expect(response.body).not_to include("outside-secret")
    end
  end
end
