require "dotenv/load"
require "sinatra/base"
require "erubi"
require "rack/protection"
require "securerandom"
require "time"
require_relative "lib/database"

class LlcApp < Sinatra::Base
  set :root, __dir__
  set :erb, escape_html: true
  set :public_folder, File.join(__dir__, "public")
  set :views, File.join(__dir__, "views")
  set :static_cache_control, [:public, max_age: 31_536_000]
  set :port, Integer(ENV.fetch("PORT", 3001))
  set :bind, ENV.fetch("BIND", "0.0.0.0")

  enable :sessions
  raw_secret = ENV["SESSION_SECRET"].to_s
  set :session_secret, raw_secret.bytesize >= 64 ? raw_secret : SecureRandom.hex(64)

  use Rack::Protection
  use Rack::Protection::HttpOrigin

  ASSET_VERSION = (ENV["APP_ENV"] == "production" ? ENV.fetch("RELEASE_SHA", "2026.1") : Time.now.to_i.to_s).freeze
  BASE_URL = ENV.fetch("APP_BASE_URL", "https://nenashev-tech.com").chomp("/").freeze

  PUBLIC_ROUTES = %w[
    /
    /capabilities/computer-vision
    /capabilities/nlp-sentinel
    /capabilities/async-databases
    /products/findway
    /contact
  ].freeze

  helpers do
    def asset_path(relative_path)
      "/assets/#{relative_path.sub(%r{\A/+}, '')}?v=#{ASSET_VERSION}"
    end

    def canonical_url
      "#{BASE_URL}#{request.path_info}"
    end

    def active_nav?(path)
      request.path_info == path ? "active" : ""
    end

    def csrf_token
      session[:csrf] ||= SecureRandom.hex(32)
    end
  end

  get "/" do
    @page_title = "Nenashev Technologies LLC — Advanced AI, Computer Vision & Biometric Infrastructure"
    @page_description = "Engineering studio building production computer vision pipelines, multi-language NLP moderation, and asynchronous global data systems."
    erb :index
  end

  get "/capabilities/computer-vision" do
    @page_title = "Computer Vision & Biometric Infrastructure — Nenashev Technologies LLC"
    @page_description = "Sub-second visual search, object detection, and human/animal biometric embeddings built on YOLOv8, DINOv2, ArcFace, and pgvector."
    erb :"capabilities/computer_vision"
  end

  get "/capabilities/nlp-sentinel" do
    @page_title = "Multi-Language NLP & Data Sentinel — Nenashev Technologies LLC"
    @page_description = "Deterministic policy-first content moderation and calibrated multi-model NLP ensembles minimizing false positives across European and CIS languages."
    erb :"capabilities/nlp_sentinel"
  end

  get "/capabilities/async-databases" do
    @page_title = "Asynchronous Global Databases & Search — Nenashev Technologies LLC"
    @page_description = "Fault-tolerant distributed storage combining PostgreSQL, pgvector, Elasticsearch, and S3/CDN edge delivery."
    erb :"capabilities/async_databases"
  end

  get "/products/findway" do
    @page_title = "FindWay Ecosystem — Case Study | Nenashev Technologies LLC"
    @page_description = "Cross-border asynchronous search platform uniting computer vision biometrics, NLP moderation, Ruby backends, and Flutter mobile clients."
    erb :"products/findway"
  end

  get "/contact" do
    @page_title = "Company & Technical Inquiries — Nenashev Technologies LLC"
    @page_description = "Initiate an architectural consultation or R&D partnership with Nenashev Technologies LLC."
    @flash_status = params["status"]
    erb :"company/contact"
  end

  post "/contact" do
    halt 200, "OK" unless params["website"].to_s.strip.empty?

    full_name   = params["full_name"].to_s.strip[0, 120]
    email       = params["email"].to_s.strip[0, 160]
    company     = params["company"].to_s.strip[0, 160]
    domain_area = params["domain_area"].to_s.strip[0, 80]
    message     = params["message"].to_s.strip[0, 4000]

    if full_name.empty? || !email.match?(/\A[^@\s]+@[^@\s]+\.[^@\s]+\z/) || message.empty?
      redirect "/contact?status=invalid"
    end

    halt 429, "Too Many Requests" if rate_limited?(request.ip.to_s)

    Database.connection.execute(
      "INSERT INTO inquiries (full_name, email, company, domain_area, message, ip_address, user_agent, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
      [full_name, email, company, domain_area, message, request.ip.to_s, request.user_agent.to_s[0, 255], Time.now.utc.iso8601]
    )

    redirect "/contact?status=sent"
  end

  get "/sitemap.xml" do
    content_type "application/xml"
    urls = PUBLIC_ROUTES.map do |route|
      "<url><loc>#{BASE_URL}#{route}</loc><changefreq>weekly</changefreq></url>"
    end.join("\n  ")

    <<~XML
      <?xml version="1.0" encoding="UTF-8"?>
      <urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
        #{urls}
      </urlset>
    XML
  end

  not_found do
    @page_title = "404 — Endpoint Not Found | Nenashev Technologies LLC"
    erb :"errors/not_found"
  end

  if app_file == $0
    Database.migrate!
    run!
  end

  private

  def rate_limited?(ip)
    now = Time.now.to_i
    window = 3600
    max_attempts = 5
    db = Database.connection

    row = db.get_first_row("SELECT attempts, window_started_at FROM rate_limits WHERE ip_address = ?", [ip])
    if row.nil? || (now - row["window_started_at"]) > window
      db.execute(
        "INSERT OR REPLACE INTO rate_limits (ip_address, attempts, window_started_at) VALUES (?, 1, ?)",
        [ip, now]
      )
      return false
    end

    return true if row["attempts"] >= max_attempts

    db.execute("UPDATE rate_limits SET attempts = attempts + 1 WHERE ip_address = ?", [ip])
    false
  end
end
