require "bundler/setup"
require "octokit"
require "dotenv/load"
require_relative "db/setup"
require_relative "lib/models"
 # Configuration: target org and test mode flag (via environment variables)
 # ORG defaults to "vercel"; set SAMPLE_ONLY=1 to limit results for faster testing.

GITHUB_ORG = ENV.fetch("ORG", "vercel")
TEST_MODE = ENV["SAMPLE_ONLY"] == "1"  # set SAMPLE_ONLY=1 to test quickly
 # Initialize GitHub API client (Octokit) with token and enable auto-pagination
client = Octokit::Client.new(access_token: ENV.fetch("GITHUB_TOKEN"))
# enable auto pagination for convenience. Octokit supports auto pagination.
client.auto_paginate = true
 # Helper: ensure a corresponding User record exists for a GitHub user-like resource.
 # Works with both Sawyer::Resource and Hash-like objects. Keeps login/html_url updated.
def find_or_create_user_from_resource(res)
  return nil unless res
  uid = res.id || res["id"]
  user = User.find_by(github_id: uid)
  unless user
    user = User.create!(
      github_id: uid,
      login: res.login || res["login"],
      html_url: res.html_url || res["html_url"]
    )
  end
  # keep login/html_url up to date
  user.update(login: res.login || res["login"], html_url: res.html_url || res["html_url"]) 
  user
end
 # Helper: proactively sleep when close to the GitHub API rate limit.
 # Uses Octokit helpers if available, otherwise falls back to last_response headers.
def check_rate_limit(client, threshold: 10)
  # Try Octokit helper if available, otherwise use last_response headers
  if client.respond_to?(:rate_limit_remaining)
    rem = client.rate_limit_remaining
    if rem && rem <= threshold
      rate = client.rate_limit
      reset_at = if rate.respond_to?(:resets_at) && rate.resets_at
                   rate.resets_at
                 elsif rate.respond_to?(:resources) && rate.resources && rate.resources.respond_to?(:core) && rate.resources.core.respond_to?(:reset)
                   Time.at(rate.resources.core.reset)
                 end
      if reset_at
        sleep_secs = [reset_at - Time.now, 0].max + 5
        puts "Rate limit low (#{rem}). Sleeping #{sleep_secs} seconds until #{reset_at}."
        sleep(sleep_secs)
      end
    end
  elsif client.last_response && client.last_response.headers
    rem = client.last_response.headers["x-ratelimit-remaining"].to_i
    reset = client.last_response.headers["x-ratelimit-reset"].to_i
    if rem <= threshold
      sleep_secs = [reset - Time.now.to_i, 0].max + 5
      puts "Rate limit low (#{rem}). Sleeping #{sleep_secs} seconds until reset."
      sleep(sleep_secs)
    end
  end
end
 # Main scraping workflow: fetch repos in the org, then PRs and reviews; persist to DB.
begin
  puts "Fetching public repos for #{GITHUB_ORG}..."
  repos = client.org_repos(GITHUB_ORG, type: "public", per_page: 100)
  repos = repos.first(5) if TEST_MODE  # sample mode for testing

  repos.each_with_index do |r, idx|
    check_rate_limit(client)
    repo = Repo.find_or_create_by(full_name: r.full_name)
    repo.update(
      name: r.name,
      html_url: r.html_url,
      private: r.private,
      archived: r.archived
    )
    puts "[#{idx+1}/#{repos.size}] Repo: #{r.full_name}"

    # list PRs (state: all)
    prs = client.pull_requests(r.full_name, state: "all", per_page: 100)
    prs = prs.first(10) if TEST_MODE

    prs.each do |pr_summary|
      check_rate_limit(client)
      # get full PR details (adds/deletes/changed_files/commits)
      pr = client.pull_request(r.full_name, pr_summary.number)
      pr_author = find_or_create_user_from_resource(pr.user)

      pr_record = PullRequest.find_or_initialize_by(repo_id: repo.id, number: pr.number)
      pr_record.update!(
        title: pr.title,
        updated_at_github: pr.updated_at,
        closed_at_github: pr.closed_at,
        merged_at_github: pr.merged_at,
        author_id: pr_author&.github_id,
        additions: pr.additions,
        deletions: pr.deletions,
        changed_files: pr.changed_files,
        commits_count: pr.commits
      )
      puts "  PR ##{pr.number} saved (#{pr.title})"

      # fetch reviews
      reviews = client.pull_request_reviews(r.full_name, pr.number)
      reviews.each do |rev|
        reviewer = find_or_create_user_from_resource(rev.user)
        Review.find_or_create_by!(
          pull_request_id: pr_record.id,
          author_id: reviewer&.github_id,
          state: rev.state,
          submitted_at: rev.submitted_at
        )
      end
    end
  end
   # Error handling: rate limiting and generic failures
rescue Octokit::TooManyRequests => e
  # Octokit exposes meaningful exceptions; sleep until reset date then retry if needed.
  puts "Hit rate limit: #{e.message}. Sleeping then retrying..."
  sleep 60
  retry
rescue StandardError => e
  puts "Error: #{e.class} - #{e.message}"
  puts e.backtrace.first(10)
end

