require "active_record"

# ActiveRecord models describing the GitHub data we persist.
# Each model maps to a table defined in the DB setup/migrations.

class User < ActiveRecord::Base
  self.primary_key = "id"
  # A GitHub user can author many pull requests and many reviews.
  has_many :authored_pull_requests, class_name: "PullRequest", foreign_key: "author_id"
  has_many :authored_reviews, class_name: "Review", foreign_key: "author_id"
end

class Repo < ActiveRecord::Base
  # A repository has many pull requests.
  has_many :pull_requests
end

class PullRequest < ActiveRecord::Base
  # Each pull request belongs to a repo and can have many reviews.
  belongs_to :repo
  has_many :reviews
end

class Review < ActiveRecord::Base
  # Each review is attached to a single pull request.
  belongs_to :pull_request
end
