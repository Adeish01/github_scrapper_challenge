# GitHub Scraper Challenge

## Objective

Build a scaper in Ruby of Github data. Use ActiveRecord for writing data into the database.

## Requirements

For all repositories in the Vercel organization, retrieve the following data:

- All public repositories for Vercel
- All pull requests for each repository
- All reviews for each pull request
- All github users who opened a pull request in a Vercel repo or did a review on one of the PRs

## Bonus

Not a requirement, but bonus if you can make it so your importer can handle rate limiting or any other errors it may encounter.

## Data points to store
- Name of repository
- URL to the repository
- Whether a repo is private or not
- Whether a repo is archived or not
- PR number
- PR title
- PR updated time
- PR closed time
- PR merged time
- PR author
- PR additions
- PR deletions
- PR changed files
- PR number of commits
- Who authored a review
- State of the review
- When the review was submitted
- User's github login

## How to run

1. Install Ruby and Bundler.
2. Install dependencies:

   ```bash
   bundle install
   ```

3. Create a `.env` file with your GitHub token (required):

   ```env
   GITHUB_TOKEN=ghp_your_personal_access_token_here
   # Optional overrides:
   # ORG=vercel            # default is "vercel"
   # SAMPLE_ONLY=1         # limit results for quick testing (5 repos, 10 PRs, 10 reviews) set value to 0 to disable Test mode
   ```

   Notes:
   - You must use a GitHub Personal Access Token with repo read permissions for public data (classic token is fine).

4. Run the scraper:

   ```bash
   ruby scraper.rb
   ```

   Data will be stored in `db/github_scraper.sqlite3`.

5. (Optional) Inspect the database with SQLite3:

   ```bash
   sqlite3 db/github_scraper.sqlite3
   .tables
   .schema
   ```

## What has been implemented

- Fetches all public repositories for the target organization (default `vercel`) using Octokit.
- Persists repositories, pull requests, reviews, and users to SQLite via ActiveRecord (`db/setup.rb`).
- Stores required data points for repositories and PRs, including counts (additions/deletions/changed files/commits).
- Captures reviews (author, state, submitted_at).
- De-duplicates users by their GitHub `id` and keeps `login`/`html_url` updated.
- Basic rate limit handling:
  - Proactive checks via `check_rate_limit` with sleep until reset when near the threshold.
  - Rescue/retry on `Octokit::TooManyRequests` with a backoff.
- Test mode via `SAMPLE_ONLY=1` to limit repos/PRs for faster runs.

