require "dotenv/load"
require_relative "lib/database"
require_relative "app"

Database.migrate!

run LlcApp
