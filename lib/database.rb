require "sqlite3"
require "fileutils"

module Database
  DB_PATH = ENV.fetch("SQLITE_DB_PATH", File.expand_path("../db/llc_app.sqlite3", __dir__))

  def self.connection
    Thread.current[:llc_app_sqlite] ||= open_connection
  end

  def self.open_connection
    FileUtils.mkdir_p(File.dirname(DB_PATH))
    db = SQLite3::Database.new(DB_PATH)
    db.results_as_hash = true
    db.busy_timeout = 5000
    db.execute("PRAGMA journal_mode = WAL;")
    db.execute("PRAGMA synchronous = NORMAL;")
    db.execute("PRAGMA foreign_keys = ON;")
    db
  end

  def self.migrate!
    db = connection
    db.execute(<<~SQL)
      CREATE TABLE IF NOT EXISTS inquiries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        full_name TEXT NOT NULL,
        email TEXT NOT NULL,
        company TEXT,
        domain_area TEXT NOT NULL,
        message TEXT NOT NULL,
        ip_address TEXT NOT NULL,
        user_agent TEXT,
        created_at TEXT NOT NULL
      );
    SQL

    db.execute(<<~SQL)
      CREATE TABLE IF NOT EXISTS rate_limits (
        ip_address TEXT PRIMARY KEY,
        attempts INTEGER NOT NULL DEFAULT 1,
        window_started_at INTEGER NOT NULL
      );
    SQL
  end
end
