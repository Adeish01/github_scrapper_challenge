require "bundler/setup"
require "active_record"
require "logger"
require "fileutils"
require "dotenv/load"  # loads .env

FileUtils.mkdir_p("db")
DB_FILE = "db/github_scraper.sqlite3"

ActiveRecord::Base.logger = Logger.new($stdout)
ActiveRecord::Base.establish_connection(
  adapter: "sqlite3",
  database: DB_FILE
)

ActiveRecord::Schema.define do
  unless ActiveRecord::Base.connection.table_exists?(:users)
    create_table :users do |t|
      t.integer :github_id, null: false
      t.string  :login
      t.string  :html_url
      t.timestamps
    end
    add_index :users, :github_id, unique: true
  end

  unless ActiveRecord::Base.connection.table_exists?(:repos)
    create_table :repos do |t|
      t.string  :name
      t.string  :full_name
      t.string  :html_url
      t.boolean :private, default: false
      t.boolean :archived, default: false
      t.timestamps
    end
    add_index :repos, :full_name, unique: true
  end

  unless ActiveRecord::Base.connection.table_exists?(:pull_requests)
    create_table :pull_requests do |t|
      t.references :repo, foreign_key: true
      t.integer    :number       # PR number
      t.string     :title
      t.datetime   :updated_at_github
      t.datetime   :closed_at_github
      t.datetime   :merged_at_github
      t.integer    :author_id    # references users.github_id
      t.integer    :additions
      t.integer    :deletions
      t.integer    :changed_files
      t.integer    :commits_count
      t.timestamps
    end
    add_index :pull_requests, [:repo_id, :number], unique: true
  end

  unless ActiveRecord::Base.connection.table_exists?(:reviews)
    create_table :reviews do |t|
      t.references :pull_request, foreign_key: true
      t.integer    :author_id
      t.string     :state
      t.datetime   :submitted_at
      t.timestamps
    end
  end
end
